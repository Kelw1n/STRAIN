package com.texasprogram.app.model

import com.texasprogram.app.service.L10n
import com.texasprogram.app.service.L
import com.texasprogram.app.service.MuscleCategory
import com.texasprogram.app.service.RuDate
import com.texasprogram.app.service.RuPlural
import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import kotlin.math.roundToLong

// MARK: - Лента STRAIN: то, что приходит с сервера и уходит на него
//
// Поля совпадают с ответами server/social.js и с iOS-версией: сервер хранит
// тренировку и программы как есть, поэтому имена ключей — общий договор.
// Все поля с умолчаниями: старая или чужая версия могла поле не прислать.

@Serializable
data class SocialAuthor(
    val id: String,
    val username: String,
    val avatar: String? = null,
    /// Уровень из сводки, которую присылает приложение автора; у старых версий — нет.
    val level: Int? = null
)

@Serializable
data class SocialUserShort(
    val id: String,
    val username: String,
    val avatar: String? = null,
    val bio: String = "",
    val isFollowing: Boolean = false,
    val isMe: Boolean = false,
    val level: Int? = null
)

/// Медаль на показ: какое достижение и на каком уровне.
@Serializable
data class SocialBadge(val id: String, val level: Int)

/// Тренировочный день программы в профиле.
@Serializable
data class SocialProgramDay(
    val title: String = "Тренировка",
    /// «template» — своя тренировка из «Мои тренировки»; у дней программы — нет.
    val kind: String? = null,
    val groups: List<String> = emptyList(),
    val exercises: List<Exercise> = emptyList()
) {
    @Serializable
    data class Exercise(val name: String, val sets: Int, val reps: String, val load: String)

    val setCount: Int get() = exercises.sumOf { it.sets }
    val isTemplate: Boolean get() = kind == "template"

    /// В «Мои тренировки» — шаблоном со своими подходами.
    val template: WorkoutTemplate
        get() = WorkoutTemplate.from(title, exercises.map { SocialProgramExercise(it.name, it.sets, it.reps, it.load) })
}

/// Программа из «Сообщества»: чья и что внутри.
@Serializable
data class CommunityProgram(
    val author: SocialAuthor,
    val title: String = "Тренировка",
    val kind: String? = null,
    val groups: List<String> = emptyList(),
    val exercises: List<SocialProgramDay.Exercise> = emptyList()
) {
    val program: SocialProgramDay get() = SocialProgramDay(title, kind, groups, exercises)
    val id: String get() = author.id + "|" + title + exercises.size
}

@Serializable
data class ShowcaseBadgePosition(val x: Double, val y: Double)

@Serializable
data class SocialUser(
    val id: String,
    val username: String,
    val bio: String = "",
    val heightCm: Int? = null,
    val weightKg: Double? = null,
    val showBody: Boolean = true,
    val avatar: String? = null,
    val cover: String? = null,
    val coverPreset: String? = null,
    val avatarMotion: String? = null,
    val coverMotion: String? = null,
    val featuredBadges: List<String> = emptyList(),
    val profileAccent: String = "orange",
    val badgePositions: Map<String, ShowcaseBadgePosition> = emptyMap(),
    val programs: List<SocialProgramDay> = emptyList(),
    val achievements: List<SocialBadge> = emptyList(),
    /// Лучшие подходы движений — их считает приложение владельца.
    val records: List<SocialRecord> = emptyList(),
    /// Год тренировок клеточками; у старых версий приложения — нет.
    val heatmap: SocialHeatmap? = null,
    val workouts: Int = 0,
    val followers: Int = 0,
    val following: Int = 0,
    val isFollowing: Boolean = false,
    val isMe: Boolean = false,
    val canModeratePosts: Boolean = false,
    /// Идёт тренировка — что делает прямо сейчас.
    val live: SocialLive? = null,
    /// Когда последний раз заходил — для «был(а) N минут назад».
    val lastSeen: Double? = null,
    val level: Int? = null,
    /// Опыт из той же сводки — для шкалы до следующего уровня; у старых версий — нет.
    val xp: Int? = null,
    /// Сколько челленджей выиграл.
    val challengeWins: Int = 0
) {
    /// «178 см · 75 кг» — то, что видно под юзернеймом.
    val bodyLine: String?
        get() {
            val parts = listOfNotNull(heightCm?.let { "$it см" }, weightKg?.let { "${formatWeight(it)} кг" })
            return parts.takeIf { it.isNotEmpty() }?.joinToString(" · ")
        }
}

@Serializable
data class SocialWorkout(
    val program: String? = null,
    val exercises: List<Exercise> = emptyList()
) {
    @Serializable
    data class SetLine(val reps: Int = 0, val weight: Double = 0.0, val record: Boolean = false) {
        /// «80 кг × 5», а без веса — «12 повт.».
        val text: String get() = if (weight > 0) "${formatWeight(weight)} кг × $reps" else "$reps повт."
    }

    @Serializable
    data class Exercise(val name: String = "Упражнение", val sets: List<SetLine> = emptyList()) {
        /// Лучший подход — по нему пост коротко рассказывает об упражнении.
        val best: SetLine? get() = sets.maxWithOrNull(compareBy({ it.weight }, { it.reps }))
        val hasRecord: Boolean get() = sets.any { it.record }
    }
}

