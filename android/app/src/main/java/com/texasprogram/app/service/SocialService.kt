package com.texasprogram.app.service

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.exifinterface.media.ExifInterface
import com.texasprogram.app.data.BackupService
import com.texasprogram.app.data.NutritionStore
import com.texasprogram.app.model.SocialVoice
import com.texasprogram.app.model.SocialCircle
import com.texasprogram.app.model.ChallengeKind
import com.texasprogram.app.model.ChallengeScoreUpdate
import com.texasprogram.app.model.SocialChallenge
import com.texasprogram.app.model.SocialWeekWinner
import com.texasprogram.app.model.AchievementCalculator
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.ChatPending
import com.texasprogram.app.model.SocialChatWorkout
import com.texasprogram.app.model.SocialActivityPage
import com.texasprogram.app.model.SocialBadge
import com.texasprogram.app.model.PersonalRecords
import com.texasprogram.app.model.SocialRecord
import com.texasprogram.app.model.TrainingHeatmap
import com.texasprogram.app.model.SocialHeatmap
import com.texasprogram.app.model.SocialChatList
import com.texasprogram.app.model.SocialChatPage
import com.texasprogram.app.model.SocialChatSearchPage
import com.texasprogram.app.model.SocialComment
import com.texasprogram.app.model.SocialFeedPage
import com.texasprogram.app.model.SocialFormat
import com.texasprogram.app.model.SocialLeaderboardEntry
import com.texasprogram.app.model.LiveCheerPreset
import com.texasprogram.app.model.SocialCheersPage
import com.texasprogram.app.model.SocialLive
import com.texasprogram.app.model.SocialLiveCheer
import com.texasprogram.app.model.SocialLiveFriend
import com.texasprogram.app.model.SocialMessage
import com.texasprogram.app.model.SocialPost
import com.texasprogram.app.model.SocialPostDraft
import com.texasprogram.app.model.SocialProgramBuilder
import com.texasprogram.app.model.SocialProgramDay
import com.texasprogram.app.model.SocialTogether
import com.texasprogram.app.model.SocialTogetherState
import com.texasprogram.app.model.SocialUser
import com.texasprogram.app.model.ShowcaseBadgePosition
import com.texasprogram.app.model.SocialUserShort
import com.texasprogram.app.model.SocialWeekStats
import com.texasprogram.app.model.SocialWorkout
import com.texasprogram.app.model.WeeklyStatsBuilder
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.encodeToJsonElement
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.asRequestBody
import java.util.concurrent.TimeUnit
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.security.MessageDigest
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.time.LocalDate
import java.util.UUID

/// Ошибка ленты с понятным текстом: показываем её человеку как есть.
class SocialException(message: String, val status: Int = 0) : Exception(message) {
    /// Нет связи, сервер просыпается или занят — стоит попробовать ещё раз позже.
    val isRetryable: Boolean get() = status == 0 || status == 429 || status >= 500
}

/// Лента STRAIN: профиль, подписки, посты, лайки и комментарии.
///
/// Состояние — в Compose-переменных: экраны перерисовываются сами, когда
/// меняется профиль или очередь публикаций. Сеть — на фоновом потоке.
object SocialService {
    const val DEFAULT_SERVER = "https://kelw1n-strain.ddnsfree.com"
    private const val LEGACY_SERVER = "https://kelw1n-strain.duckdns.org"
    private const val PREFS = "social"

    private lateinit var appContext: Context
    @Volatile private var initialized = false
    private val initLock = Any()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var syncJob: Job? = null
    private var badgePositionSave: Job? = null
    private var autoBackupJob: Job? = null

    val json = Json {
        ignoreUnknownKeys = true
        coerceInputValues = true
        explicitNulls = false
        encodeDefaults = true
    }

    var token by mutableStateOf<String?>(null)
        private set
    @Volatile private var accountGeneration = 0L
    var connectionVersion by mutableIntStateOf(0)
        private set
    var accountVersion by mutableIntStateOf(0)
        private set
    var me by mutableStateOf<SocialUser?>(null)
        private set
    /// Посты в очереди на отправку — их видно в ленте до того, как они уйдут.
    var outbox by mutableStateOf<List<SocialPostDraft>>(emptyList())
        private set
    var outboxError by mutableStateOf<String?>(null)
        private set
    var isFlushing by mutableStateOf(false)
        private set
    /// Меняется после каждой публикации или удаления: ленты по нему перезагружаются.
    var feedVersion by mutableIntStateOf(0)
        private set
    /// Непрочитанные личные сообщения — точка на вкладке «Друзья».
    var unreadMessages by mutableIntStateOf(0)
        private set
    /// Новые лайки, комментарии и подписчики — точка на колокольчике и вкладке «Главное».
    var unseenActivity by mutableIntStateOf(0)
        private set
    /// Приглашения в челленджи, на которые ещё не ответил.
    var challengeInvites by mutableIntStateOf(0)
    /// Подписки, которые тренируются прямо сейчас.
    var liveFriends by mutableStateOf<List<SocialLiveFriend>>(emptyList())
        private set
    /// Приглашения на совместную тренировку и идущая совместная тренировка.
    var together by mutableStateOf(SocialTogetherState())
        private set
    /// Переписка прячет панель вкладок: внизу экрана живёт поле ввода.
    var hidesTabBar by mutableStateOf(false)
    /// Сообщения, которые ещё не ушли: лежат на телефоне и отправляются сами.
    var pendingMessages by mutableStateOf<List<ChatPending>>(emptyList())
        private set
    /// Сервер отказал — такое сообщение само больше не уйдёт: его повторяют или удаляют.
    var pendingFailures by mutableStateOf<Map<String, String>>(emptyMap())
        private set
    /// Последняя попытка отправить упёрлась в отсутствие связи.
    var chatOffline by mutableStateOf(false)
        private set
    /// Видно ли друзьям, что идёт тренировка.
    var sharesLive by mutableStateOf(true)
        private set
    var autoCloudBackupEnabled by mutableStateOf(true)
        private set
    var lastCloudBackupAt by mutableLongStateOf(0L)
        private set

    /// Последняя загруженная лента: при переходе между вкладками она видна сразу,
    /// а свежая подгружается без пустого экрана со спиннером.
    val feedCache = mutableMapOf<FeedScope, SocialFeedPage>()

    /// Профили и комментарии, которые уже открывали. Экран под открытым поверх
    /// создаётся заново при возврате «Назад» — с кэшем он сразу показывает
    /// прошлое содержимое, а не пустой экран со спиннером.
    val userCache = mutableMapOf<String, Pair<SocialUser, SocialFeedPage>>()
    val commentCache = mutableMapOf<String, List<SocialComment>>()

    val isSignedIn: Boolean get() = token != null
    val isPreviewBuild: Boolean get() = ::appContext.isInitialized && appContext.packageName == "com.texasprogram.app.preview"

    fun init(context: Context) {
        if (initialized) return
        synchronized(initLock) {
            if (initialized) return
            appContext = context.applicationContext
            token = prefs().getString("token", null)
            sharesLive = prefs().getBoolean("share_live", true)
            autoCloudBackupEnabled = prefs().getBoolean("social_auto_cloud_backup", true)
            lastCloudBackupAt = prefs().getLong("social_last_cloud_backup_at", 0L)
            reloadPostQueue()
            pendingMessages = ChatOutboxStore.loadAll()
            // Связь вернулась — неотправленное уходит само.
            runCatching {
                appContext.getSystemService(ConnectivityManager::class.java)?.registerDefaultNetworkCallback(
                    object : ConnectivityManager.NetworkCallback() {
                        override fun onAvailable(network: Network) {
                            scope.launch {
                                flushOutbox()
                                connectionVersion++
                            }
                        }
                    }
                )
            }
            initialized = true
        }
    }

    private fun prefs() = appContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    val serverUrl: String
        get() {
            val saved = if (::appContext.isInitialized) prefs().getString("server", null) else null
            if (saved != null && (saved.startsWith("https://") || saved.startsWith("http://127.0.0.1") || saved.startsWith("http://localhost"))) {
                val address = saved.trimEnd('/')
                return if (address.equals(LEGACY_SERVER, ignoreCase = true)) DEFAULT_SERVER else address
            }
            return DEFAULT_SERVER
        }

    fun imageUrl(id: String?): String? = id?.takeIf { it.isNotBlank() }?.let { "$serverUrl/v2/images/${q(it)}" }

    private const val MAX_RESPONSE_BYTES = 4 * 1024 * 1024

    private fun readBoundedText(stream: java.io.InputStream?): String {
        if (stream == null) return ""
        return stream.use { input ->
            val out = ByteArrayOutputStream()
            val buf = ByteArray(8192)
            var total = 0
            while (true) {
                val read = input.read(buf)
                if (read < 0) break
                total += read
                if (total > MAX_RESPONSE_BYTES) throw IOException("Ответ сервера слишком большой")
                out.write(buf, 0, read)
            }
            out.toString(Charsets.UTF_8.name())
        }
    }

