package com.texasprogram.app.data

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.texasprogram.app.model.FoodEntry
import com.texasprogram.app.model.LimarMethod
import com.texasprogram.app.model.NormChange
import com.texasprogram.app.model.Nutrients
import com.texasprogram.app.model.NutritionData
import com.texasprogram.app.model.NutritionGoal
import com.texasprogram.app.model.NutritionPlan
import com.texasprogram.app.model.Supplement
import com.texasprogram.app.model.SupplementData
import com.texasprogram.app.model.SupplementTracker
import kotlinx.serialization.json.Json
import java.io.File
import java.time.LocalDate
import java.time.ZoneId

/// Дневник питания открытого профиля.
///
/// Каждый профиль — свой файл в папке приложения, а не поле профиля:
/// если вкладку «Питание» уберут, профили откроются как ни в чём не бывало.
/// Формат файла тот же, что у питания в копии iOS.
class NutritionStore(private val directory: File) {

    /// Добавки поменялись или открыт другой профиль — пересобрать напоминания.
    /// У тестового дневника его нет.
    var onSupplementsChanged: ((SupplementData) -> Unit)? = null

    var storageError by mutableStateOf<String?>(null)
    var readFailed by mutableStateOf(false)
        private set

    var profileId by mutableStateOf<String?>(null)
        private set
    var data by mutableStateOf(NutritionData())
        private set

    /// Профиль сменился — читаем его файл. Тот же профиль второй раз не перечитываем.
    fun open(profileId: String) {
        if (this.profileId == profileId && !readFailed) return
        if (this.profileId != profileId) data = NutritionData()
        this.profileId = profileId
        reload()
    }

    /// После восстановления из копии файл мог смениться под открытым профилем.
    fun reload() {
        val id = profileId ?: return
        try {
            data = readDiary(directory, id) ?: NutritionData()
            readFailed = false
            storageError = null
        } catch (error: Exception) {
            readFailed = true
            storageError = "Не удалось прочитать дневник питания"
        }
        rescheduleReminders()
    }

    // MARK: Записи

    fun add(entries: List<FoodEntry>): Boolean {
        if (entries.isEmpty()) return true
        return save(data.copy(entries = data.entries + entries))
    }

    fun update(entry: FoodEntry): Boolean {
        if (data.entries.none { it.id == entry.id }) return false
        return save(data.copy(entries = data.entries.map { if (it.id == entry.id) entry else it }))
    }

    fun remove(entry: FoodEntry): Boolean = save(data.copy(entries = data.entries.filterNot { it.id == entry.id }))

    /// Недавние продукты без повторов по названию — добавить ещё раз в одно касание.
    fun recentFoods(limit: Int = 12): List<FoodEntry> {
        if (limit <= 0) return emptyList()
        val seen = mutableSetOf<String>()
        val result = mutableListOf<FoodEntry>()
        for (entry in data.entries.sortedByDescending { it.date }) {
            val key = entry.name.trim().lowercase()
            if (key.isEmpty() || !seen.add(key)) continue
            result += entry
            if (result.size == limit) break
        }
        return result
    }

    // MARK: Метод

    /// Новая неделя наблюдения с сегодняшнего дня. Записи еды остаются.
    fun startObservation(day: LocalDate = LocalDate.now(), zone: ZoneId = ZoneId.systemDefault()) {
        save(data.copy(plan = NutritionPlan(observationStart = LimarMethod.startOf(day, zone))))
    }

    fun choose(goal: NutritionGoal, maintenance: Nutrients, today: LocalDate = LocalDate.now(), zone: ZoneId = ZoneId.systemDefault()) {
        val plan = data.plan ?: return
        val start = LimarMethod.startOf(today, zone)
        val norm = LimarMethod.startingNorm(goal, maintenance)
        save(
            data.copy(
                plan = plan.copy(
                    maintenance = maintenance,
                    goal = goal,
                    target = norm,
                    stepStart = start,
                    history = plan.history + NormChange(start, norm, goal.title)
                )
            )
        )
    }