@Serializable
data class SocialPost(
    val id: String,
    val author: SocialAuthor,
    val createdAt: Double = 0.0,
    val title: String = "Тренировка",
    val description: String = "",
    val durationSeconds: Int = 0,
    val volumeKg: Double = 0.0,
    val sets: Int = 0,
    val effort: Int? = null,
    val photos: List<String> = emptyList(),
    val workout: SocialWorkout = SocialWorkout(),
    val likes: Int = 0,
    val comments: Int = 0,
    val liked: Boolean = false,
    val saved: Boolean = false,
    val edited: Boolean = false,
    /// С кем тренировались вместе.
    val partner: SocialAuthor? = null
) {
    val instant: Instant get() = Instant.ofEpochMilli(createdAt.toLong())

    /// Плотность — сколько килограммов в минуту.
    val density: Double get() = if (durationSeconds >= 60) volumeKg / (durationSeconds / 60.0) else 0.0
}

@Serializable
data class SocialFeedPage(
    val posts: List<SocialPost> = emptyList(),
    val next: Double? = null,
    val nextCursor: String? = null
) {
    val olderCursor: String? get() = nextCursor ?: next?.toString()
}

@Serializable
data class SocialChatSearchPage(
    val messages: List<SocialMessage> = emptyList(),
    val next: Double? = null,
    val nextCursor: String? = null
) {
    val olderCursor: String? get() = nextCursor ?: next?.toString()
}

@Serializable
data class SocialComment(
    val id: String,
    val postId: String = "",
    val author: SocialAuthor,
    val text: String = "",
    val createdAt: Double = 0.0,
    /// Корневой комментарий ветки, если это ответ.
    val replyTo: String? = null,
    /// Кому отвечают — «@имя» перед текстом ответа.
    val replyToUsername: String? = null
) {
    val instant: Instant get() = Instant.ofEpochMilli(createdAt.toLong())
    val isReply: Boolean get() = replyTo != null

    companion object {
        /// Корневые комментарии по порядку, под каждым — его ответы.
        fun threads(comments: List<SocialComment>): List<SocialCommentThread> {
            val ids = comments.map { it.id }.toSet()
            val replies = mutableMapOf<String, MutableList<SocialComment>>()
            val roots = mutableListOf<SocialComment>()
            for (comment in comments) {
                // Ответ на удалённый корень показываем как обычный комментарий.
                val root = comment.replyTo
                if (root != null && root in ids) replies.getOrPut(root) { mutableListOf() }.add(comment) else roots.add(comment)
            }
            return roots.map { SocialCommentThread(it, replies[it.id].orEmpty()) }
        }
    }
}

/// Комментарий и ответы под ним.
data class SocialCommentThread(val root: SocialComment, val replies: List<SocialComment>)

// MARK: - Личные сообщения

@Serializable
data class SocialMessage(
    val id: String,
    val text: String = "",
    val fromMe: Boolean = false,
    val createdAt: Double = 0.0,
    val read: Boolean = false,
    /// Фото в сообщении — id картинки на сервере.
    val image: String? = null,
    /// Удалено отправителем — приходит при обновлении переписки, чтобы пропасть и здесь.
    val deleted: Boolean = false,
    val reactions: List<SocialReaction> = emptyList(),
    /// На какое сообщение это ответ.
    val replyTo: SocialMessageQuote? = null,
    /// Приглашение на совместную тренировку — карточкой в переписке.
    val invite: SocialInvite? = null,
    /// Голосовое сообщение.
    val voice: SocialVoice? = null,
    /// Видеосообщение-кружок.
    val circle: SocialCircle? = null,
    /// Свой clientId: по нему сообщение из очереди неотправленных узнаётся
    /// в ответе сервера, даже если ответ на саму отправку потерялся.
    val clientId: String? = null,
    /// Голосовое или кружок прослушано/просмотрено получателем.
    val heard: Boolean = false,
    /// Текст поправили после отправки.
    val edited: Boolean = false,
    /// Переслано — от кого изначально.
    val forwarded: SocialForward? = null,
    /// Тренировка карточкой.
    val workout: SocialChatWorkout? = null,
    /// Ключ строки на экране. У своего сообщения — тот, что был до ответа сервера:
    /// подтверждённое сообщение не пересоздаётся и не мигает в переписке.
    @kotlinx.serialization.Transient val rowKey: String? = null,
    /// Версия с сервера: запоздавший ответ не откатывает новую правку.
    val updatedAt: Double? = null
) {
    /// У своего сообщения ключ строки — от clientId: им же помечен пузырь,
    /// пока сообщение ждало отправки, и строка остаётся той же.
    val key: String get() = rowKey ?: clientId?.let { "local-$it" } ?: id
    val instant: Instant get() = Instant.ofEpochMilli(createdAt.toLong())
    val isLocal: Boolean get() = id.startsWith("local-")
    /// Подпись в списке переписок: фото без текста — «Фото», голосовое — «Голосовое».
    /// Свои подписи переведены, текст человека — как есть: показывать через `RawText`.
    val preview: String get() = when {
        voice != null -> L(SocialVoice.PREVIEW)
        circle != null -> L(SocialCircle.PREVIEW)
        workout != null -> workout.previewText
        text.isEmpty() && image != null -> L("📷 Фото")
        else -> text
    }

    /// Свой текст или подпись к фото можно поправить; голосовое, кружок, приглашение,
    /// тренировку и пересланное — нет, как и на сервере.
    val canEdit: Boolean get() = fromMe && !isLocal && voice == null && circle == null && invite == null && workout == null && forwarded == null

    /// Пересылают всё, кроме приглашения на совместную тренировку.
    val canForward: Boolean get() = !isLocal && invite == null

    val quote: SocialMessageQuote get() = SocialMessageQuote(id, workout?.previewText ?: text, image ?: circle?.poster, voice != null, fromMe, circle != null)

    companion object {
        /// Переписка после обновления с сервера: новое добавлено, изменённое
        /// (реакции, прочтение, правка) заменено, удалённое убрано. Своё сообщение
        /// из очереди уступает место пришедшему с тем же clientId. Старые — сверху.
        fun merged(current: List<SocialMessage>, incoming: List<SocialMessage>): List<SocialMessage> {
            val byId = LinkedHashMap<String, SocialMessage>()
            for (message in current) byId[message.id] = message
            for (message in incoming) {
                val oldVersion = byId[message.id]?.updatedAt
                if (oldVersion != null && message.updatedAt != null && message.updatedAt < oldVersion) continue
                if (message.deleted) {
                    byId.remove(message.id)
                    continue
                }
                var updated = message
                val local = message.clientId?.let { byId.remove("local-$it") }
                if (local != null) updated = updated.copy(rowKey = local.key)
                // Ключ строки остаётся прежним, что бы ни пришло с сервера.
                val old = byId[message.id]
                if (old != null) updated = updated.copy(
                    rowKey = old.rowKey ?: message.rowKey ?: updated.rowKey,
                    read = old.read || message.read,
                    heard = old.heard || message.heard
                )
                byId[message.id] = updated
            }
            return byId.values.sortedWith(compareBy({ it.createdAt }, { it.id }))
        }
    }
}