    // MARK: Запросы

    private suspend fun call(
        method: String,
        path: String,
        body: String? = null,
        bytes: ByteArray? = null,
        contentType: String? = null,
        requiresAuth: Boolean = false,
        useToken: String? = token,
        background: Boolean = false,
        headers: Map<String, String> = emptyMap()
    ): String {
        val generation = accountGeneration
        if (requiresAuth && useToken != token) throw CancellationException("Account changed")
        val attempts = if (method == "GET" && !background) 3 else 1
        val timeoutMs = if (background) 4_000 else 75_000
        val result = withContext(Dispatchers.IO) {
            if (requiresAuth && useToken == null) throw SocialException("Сначала создай профиль STRAIN во вкладке «Профиль».", 401)
            val payload = body?.toByteArray(Charsets.UTF_8) ?: bytes
            for (attempt in 1..attempts) {
                if (attempt > 1) delay(2_000L * (attempt - 1))
                if (generation != accountGeneration) throw CancellationException("Account changed")
                val connection = try {
                    URL(serverUrl + "/v2" + path).openConnection() as HttpURLConnection
                } catch (e: Exception) {
                    throw SocialException("Неверный адрес сервера")
                }
                try {
                    connection.requestMethod = method
                    headers.forEach { (name, value) -> connection.setRequestProperty(name, value) }
                    // Спящий бесплатный сервер просыпается до минуты; для фонового опроса лимит короткий.
                    connection.connectTimeout = timeoutMs
                    connection.readTimeout = timeoutMs
                    connection.setRequestProperty("Accept", "application/json")
                    if (background) connection.setRequestProperty("X-Background-Poll", "1")
                    useToken?.let { connection.setRequestProperty("Authorization", "Bearer $it") }
                    if (payload != null) {
                        connection.doOutput = true
                        connection.setRequestProperty("Content-Type", if (body != null) "application/json; charset=utf-8" else contentType ?: "application/octet-stream")
                        connection.setFixedLengthStreamingMode(payload.size)
                        connection.outputStream.use { it.write(payload) }
                    }
                    val status = connection.responseCode
                    val stream = if (status in 200..299) connection.inputStream else connection.errorStream
                    val text = readBoundedText(stream)
                    if (status in setOf(502, 503, 504) && attempt < attempts) continue
                    if (status !in 200..299) {
                        val message = runCatching {
                            json.parseToJsonElement(text).jsonObject["error"]?.jsonPrimitive?.content
                        }.getOrNull() ?: if (status == 503) "Сервер ленты ещё не настроен или перезапускается." else "Ошибка сервера ($status)"
                        throw SocialException(message, status)
                    }
                    return@withContext text
                } catch (e: SocialException) {
                    throw e
                } catch (e: IOException) {
                    if (attempt < attempts) continue
                    throw SocialException("Нет связи с сервером. Если ленту давно не открывали, сервер просыпается — попробуй через полминуты.")
                } catch (e: RuntimeException) {
                    // Сбой внутри HttpURLConnection не должен ронять приложение.
                    throw SocialException("Не удалось связаться с сервером")
                } finally {
                    connection.disconnect()
                }
            }
            throw SocialException("Нет связи с сервером. Если ленту давно не открывали, сервер просыпается — попробуй через полминуты.")
        }
        // Проверяем на главном потоке, прежде чем ответ попадёт в состояние экранов.
        if (generation != accountGeneration) throw CancellationException("Account changed")
        return result
    }

    private inline fun <reified T> decode(text: String): T = try {
        json.decodeFromString<T>(text)
    } catch (e: Exception) {
        throw SocialException("Сервер ответил непонятно — возможно, приложение устарело.")
    }

    private fun q(value: String) = URLEncoder.encode(value, "UTF-8")

    // MARK: Профиль

    @Serializable
    private data class RegisterResponse(val token: String, val user: SocialUser)

    suspend fun register(username: String) {
        val name = SocialFormat.normalizedUsername(username)
        if (!SocialFormat.isValidUsername(name)) throw SocialException("Юзернейм: 3–24 символа — латиница, цифры, точка и подчёркивание")
        val body = buildJsonObject { put("username", name) }.toString()
        val response = decode<RegisterResponse>(call("POST", "/register", body = body, useToken = null))
        storeToken(response.token)
        me = response.user
    }

    /// Вход кодом с другого телефона или из резервной копии.
    suspend fun signIn(code: String) {
        val cleaned = code.trim().lowercase()
        if (!Regex("^[a-f0-9]{64}$").matches(cleaned)) throw SocialException("Код входа — 64 символа из цифр и латинских букв a–f")
        val user = decode<SocialUser>(call("GET", "/me", useToken = cleaned))
        storeToken(cleaned)
        me = user
    }

    /// Код из копии подхватываем молча, только если своего профиля ещё нет.
    fun adoptBackupToken(code: String?) {
        if (token != null || code.isNullOrBlank()) return
        scope.launch { if (token == null) runCatching { signIn(code) } }
    }

    fun signOut() {
        storeToken(null)
        me = null
        unreadMessages = 0
        unseenActivity = 0
        challengeInvites = 0
        liveFriends = emptyList()
        together = SocialTogetherState()
        lastLive = null
    }

    suspend fun deleteAccount() {
        val account = token
        val drafts = outbox
        call("DELETE", "/me", requiresAuth = true, useToken = account)
        // Неотправленные посты удалённого профиля не должны уйти от имени следующего.
        withContext(Dispatchers.IO) { drafts.forEach { OutboxStore.remove(it.clientId) } }
        if (token != account) return
        outbox = emptyList()
        signOut()
    }

    private fun storeToken(value: String?) {
        if (token != value) {
            accountGeneration++
            accountVersion++
            sentHandlers.clear()
            syncJob?.cancel()
            liveJob?.cancel()
            autoBackupJob?.cancel()
            badgePositionSave?.cancel()
            badgePositionSave = null
            VoicePlayer.stop()
            CirclePlayer.stop()
            if (initialized) {
                val app = appContext
                runCatching { coil.Coil.imageLoader(app).memoryCache?.clear() }
                scope.launch(Dispatchers.IO) {
                    VoicePlayer.clearCache(app)
                    CirclePlayer.clearCache(app)
                    clearDiskImageCache(app)
                }
            }
            me = null
            unreadMessages = 0
            unseenActivity = 0
            challengeInvites = 0
            liveFriends = emptyList()
            together = SocialTogetherState()
            lastLive = null
            typingSentAt.clear()
            chatOffline = false
            preparingClientIds.clear()
            cancelledPreparingMessages.clear()
            discardedWhileSending.clear()
            discardedDrafts.clear()
            pendingMessages.forEach { ChatOutboxStore.remove(it.clientId) }
            pendingMessages = emptyList()
            pendingFailures = emptyMap()
            saveLastCloudBackupAt(0L)
            invalidateCloudBackupBase()
            ChallengeStore.clear()
            if (initialized) SocialNotifier.resetCounts(appContext)
        }
        token = value
        outboxError = null
        reloadPostQueue()
        prefs().edit().apply { if (value == null) remove("token") else putString("token", value) }.apply()
        prefs().edit().remove("sync_fingerprint").apply()
        feedCache.clear()
        userCache.clear()
        commentCache.clear()
        feedVersion++
    }

    suspend fun refreshMe() {
        val account = token ?: return
        try {
            val user = decode<SocialUser>(call("GET", "/me", useToken = account))
            if (token == account) me = user
        } catch (e: SocialException) {
            if (e.status == 401 && token == account) signOut()
        }
    }

