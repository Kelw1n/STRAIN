package com.texasprogram.app.data

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.texasprogram.app.model.ProgramProfile
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

/// Локальное хранилище профилей. Аналог SwiftData из iOS-версии:
/// список профилей плюс идентификатор активного.
class AppStore private constructor(val context: Context) {

    private val prefs: SharedPreferences =
        context.getSharedPreferences("strain.store", Context.MODE_PRIVATE)

    /// Один поток записи: сохранения идут строго по порядку, последнее побеждает.
    private val writer = java.util.concurrent.Executors.newSingleThreadExecutor()

    private val main = android.os.Handler(android.os.Looper.getMainLooper())
    private var revision = 0L
    private val pendingDeletes = mutableSetOf<String>()
    var saveFailed by mutableStateOf(false)
        private set

    fun retrySave() {
        saveFailed = false
        persist()
    }

    fun dismissSaveError() { saveFailed = false }

    private val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    }

    // После загрузки этот снимок меняет только последовательный поток записи.
    private var lastSavedProfiles: String? = null

    var profiles by mutableStateOf(loadProfiles())
        private set

    var activeId by mutableStateOf(prefs.getString(KEY_ACTIVE, "").orEmpty())
        private set

    val active: ProgramProfile?
        get() = profiles.firstOrNull { it.id == activeId } ?: profiles.firstOrNull()

    private fun loadProfiles(): List<ProgramProfile> {
        val raw = prefs.getString(KEY_PROFILES, null)
            ?: prefs.getString(KEY_PROFILES_BACKUP, null)
            ?: return emptyList()
        return try {
            decodeProfiles(raw)
        } catch (_: Exception) {
            // Если основной повреждён, пробуем резервную копию
            val backup = prefs.getString(KEY_PROFILES_BACKUP, null)
            try {
                backup?.let(::decodeProfiles) ?: keepUnreadable(raw)
            } catch (_: Exception) {
                keepUnreadable(raw)
            }
        }
    }

    private fun decodeProfiles(raw: String): List<ProgramProfile> =
        json.decodeFromString<List<ProgramProfile>>(raw).also { lastSavedProfiles = raw }

    /// Не прочиталось ни основное, ни запасное. Пустой список откроет создание
    /// профиля, и первое же сохранение затёрло бы данные навсегда — поэтому
    /// сырой текст откладываем под отдельный ключ: его можно будет достать.
    private fun keepUnreadable(raw: String): List<ProgramProfile> {
        if (prefs.getString(KEY_UNREADABLE, null) == null) {
            prefs.edit().putString(KEY_UNREADABLE, raw).commit()
        }
        return emptyList()
    }

    /// Запись в фоне и по порядку: разбор в JSON всех профилей с журналом
    /// подходов на каждую отметку подхода в главном потоке давал подёргивания.
    /// Профили неизменяемые, поэтому список можно отдать другому потоку как есть.
    /// `commit` в своём потоке — запись доходит до диска, а не висит в памяти.
    private fun persist() {
        val snapshot = profiles
        val active = activeId
        val version = ++revision
        val toDelete: List<String> = synchronized(pendingDeletes) {
            if (pendingDeletes.isEmpty()) emptyList() else pendingDeletes.toList().also { pendingDeletes.clear() }
        }
        writer.execute {
            val saved = runCatching {
                val serialized = json.encodeToString<List<ProgramProfile>>(snapshot)
                val previous = lastSavedProfiles
                val editor = prefs.edit()
                    .putString(KEY_PROFILES, serialized)
                    .putString(KEY_ACTIVE, active)
                // Выбор активного профиля не должен затирать предыдущий снимок.
                if (previous != serialized) editor.putString(KEY_PROFILES_BACKUP, previous ?: serialized)
                editor.commit().also { success -> if (success) lastSavedProfiles = serialized }
            }.getOrDefault(false)
            if (saved && toDelete.isNotEmpty()) {
                for (id in toDelete) {
                    if (snapshot.none { it.id == id }) {
                        NutritionStore.delete(NutritionStore.directory(context), id)
                        com.texasprogram.app.service.WeeklyReminder.delete(context, id)
                        com.texasprogram.app.model.CoachHistory.delete(com.texasprogram.app.model.CoachHistory.directory(context.filesDir), id)
                    }
                }
            } else if (!saved && toDelete.isNotEmpty()) {
                synchronized(pendingDeletes) { pendingDeletes.addAll(toDelete) }
            }
            main.post {
                if (version != revision) return@post
                saveFailed = !saved
            }
        }
    }

    /// Дождаться записи — при уходе приложения в фон.
    fun flush() {
        runCatching { writer.submit {}.get(2, java.util.concurrent.TimeUnit.SECONDS) }
    }

    /// `activate = false` — профиль добавится, но открытым останется текущий
    /// (копия чужой программы из ленты).
    fun add(profile: ProgramProfile, activate: Boolean = true) {
        profiles = profiles + profile
        if (activate) activeId = profile.id
        persist()
    }

    fun setActive(id: String) {
        activeId = id
        persist()
    }

    fun delete(id: String) {
        profiles = profiles.filterNot { it.id == id }
        if (activeId == id) activeId = profiles.firstOrNull()?.id.orEmpty()
        synchronized(pendingDeletes) { pendingDeletes.add(id) }
        com.texasprogram.app.service.WorkoutSessionManager.forgetProfile(id)
        persist()
        // Профилей не осталось: раньше будильник удалённого профиля звенел и дальше.
        if (profiles.isEmpty()) {
            com.texasprogram.app.service.ReminderScheduler.cancel(context)
            com.texasprogram.app.service.SupplementReminders.cancel(context)
        }
    }

    /// Профили неизменяемые: правка — это замена элемента списка новой копией.
    fun update(id: String, transform: (ProgramProfile) -> ProgramProfile) {
        profiles = profiles.map { current ->
            if (current.id != id) return@map current
            val updated = transform(current)
            // Номера дней совпадают в разных циклах. Старая сессия не должна писать в новый журнал.
            if (updated.cycleNumber != current.cycleNumber) {
                com.texasprogram.app.service.WorkoutSessionManager.forgetProfile(id)
            }
            updated
        }
        persist()
    }

    fun updateActive(transform: (ProgramProfile) -> ProgramProfile) {
        val current = active ?: return
        update(current.id, transform)
    }

    /// Восстановление из копии: профиль с тем же идентификатором заменяется.
    fun restore(profile: ProgramProfile) {
        com.texasprogram.app.service.SocialService.invalidateCloudBackupBase()
        com.texasprogram.app.service.WorkoutSessionManager.forgetProfile(profile.id)
        profiles = profiles.filterNot { it.id == profile.id } + profile
        if (activeId.isEmpty()) activeId = profile.id
        persist()
    }

    /// Подготовку можно прервать. Между установкой дневников, заменой
    /// профилей и обновлением открытого дневника точек приостановки нет.
    suspend fun importBackup(archive: BackupArchive, restored: List<ProgramProfile>, account: String? = null): Boolean {
        require(restored.isNotEmpty())
        val directory = NutritionStore.directory(context)
        BackupService.DiaryImport(directory).use { diaries ->
            withContext(Dispatchers.IO) { diaries.prepare(archive) }
            if (account != null && com.texasprogram.app.service.SocialService.token != account) return false
            diaries.install()
            restoreAll(restored)
            val nutrition = NutritionStore.get(context)
            val id = restored.first().id
            if (nutrition.profileId == id) nutrition.reload() else nutrition.open(id)
            return true
        }
    }

    /// Восстановление копии целиком: профили с теми же идентификаторами
    /// заменяются, и сразу открывается первый из копии. Раньше открытым
    /// оставался текущий — после переустановки это был только что созданный
    /// пустой профиль, и казалось, что копия «импортировалась, но не применилась».
    fun restoreAll(restored: List<ProgramProfile>) {
        if (restored.isEmpty()) return
        com.texasprogram.app.service.SocialService.invalidateCloudBackupBase()
        val ids = restored.map { it.id }.toSet()
        ids.forEach(com.texasprogram.app.service.WorkoutSessionManager::forgetProfile)
        profiles = profiles.filterNot { it.id in ids } + restored
        activeId = restored.first().id
        persist()
    }

    fun suggestedName(): String = if (profiles.isEmpty()) "Профиль" else "Профиль ${profiles.size + 1}"

    companion object {
        @Volatile
        private var instance: AppStore? = null

        /// Один на процесс: новый экземпляр после пересоздания экрана читал бы
        /// настройки, пока фоновая запись ещё не дошла, и получил бы старые данные.
        fun get(context: Context): AppStore =
            instance ?: synchronized(this) {
                instance ?: AppStore(context.applicationContext).also { instance = it }
            }

        private const val KEY_PROFILES = "profiles"
        private const val KEY_PROFILES_BACKUP = "profiles_backup"
        private const val KEY_ACTIVE = "activeId"
        private const val KEY_UNREADABLE = "profiles_unreadable"
    }
}