/// От кого переслано. Имени нет — автор удалил профиль.
@Serializable
data class SocialForward(val username: String? = null) {
    val title: String get() = username?.let { "Переслано от @$it" } ?: "Пересланное сообщение"
}

/// Тренировка, отправленная в переписку карточкой: то же, что в посте ленты,
/// но без лайков и комментариев.
@Serializable
data class SocialChatWorkout(
    val title: String = "Тренировка",
    val durationSeconds: Int = 0,
    val volumeKg: Double = 0.0,
    val sets: Int = 0,
    val effort: Int? = null,
    val workout: SocialWorkout = SocialWorkout()
) {
    val records: Int get() = workout.exercises.sumOf { exercise -> exercise.sets.count { it.record } }

    /// Подпись в списке переписок и текст для старых версий приложения.
    val previewText: String get() = "🏋️ $title"

    companion object {
        fun from(post: SocialPost) = SocialChatWorkout(post.title, post.durationSeconds, post.volumeKg, post.sets, post.effort, post.workout)
    }
}

/// Сообщение, которое ещё не ушло: лежит на телефоне вместе с фото или звуком
/// и уходит само, как только появится связь. Пока ждёт — видно в переписке
/// пузырём с часиками.
@Serializable
data class ChatPending(
    val clientId: String,
    /// Кому.
    val username: String,
    val createdAt: Double = System.currentTimeMillis().toDouble(),
    val text: String = "",
    val replyTo: SocialMessageQuote? = null,
    /// Что показать в пузыре: «local» — своё фото ещё на телефоне, иначе id на сервере.
    val image: String? = null,
    /// Своё голосовое ещё на телефоне — с id «local-…».
    val voice: SocialVoice? = null,
    /// Свой кружок ещё на телефоне — с id «local-…».
    val circle: SocialCircle? = null,
    val workout: SocialChatWorkout? = null,
    /// Пересылка: какое сообщение и от кого оно изначально.
    val forward: String? = null,
    val forwarded: SocialForward? = null,
    /// Уже загруженные фото, звук и кружок: после обрыва связи второй раз их не грузим.
    val uploadedImage: String? = null,
    val uploadedVoice: String? = null,
    val uploadedPoster: String? = null,
    val uploadedCircle: String? = null
) {
    /// Своё фото, голосовое или кружок, которые ещё надо загрузить на сервер.
    val hasPhotoFile: Boolean get() = forward == null && image == "local"
    val hasVoiceFile: Boolean get() = forward == null && voice?.id?.startsWith("local-") == true
    val hasCircleFile: Boolean get() = forward == null && circle?.id?.startsWith("local-") == true

    /// Пузырь, пока сообщение в пути.
    val message: SocialMessage get() = SocialMessage(
        id = "local-$clientId",
        clientId = clientId,
        text = text,
        fromMe = true,
        createdAt = createdAt,
        image = image,
        replyTo = replyTo,
        voice = voice,
        circle = circle,
        workout = workout,
        forwarded = forwarded
    )
}