    /// Правка профиля: в JSON уходят только заданные поля. `clearHeight`
    /// отправляет null — рост стёрт, а не «не трогать».
    data class ProfilePatch(
        val username: String? = null,
        val bio: String? = null,
        val heightCm: Int? = null,
        val clearHeight: Boolean = false,
        val weightKg: Double? = null,
        val showBody: Boolean? = null,
        val avatar: String? = null,
        val cover: String? = null,
        val coverPreset: String? = null,
        val clearCoverPreset: Boolean = false,
        val avatarMotion: String? = null,
        val coverMotion: String? = null,
        val featuredBadges: List<String>? = null,
        val profileAccent: String? = null,
        val badgePositions: Map<String, ShowcaseBadgePosition>? = null,
        val programs: List<SocialProgramDay>? = null,
        val achievements: List<SocialBadge>? = null,
        val records: List<SocialRecord>? = null,
        val heatmap: SocialHeatmap? = null,
        val stats: SocialWeekStats? = null
    ) {
        fun toJson(): String {
            val map = mutableMapOf<String, JsonElement>()
            username?.let { map["username"] = JsonPrimitive(it) }
            bio?.let { map["bio"] = JsonPrimitive(it) }
            if (clearHeight) map["heightCm"] = JsonNull else heightCm?.let { map["heightCm"] = JsonPrimitive(it) }
            weightKg?.let { map["weightKg"] = JsonPrimitive(it) }
            showBody?.let { map["showBody"] = JsonPrimitive(it) }
            avatar?.let { map["avatar"] = JsonPrimitive(it) }
            cover?.let { map["cover"] = JsonPrimitive(it) }
            if (clearCoverPreset) map["coverPreset"] = JsonNull else coverPreset?.let { map["coverPreset"] = JsonPrimitive(it) }
            avatarMotion?.let { map["avatarMotion"] = JsonPrimitive(it) }
            coverMotion?.let { map["coverMotion"] = JsonPrimitive(it) }
            featuredBadges?.let { map["featuredBadges"] = JsonArray(it.map(::JsonPrimitive)) }
            profileAccent?.let { map["profileAccent"] = JsonPrimitive(it) }
            badgePositions?.let { map["badgePositions"] = json.encodeToJsonElement(it) }
            programs?.let { map["programs"] = json.encodeToJsonElement(kotlinx.serialization.builtins.ListSerializer(SocialProgramDay.serializer()), it) }
            achievements?.let { map["achievements"] = json.encodeToJsonElement(kotlinx.serialization.builtins.ListSerializer(SocialBadge.serializer()), it) }
            records?.let { map["records"] = json.encodeToJsonElement(kotlinx.serialization.builtins.ListSerializer(SocialRecord.serializer()), it) }
            heatmap?.let { map["heatmap"] = json.encodeToJsonElement(SocialHeatmap.serializer(), it) }
            stats?.let { map["stats"] = json.encodeToJsonElement(SocialWeekStats.serializer(), it) }
            return JsonObject(map).toString()
        }
    }

    suspend fun update(patch: ProfilePatch): SocialUser {
        val account = token
        val user = decode<SocialUser>(call("PATCH", "/me", body = patch.toJson(), requiresAuth = true, useToken = account))
        if (token != account) throw CancellationException("Account changed")
        me = user
        return user
    }

    /// Программа, медали, вес и сводка недели — в профиль. Шлём, только если что-то поменялось.
    fun scheduleSync(profile: ProgramProfile) {
        val account = token ?: return
        if (!::appContext.isInitialized || isPreviewBuild) return
        syncJob?.cancel()
        syncJob = scope.launch {
            delay(3_000)
            val patch = withContext(Dispatchers.Default) {
                val completeHistory = profile.completionLog.isNotEmpty() || !profile.hasUndatedWorkoutMarks
                ProfilePatch(
                    weightKg = profile.latestBodyWeight,
                    programs = SocialProgramBuilder.days(profile),
                    achievements = if (completeHistory) AchievementCalculator.badges(AchievementCalculator.progress(profile)) else null,
                    records = if (completeHistory) PersonalRecords.records(profile) else null,
                    heatmap = if (completeHistory) TrainingHeatmap.build(profile) else null,
                    stats = if (completeHistory) WeeklyStatsBuilder.stats(profile) else null
                )
            }
            val fingerprint = patch.toJson()
            val serverBehind = me?.let { (patch.stats?.xp ?: 0) > (it.xp ?: 0) } ?: false
            if (token != account || (!serverBehind && fingerprint == prefs().getString("sync_fingerprint", null))) return@launch
            // При отмене запроса сервер уже мог принять изменения.
            prefs().edit().remove("sync_fingerprint").apply()
            for (attempt in 0..1) {
                if (token != account) return@launch
                try {
                    update(patch)
                    if (token == account) prefs().edit().putString("sync_fingerprint", fingerprint).apply()
                    return@launch
                } catch (e: SocialException) {
                    if (!e.isRetryable || attempt != 0) return@launch
                    delay(10_000)
                } catch (e: CancellationException) {
                    throw e
                } catch (_: Exception) { return@launch }
            }
        }
    }

    // MARK: Люди

    /// Свои тренировки и программы других людей — вкладка «Сообщество».
    suspend fun communityPrograms(query: String = ""): List<com.texasprogram.app.model.CommunityProgram> =
        decode(call("GET", if (query.isBlank()) "/programs" else "/programs?q=${q(query.trim())}"))

    suspend fun user(username: String): SocialUser = decode(call("GET", "/users/${q(username)}"))

    suspend fun searchUsers(query: String): List<SocialUserShort> = decode(call("GET", "/users?q=${q(query)}"))

    suspend fun followers(username: String): List<SocialUserShort> = decode(call("GET", "/users/${q(username)}/followers"))

    suspend fun following(username: String): List<SocialUserShort> = decode(call("GET", "/users/${q(username)}/following"))

    suspend fun setFollowing(username: String, follow: Boolean): SocialUser {
        val user = decode<SocialUser>(call(if (follow) "POST" else "DELETE", "/users/${q(username)}/follow", requiresAuth = true))
        feedCache.remove(FeedScope.FOLLOWING)
        userCache.remove(username)
        feedVersion++
        refreshMe()
        return user
    }

    // MARK: Посты

    enum class FeedScope(val title: String, val query: String) {
        ALL("Все", "all"),
        FOLLOWING("Подписки", "following"),
        SAVED("Сохранённое", "saved")
    }

    suspend fun feed(scope: FeedScope, before: String? = null): SocialFeedPage {
        if (scope == FeedScope.SAVED) {
            val tail = before?.let { "?before=${q(it)}" }.orEmpty()
            return decode(call("GET", "/posts/saved$tail", requiresAuth = true))
        }
        val tail = before?.let { "&before=${q(it)}" }.orEmpty()
        return decode(call("GET", "/feed?scope=${scope.query}$tail"))
    }

    suspend fun posts(username: String, before: String? = null): SocialFeedPage {
        val tail = before?.let { "?before=${q(it)}" }.orEmpty()
        return decode(call("GET", "/users/${q(username)}/posts$tail"))
    }

    suspend fun post(id: String): SocialPost = decode(call("GET", "/posts/${q(id)}"))

    suspend fun setLiked(postId: String, liked: Boolean): SocialPost =
        decode<SocialPost>(call(if (liked) "POST" else "DELETE", "/posts/${q(postId)}/like", requiresAuth = true))
            .also { updateCachedPost(postId, it) }

    suspend fun setSaved(postId: String, saved: Boolean): SocialPost =
        decode<SocialPost>(call(if (saved) "POST" else "DELETE", "/posts/${q(postId)}/save", requiresAuth = true))
            .also { updateCachedPost(postId, it) }

    suspend fun editPost(
        postId: String,
        title: String,
        description: String,
        effort: Int?,
        photos: List<String>
    ): SocialPost {
        val body = buildJsonObject {
            put("title", title)
            put("description", description)
            if (effort != null) put("effort", effort) else put("effort", JsonNull)
            put("photos", JsonArray(photos.map(::JsonPrimitive)))
        }.toString()
        return decode<SocialPost>(call("PATCH", "/posts/${q(postId)}", body = body, requiresAuth = true))
            .also { updateCachedPost(postId, it) }
    }

    fun updateCachedPost(id: String, value: SocialPost?) {
        fun updated(page: SocialFeedPage, isSavedScope: Boolean): SocialFeedPage {
            if (page.posts.none { it.id == id }) return page
            return page.copy(
                posts = page.posts.mapNotNull { post ->
                    if (post.id != id) post
                    else if (value != null && (!isSavedScope || value.saved)) value
                    else null
                }
            )
        }
        var clearSaved = false
        feedCache.entries.forEach { entry ->
            val isSaved = entry.key == FeedScope.SAVED
            if (isSaved && value?.saved == true && entry.value.posts.none { it.id == id }) {
                clearSaved = true
            } else {
                entry.setValue(updated(entry.value, isSaved))
            }
        }
        if (clearSaved) feedCache.remove(FeedScope.SAVED)
        userCache.entries.forEach { entry ->
            val (user, page) = entry.value
            val next = updated(page, false)
            if (next !== page) entry.setValue(user to next)
        }
        if (value == null) commentCache.remove(id)
    }

    suspend fun deletePost(postId: String) {
        call("DELETE", "/posts/${q(postId)}", requiresAuth = true)
        updateCachedPost(postId, null)
        feedVersion++
        refreshMe()
    }

    suspend fun comments(postId: String): List<SocialComment> = decode(call("GET", "/posts/${q(postId)}/comments"))

    /// `replyTo` — комментарий, на который отвечаем: ответ встанет в его ветку.
    suspend fun addComment(postId: String, text: String, replyTo: String? = null): SocialComment {
        val body = buildJsonObject {
            put("text", text)
            if (replyTo != null) put("replyTo", replyTo)
        }.toString()
        return decode(call("POST", "/posts/${q(postId)}/comments", body = body, requiresAuth = true))
    }

    // MARK: Личные сообщения

    suspend fun chats(): SocialChatList {
        val list = decode<SocialChatList>(call("GET", "/chats", requiresAuth = true))
        unreadMessages = list.unread
        return list
    }

