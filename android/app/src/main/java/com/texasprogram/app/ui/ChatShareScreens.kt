package com.texasprogram.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.EmojiEvents
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.SubdirectoryArrowRight
import androidx.compose.material.icons.filled.Videocam
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.texasprogram.app.model.SocialChatWorkout
import com.texasprogram.app.model.SocialFormat
import com.texasprogram.app.model.SocialMessage
import com.texasprogram.app.model.SocialUserShort
import com.texasprogram.app.service.CirclePlayer
import com.texasprogram.app.service.RuDate
import com.texasprogram.app.service.RuPlural
import com.texasprogram.app.service.SocialException
import com.texasprogram.app.service.SocialService
import com.texasprogram.app.service.VoicePlayer
import java.time.ZoneId
import kotlinx.coroutines.delay
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.launch
import kotlinx.coroutines.ensureActive

// MARK: - Кому отправить

/// Друзья, которым можно что-то отправить: сначала те, с кем переписываешься,
/// потом подписки. Своего профиля здесь нет.
internal suspend fun chatRecipients(): List<SocialUserShort> {
    val me = SocialService.me
    val result = mutableListOf<SocialUserShort>()
    val seen = mutableSetOf<String>()
    fun add(users: List<SocialUserShort>) {
        users.forEach { if (!it.isMe && it.id != me?.id && seen.add(it.id)) result.add(it) }
    }
    runCatching { SocialService.chats().chats.map { it.user } }.onSuccess(::add)
    if (me != null) runCatching { SocialService.following(me.username) }.onSuccess(::add)
    return result
}