@Serializable
data class SocialReaction(val emoji: String, val count: Int = 1, val mine: Boolean = false) {
    companion object {
        /// Реакции, которые можно поставить, — те же, что принимает сервер.
        val choices = listOf("🔥", "💪", "👍", "❤️", "😂", "😮")

        /// Своя реакция поставлена или снята — сразу, не дожидаясь сервера.
        fun toggled(reactions: List<SocialReaction>, emoji: String): List<SocialReaction> {
            val had = reactions.firstOrNull { it.mine }?.emoji
            val result = reactions.mapNotNull {
                if (!it.mine) it else it.copy(count = it.count - 1, mine = false).takeIf { copy -> copy.count > 0 }
            }.toMutableList()
            if (had == emoji) return result
            val index = result.indexOfFirst { it.emoji == emoji }
            if (index >= 0) result[index] = result[index].copy(count = result[index].count + 1, mine = true)
            else result.add(SocialReaction(emoji, 1, true))
            return result
        }
    }
}

/// Цитата сообщения, на которое ответили.
@Serializable
data class SocialMessageQuote(
    val id: String,
    val text: String = "",
    val image: String? = null,
    /// Отвечают на голосовое.
    val voice: Boolean = false,
    val fromMe: Boolean = false,
    /// Отвечают на кружок.
    val circle: Boolean = false
) {
    val preview: String get() = when {
        voice -> L(SocialVoice.PREVIEW)
        circle -> L(SocialCircle.PREVIEW)
        else -> text.ifEmpty { L(if (image != null) "📷 Фото" else "Сообщение удалено") }
    }
}

/// Голосовое сообщение: звук на сервере, длительность и «волна» — громкость
/// по кусочкам, по шестнадцатеричной цифре на кусочек.
@Serializable
data class SocialVoice(val id: String, val durationMs: Int = 0, val waveform: String = "") {
    /// Громкость кусочков от 0 до 1. Пустая волна — ровная полоска.
    val levels: List<Float>
        get() = waveform.mapNotNull { it.digitToIntOrNull(16) }.map { it / 15f }.ifEmpty { List(32) { 0.25f } }

    companion object {
        /// Подпись в списке переписок. Её же получают в тексте старые версии
        /// приложения, которые голосовые ещё не умеют проигрывать.
        const val PREVIEW = "🎤 Голосовое сообщение"

        /// «0:07», «1:00».
        fun format(millis: Long): String {
            val total = (millis / 1000).coerceAtLeast(0)
            return String.format(java.util.Locale.US, "%d:%02d", total / 60, total % 60)
        }
    }
}

/// Видеосообщение-кружок: MP4 на сервере (потоково с диска), длительность и JPEG-превью.
@Serializable
data class SocialCircle(val id: String, val durationMs: Int = 0, val poster: String? = null) {
    companion object {
        /// Подпись в списке переписок и текст для старых версий приложения.
        const val PREVIEW = "🎥 Видеосообщение"
    }
}

/// Переписка в списке: с кем, последнее сообщение и сколько не прочитано.
@Serializable
data class SocialChat(val user: SocialUserShort, val last: SocialMessage, val unread: Int = 0, val live: SocialLive? = null)

@Serializable
data class SocialChatList(val chats: List<SocialChat> = emptyList(), val unread: Int = 0)

@Serializable
data class SocialChatPage(
    val user: SocialUserShort,
    val messages: List<SocialMessage> = emptyList(),
    val next: Double? = null,
    /// Время сервера на момент ответа: с него начинается следующее обновление.
    val serverTime: Double? = null,
    val changeCursor: String? = null,
    val nextCursor: String? = null,
    val typing: Boolean = false,
    val lastSeen: Double? = null,
    val live: SocialLive? = null
)

// MARK: - Тренируется сейчас

/// Идущая тренировка друга: что за день, какое упражнение и сколько подходов.
@Serializable
data class SocialLive(
    val title: String = "",
    val exercise: String = "",
    val done: Int = 0,
    val total: Int = 0,
    val setsDone: Int = 0,
    val setsTotal: Int = 0,
    val startedAt: Double = 0.0,
    val updatedAt: Double? = null,
    /// Тренировка скрыта от подписчиков, но видна напарнику по совместной.
    val partnerOnly: Boolean? = null
) {
    /// «Присед · 3/5».
    val line: String get() = when {
        exercise.isEmpty() -> title
        total > 0 -> "$exercise · $done/$total"
        else -> exercise
    }
}

// MARK: - Совместная тренировка

/// Приглашение в переписке: статус меняется у обоих.
@Serializable
data class SocialInvite(val id: String, val status: String = "pending", val fromMe: Boolean = false) {
    val isPending: Boolean get() = status == "pending"

    /// Что написать на карточке, когда ответ уже есть.
    val statusText: String get() = when (status) {
        "pending" -> if (fromMe) "Ждём ответа" else "Зовёт тренироваться вместе"
        "accepted" -> "Тренируетесь вместе"
        "declined" -> if (fromMe) "Отказался(-ась)" else "Ты отказался(-ась)"
        "cancelled" -> "Приглашение отменено"
        "expired" -> "Приглашение истекло"
        else -> "Совместная тренировка закончилась"
    }
}

@Serializable
data class SocialTogether(
    val id: String,
    val status: String = "pending",
    val fromMe: Boolean = false,
    val partner: SocialUserShort,
    val createdAt: Double = 0.0,
    val meDone: Boolean = false,
    val partnerDone: Boolean = false,
    /// Что сейчас делает напарник — только у идущей совместной тренировки.
    val partnerLive: SocialLive? = null
)

@Serializable
data class SocialTogetherState(
    val incoming: List<SocialTogether> = emptyList(),
    val outgoing: List<SocialTogether> = emptyList(),
    val active: SocialTogether? = null
)