    @Serializable
    data class SocialBadges(
        val messages: Int = 0,
        val activity: Int = 0,
        val invites: Int = 0,
        val challenges: Int = 0
    )

    suspend fun fetchBadges(background: Boolean = false): SocialBadges =
        decode(call("GET", "/badges", requiresAuth = true, background = background))

    /// Сколько непрочитанных сообщений и новой активности — для точек на вкладках.
    suspend fun refreshUnread() {
        if (token == null) {
            unreadMessages = 0
            unseenActivity = 0
            return
        }
        runCatching { fetchBadges() }
            .onSuccess {
                unreadMessages = it.messages
                unseenActivity = it.activity
                challengeInvites = it.challenges
                // Приглашения и совместную тренировку спрашиваем, только когда они есть.
                if (it.invites > 0 || together.active != null || together.outgoing.isNotEmpty() || together.incoming.isNotEmpty()) refreshTogether()
            }
    }

    // MARK: Облачная копия тренировок

    @Serializable
    data class CloudBackupMeta(
        val exists: Boolean? = null,
        val updatedAt: Double? = null,
        val bytes: Int = 0,
        val revision: String? = null,
        val conditionalWrites: Boolean = false
    )

    @Serializable
    data class CloudBackupPayload(
        val updatedAt: Double = 0.0,
        val bytes: Int = 0,
        val data: String = "",
        val revision: String? = null
    )

    fun setAutoCloudBackup(enabled: Boolean) {
        autoCloudBackupEnabled = enabled
        if (::appContext.isInitialized) prefs().edit().putBoolean("social_auto_cloud_backup", enabled).apply()
    }

    private fun saveLastCloudBackupAt(ts: Long) {
        lastCloudBackupAt = ts
        if (::appContext.isInitialized) prefs().edit().putLong("social_last_cloud_backup_at", ts).apply()
    }

    val cloudBackupRevision: String?
        get() = if (initialized) prefs().getString("social_cloud_backup_revision", null) else null

    private var cloudBackupGeneration = 0
    var cloudBackupNeedsReview by mutableStateOf(false)
        private set

    fun cancelAutoBackup() {
        autoBackupJob?.cancel()
        autoBackupJob = null
    }

    fun invalidateCloudBackupBase() {
        cloudBackupGeneration++
        autoBackupJob?.cancel()
        autoBackupJob = null
        cloudBackupNeedsReview = false
        if (initialized) prefs().edit().remove("social_cloud_backup_revision").apply()
    }

    fun didRestoreCloudBackup(payload: CloudBackupPayload, account: String) {
        if (token != account) return
        cloudBackupNeedsReview = false
        prefs().edit().putString("social_cloud_backup_revision", payload.revision).apply()
        saveLastCloudBackupAt(payload.updatedAt.toLong())
    }

    suspend fun uploadCloudBackup(rawJson: String, expectedRevision: String?, useToken: String): CloudBackupMeta {
        if (token != useToken) throw CancellationException("Account changed")
        val generation = cloudBackupGeneration
        val remote = decode<CloudBackupMeta>(call("GET", "/me/backup?meta=1", requiresAuth = true, useToken = useToken))
        if (!remote.conditionalWrites) throw SocialException("Для безопасного сохранения копии нужно обновить сервер STRAIN.")
        if (generation != cloudBackupGeneration) throw CancellationException("Local history changed")
        if (remote.revision != expectedRevision) {
            cloudBackupNeedsReview = true
            throw SocialException("Облачная копия изменилась на другом устройстве. Восстанови её или подтверди замену в настройках.", 412)
        }
        val headers = if (expectedRevision == null) mapOf("If-None-Match" to "*") else mapOf("If-Match" to "\"$expectedRevision\"")
        val meta = try {
            decode<CloudBackupMeta>(call("PUT", "/me/backup", body = rawJson, requiresAuth = true, useToken = useToken, headers = headers))
        } catch (e: SocialException) {
            if (e.status == 412) cloudBackupNeedsReview = true
            throw e
        }
        if (generation != cloudBackupGeneration) throw CancellationException("Local history changed")
        prefs().edit().putString("social_cloud_backup_revision", meta.revision).apply()
        cloudBackupNeedsReview = false
        if (token == useToken) meta.updatedAt?.toLong()?.let(::saveLastCloudBackupAt)
        return meta
    }

    suspend fun fetchCloudBackupMeta(): CloudBackupMeta {
        val account = token
        val meta = decode<CloudBackupMeta>(call("GET", "/me/backup?meta=1", requiresAuth = true, useToken = account))
        cloudBackupNeedsReview = meta.exists == true && meta.revision != cloudBackupRevision
        if (token == account) saveLastCloudBackupAt(meta.updatedAt?.toLong() ?: 0L)
        return meta
    }

    suspend fun downloadCloudBackup(): CloudBackupPayload =
        decode(call("GET", "/me/backup", requiresAuth = true))

    suspend fun deleteCloudBackup() {
        val account = token
        call("DELETE", "/me/backup", requiresAuth = true, useToken = account)
        if (token == account) saveLastCloudBackupAt(0L)
        if (token == account) invalidateCloudBackupBase()
    }

    fun maybeAutoBackup(context: Context, profiles: List<ProgramProfile>, activeProfileId: String?) {
        if (!initialized) init(context)
        val account = token ?: return
        if (!autoCloudBackupEnabled || cloudBackupNeedsReview || profiles.isEmpty() || isPreviewBuild) return
        if (profiles.none { it.setLog.isNotEmpty() || it.completionLog.isNotEmpty() }) return
        if (autoBackupJob?.isActive == true) return
        val nowMs = System.currentTimeMillis()
        if (nowMs - lastCloudBackupAt < 24L * 60 * 60 * 1000) return
        val app = context.applicationContext
        val expectedRevision = cloudBackupRevision
        autoBackupJob = scope.launch {
            runCatching {
                val raw = withContext(Dispatchers.Default) {
                    val dir = NutritionStore.directory(app)
                    BackupService.export(
                        profiles = profiles,
                        socialToken = null,
                        activeProfileId = activeProfileId,
                        nutrition = { id -> NutritionStore.readDiary(dir, id) }
                    )
                }
                if (token != account) return@launch
                uploadCloudBackup(raw, expectedRevision = expectedRevision, useToken = account)
            }
        }
    }

    // MARK: Совместная тренировка

    suspend fun refreshTogether() {
        if (token == null) {
            together = SocialTogetherState()
            return
        }
        runCatching { decode<SocialTogetherState>(call("GET", "/together", requiresAuth = true)) }.onSuccess { together = it }
    }

    /// Позвать друга: приглашение придёт ему и появится карточкой в переписке.
    suspend fun invite(username: String): SocialTogether {
        val invite = decode<SocialTogether>(call("POST", "/users/${q(username)}/together", requiresAuth = true))
        refreshTogether()
        return invite
    }

    suspend fun acceptTogether(id: String) {
        call("POST", "/together/${q(id)}/accept", requiresAuth = true)
        refreshTogether()
    }

    /// `decline`, `cancel`, `leave` или `done`.
    suspend fun respondTogether(id: String, action: String) {
        call("POST", "/together/${q(id)}/${q(action)}", requiresAuth = true)
        refreshTogether()
    }

    /// Тренировка закончена без поста. Пост сам отмечает напарника закончившим,
    /// а без него совместная висела бы ещё шесть часов — и следующий пост
    /// вышел бы «вместе с» напарником.
    fun finishTogether() {
        val id = together.active?.id ?: return
        scope.launch { runCatching { respondTogether(id, "done") } }
    }

    /// Сообщения переписки, новые первыми. `after` — только пришедшие позже,
    /// `since` — всё, что появилось или поменялось с `serverTime` прошлого ответа.
    suspend fun messages(username: String, before: String? = null, after: Double? = null, since: Double? = null, changeCursor: String? = null): SocialChatPage {
        val query = listOfNotNull(
            before?.let { "before=${q(it)}" },
            after?.let { "after=${it.toLong()}" },
            since?.let { "since=${it.toLong()}&changes=1" },
            changeCursor?.let { "changeCursor=${q(it)}" }
        )
        val tail = if (query.isEmpty()) "" else "?" + query.joinToString("&")
        val page = decode<SocialChatPage>(call("GET", "/chats/${q(username)}/messages$tail", requiresAuth = true))
        // Сервер мог сохранить сообщение до обрыва связи с отправителем.
        if (pendingMessages.isNotEmpty()) {
            val ids = page.messages.filter { it.fromMe }.mapNotNull { it.clientId }.toSet()
            for (item in pending(username).filter { it.clientId in ids }) {
                pendingMessages = pendingMessages.filterNot { it.clientId == item.clientId }
                pendingFailures = pendingFailures - item.clientId
                chatOffline = false
                scope.launch(Dispatchers.IO) { ChatOutboxStore.remove(item.clientId) }
            }
        }
        return page
    }