    /// Новая норма после недельной проверки — или прежняя ещё на неделю.
    fun apply(norm: Nutrients, note: String, today: LocalDate = LocalDate.now(), zone: ZoneId = ZoneId.systemDefault()) {
        val plan = data.plan ?: return
        val start = LimarMethod.startOf(today, zone)
        save(data.copy(plan = plan.copy(target = norm, stepStart = start, history = plan.history + NormChange(start, norm, note))))
    }

    fun setManualGoal(goal: NutritionGoal, kcal: Double, weightKg: Double?, today: LocalDate = LocalDate.now(), zone: ZoneId = ZoneId.systemDefault()) {
        val start = LimarMethod.startOf(today, zone)
        val norm = balancedNorm(kcal, weightKg)
        val base = data.plan ?: NutritionPlan(observationStart = start)
        save(
            data.copy(
                plan = base.copy(
                    maintenance = norm,
                    goal = goal,
                    target = norm,
                    stepStart = start,
                    history = base.history + NormChange(start, norm, "Своя норма · ${goal.title}")
                )
            )
        )
    }

    fun resetPlan() {
        save(data.copy(plan = null))
    }

    // MARK: Добавки

    val supplements: SupplementData get() = data.supplements ?: SupplementData()

    /// Новая добавка или правка старой.
    fun saveSupplement(item: Supplement): Boolean {
        val current = supplements
        val items = if (current.items.any { it.id == item.id }) current.items.map { if (it.id == item.id) item else it }
        else current.items + item
        return setSupplements(current.copy(items = items))
    }

    /// Добавка уходит вместе со своими отметками.
    fun deleteSupplement(item: Supplement): Boolean {
        val current = supplements
        return setSupplements(SupplementData(current.items.filterNot { it.id == item.id }, current.taken.filterNot { it.supplementId == item.id }))
    }

    /// «Выпил» — или снять отметку, если нажал по ошибке.
    fun toggleSupplement(item: Supplement, day: LocalDate, now: java.time.Instant = java.time.Instant.now(), zone: ZoneId = ZoneId.systemDefault()) {
        setSupplements(SupplementTracker.pruned(SupplementTracker.toggle(item, day, supplements, now, zone), now, zone))
    }

    private fun setSupplements(next: SupplementData): Boolean {
        if (!save(data.copy(supplements = if (next.items.isEmpty() && next.taken.isEmpty()) null else next))) return false
        rescheduleReminders()
        return true
    }

    /// Напоминания — по добавкам открытого профиля. Выпил всё до времени
    /// напоминания — сегодня оно уже не придёт.
    fun rescheduleReminders() {
        onSupplementsChanged?.invoke(supplements)
    }

    // MARK: Файлы

    private fun save(next: NutritionData): Boolean {
        val id = profileId
        if (readFailed || id == null) {
            storageError = "Не удалось прочитать дневник питания"
            return false
        }
        return try {
            write(directory, id, next)
            storageError = null
            data = next
            true
        } catch (error: Exception) {
            storageError = "Не удалось сохранить дневник питания"
            false
        }
    }