@Serializable
data class SocialLiveFriend(val user: SocialUserShort, val live: SocialLive)

/// Быстрые реакции поддержки другу во время живой тренировки.
enum class LiveCheerPreset(val id: String, val emoji: String, val title: String) {
    FIRE("fire", "\uD83D\uDD25", "Огонь!"),
    PUSH("push", "\uD83D\uDCAA", "Жми до конца!"),
    LIGHTWEIGHT("lightweight", "\u26A1\uFE0F", "Лёгкий вес!"),
    BEAST("beast", "\uD83E\uDD81", "Машина!");

    companion object {
        fun fromId(id: String): LiveCheerPreset = entries.firstOrNull { it.id == id } ?: FIRE
    }
}

@Serializable
data class SocialLiveCheer(
    val id: String,
    val preset: String = "fire",
    val sender: SocialUserShort,
    val createdAt: Double = 0.0
) {
    val presetValue: LiveCheerPreset get() = LiveCheerPreset.fromId(preset)
}

@Serializable
data class SocialCheersPage(val cheers: List<SocialLiveCheer> = emptyList())

// MARK: - Рейтинг недели

/// Сводка недели: её присылает само приложение — в ней все тренировки,
/// а не только выложенные в ленту.
@Serializable
data class SocialWeekStats(
    val week: String = "",
    val workouts: Int = 0,
    val volumeKg: Double = 0.0,
    val records: Int = 0,
    val streakWeeks: Int = 0,
    /// Уровень и опыт за всю историю — по ним сервер показывает уровень у ника.
    val level: Int? = null,
    val xp: Int? = null
)

@Serializable
data class SocialLeaderboardEntry(
    val user: SocialUserShort,
    val stats: SocialWeekStats = SocialWeekStats(),
    /// Сколько прошлых недель выигрывал среди своих и корона за прошлую.
    val wins: Int = 0,
    val crown: Boolean = false
)

// MARK: - Активность

/// Кто что сделал: лайк, комментарий, ответ или подписка.
@Serializable
data class SocialActivityItem(
    val kind: String = "like",
    val actor: SocialUserShort,
    val postId: String? = null,
    val postTitle: String? = null,
    val text: String? = null,
    val createdAt: Double = 0.0,
    val unseen: Boolean = false
) {
    val key: String get() = "$kind-${actor.id}-${postId.orEmpty()}-${createdAt.toLong()}"
    val instant: Instant get() = Instant.ofEpochMilli(createdAt.toLong())

    /// «поставил(а) лайк тренировке «День 1»».
    val action: String get() = when (kind) {
        "comment" -> "прокомментировал(а) «${postTitle.orEmpty()}»: ${text.orEmpty()}"
        "reply" -> "ответил(а) тебе: ${text.orEmpty()}"
        "follow" -> "подписался(-ась) на тебя"
        else -> "поставил(а) лайк тренировке «${postTitle.orEmpty()}»"
    }
}

@Serializable
data class SocialActivityPage(val items: List<SocialActivityItem> = emptyList(), val unseen: Int = 0)

/// Пост, который ещё не ушёл на сервер: лежит на телефоне вместе с фото
/// и отправляется, как только появится связь.
@Serializable
data class SocialPostDraft(
    val clientId: String,
    val createdAtMillis: Long,
    val title: String,
    val description: String,
    val durationSeconds: Int,
    val volumeKg: Double,
    val sets: Int,
    val effort: Int? = null,
    val workout: SocialWorkout,
    val photoCount: Int = 0,
    /// Уже загруженные фото: после обрыва связи их не грузим второй раз.
    val uploadedPhotos: List<String?> = emptyList(),
    /// Совместная тренировка — пост выйдет «вместе с» напарником.
    val together: String? = null,
    val ownerKey: String? = null
)

// MARK: - Подписи

object SocialFormat {
    /// «только что», «5 минут назад», «вчера», «12 окт».
    fun ago(instant: Instant, now: Instant = Instant.now(), zone: ZoneId = ZoneId.systemDefault()): String {
        val seconds = maxOf(0L, ChronoUnit.SECONDS.between(instant, now))
        if (seconds < 60) return "только что"
        val minutes = (seconds / 60).toInt()
        if (minutes < 60) return "$minutes ${RuPlural.word(minutes, "минуту", "минуты", "минут")} назад"
        val date = instant.atZone(zone).toLocalDate()
        val today = now.atZone(zone).toLocalDate()
        val hours = minutes / 60
        if (hours < 24 && date == today) return "$hours ${RuPlural.word(hours, "час", "часа", "часов")} назад"
        if (date == today.minusDays(1)) return "вчера"
        val days = ChronoUnit.DAYS.between(date, today).toInt()
        if (days < 7) return "$days ${RuPlural.word(days, "день", "дня", "дней")} назад"
        return RuDate.shortDayMonth(date)
    }

    /// «в сети» или «был(а) 5 минут назад».
    fun lastSeen(instant: Instant, now: Instant = Instant.now(), zone: ZoneId = ZoneId.systemDefault()): String =
        if (ChronoUnit.SECONDS.between(instant, now) < 120) "в сети" else "был(а) " + ago(instant, now, zone)