    enum class ChatMediaKind(val query: String, val title: String) {
        PHOTO("photo", "Фото"),
        CIRCLE("circle", "Кружки"),
        VOICE("voice", "Голосовые")
    }

    /// Поиск сообщений в конкретной переписке по всей истории.
    suspend fun searchMessages(username: String, queryText: String, before: String? = null): SocialChatSearchPage {
        val tail = before?.let { "&before=${q(it)}" }.orEmpty()
        return decode(call("GET", "/chats/${q(username)}/search?q=${q(queryText)}$tail", requiresAuth = true))
    }

    /// Вложения переписки: фото, видеокружки или голосовые.
    suspend fun chatMedia(username: String, kind: ChatMediaKind, before: String? = null): SocialChatSearchPage {
        val tail = before?.let { "&before=${q(it)}" }.orEmpty()
        return decode(call("GET", "/chats/${q(username)}/media?kind=${kind.query}$tail", requiresAuth = true))
    }

    /// Новый текст своего сообщения или подписи к фото.
    suspend fun editMessage(id: String, text: String): SocialMessage {
        val body = buildJsonObject { put("text", text) }.toString()
        return decode(call("PATCH", "/messages/${q(id)}", body = body, requiresAuth = true))
    }

    /// Голосовое прослушано — точка гаснет и у отправителя.
    fun markHeard(id: String) {
        if (token == null) return
        scope.launch { runCatching { call("POST", "/messages/${q(id)}/heard", requiresAuth = true) } }
    }

    // MARK: Очередь сообщений

    /// Открытые переписки: ушедшее сообщение сразу встаёт на место своего пузыря.
    private val sentHandlers = mutableMapOf<String, (String, SocialMessage) -> Unit>()
    private var flushingMessages = false
    private var flushRequested = false
    /// Удалённые из очереди, пока уже летели на сервер: дошедшее удаляем и там.
    private val discardedWhileSending = mutableSetOf<String>()
    private val preparingClientIds = mutableSetOf<String>()
    private val cancelledPreparingMessages = mutableSetOf<String>()
    private var sendingClientId: String? = null

    fun onMessageSent(username: String, handler: (String, SocialMessage) -> Unit): () -> Unit {
        sentHandlers[username] = handler
        return { if (sentHandlers[username] === handler) sentHandlers.remove(username) }
    }

    fun pending(username: String): List<ChatPending> = pendingMessages.filter { it.username == username }

    /// Сообщение — сначала на диск, потом в путь. Нет связи — дождётся её.
    fun queue(item: ChatPending, photo: ByteArray? = null, voice: ByteArray? = null, circleFile: File? = null, circlePoster: ByteArray? = null) {
        if (token == null) return
        runCatching { ChatOutboxStore.save(item, photo, voice, circleFile, circlePoster) }
        pendingMessages = pendingMessages + item
        flushMessages()
    }

    /// Кружок сжимается в квадратный MP4 360×360 на фоне и сразу встаёт в очередь.
    fun queueCircle(context: Context, item: ChatPending, rawFile: File, poster: ByteArray?) {
        val accountToken = token ?: run { rawFile.delete(); return }
        cancelledPreparingMessages.remove(item.clientId)
        preparingClientIds.add(item.clientId)
        pendingMessages = pendingMessages + item
        scope.launch {
            var ready = false
            try {
                val prepared = try {
                    CircleMediaProcessor.prepareSquareMp4(context, rawFile)
                } catch (e: CancellationException) {
                    rawFile.delete()
                    throw e
                } catch (_: Exception) {
                    if (rawFile.exists() && rawFile.length() <= 10 * 1024 * 1024) rawFile else null
                }
                if (cancelledPreparingMessages.remove(item.clientId) || token != accountToken) {
                    prepared?.delete()
                    rawFile.delete()
                    return@launch
                }
                if (prepared == null) {
                    rawFile.delete()
                    pendingFailures = pendingFailures + (item.clientId to "Не удалось подготовить кружок")
                    return@launch
                }
                withContext(Dispatchers.IO) {
                    runCatching { ChatOutboxStore.save(item, null, null, prepared, poster) }
                    if (prepared !== rawFile) rawFile.delete()
                }
                if (cancelledPreparingMessages.remove(item.clientId) || token != accountToken) {
                    withContext(Dispatchers.IO) { ChatOutboxStore.remove(item.clientId) }
                    return@launch
                }
                ready = true
            } finally {
                preparingClientIds.remove(item.clientId)
            }
            if (ready) flushMessages()
        }
    }

    /// Фото с телефона сжимается в фоне, потом сообщение встаёт в очередь.
    fun queue(context: Context, item: ChatPending, photo: Uri) {
        val accountToken = token ?: return
        cancelledPreparingMessages.remove(item.clientId)
        preparingClientIds.add(item.clientId)
        scope.launch {
            var ready = false
            try {
                val data = withContext(Dispatchers.IO) { jpeg(context, photo, maxSide = 1600) }
                if (cancelledPreparingMessages.remove(item.clientId) || token != accountToken) return@launch
                if (data == null) {
                    pendingMessages = pendingMessages + item
                    pendingFailures = pendingFailures + (item.clientId to "Не удалось открыть фото")
                    return@launch
                }
                withContext(Dispatchers.IO) { runCatching { ChatOutboxStore.save(item, data, null) } }
                if (cancelledPreparingMessages.remove(item.clientId) || token != accountToken) {
                    withContext(Dispatchers.IO) { ChatOutboxStore.remove(item.clientId) }
                    return@launch
                }
                pendingMessages = pendingMessages + item
                ready = true
            } finally {
                preparingClientIds.remove(item.clientId)
            }
            if (ready) flushMessages()
        }
    }

    /// Тренировка карточкой — тому, кого выбрали. Уходит той же очередью, что
    /// и сообщения: без связи дождётся её.
    fun send(workout: SocialChatWorkout, username: String) {
        queue(ChatPending(clientId = newClientId(), username = username, text = workout.previewText, workout = workout))
    }

    fun retryPending(clientId: String) {
        pendingFailures = pendingFailures - clientId
        flushMessages()
    }

    fun discardPending(clientId: String) {
        if (sendingClientId == clientId) discardedWhileSending.add(clientId)
        if (clientId in preparingClientIds || pendingMessages.none { it.clientId == clientId }) {
            cancelledPreparingMessages.add(clientId)
        }
        ChatOutboxStore.remove(clientId)
        pendingMessages = pendingMessages.filter { it.clientId != clientId }
        pendingFailures = pendingFailures - clientId
    }

    /// Отправляет очередь по порядку. Нет связи — останавливается до следующего
    /// раза; сервер отказал — сообщение помечается и не мешает остальным.
    fun flushMessages() {
        if (!::appContext.isInitialized) return
        val accountToken = token ?: return
        if (flushingMessages) {
            flushRequested = true
            return
        }
        if (pendingMessages.none { it.clientId !in pendingFailures && it.clientId !in preparingClientIds }) return
        flushingMessages = true
        scope.launch {
            var stalled = false
            try {
                for (item in pendingMessages.sortedBy { it.createdAt }) {
                    if (item.clientId in pendingFailures || item.clientId in preparingClientIds) continue
                    // Пока отправляли предыдущие, это сообщение могли удалить.
                    if (pendingMessages.none { it.clientId == item.clientId }) continue
                    sendingClientId = item.clientId
                    try {
                        val sent = deliver(item, accountToken)
                        if (sent == null || token != accountToken) {
                            discardedWhileSending.remove(item.clientId)
                            continue
                        }
                        chatOffline = false
                        // Пока сообщение летело, его отменили — убираем и с сервера.
                        if (discardedWhileSending.remove(item.clientId)) {
                            runCatching { call("DELETE", "/messages/${q(sent.id)}", requiresAuth = true, useToken = accountToken) }
                            continue
                        }
                        pendingMessages = pendingMessages.filter { it.clientId != item.clientId }
                        scope.launch(Dispatchers.IO) { ChatOutboxStore.remove(item.clientId) }
                        sentHandlers[item.username]?.invoke(item.clientId, sent)
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: SocialException) {
                        if (token != accountToken || pendingMessages.none { it.clientId == item.clientId }) {
                            discardedWhileSending.remove(item.clientId)
                            continue
                        }
                        if (e.isRetryable) {
                            chatOffline = true
                            stalled = true
                            break
                        }
                        if (!discardedWhileSending.remove(item.clientId)) {
                            pendingFailures = pendingFailures + (item.clientId to (e.message ?: "Не отправлено"))
                        }
                    } catch (e: Exception) {
                        if (!discardedWhileSending.remove(item.clientId) && token == accountToken &&
                            pendingMessages.any { it.clientId == item.clientId }) {
                            pendingFailures = pendingFailures + (item.clientId to "Не отправлено")
                        }
                    } finally {
                        sendingClientId = null
                    }
                }
            } finally {
                flushingMessages = false
                val again = flushRequested && (!stalled || token != accountToken)
                flushRequested = false
                if (again) flushMessages()
            }
        }
    }