    companion object {
        /// Быстрый старт без недели наблюдения — если человек уже знает свою норму калорий.
        /// Дальше недельные проверки по методу Лимара работают как обычно.
        fun balancedNorm(kcal: Double, weightKg: Double?): Nutrients {
            val clampedKcal = kcal.coerceIn(1000.0, 8000.0)
            val protein: Double
            val fat: Double
            if (weightKg != null && weightKg > 30.0 && weightKg < 220.0) {
                protein = (weightKg * 1.8).coerceIn(clampedKcal * 0.18 / 4.0, clampedKcal * 0.35 / 4.0)
                fat = (weightKg * 0.9).coerceIn(clampedKcal * 0.18 / 9.0, clampedKcal * 0.35 / 9.0)
            } else {
                protein = clampedKcal * 0.25 / 4.0
                fat = clampedKcal * 0.25 / 9.0
            }
            val carbs = maxOf(0.0, (clampedKcal - protein * 4.0 - fat * 9.0) / 4.0)
            return Nutrients(kcal = clampedKcal, protein = protein, fat = fat, carbs = carbs).rounded()
        }

        @Volatile
        private var instance: NutritionStore? = null

        fun get(context: Context): NutritionStore =
            instance ?: synchronized(this) {
                instance ?: NutritionStore(directory(context)).also { store ->
                    val app = context.applicationContext
                    store.onSupplementsChanged = { com.texasprogram.app.service.SupplementReminders.reschedule(app, it) }
                    instance = store
                }
            }

        fun directory(context: Context): File = File(context.applicationContext.filesDir, "nutrition")

        private val json = Json {
            ignoreUnknownKeys = true
            encodeDefaults = true
        }

        private val safeIdPattern = Regex("^[A-Za-z0-9._-]+$")

        private fun safeProfileName(profileId: String): String =
            if (safeIdPattern.matches(profileId) && !profileId.contains("..")) profileId
            else android.util.Base64.encodeToString(
                profileId.toByteArray(Charsets.UTF_8),
                android.util.Base64.URL_SAFE or android.util.Base64.NO_WRAP or android.util.Base64.NO_PADDING
            )

        fun file(directory: File, profileId: String): File = File(directory, "${safeProfileName(profileId)}.json")

        fun read(directory: File, profileId: String): NutritionData? = runCatching {
            readDiary(directory, profileId)
        }.getOrNull()

        fun readDiary(directory: File, profileId: String): NutritionData? = try {
            json.decodeFromString<NutritionData>(java.nio.file.Files.readAllBytes(file(directory, profileId).toPath()).toString(Charsets.UTF_8))
        } catch (missing: java.nio.file.NoSuchFileException) {
            null
        }

        fun write(directory: File, profileId: String, data: NutritionData) {
            directory.mkdirs()
            val temporary = File.createTempFile("diary-", ".tmp", directory)
            try {
                temporary.writeText(json.encodeToString(NutritionData.serializer(), data))
                val target = file(directory, profileId).toPath()
                try {
                    java.nio.file.Files.move(
                        temporary.toPath(),
                        target,
                        java.nio.file.StandardCopyOption.ATOMIC_MOVE,
                        java.nio.file.StandardCopyOption.REPLACE_EXISTING
                    )
                } catch (_: java.nio.file.AtomicMoveNotSupportedException) {
                    java.nio.file.Files.move(
                        temporary.toPath(),
                        target,
                        java.nio.file.StandardCopyOption.REPLACE_EXISTING
                    )
                }
            } finally {
                temporary.delete()
            }
        }

        fun delete(directory: File, profileId: String) {
            runCatching { file(directory, profileId).delete() }
        }
    }
}

/// Свой ключ Google AI у каждого — в закрытых настройках приложения, как код
/// входа в ленту. В коде приложения и в репозитории ключей нет.
object GeminiKeyStore {
    private const val PREFS = "strain.gemini"
    private const val KEY = "api-key"

    fun mode(context: Context): String {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        return prefs.getString("provider", null) ?: if (prefs.getString(KEY, null).isNullOrBlank()) "strain" else "google"
    }
    fun setMode(context: Context, mode: String) { context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString("provider", mode).apply() }
    fun savedKey(context: Context): String? = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        .getString(if (mode(context) == "rusapix") "rusapix-key" else KEY, null)?.takeIf { it.isNotBlank() }
    fun load(context: Context): String? = when (mode(context)) {
        "strain" -> "strain-default"
        "google" -> savedKey(context)
        "rusapix" -> savedKey(context)?.let { "rusapix:$it" }
        else -> null
    }

    fun save(context: Context, key: String?) {
        val value = key?.trim().orEmpty()
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().apply {
            val slot = if (mode(context) == "rusapix") "rusapix-key" else KEY
            if (value.isEmpty()) remove(slot) else putString(slot, value)
        }.apply()
    }
}