    /// «1ч 48м», «45м».
    fun duration(seconds: Int): String {
        val hours = seconds / 3600
        val minutes = (seconds % 3600) / 60
        return if (hours > 0) "${hours}ч ${minutes}м" else "${maxOf(minutes, if (seconds > 0) 1 else 0)}м"
    }

    /// «1 470» — с узким пробелом между тысячами.
    fun grouped(value: Double): String {
        val rounded = value.roundToLong()
        val digits = kotlin.math.abs(rounded).toString()
        val out = StringBuilder()
        digits.forEachIndexed { index, c ->
            if (index > 0 && (digits.length - index) % 3 == 0) out.append(' ')
            out.append(c)
        }
        return (if (rounded < 0) "−" else "") + out
    }

    fun normalizedUsername(raw: String): String = raw.trim().replace("@", "").lowercase()

    private val usernamePattern = Regex("^[a-z0-9_.]{3,24}$")
    fun isValidUsername(value: String): Boolean = usernamePattern.matches(value)
}

// MARK: - Достижения
//
// Восемь медалей по пять уровней. Всё считается на телефоне из того, что уже
// записано; на сервер уходят только итоговые уровни — их видят в профиле.

enum class AchievementGroup(val title: String) {
    VOLUME("ОБЪЁМ И СЧЁТ"),
    RECORDS("РЕКОРДЫ И ПОСТОЯНСТВО"),
    STRENGTH("ОТНОСИТЕЛЬНАЯ СИЛА")
}

enum class AchievementKind(
    val id: String,
    val title: String,
    val group: AchievementGroup,
    val thresholds: List<Double>,
    val caption: String
) {
    PATH("path", "Путь", AchievementGroup.VOLUME, listOf(1.0, 15.0, 50.0, 100.0, 250.0), "тренировок всего"),
    IRON("iron", "Гора железа", AchievementGroup.VOLUME, listOf(1_000.0, 30_000.0, 100_000.0, 500_000.0, 1_000_000.0), "тоннаж за всё время"),
    RECORDS("records", "Охота за рекордами", AchievementGroup.RECORDS, listOf(1.0, 5.0, 20.0, 50.0, 100.0), "личных рекордов всего"),
    STREAK("streak", "Без пропусков", AchievementGroup.RECORDS, listOf(2.0, 4.0, 8.0, 16.0, 52.0), "недель подряд, лучшая серия"),
    BENCH("bench", "Жим", AchievementGroup.STRENGTH, listOf(0.75, 1.0, 1.25, 1.5, 2.0), "жим лёжа ÷ свой вес"),
    SQUAT("squat", "Присед", AchievementGroup.STRENGTH, listOf(1.0, 1.25, 1.5, 2.0, 2.5), "присед ÷ свой вес"),
    DEADLIFT("deadlift", "Тяга", AchievementGroup.STRENGTH, listOf(1.25, 1.5, 2.0, 2.5, 3.0), "становая ÷ свой вес"),
    TOTAL("total", "Троеборец", AchievementGroup.STRENGTH, listOf(3.0, 4.0, 5.0, 6.0, 7.0), "сумма трёх ÷ свой вес");

    val isRatio: Boolean get() = group == AchievementGroup.STRENGTH

    fun format(value: Double): String = when (this) {
        IRON -> when {
            value < 1000 -> "${value.roundToLong()}" + if (L10n.isEnglish) " kg" else " кг"
            L10n.isEnglish -> formatWeight(Math.round(value / 100.0) / 10.0) + " t"
            else -> formatWeight(Math.round(value / 100.0) / 10.0).replace('.', ',') + " т"
        }
        BENCH, SQUAT, DEADLIFT, TOTAL -> "×" + formatWeight(Math.round(value * 100.0) / 100.0).let { if (L10n.isEnglish) it else it.replace('.', ',') }
        else -> "${value.roundToLong()}"
    }

    companion object {
        fun byId(id: String): AchievementKind? = entries.firstOrNull { it.id == id }
    }
}

data class AchievementProgress(
    val kind: AchievementKind,
    val value: Double,
    /// Для силы к весу без замера веса считать не от чего.
    val needsBodyWeight: Boolean
) {
    /// Взятые уровни, 0…5.
    val level: Int get() = kind.thresholds.count { value >= it - 1e-9 }
    val isMaxed: Boolean get() = level >= kind.thresholds.size
    val nextThreshold: Double? get() = if (isMaxed) null else kind.thresholds[level]

    /// «0 из 15 · тренировок всего».
    val caption: String
        get() {
            if (needsBodyWeight) return "Запиши вес тела · ${kind.caption}"
            val next = nextThreshold ?: return "${kind.format(value)} · все уровни взяты"
            return "${kind.format(value)} из ${kind.format(next)} · ${kind.caption}"
        }

    /// Доля пути до следующего уровня внутри текущего отрезка шкалы, 0…1.
    val segmentFraction: Double
        get() {
            val next = nextThreshold ?: return 1.0
            val start = if (level == 0) 0.0 else kind.thresholds[level - 1]
            if (next <= start) return 0.0
            return ((value - start) / (next - start)).coerceIn(0.0, 1.0)
        }
}

object AchievementCalculator {
    val squatNames = listOf("Приседания", "Приседания со штангой")
    val benchNames = listOf("Жим лёжа")
    val deadliftNames = listOf("Становая тяга")