    private fun savePending(item: ChatPending) {
        runCatching { ChatOutboxStore.update(item) }
        pendingMessages = pendingMessages.map { if (it.clientId == item.clientId) item else it }
    }

    /// Фото и звук грузятся один раз, потом уходит само сообщение. Повтор с тем же
    /// clientId сервер не дублирует, поэтому оборванную отправку можно повторять.
    private suspend fun deliver(pending: ChatPending, accountToken: String): SocialMessage? {
        fun shouldSend() = token == accountToken && pendingMessages.any { it.clientId == pending.clientId }
        if (!shouldSend()) return null
        var item = pending
        if (item.hasPhotoFile && item.uploadedImage == null) {
            val data = withContext(Dispatchers.IO) { ChatOutboxStore.photo(item.clientId) }
                ?: throw SocialException("Фото потерялось — отправь его заново", 400)
            if (!shouldSend()) return null
            item = item.copy(uploadedImage = uploadImage(data, accountToken))
            if (!shouldSend()) return null
            savePending(item)
        }
        val voice = item.voice
        if (item.hasVoiceFile && item.uploadedVoice == null && voice != null) {
            val data = withContext(Dispatchers.IO) { ChatOutboxStore.voice(item.clientId) }
                ?: throw SocialException("Запись потерялась — запиши заново", 400)
            if (!shouldSend()) return null
            item = item.copy(uploadedVoice = uploadVoice(data, voice.durationMs, voice.waveform, accountToken).id)
            if (!shouldSend()) return null
            savePending(item)
        }
        val circle = item.circle
        if (item.hasCircleFile && item.uploadedCircle == null && circle != null) {
            val file = withContext(Dispatchers.IO) { ChatOutboxStore.circleFile(item.clientId) }
                ?: throw SocialException("Кружок потерялся — запиши заново", 400)
            if (item.uploadedPoster == null) {
                val posterBytes = withContext(Dispatchers.IO) { ChatOutboxStore.circlePoster(item.clientId) }
                if (posterBytes != null) {
                    val uploadedPosterId = try {
                        uploadImage(posterBytes, accountToken)
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: SocialException) {
                        if (e.isRetryable) throw e
                        null
                    } catch (_: Throwable) {
                        null
                    }
                    if (!shouldSend()) return null
                    if (uploadedPosterId != null) {
                        item = item.copy(uploadedPoster = uploadedPosterId)
                        savePending(item)
                    }
                }
            }
            val uploaded = uploadCircle(file, circle.durationMs, item.uploadedPoster, accountToken)
            if (!shouldSend()) return null
            item = item.copy(uploadedCircle = uploaded.id)
            withContext(Dispatchers.IO) {
                val cacheDest = CirclePlayer.cacheFile(appContext, uploaded.id)
                if (!cacheDest.exists()) runCatching { file.copyTo(cacheDest, overwrite = false) }
            }
            savePending(item)
        }
        val ready = item
        val body = buildJsonObject {
            put("text", ready.text)
            put("clientId", ready.clientId)
            val forward = ready.forward
            if (forward != null) {
                put("forward", forward)
            } else {
                (if (ready.hasPhotoFile) ready.uploadedImage else ready.image)?.let { put("image", it) }
                if (ready.hasVoiceFile) ready.uploadedVoice?.let { put("voice", it) }
                if (ready.hasCircleFile) ready.uploadedCircle?.let { put("circle", it) }
                ready.replyTo?.let { put("replyTo", it.id) }
                ready.workout?.let { put("workout", json.encodeToJsonElement(SocialChatWorkout.serializer(), it)) }
            }
        }.toString()
        return try {
            decode(call("POST", "/chats/${q(ready.username)}/messages", body = body, requiresAuth = true, useToken = accountToken))
        } catch (e: SocialException) {
            // Сообщение, на которое отвечали, удалили, пока ждали связи, — уходим без цитаты.
            if (e.status == 404 && ready.replyTo != null && e.message == "Сообщение удалено") {
                if (!shouldSend()) return null
                val plain = ready.copy(replyTo = null)
                savePending(plain)
                deliver(plain, accountToken)
            } else throw e
        }
    }

    /// Реакция на сообщение; та же ещё раз — снимает её.
    suspend fun react(messageId: String, emoji: String): SocialMessage {
        val body = buildJsonObject { put("emoji", emoji) }.toString()
        return decode(call("POST", "/messages/${q(messageId)}/react", body = body, requiresAuth = true))
    }

    private val typingSentAt = mutableMapOf<String, Long>()

    /// «Печатает…» у собеседника: не чаще раза в три секунды.
    fun sendTyping(username: String) {
        if (token == null) return
        val now = System.currentTimeMillis()
        if (now - (typingSentAt[username] ?: 0L) < 3_000) return
        typingSentAt[username] = now
        scope.launch { runCatching { call("POST", "/chats/${q(username)}/typing", requiresAuth = true) } }
    }

    // MARK: Активность

    suspend fun activity(): SocialActivityPage {
        val page = decode<SocialActivityPage>(call("GET", "/activity", requiresAuth = true))
        unseenActivity = page.unseen
        return page
    }

    /// Всё в списке активности просмотрено — точка гаснет.
    suspend fun markActivitySeen() {
        if (token == null) return
        unseenActivity = 0
        runCatching { call("POST", "/activity/seen", requiresAuth = true) }
    }

    // MARK: Тренируется сейчас

    suspend fun refreshLive(): List<SocialLiveFriend> {
        if (token == null) {
            liveFriends = emptyList()
            return liveFriends
        }
        runCatching { decode<List<SocialLiveFriend>>(call("GET", "/live", requiresAuth = true)) }
            .onSuccess { liveFriends = it }
        return liveFriends
    }

    private var lastLive: Pair<SocialLive, Long>? = null
    private var liveJob: Job? = null

    /// Идущая тренировка — друзьям. Одинаковое не шлём чаще раза в пять минут:
    /// этого хватает, чтобы статус на сервере не протух.
    fun reportLive(live: SocialLive?) {
        if (isPreviewBuild || token == null) return
        val account = token ?: return
        // Скрытая тренировка всё равно видна напарнику по совместной.
        val partnerOnly = !sharesLive && together.active != null
        if (live == null || !(sharesLive || partnerOnly)) {
            if (lastLive != null) scope.launch { if (token == account) clearLive() }
            return
        }
        val sent = if (partnerOnly) live.copy(partnerOnly = true) else live
        val last = lastLive
        val now = System.currentTimeMillis()
        if (last != null && last.first == sent && now - last.second < 300_000) return
        lastLive = sent to now
        liveJob?.cancel()
        liveJob = scope.launch {
            // Несколько отметок подряд — один запрос.
            delay(1_500)
            if (token != account) return@launch
            runCatching { call("PUT", "/me/live", body = json.encodeToString(SocialLive.serializer(), sent), requiresAuth = true, useToken = account) }
                .onFailure { if (it !is CancellationException && token == account && lastLive?.first == sent) lastLive = null }
        }
    }

    suspend fun clearLive() {
        liveJob?.cancel()
        lastLive = null
        if (isPreviewBuild || token == null) return
        runCatching { call("DELETE", "/me/live", requiresAuth = true) }
    }

    suspend fun sendCheer(username: String, preset: LiveCheerPreset): Boolean {
        if (isPreviewBuild || token == null) return false
        val body = buildJsonObject { put("preset", preset.id) }.toString()
        return runCatching { call("POST", "/users/${q(username)}/cheer", body = body, requiresAuth = true) }.isSuccess
    }

    suspend fun pollCheers(): List<SocialLiveCheer> {
        if (isPreviewBuild || token == null) return emptyList()
        return runCatching { decode<SocialCheersPage>(call("GET", "/me/cheers", requiresAuth = true)).cheers }
            .getOrDefault(emptyList())
    }

    fun updateSharesLive(value: Boolean) {
        sharesLive = value
        if (::appContext.isInitialized) prefs().edit().putBoolean("share_live", value).apply()
        if (!value) scope.launch { clearLive() }
    }

    // MARK: Рейтинг недели

    suspend fun leaderboard(): List<SocialLeaderboardEntry> = decode(call("GET", "/leaderboard", requiresAuth = true))

    /// Кто выигрывал прошлые недели среди своих — новые первыми.
    suspend fun leaderboardHistory(): List<SocialWeekWinner> = decode(call("GET", "/leaderboard/history", requiresAuth = true))

    // MARK: Челленджи

    suspend fun challenges(): List<SocialChallenge> = decode(call("GET", "/challenges", requiresAuth = true))