/// Лист «Переслать» / «Отправить другу»: недавние переписки, подписки и поиск.
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ChatTargetSheet(title: String, onDismiss: () -> Unit, onPick: (SocialUserShort) -> Unit) {
    val haptics = rememberHapticEngine()
    var query by remember { mutableStateOf("") }
    val recent = remember { mutableStateListOf<SocialUserShort>() }
    val found = remember { mutableStateListOf<SocialUserShort>() }
    var recentLoading by remember { mutableStateOf(true) }
    var searchLoading by remember { mutableStateOf(false) }
    val searching = query.isNotBlank()
    val loading = if (searching) searchLoading else recentLoading

    LaunchedEffect(Unit) {
        recent.addAll(chatRecipients())
        recentLoading = false
    }
    LaunchedEffect(query) {
        if (!searching) {
            found.clear()
            searchLoading = false
            return@LaunchedEffect
        }
        searchLoading = true
        // Ждём, пока допечатают, — не шлём запрос на каждую букву.
        delay(300)
        val users = runCatching { SocialService.searchUsers(SocialFormat.normalizedUsername(query)) }.getOrDefault(emptyList())
        currentCoroutineContext().ensureActive()
        found.clear()
        found.addAll(users.filter { !it.isMe })
        searchLoading = false
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = Theme.tone(0xFF121212)
    ) {
        Column(Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 16.dp)) {
            Text(title, color = Theme.ink, fontSize = 20.sp, fontWeight = FontWeight.Black)
            Spacer(Modifier.height(12.dp))
            Row(
                Modifier
                    .fillMaxWidth()
                    .height(44.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(Theme.ink.copy(alpha = 0.08f))
                    .padding(horizontal = 12.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Icon(Icons.Filled.Search, contentDescription = null, tint = Theme.ink.copy(alpha = 0.5f), modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(8.dp))
                Box(Modifier.weight(1f)) {
                    if (query.isEmpty()) Text("Юзернейм", color = Theme.ink.copy(alpha = 0.4f), fontSize = 15.sp)
                    BasicTextField(
                        value = query,
                        onValueChange = { query = it.take(24) },
                        singleLine = true,
                        textStyle = TextStyle(fontFamily = Theme.fontFamily, color = Theme.ink, fontSize = 15.sp),
                        cursorBrush = SolidColor(Theme.accent),
                        modifier = Modifier.fillMaxWidth()
                    )
                }
            }
            Spacer(Modifier.height(8.dp))
            val shown = if (searching) found else recent
            LazyColumn(
                Modifier.fillMaxWidth().heightIn(min = 160.dp, max = 460.dp),
                contentPadding = PaddingValues(bottom = 16.dp)
            ) {
                if (loading && shown.isEmpty()) {
                    item {
                        Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator(color = Theme.ink, strokeWidth = 2.dp, modifier = Modifier.size(22.dp))
                        }
                    }
                } else if (shown.isEmpty()) {
                    item {
                        Text(
                            if (searching) "Никого не нашли" else "Пока не с кем — найди друга по юзернейму",
                            color = Theme.ink.copy(alpha = 0.5f),
                            fontSize = 14.sp,
                            modifier = Modifier.padding(vertical = 20.dp)
                        )
                    }
                }
                items(shown, key = { it.id }) { user ->
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .pressable {
                                haptics.light()
                                onPick(user)
                                onDismiss()
                            }
                            .padding(vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Avatar(user.avatar, user.username, 40.dp)
                        Spacer(Modifier.width(12.dp))
                        Text("@${user.username}", color = Theme.ink, fontSize = 16.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                        Icon(Icons.AutoMirrored.Filled.Send, contentDescription = null, tint = Theme.accent, modifier = Modifier.size(18.dp))
                    }
                }
            }
        }
    }
}

/// Друзья кружками в итогах тренировки: отметил — тренировка уйдёт им
/// карточкой в переписку, когда нажмёшь «Дальше».
@Composable
fun WorkoutRecipientsPicker(selected: Set<String>, onToggle: (String) -> Unit) {
    val haptics = rememberHapticEngine()
    val friends = remember { mutableStateListOf<SocialUserShort>() }
    var loaded by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        if (!loaded) {
            friends.addAll(chatRecipients())
            loaded = true
        }
    }
    if (loaded && friends.isEmpty()) {
        Text(
            "Подпишись на друзей или напиши кому-нибудь — и здесь можно будет отправить им тренировку.",
            color = Theme.ink.copy(alpha = 0.5f),
            fontSize = 12.sp
        )
        return
    }
    Row(
        Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(vertical = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        if (!loaded) {
            Box(Modifier.size(58.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = Theme.ink, strokeWidth = 2.dp, modifier = Modifier.size(20.dp))
            }
        }
        friends.forEach { friend ->
            val on = friend.username in selected
            Column(
                Modifier.width(66.dp).pressable {
                    haptics.light()
                    onToggle(friend.username)
                },
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Box {
                    Box(
                        Modifier
                            .size(60.dp)
                            .border(3.dp, if (on) Theme.accent else Color.Transparent, CircleShape)
                            .padding(4.dp)
                    ) {
                        Avatar(friend.avatar, friend.username, 52.dp)
                    }
                    if (on) {
                        Icon(
                            Icons.Filled.CheckCircle,
                            contentDescription = null,
                            tint = Theme.accent,
                            modifier = Modifier
                                .align(Alignment.BottomEnd)
                                .size(20.dp)
                                .clip(CircleShape)
                                .background(Theme.canvas)
                                .popIn()
                        )
                    }
                }
                Text(
                    "@${friend.username}",
                    color = if (on) Theme.ink else Theme.ink.copy(alpha = 0.6f),
                    fontSize = 11.sp,
                    fontWeight = if (on) FontWeight.Bold else FontWeight.Medium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
    }
}

// MARK: - Тренировка в переписке

/// Тренировка карточкой в пузыре: название, время, объём, подходы, рекорды
/// и лучшие подходы первых упражнений. По нажатию открывается целиком.
@Composable
internal fun ChatWorkoutCard(workout: SocialChatWorkout, fromMe: Boolean, onOpen: () -> Unit) {
    // На моей карточке (оранжевый пузырь) текст белый в любой теме.
    val cardInk = if (fromMe) Color.White else Theme.ink
    Column(
        Modifier.width(236.dp).pressable(onClick = onOpen),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Filled.FitnessCenter, contentDescription = null, tint = cardInk.copy(alpha = 0.7f), modifier = Modifier.size(13.dp))
            Spacer(Modifier.width(6.dp))
            Text("ТРЕНИРОВКА", color = cardInk.copy(alpha = 0.7f), fontSize = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.1.sp)
            if (workout.records > 0) {
                Spacer(Modifier.weight(1f))
                Icon(Icons.Filled.EmojiEvents, contentDescription = null, tint = Theme.warning, modifier = Modifier.size(13.dp))
                Text(" ${workout.records}", color = Theme.warning, fontSize = 11.sp, fontWeight = FontWeight.Bold)
            }
        }
        Text(workout.title, color = cardInk, fontSize = 18.sp, fontWeight = FontWeight.Black, maxLines = 2, overflow = TextOverflow.Ellipsis)
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            CardStat(SocialFormat.duration(workout.durationSeconds), "время", cardInk)
            CardStat("${SocialFormat.grouped(workout.volumeKg)} кг", "объём", cardInk)
            CardStat("${workout.sets}", RuPlural.word(workout.sets, "подход", "подхода", "подходов"), cardInk)
        }
        val exercises = workout.workout.exercises
        if (exercises.isNotEmpty()) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(12.dp))
                    .background(Color.Black.copy(alpha = if (fromMe) 0.18f else if (Theme.isLight) 0.05f else 0.25f))
                    .padding(10.dp),
                verticalArrangement = Arrangement.spacedBy(5.dp)
            ) {
                exercises.take(3).forEach { exercise ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        if (exercise.hasRecord) {
                            Icon(Icons.Filled.EmojiEvents, contentDescription = null, tint = Theme.warning, modifier = Modifier.size(11.dp))
                            Spacer(Modifier.width(4.dp))
                        }
                        Text(exercise.name, color = cardInk.copy(alpha = 0.85f), fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                        exercise.best?.let {
                            Spacer(Modifier.width(6.dp))
                            Text(it.text, color = cardInk.copy(alpha = 0.85f), fontSize = 13.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                }
                if (exercises.size > 3) {
                    val rest = exercises.size - 3
                    Text(
                        "и ещё $rest ${RuPlural.word(rest, "упражнение", "упражнения", "упражнений")}",
                        color = cardInk.copy(alpha = 0.5f),
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Открыть", color = if (fromMe) Color.White else Theme.accent, fontSize = 13.sp, fontWeight = FontWeight.Bold)
            Icon(
                Icons.AutoMirrored.Filled.KeyboardArrowRight,
                contentDescription = null,
                tint = if (fromMe) Color.White else Theme.accent,
                modifier = Modifier.size(16.dp)
            )
        }
    }
}

@Composable
private fun CardStat(value: String, title: String, ink: Color = Theme.ink) {
    Column {
        Text(value, color = ink, fontSize = 15.sp, fontWeight = FontWeight.Black, maxLines = 1)
        Text(title, color = ink.copy(alpha = 0.55f), fontSize = 11.sp)
    }
}

/// Тренировка из переписки целиком: все подходы и «Скопировать к себе».
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ChatWorkoutSheet(workout: SocialChatWorkout, author: String?, navigator: SocialNavigator, onDismiss: () -> Unit) {
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = Theme.tone(0xFF121212)
    ) {
        LazyColumn(
            Modifier.fillMaxWidth().navigationBarsPadding(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            item { Text(workout.title, color = Theme.ink, fontSize = 20.sp, fontWeight = FontWeight.Black) }
            item {
                Row(horizontalArrangement = Arrangement.spacedBy(22.dp)) {
                    SheetStat(SocialFormat.duration(workout.durationSeconds), null, "Время")
                    SheetStat(SocialFormat.grouped(workout.volumeKg), "кг", "Объём")
                    SheetStat("${workout.sets}", null, RuPlural.word(workout.sets, "Подход", "Подхода", "Подходов"))
                    workout.effort?.let { SheetStat("$it", "/10", "Усилие") }
                }
            }
            if (author != null && workout.workout.exercises.isNotEmpty()) {
                item {
                    CopyProgramButton(days = emptyList(), author = author, navigator = navigator, workout = workout.title to workout.workout, onOpen = onDismiss)
                }
            }
            item { SectionCaption(workout.workout.program?.let { "ТРЕНИРОВКА · ${it.uppercase()}" } ?: "ТРЕНИРОВКА") }
            items(workout.workout.exercises.size) { index -> WorkoutSetsCard(workout.workout.exercises[index]) }
        }
    }
}

@Composable
private fun SheetStat(value: String, unit: String?, title: String) {
    Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Row(verticalAlignment = Alignment.Bottom) {
            Text(value, color = Theme.ink, fontSize = 20.sp, fontWeight = FontWeight.Black, maxLines = 1)
            unit?.let { Text(" $it", color = Theme.ink.copy(alpha = 0.5f), fontSize = 12.sp, fontWeight = FontWeight.SemiBold) }
        }
        Text(title, color = Theme.ink.copy(alpha = 0.5f), fontSize = 13.sp)
    }
}

// MARK: - Поиск по переписке

@Composable
internal fun ChatSearchDialog(
    username: String,
    onSelect: (SocialMessage) -> Unit,
    onDismiss: () -> Unit
) {
    val scope = rememberCoroutineScope()
    var query by remember { mutableStateOf("") }
    val results = remember { mutableStateListOf<SocialMessage>() }
    var older by remember { mutableStateOf<String?>(null) }
    var loading by remember { mutableStateOf(false) }
    var loadingMore by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val trimmed = query.trim()

    LaunchedEffect(trimmed) {
        if (trimmed.isEmpty()) {
            results.clear()
            older = null
            error = null
            loading = false
            return@LaunchedEffect
        }
        loading = true
        error = null
        delay(250)
        try {
            val page = SocialService.searchMessages(username, trimmed)
            results.clear()
            results.addAll(page.messages)
            older = page.olderCursor
        } catch (e: SocialException) {
            error = e.message
        } finally {
            loading = false
        }
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Column(
            Modifier
                .fillMaxSize()
                .background(Theme.canvas)
                .statusBarsPadding()
                .navigationBarsPadding()
        ) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(
                    Modifier.size(40.dp).clip(CircleShape).background(Theme.surfaceSoft).clickable(onClick = onDismiss),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.Filled.Close, contentDescription = "Закрыть", tint = Theme.ink, modifier = Modifier.size(18.dp))
                }
                Text(
                    "Поиск в чате",
                    color = Theme.ink,
                    fontSize = 18.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.weight(1f).padding(horizontal = 12.dp)
                )
            }

            Row(
                Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 4.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(Theme.surfaceSoft)
                    .padding(horizontal = 12.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Icon(Icons.Filled.Search, contentDescription = null, tint = Theme.ink.copy(alpha = 0.5f), modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(8.dp))
                BasicTextField(
                    value = query,
                    onValueChange = { query = it.take(120) },
                    singleLine = true,
                    textStyle = TextStyle(fontFamily = Theme.fontFamily, color = Theme.ink, fontSize = 15.sp),
                    cursorBrush = SolidColor(Theme.accent),
                    modifier = Modifier.weight(1f),
                    decorationBox = { inner ->
                        if (query.isEmpty()) Text("Поиск сообщений", color = Theme.ink.copy(alpha = 0.45f), fontSize = 15.sp)
                        inner()
                    }
                )
            }

            LazyColumn(
                modifier = Modifier.weight(1f).fillMaxWidth(),
                contentPadding = PaddingValues(16.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                if (trimmed.isEmpty()) {
                    item {
                        Text(
                            "Введи слово или фразу — найду по всей переписке с @$username.",
                            color = Theme.ink.copy(alpha = 0.5f),
                            fontSize = 14.sp
                        )
                    }
                } else if (loading && results.isEmpty()) {
                    item {
                        Box(Modifier.fillMaxWidth().padding(28.dp), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator(color = Theme.ink, modifier = Modifier.size(24.dp))
                        }
                    }
                } else if (error != null && results.isEmpty()) {
                    item { Text(error.orEmpty(), color = Theme.warning, fontSize = 14.sp) }
                } else if (results.isEmpty()) {
                    item { Text("Ничего не нашлось", color = Theme.ink.copy(alpha = 0.5f), fontSize = 14.sp) }
                } else {
                    items(results, key = { it.id }) { message ->
                        val day = message.instant.atZone(ZoneId.systemDefault()).toLocalDate()
                        Column(
                            Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(14.dp))
                                .background(Theme.tone(0xFF161617))
                                .clickable {
                                    onSelect(message)
                                    onDismiss()
                                }
                                .padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(4.dp)
                        ) {
                            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    if (message.fromMe) "Ты" else "@$username",
                                    color = if (message.fromMe) Theme.accent else Theme.ink,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Bold,
                                    modifier = Modifier.weight(1f)
                                )
                                Text(RuDate.shortDayMonth(day), color = Theme.ink.copy(alpha = 0.45f), fontSize = 11.sp)
                            }
                            RawText(
                                message.text,
                                color = Theme.ink,
                                fontSize = 14.sp,
                                maxLines = 3,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                    older?.let { cursor ->
                        item(key = "more") {
                            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                                if (loadingMore) {
                                    CircularProgressIndicator(color = Theme.ink, modifier = Modifier.size(22.dp))
                                } else {
                                    TextButton(onClick = {
                                        loadingMore = true
                                        scope.launch {
                                            try {
                                                val page = SocialService.searchMessages(username, trimmed, before = cursor)
                                                val known = results.map { it.id }.toSet()
                                                results.addAll(page.messages.filterNot { it.id in known })
                                                older = page.olderCursor?.takeUnless { it == cursor }
                                            } catch (_: SocialException) {
                                            } finally {
                                                loadingMore = false
                                            }
                                        }
                                    }) { Text("Загрузить ещё", color = Theme.accent, fontWeight = FontWeight.Bold) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Медиа в переписке (Фото / Кружки / Голосовые)

@Composable
internal fun ChatMediaDialog(
    username: String,
    onJumpToMessage: (SocialMessage) -> Unit,
    onDismiss: () -> Unit
) {
    val scope = rememberCoroutineScope()
    var kind by remember { mutableStateOf(SocialService.ChatMediaKind.PHOTO) }
    val items = remember { mutableStateListOf<SocialMessage>() }
    var older by remember { mutableStateOf<String?>(null) }
    var loading by remember { mutableStateOf(true) }
    var loadingMore by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var viewingImage by remember { mutableStateOf<String?>(null) }

    DisposableEffect(Unit) {
        onDispose {
            VoicePlayer.stop()
            CirclePlayer.stop()
        }
    }

    LaunchedEffect(kind) {
        loading = true
        error = null
        items.clear()
        older = null
        try {
            val page = SocialService.chatMedia(username, kind)
            items.addAll(page.messages)
            older = page.olderCursor
        } catch (e: SocialException) {
            error = e.message
        } finally {
            loading = false
        }
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Column(
            Modifier
                .fillMaxSize()
                .background(Theme.canvas)
                .statusBarsPadding()
                .navigationBarsPadding()
        ) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(
                    Modifier.size(40.dp).clip(CircleShape).background(Theme.surfaceSoft).clickable(onClick = onDismiss),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.Filled.Close, contentDescription = "Закрыть", tint = Theme.ink, modifier = Modifier.size(18.dp))
                }
                Text(
                    "Медиа · @$username",
                    color = Theme.ink,
                    fontSize = 18.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f).padding(horizontal = 12.dp)
                )
            }

            Row(
                Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 6.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(Theme.tone(0xFF1A1A1D))
                    .padding(4.dp),
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                SocialService.ChatMediaKind.entries.forEach { tab ->
                    val selected = kind == tab
                    Box(
                        Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(9.dp))
                            .background(if (selected) Theme.ink else Color.Transparent)
                            .clickable { kind = tab }
                            .padding(vertical = 8.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            tab.title,
                            color = if (selected) Theme.canvas else Theme.ink.copy(alpha = 0.65f),
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Bold
                        )
                    }
                }
            }

            if (loading && items.isEmpty()) {
                Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = Theme.ink, modifier = Modifier.size(26.dp))
                }
            } else if (error != null && items.isEmpty()) {
                Box(Modifier.weight(1f).fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                    Text(error.orEmpty(), color = Theme.warning, fontSize = 14.sp)
                }
            } else if (items.isEmpty()) {
                Column(
                    Modifier.weight(1f).fillMaxWidth(),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center
                ) {
                    val icon = when (kind) {
                        SocialService.ChatMediaKind.PHOTO -> Icons.Filled.PhotoLibrary
                        SocialService.ChatMediaKind.CIRCLE -> Icons.Filled.Videocam
                        SocialService.ChatMediaKind.VOICE -> Icons.Filled.GraphicEq
                    }
                    Icon(icon, contentDescription = null, tint = Theme.ink.copy(alpha = 0.35f), modifier = Modifier.size(34.dp))
                    Spacer(Modifier.height(8.dp))
                    Text("Пока пусто", color = Theme.ink, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                }
            } else if (kind == SocialService.ChatMediaKind.PHOTO) {
                LazyVerticalGrid(
                    columns = GridCells.Fixed(3),
                    modifier = Modifier.weight(1f).fillMaxWidth(),
                    contentPadding = PaddingValues(12.dp),
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    items(items.filter { it.image != null }, key = { it.id }) { message ->
                        val imageId = message.image ?: return@items
                        RemoteImage(
                            imageId,
                            Modifier
                                .aspectRatio(1f)
                                .clip(RoundedCornerShape(8.dp))
                                .clickable { viewingImage = imageId }
                        )
                    }
                }
            } else {
                LazyColumn(
                    modifier = Modifier.weight(1f).fillMaxWidth(),
                    contentPadding = PaddingValues(16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    items(items, key = { it.id }) { message ->
                        val day = message.instant.atZone(ZoneId.systemDefault()).toLocalDate()
                        Column(
                            Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(18.dp))
                                .background(Theme.tone(0xFF161617))
                                .padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                            horizontalAlignment = if (kind == SocialService.ChatMediaKind.CIRCLE) Alignment.CenterHorizontally else Alignment.Start
                        ) {
                            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    if (message.fromMe) "Ты" else "@$username",
                                    color = if (message.fromMe) Theme.accent else Theme.ink,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Bold,
                                    modifier = Modifier.weight(1f)
                                )
                                Text(RuDate.shortDayMonth(day), color = Theme.ink.copy(alpha = 0.45f), fontSize = 12.sp)
                                Spacer(Modifier.width(8.dp))
                                Box(
                                    Modifier.size(30.dp).clip(CircleShape).clickable {
                                        onJumpToMessage(message)
                                        onDismiss()
                                    },
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(Icons.Filled.SubdirectoryArrowRight, contentDescription = "Перейти к сообщению", tint = Theme.ink.copy(alpha = 0.6f), modifier = Modifier.size(18.dp))
                                }
                            }
                            if (kind == SocialService.ChatMediaKind.CIRCLE) {
                                message.circle?.let { circle ->
                                    CircleMessageContent(circle = circle, fromMe = message.fromMe, heard = true)
                                }
                            } else {
                                message.voice?.let { voice ->
                                    VoiceMessageContent(voice = voice, fromMe = false, isLocal = false, heard = true)
                                }
                            }
                        }
                    }
                    older?.let { cursor ->
                        item(key = "more") {
                            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                                if (loadingMore) {
                                    CircularProgressIndicator(color = Theme.ink, modifier = Modifier.size(22.dp))
                                } else {
                                    TextButton(onClick = {
                                        loadingMore = true
                                        scope.launch {
                                            try {
                                                val page = SocialService.chatMedia(username, kind, before = cursor)
                                                val known = items.map { it.id }.toSet()
                                                items.addAll(page.messages.filterNot { it.id in known })
                                                older = page.olderCursor?.takeUnless { it == cursor }
                                            } catch (_: SocialException) {
                                            } finally {
                                                loadingMore = false
                                            }
                                        }
                                    }) { Text("Загрузить ещё", color = Theme.accent, fontWeight = FontWeight.Bold) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    viewingImage?.let { id -> ImageViewer(id) { viewingImage = null } }
}