    fun progress(profile: ProgramProfile): List<AchievementProgress> {
        val bodyWeight = profile.latestBodyWeight
        val squat = best(profile, squatNames, profile.squat5RM)
        val bench = best(profile, benchNames, profile.bench5RM)
        val deadlift = best(profile, deadliftNames, profile.deadlift5RM)
        fun ratio(lift: Double) = if (bodyWeight != null && bodyWeight > 0) lift / bodyWeight else 0.0

        return AchievementKind.entries.map { kind ->
            val value = when (kind) {
                AchievementKind.PATH -> profile.completionLog.size.toDouble()
                AchievementKind.IRON -> profile.setLog.values.sumOf { it.tonnage }
                AchievementKind.RECORDS -> recordCount(profile).toDouble()
                AchievementKind.STREAK -> bestWeekStreak(
                    profile.completionLog.map { LocalDate.ofEpochDay(it.epochDay) },
                    profile.allFrozenWeekKeys()
                ).toDouble()
                AchievementKind.BENCH -> ratio(bench)
                AchievementKind.SQUAT -> ratio(squat)
                AchievementKind.DEADLIFT -> ratio(deadlift)
                AchievementKind.TOTAL -> ratio(squat + bench + deadlift)
            }
            AchievementProgress(kind, value, kind.isRatio && bodyWeight == null)
        }
    }

    /// Медали на показ: три самых высоких взятых уровня.
    fun badges(progress: List<AchievementProgress>, limit: Int = 3): List<SocialBadge> =
        progress.filter { it.level > 0 }
            .sortedWith(compareByDescending<AchievementProgress> { it.level }.thenBy { it.kind.ordinal })
            .take(limit)
            .map { SocialBadge(it.kind.id, it.level) }

    /// Лучший поднятый вес: из записанных подходов или из максимума,
    /// с которого начата программа, — он тоже был поднят по-настоящему.
    fun best(profile: ProgramProfile, names: List<String>, floor: Double): Double {
        var best = floor
        for (name in names) for (point in profile.fullHistory(name)) best = maxOf(best, point.best)
        return best
    }

    /// Рекорд — тренировка, где лучший вес движения выше всех прошлых.
    /// Первая тренировка движения рекордом не считается: побить ещё нечего.
    fun recordCount(profile: ProgramProfile): Int {
        var count = 0
        for (name in profile.loggedExerciseNames) {
            var top: Double? = null
            for (point in profile.fullHistory(name)) {
                if (point.best <= 0) continue
                val current = top
                if (current == null) top = point.best
                else if (point.best > current + 1e-9) {
                    count++
                    top = point.best
                }
            }
        }
        return count
    }

    /// Самая длинная серия календарных недель (пн–вс) с тренировкой в каждой (или заморозкой).
    fun bestWeekStreak(dates: List<LocalDate>, frozenWeekKeys: Set<String> = emptySet()): Int {
        val trainedWeeks = dates.map { RuDate.mondayOf(it) }.toSortedSet()
        if (trainedWeeks.isEmpty()) return 0
        val earliest = trainedWeeks.first()
        val latest = trainedWeeks.last()
        val frozenStarts = sortedSetOf<LocalDate>()
        if (frozenWeekKeys.isNotEmpty()) {
            var cur = earliest
            var guardCount = 0
            while (!cur.isAfter(latest) && guardCount < 1000) {
                guardCount++
                if (cur.toString() in frozenWeekKeys && cur !in trainedWeeks) {
                    frozenStarts.add(cur)
                }
                cur = cur.plusWeeks(1)
            }
        }
        val combined = (trainedWeeks + frozenStarts).toSortedSet()
        var best = 0
        var run = 0
        var previous: LocalDate? = null
        for (week in combined) {
            val trained = week in trainedWeeks
            if (previous != null && previous.plusWeeks(1) == week) {
                if (trained) run += 1
            } else {
                run = if (trained) 1 else 0
            }
            best = maxOf(best, run)
            previous = week
        }
        return best
    }
}

// MARK: - Программа для профиля

object SocialProgramBuilder {
    /// Дни текущей недели программы: название, две главные группы мышц и упражнения.
    fun days(profile: ProgramProfile): List<SocialProgramDay> = programDays(profile) + sharedTemplates(profile)

    /// Свои тренировки, которые решили показать в профиле, — их видят в «Сообществе».
    fun sharedTemplates(profile: ProgramProfile): List<SocialProgramDay> =
        profile.workoutTemplates.filter { it.isShared && it.exercises.isNotEmpty() }.map { template ->
            SocialProgramDay(
                title = template.name,
                kind = "template",
                groups = template.groups(profile.customExercises).take(2),
                exercises = template.exercises.map { exercise ->
                    val weight = exercise.sets.firstOrNull { it.weight > 0 }?.weight
                    SocialProgramDay.Exercise(
                        exercise.name,
                        exercise.sets.size,
                        "${exercise.sets.firstOrNull()?.reps ?: 10}",
                        weight?.let { "${formatWeight(it)} кг" } ?: "—"
                    )
                }
            )
        }