    /// Начало — полночь сегодняшнего дня: тренировка, сделанная утром, уже в счёт.
    suspend fun createChallenge(kind: ChallengeKind, weeks: Int, invite: List<String>): SocialChallenge {
        val start = LocalDate.now().atStartOfDay(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli()
        val body = buildJsonObject {
            put("kind", kind.key)
            put("weeks", weeks)
            put("invite", JsonArray(invite.map { JsonPrimitive(it) }))
            put("startsAt", start)
        }
        return decode(call("POST", "/challenges", body = body.toString(), requiresAuth = true))
    }

    suspend fun challenge(id: String, action: String): SocialChallenge =
        decode(call("POST", "/challenges/${q(id)}/${q(action)}", requiresAuth = true))

    suspend fun postChallengeScores(scores: List<ChallengeScoreUpdate>) {
        val body = buildJsonObject { put("scores", json.encodeToJsonElement(scores)) }
        call("PUT", "/challenges/scores", body = body.toString(), requiresAuth = true)
    }

    suspend fun deleteMessage(id: String) {
        call("DELETE", "/messages/${q(id)}", requiresAuth = true)
    }

    suspend fun deleteComment(id: String) {
        call("DELETE", "/comments/${q(id)}", requiresAuth = true)
    }

    // MARK: Фото

    @Serializable
    private data class ImageResponse(val id: String)

    /// Звук голосового (AAC в m4a); длительность и волна — в адресе.
    suspend fun uploadVoice(m4a: ByteArray, durationMs: Int, waveform: String, useToken: String? = token): SocialVoice =
        decode<SocialVoice>(
            call("POST", "/voices?durationMs=$durationMs&waveform=${q(waveform)}", bytes = m4a, contentType = "audio/mp4", requiresAuth = true, useToken = useToken)
        )

    fun voiceUrl(id: String): String = "$serverUrl/v2/voices/${q(id)}"

    private val streamClient = OkHttpClient.Builder()
        .connectTimeout(20, TimeUnit.SECONDS)
        .writeTimeout(90, TimeUnit.SECONDS)
        .readTimeout(45, TimeUnit.SECONDS)
        .build()

    /// Потоковая загрузка MP4-кружка с диска без загрузки всего файла в ОЗУ.
    suspend fun uploadCircle(file: File, durationMs: Int, poster: String?, useToken: String? = token): SocialCircle =
        withContext(Dispatchers.IO) {
            val authToken = useToken ?: throw SocialException("Нужно войти в профиль", 401)
            val query = buildString {
                append("durationMs=").append(durationMs)
                if (!poster.isNullOrBlank()) append("&poster=").append(q(poster))
            }
            val request = Request.Builder()
                .url("$serverUrl/v2/circles?$query")
                .addHeader("Authorization", "Bearer $authToken")
                .post(file.asRequestBody("video/mp4".toMediaType()))
                .build()
            try {
                streamClient.newCall(request).execute().use { response ->
                    val text = response.body?.string().orEmpty()
                    if (!response.isSuccessful) {
                        val msg = runCatching {
                            json.parseToJsonElement(text).jsonObject["error"]?.jsonPrimitive?.content
                        }.getOrNull() ?: "Не удалось загрузить кружок"
                        throw SocialException(msg, response.code)
                    }
                    decode(text)
                }
            } catch (e: SocialException) {
                throw e
            } catch (e: IOException) {
                throw SocialException("Нет связи с сервером", 0)
            }
        }

    fun circleUrl(id: String): String = "$serverUrl/v2/circles/${q(id)}"

    suspend fun uploadImage(jpeg: ByteArray, useToken: String? = token): String =
        decode<ImageResponse>(call("POST", "/images", bytes = jpeg, contentType = "image/jpeg", requiresAuth = true, useToken = useToken)).id

    fun saveBadgePositions(positions: Map<String, ShowcaseBadgePosition>, onSaved: () -> Unit = {}, onFailure: (String) -> Unit) {
        val account = token ?: return
        val previous = badgePositionSave
        badgePositionSave = scope.launch {
            previous?.join()
            if (token != account) return@launch
            try {
                update(ProfilePatch(badgePositions = positions))
                if (token == account) onSaved()
            }
            catch (e: SocialException) { if (token == account) onFailure(e.message ?: "Не удалось сохранить положение награды") }
        }
    }

    fun profileMediaUrl(id: String): String = "$serverUrl/v2/profile-media/${q(id)}"

    @OptIn(coil.annotation.ExperimentalCoilApi::class)
    private fun clearDiskImageCache(context: Context) {
        runCatching { coil.Coil.imageLoader(context).diskCache?.clear() }
    }

    suspend fun uploadProfileMotion(data: ByteArray, mime: String, durationMs: Long): String =
        decode<ImageResponse>(call("POST", "/profile-media?durationMs=$durationMs", bytes = data, contentType = mime, requiresAuth = true)).id

    suspend fun uploadImage(context: Context, uri: Uri, maxSide: Int = 1280): String {
        val jpeg = withContext(Dispatchers.IO) { jpeg(context, uri, maxSide) } ?: throw SocialException("Не удалось открыть фото")
        return uploadImage(jpeg)
    }

    /// Фото уменьшается до 1280 px по длинной стороне, поворачивается и отражается по EXIF:
    /// так пост грузится быстро, а в бесплатную базу помещаются тысячи тренировок.
    fun jpeg(context: Context, uri: Uri, maxSide: Int = 1280, quality: Int = 72): ByteArray? = runCatching {
        val resolver = context.contentResolver
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= maxSide) sample *= 2
        val decoded = resolver.openInputStream(uri)?.use {
            BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = sample })
        } ?: return null
        // Поворот и отражение: камеры часто пишут селфи «зеркально» отметкой в EXIF,
        // а не самими пикселями — без неё фото ушло бы неотражённым.
        val exif = resolver.openInputStream(uri)?.use { ExifInterface(it) }
        val rotation = exif?.rotationDegrees?.toFloat() ?: 0f
        val flipped = exif?.isFlipped == true
        val scale = minOf(1f, maxSide.toFloat() / maxOf(decoded.width, decoded.height))
        val matrix = Matrix().apply {
            if (scale < 1f) postScale(scale, scale)
            // ExifInterface считает поворот для уже отражённого кадра: сначала отражение.
            if (flipped) postScale(-1f, 1f)
            if (rotation != 0f) postRotate(rotation)
        }
        val bitmap = if (scale < 1f || rotation != 0f || flipped) {
            Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, matrix, true)
        } else decoded
        ByteArrayOutputStream().use { out ->
            bitmap.compress(Bitmap.CompressFormat.JPEG, quality, out)
            out.toByteArray()
        }
    }.getOrNull()

    // MARK: Публикация

    /// Кладёт пост в очередь на телефоне и сразу пробует отправить.
    /// Нет связи — пост дождётся следующего открытия приложения.
    fun enqueue(context: Context, draft: SocialPostDraft, photos: List<Uri>) {
        val owner = postQueueOwner ?: return
        scope.launch {
            val selected = photos.take(5)
            val files = withContext(Dispatchers.IO) { selected.mapNotNull { jpeg(context, it) } }
            if (files.size != selected.size) {
                if (postQueueOwner == owner) outboxError = "Не удалось открыть фото"
                return@launch
            }
            val saved = draft.copy(photoCount = files.size, uploadedPhotos = List(files.size) { null }, ownerKey = owner)
            // Нет места на диске — пост не сохранится, но и приложение не упадёт.
            val stored = withContext(Dispatchers.IO) { runCatching { OutboxStore.save(saved, files) }.isSuccess }
            if (!stored) {
                if (postQueueOwner == owner) outboxError = "Не удалось сохранить тренировку для ленты — мало места на телефоне"
                return@launch
            }
            reloadPostQueue()
            flushOutbox()
        }
    }

    private val discardedDrafts = mutableSetOf<String>()
    private var flushingDraftId: String? = null

    fun discard(draft: SocialPostDraft) {
        if (flushingDraftId == draft.clientId) discardedDrafts.add(draft.clientId)
        OutboxStore.remove(draft.clientId)
        reloadPostQueue()
        if (outbox.isEmpty()) outboxError = null
    }

    private val postQueueOwner: String?
        get() = token?.let { value ->
            // Оба адреса ведут на один VPS. Сохраняем ключ очереди из версии 3.9.0.
            val address = serverUrl
            val queueServer = if (address == DEFAULT_SERVER) LEGACY_SERVER else address
            val data = MessageDigest.getInstance("SHA-256").digest("$queueServer\n$value".toByteArray(Charsets.UTF_8))
            java.util.Base64.getEncoder().encodeToString(data)
        }

    private const val OLD_DRAFT_MESSAGE = "Подтверди отправку публикаций, сохранённых старой версией."

    private fun reloadPostQueue() {
        val owner = postQueueOwner
        if (owner == null) {
            outbox = emptyList()
            return
        }
        outbox = OutboxStore.loadAll().filter { it.ownerKey == owner || it.ownerKey == null }
        if (outbox.any { it.ownerKey == null }) {
            if (outboxError == null) outboxError = OLD_DRAFT_MESSAGE
        } else if (outboxError == OLD_DRAFT_MESSAGE) {
            outboxError = null
        }
    }

    @Serializable
    private data class PostBody(
        val clientId: String,
        val title: String,
        val description: String,
        val durationSeconds: Int,
        val volumeKg: Double,
        val sets: Int,
        val effort: Int? = null,
        val photos: List<String>,
        val workout: SocialWorkout,
        val together: String? = null
    )

    fun flushOutbox(confirmLegacy: Boolean = false) {
        flushMessages()
        val accountToken = token ?: return
        val owner = postQueueOwner ?: return
        if (!::appContext.isInitialized || isFlushing) return
        val batch = outbox.filter { it.ownerKey == owner || (confirmLegacy && it.ownerKey == null) }
        if (batch.isEmpty()) return
        isFlushing = true
        outboxError = null
        val attempted = batch.mapTo(hashSetOf()) { it.clientId }
        scope.launch {
            var stopped = false
            try {
                for (pending in batch) {
                    if (postQueueOwner != owner) break
                    if (pending.clientId in discardedDrafts || outbox.none { it.clientId == pending.clientId }) continue
                    flushingDraftId = pending.clientId
                    var draft = pending
                    if (draft.uploadedPhotos.size != draft.photoCount) {
                        draft = draft.copy(uploadedPhotos = List(draft.photoCount) { null })
                    }
                    try {
                        if (draft.ownerKey == null) {
                            draft = draft.copy(ownerKey = owner, uploadedPhotos = List(draft.photoCount) { null })
                            withContext(Dispatchers.IO) { OutboxStore.update(draft) }
                        }
                        for (index in 0 until draft.photoCount) {
                            if (postQueueOwner != owner || draft.clientId in discardedDrafts) break
                            if (draft.uploadedPhotos.getOrNull(index) != null) continue
                            val data = withContext(Dispatchers.IO) { OutboxStore.photo(draft.clientId, index) }
                                ?: throw SocialException("Фото публикации потерялось", 400)
                            if (postQueueOwner != owner || draft.clientId in discardedDrafts) break
                            val id = decode<ImageResponse>(call("POST", "/images", bytes = data,
                                contentType = "image/jpeg", requiresAuth = true, useToken = accountToken)).id
                            if (postQueueOwner != owner || draft.clientId in discardedDrafts) break
                            draft = draft.copy(uploadedPhotos = draft.uploadedPhotos.toMutableList().also { it[index] = id })
                            withContext(Dispatchers.IO) { OutboxStore.update(draft) }
                        }
                        if (postQueueOwner != owner || discardedDrafts.remove(draft.clientId)) continue
                        val body = PostBody(
                            clientId = draft.clientId,
                            title = draft.title,
                            description = draft.description,
                            durationSeconds = draft.durationSeconds,
                            volumeKg = draft.volumeKg,
                            sets = draft.sets,
                            effort = draft.effort,
                            photos = draft.uploadedPhotos.filterNotNull(),
                            workout = draft.workout,
                            together = draft.together
                        )
                        val created = decode<SocialPost>(call("POST", "/posts", body = json.encodeToString(body), requiresAuth = true, useToken = accountToken))
                        if (discardedDrafts.remove(draft.clientId)) {
                            runCatching { call("DELETE", "/posts/${created.id}", requiresAuth = true, useToken = accountToken) }
                            continue
                        }
                        withContext(Dispatchers.IO) { OutboxStore.remove(draft.clientId) }
                        reloadPostQueue()
                        feedVersion++
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: Exception) {
                        if (discardedDrafts.remove(draft.clientId)) continue
                        // Любая ошибка — пост остаётся в очереди. Раньше всё, кроме
                        // ошибки сервера, роняло приложение.
                        if (postQueueOwner == owner) outboxError = (e as? SocialException)?.message ?: "Не удалось отправить тренировку"
                        if (e is SocialException && !e.isRetryable && e.status != 401) continue
                        stopped = true
                        break
                    } finally {
                        flushingDraftId = null
                    }
                }
                refreshMe()
                // Пост совместной тренировки отмечает её законченной.
                if (together.active != null) refreshTogether()
            } finally {
                isFlushing = false
            }
            reloadPostQueue()
            if ((!stopped || postQueueOwner != owner) && outbox.any { it.ownerKey != null && it.clientId !in attempted }) {
                flushOutbox()
            }
        }
    }

    fun newClientId(): String = UUID.randomUUID().toString().lowercase()

    // MARK: Очередь на диске

    /// Каждый неотправленный пост — папка с draft.json и фото photo-N.jpg.
    private object OutboxStore {
        private val root: File get() = File(appContext.filesDir, "social_outbox")
        private fun folder(id: String) = File(root, id)

        fun save(draft: SocialPostDraft, photos: List<ByteArray>) {
            val dir = folder(draft.clientId).apply { mkdirs() }
            try {
                photos.forEachIndexed { index, data -> File(dir, "photo-$index.jpg").writeBytes(data) }
                update(draft)
            } catch (e: IOException) {
                dir.deleteRecursively()
                throw e
            }
        }

        fun update(draft: SocialPostDraft) {
            val dir = folder(draft.clientId)
            val target = File(dir, "draft.json")
            val temp = File(dir, "draft.json.tmp")
            try {
                temp.writeText(json.encodeToString(draft))
                try {
                    Files.move(temp.toPath(), target.toPath(),
                        StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
                } catch (_: java.nio.file.AtomicMoveNotSupportedException) {
                    Files.move(temp.toPath(), target.toPath(), StandardCopyOption.REPLACE_EXISTING)
                }
            } finally {
                temp.delete()
            }
        }

        fun photo(id: String, index: Int): ByteArray? = File(folder(id), "photo-$index.jpg").takeIf { it.exists() }?.readBytes()

        fun remove(id: String) {
            folder(id).deleteRecursively()
        }

        fun loadAll(): List<SocialPostDraft> =
            (root.listFiles() ?: emptyArray())
                .mapNotNull { dir ->
                    runCatching { json.decodeFromString<SocialPostDraft>(File(dir, "draft.json").readText()) }.getOrNull()
                }
                .sortedBy { it.createdAtMillis }
    }

    /// Каждое неотправленное сообщение — папка с pending.json, рядом photo.jpg
    /// или voice.m4a, если они ещё не загружены.
    private object ChatOutboxStore {
        private val root: File get() = File(appContext.filesDir, "chat_outbox")
        private fun folder(id: String) = File(root, id)

        fun save(item: ChatPending, photo: ByteArray?, voice: ByteArray?, circleFile: File? = null, circlePoster: ByteArray? = null) {
            val dir = folder(item.clientId).apply { mkdirs() }
            photo?.let { File(dir, "photo.jpg").writeBytes(it) }
            voice?.let { File(dir, "voice.m4a").writeBytes(it) }
            circleFile?.let { src ->
                val dest = File(dir, "circle.mp4")
                dest.delete()
                if (!src.renameTo(dest)) {
                    src.copyTo(dest, overwrite = true)
                    src.delete()
                }
            }
            circlePoster?.let { File(dir, "circle_poster.jpg").writeBytes(it) }
            update(item)
        }

        fun update(item: ChatPending) {
            val dir = folder(item.clientId).apply { mkdirs() }
            val target = File(dir, "pending.json")
            val temp = File(dir, "pending.json.tmp")
            try {
                temp.writeText(json.encodeToString(item))
                if (!temp.renameTo(target)) {
                    target.writeText(temp.readText())
                }
            } finally {
                temp.delete()
            }
        }

        fun photo(id: String): ByteArray? = File(folder(id), "photo.jpg").takeIf { it.exists() }?.readBytes()

        fun voice(id: String): ByteArray? = File(folder(id), "voice.m4a").takeIf { it.exists() }?.readBytes()

        fun circleFile(id: String): File? = File(folder(id), "circle.mp4").takeIf { it.exists() }

        fun circlePoster(id: String): ByteArray? = File(folder(id), "circle_poster.jpg").takeIf { it.exists() }?.readBytes()

        fun remove(id: String) {
            folder(id).deleteRecursively()
        }

        fun loadAll(): List<ChatPending> =
            (root.listFiles() ?: emptyArray())
                .mapNotNull { dir ->
                    runCatching { json.decodeFromString<ChatPending>(File(dir, "pending.json").readText()) }.getOrNull()
                }
                .sortedBy { it.createdAt }
    }

    /// Фото сообщения из очереди — показать в пузыре, пока оно не ушло.
    fun pendingPhoto(clientId: String): ByteArray? = runCatching { ChatOutboxStore.photo(clientId) }.getOrNull()

    /// Превью кружка из очереди — показать в пузыре, пока он сжимается и грузится.
    fun pendingCirclePoster(clientId: String): ByteArray? = runCatching { ChatOutboxStore.circlePoster(clientId) }.getOrNull()
}