    private fun programDays(profile: ProgramProfile): List<SocialProgramDay> {
        val plan = profile.workoutPlan
        val week = plan.weeks.firstOrNull { it.number == profile.currentWeek } ?: plan.weeks.firstOrNull() ?: return emptyList()
        return week.days.map { day ->
            val sets = mutableMapOf<String, Int>()
            for (exercise in day.exercises) {
                val group = MuscleCategory.categorize(exercise.name).shortName
                sets[group] = (sets[group] ?: 0) + exercise.sets
            }
            val groups = sets.entries
                .sortedWith(compareByDescending<Map.Entry<String, Int>> { it.value }.thenBy { it.key })
                .take(2)
                .map { it.key }
            SocialProgramDay(
                title = day.title,
                groups = groups,
                exercises = day.exercises.map { SocialProgramDay.Exercise(it.name, it.sets, it.reps, it.load.displayText) }
            )
        }
    }
}

// MARK: - Сводка недели для рейтинга

/// Неделя — с понедельника, номер — как в ISO и на iOS: «2026-W42».
object WeeklyStatsBuilder {
    fun weekKey(date: LocalDate): String =
        String.format(java.util.Locale.ROOT, "%04d-W%02d", date.get(java.time.temporal.IsoFields.WEEK_BASED_YEAR), date.get(java.time.temporal.IsoFields.WEEK_OF_WEEK_BASED_YEAR))

    fun stats(profile: ProgramProfile, today: LocalDate = LocalDate.now()): SocialWeekStats {
        val monday = RuDate.mondayOf(today)
        val inWeek = { epochDay: Long -> epochDay >= monday.toEpochDay() && epochDay <= today.toEpochDay() }
        val log = profile.completionLog
        val thisWeek = log.filter { inWeek(it.epochDay) }
        val volume = thisWeek.sumOf { profile.tonnage(it.key) }

        // Рекорд недели — тренировка этой недели, где лучший вес движения выше всех прошлых.
        val days = log.groupBy { it.key }.mapValues { (_, records) -> records.maxOf { it.epochDay } }
        var records = 0
        for (name in profile.loggedExerciseNames) {
            var top: Double? = null
            for (point in profile.fullHistory(name)) {
                if (point.best <= 0) continue
                val current = top
                if (current == null) top = point.best
                else if (point.best > current + 1e-9) {
                    top = point.best
                    val day = days[profile.dayKey(point.week, point.day)]
                    if (day != null && inWeek(day)) records++
                }
            }
        }
        val experience = Progression.xp(profile)
        return SocialWeekStats(
            week = weekKey(today),
            workouts = thisWeek.size,
            volumeKg = Math.round(volume * 10) / 10.0,
            records = records,
            streakWeeks = profile.calendarStreak(today).weeks,
            level = Progression.level(experience).level,
            xp = experience
        )
    }

    /// Недели подряд с тренировкой, считая эту. Эта ещё пустая — серия
    /// не прервана, пока не кончилась: считаем с прошлой.
    fun currentStreak(dates: List<LocalDate>, today: LocalDate = LocalDate.now()): Int {
        val weeks = dates.filter { it <= today }.map { RuDate.mondayOf(it) }.toSet()
        var cursor = RuDate.mondayOf(today)
        if (cursor !in weeks) cursor = cursor.minusWeeks(1)
        var count = 0
        while (cursor in weeks) {
            count++
            cursor = cursor.minusWeeks(1)
        }
        return count
    }

    /// Сводка из рейтинга на эту неделю: прошлонедельная — нули, а серия
    /// живёт, только если прошлая неделя была последней с тренировкой.
    fun current(stats: SocialWeekStats, today: LocalDate = LocalDate.now()): SocialWeekStats {
        val key = weekKey(today)
        if (stats.week == key) return stats
        val streak = if (stats.week == weekKey(today.minusWeeks(1)) && stats.workouts > 0) stats.streakWeeks else 0
        // Уровень не обнуляется с неделей — его копят за всю историю.
        return SocialWeekStats(week = key, streakWeeks = streak, level = stats.level, xp = stats.xp)
    }
}

/// Чем меряемся в рейтинге.
enum class LeaderboardMetric(val title: String) {
    VOLUME("Тоннаж"), WORKOUTS("Тренировки"), STREAK("Серия"), RECORDS("Рекорды");

    fun value(stats: SocialWeekStats): Double = when (this) {
        VOLUME -> stats.volumeKg
        WORKOUTS -> stats.workouts.toDouble()
        STREAK -> stats.streakWeeks.toDouble()
        RECORDS -> stats.records.toDouble()
    }

    fun format(stats: SocialWeekStats): String = when (this) {
        VOLUME -> AchievementKind.IRON.format(stats.volumeKg)
        WORKOUTS -> "${stats.workouts} ${RuPlural.word(stats.workouts, "тренировка", "тренировки", "тренировок")}"
        STREAK -> "${stats.streakWeeks} ${RuPlural.word(stats.streakWeeks, "неделя", "недели", "недель")}"
        RECORDS -> "${stats.records} ${RuPlural.word(stats.records, "рекорд", "рекорда", "рекордов")}"
    }

    companion object {
        /// Места: больше — выше; поровну — по тоннажу, потом по имени.
        fun ranked(entries: List<SocialLeaderboardEntry>, metric: LeaderboardMetric, today: LocalDate = LocalDate.now()) =
            entries.map { it.copy(stats = WeeklyStatsBuilder.current(it.stats, today)) }
                .sortedWith(
                    compareByDescending<SocialLeaderboardEntry> { metric.value(it.stats) }
                        .thenByDescending { it.stats.volumeKg }
                        .thenBy { it.user.username }
                )
    }
}
