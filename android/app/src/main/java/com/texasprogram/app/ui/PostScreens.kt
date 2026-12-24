package com.texasprogram.app.ui

import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.material3.MaterialTheme
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.KeyboardCapitalization

import com.texasprogram.app.service.L
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.draw.drawBehind
import androidx.compose.animation.core.tween
import android.content.Intent
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Bookmark
import androidx.compose.material.icons.filled.BookmarkBorder
import androidx.compose.material.icons.filled.Edit
import coil.compose.AsyncImage
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animate
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculatePan
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.ChatBubbleOutline
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.EmojiEvents
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.Share
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.zIndex
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.model.SocialComment
import com.texasprogram.app.model.SocialFormat
import com.texasprogram.app.model.SocialChatWorkout
import com.texasprogram.app.model.SocialPost
import com.texasprogram.app.model.SocialWorkout
import com.texasprogram.app.service.RuPlural
import com.texasprogram.app.service.SocialException
import com.texasprogram.app.service.SocialService
import kotlinx.coroutines.launch

// MARK: - Пост в ленте

/// Пост как в REBRN: кто и когда, название, заметка, время, объём и плотность,
/// карусель «фото → тренировка» и под ней лайк с комментариями.
@Composable
fun PostCard(
    post: SocialPost,
    onOpen: () -> Unit,
    onOpenAuthor: () -> Unit,
    onChange: (SocialPost?) -> Unit,
    /// Упражнения с весами и под фото — в списке тренировок профиля.
    showsWorkout: Boolean = false
) {
    val scope = rememberCoroutineScope()
    var confirmDelete by remember { mutableStateOf(false) }
    var editing by remember { mutableStateOf(false) }
    var sharing by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }

    Column(Modifier.fillMaxWidth().padding(vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(9.dp)) {
        PostHeader(
            post,
            onOpenAuthor,
            onEdit = if (SocialService.me?.id == post.author.id) ({ editing = true }) else null,
            onDelete = { confirmDelete = true },
            showSendInMenu = false
        )
        Column(Modifier.fillMaxWidth().pressable(onClick = onOpen), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            PostTitleBlock(post)
            PostStatsRow(post)
        }
        // Фото — без сжатия при нажатии: оно дёргало карточку на каждом свайпе.
        PostMedia(post, onTap = onOpen)
        if (post.photos.isNotEmpty() && showsWorkout && post.workout.exercises.isNotEmpty()) {
            Box(Modifier.pressable(onClick = onOpen)) { WorkoutSummary(post.workout, limit = 3) }
        }
        PostActions(
            post, onComments = onOpen,
            onShare = if (SocialService.isSignedIn) ({ sharing = true }) else null,
            onChange = { onChange(it) }
        )
        error?.let { Text(it, color = Theme.warning, fontSize = 12.sp) }
    }

    if (sharing) {
        SendPostToFriend(post, onDismiss = { sharing = false })
    }

    if (editing) {
        PostEditDialog(post = post, onSaved = { onChange(it) }, onDismiss = { editing = false })
    }

    if (confirmDelete) {
        AlertDialog(
            modifier = Modifier.popIn(),
            onDismissRequest = { confirmDelete = false },
            containerColor = Theme.dialog,
            title = { Text(if (SocialService.me?.id == post.author.id) "Удалить тренировку из ленты?" else "Удалить пост @${post.author.username} из ленты?", color = Theme.textPrimary, fontWeight = FontWeight.Bold) },
            confirmButton = {
                TextButton(onClick = {
                    confirmDelete = false
                    scope.launch {
                        try {
                            SocialService.deletePost(post.id)
                            onChange(null)
                        } catch (e: SocialException) {
                            error = e.message
                        }
                    }
                }) { Text("Удалить", color = Theme.record) }
            },
            dismissButton = { TextButton(onClick = { confirmDelete = false }) { Text("Отмена", color = Theme.textSecondary) } }
        )
    }
}

@Composable
private fun PostHeader(
    post: SocialPost,
    onOpenAuthor: () -> Unit,
    onEdit: (() -> Unit)? = null,
    onDelete: (() -> Unit)?,
    showSendInMenu: Boolean = true
) {
    val context = LocalContext.current
    var menu by remember { mutableStateOf(false) }
    var sharing by remember { mutableStateOf(false) }
    val isMine = SocialService.me?.id == post.author.id
    val canDeletePost = SocialService.me?.let { it.id == post.author.id || it.canModeratePosts } == true
    Row(verticalAlignment = Alignment.CenterVertically) {
        Row(
            Modifier.weight(1f).pressable(onClick = onOpenAuthor),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box {
                Avatar(post.author.avatar, post.author.username, 46.dp)
                // Тренировались вместе — аватар напарника рядом.
                post.partner?.let { partner ->
                    Box(Modifier.align(Alignment.BottomEnd).offset(x = 6.dp, y = 4.dp).size(26.dp).clip(CircleShape).background(Theme.canvas).padding(2.dp)) {
                        Avatar(partner.avatar, partner.username, 22.dp)
                    }
                }
            }
            Spacer(Modifier.width(12.dp))
            Column {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(
                        post.partner?.let { "@${post.author.username} и @${it.username}" } ?: "@${post.author.username}",
                        color = Theme.ink,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.Bold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false)
                    )
                    LevelChip(post.author.level)
                }
                Text(
                    if (post.edited) "${SocialFormat.ago(post.instant)} · ${L("изм.")}" else SocialFormat.ago(post.instant),
                    color = Theme.ink.copy(alpha = 0.5f),
                    fontSize = 13.sp
                )
            }
        }
        Box {
            Box(
                Modifier.size(48.dp).pressable { menu = true }.clip(CircleShape),
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.Filled.MoreHoriz, contentDescription = "Действия с постом", tint = Theme.ink.copy(alpha = 0.55f))
            }
            DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                if (showSendInMenu && SocialService.isSignedIn) {
                    DropdownMenuItem(
                        text = { Text("Отправить другу") },
                        leadingIcon = { Icon(Icons.AutoMirrored.Filled.Send, contentDescription = null) },
                        onClick = {
                            menu = false
                            sharing = true
                        }
                    )
                }
                DropdownMenuItem(
                    text = { Text("Поделиться текстом") },
                    leadingIcon = { Icon(Icons.Filled.Share, contentDescription = null) },
                    onClick = {
                        menu = false
                        val intent = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT, shareText(post))
                        }
                        runCatching { context.startActivity(Intent.createChooser(intent, null)) }
                    }
                )
                if (isMine && onEdit != null) {
                    DropdownMenuItem(
                        text = { Text("Редактировать пост") },
                        leadingIcon = { Icon(Icons.Filled.Edit, contentDescription = null) },
                        onClick = {
                            menu = false
                            onEdit()
                        }
                    )
                }
                if (canDeletePost && onDelete != null) {
                    DropdownMenuItem(
                        text = { Text("Удалить пост", color = Theme.record) },
                        leadingIcon = { Icon(Icons.Filled.Delete, contentDescription = null, tint = Theme.record) },
                        onClick = {
                            menu = false
                            onDelete()
                        }
                    )
                }
            }
        }
    }
    if (sharing) {
        SendPostToFriend(post, onDismiss = { sharing = false })
    }

    if (editing) {
        PostEditDialog(post = post, onSaved = { onChange(it) }, onDismiss = { editing = false })
    }
}

@Composable
private fun SendPostToFriend(post: SocialPost, onDismiss: () -> Unit) {
    ChatTargetSheet("Отправить другу", onDismiss = onDismiss) { friend ->
        SocialService.send(SocialChatWorkout.from(post), friend.username)
    }
}

private fun shareText(post: SocialPost): String = buildString {
    appendLine("@${post.author.username} — ${post.title}")
    appendLine(L("Время ${SocialFormat.duration(post.durationSeconds)} · объём ${SocialFormat.grouped(post.volumeKg)} кг"))
    post.workout.exercises.forEach { exercise ->
        exercise.best?.let { appendLine("${L(exercise.name)}: ${exercise.sets.size} × ${L(it.text)}") }
    }
    append("STRAIN")
}

@Composable
fun PostTitleBlock(post: SocialPost) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(post.title, color = Theme.ink, fontSize = 22.sp, fontWeight = FontWeight.Black)
        if (post.description.isNotBlank()) {
            RawText(post.description, color = Theme.ink.copy(alpha = 0.6f), fontSize = 15.sp)
        }
    }
}

/// Промежутки сжимаются от 26 до 10 dp: на телефоне шириной 360 dp четыре
/// показателя с крупными числами иначе не влезали и последний обрезался.
@Composable
fun PostStatsRow(post: SocialPost) {
    Layout(content = {
        PostStat(SocialFormat.duration(post.durationSeconds), null, "Время")
        PostStat(SocialFormat.grouped(post.volumeKg), "кг", "Объём")
        if (post.density > 0) PostStat(SocialFormat.grouped(post.density), "кг/мин", "Плотность")
        post.effort?.let { PostStat("$it", "/10", "Усилие") }
    }) { measurables, constraints ->
        val minimumGap = 10.dp.roundToPx()
        val naturalWidths = measurables.map { it.maxIntrinsicWidth(Constraints.Infinity) }
        val naturalTotal = naturalWidths.sum()
        val gaps = (measurables.size - 1).coerceAtLeast(1)
        val width = if (constraints.hasBoundedWidth) constraints.maxWidth else naturalTotal + gaps * 26.dp.roundToPx()
        val wrap = constraints.hasBoundedWidth && naturalTotal + gaps * minimumGap > width
        val gap = if (wrap) 24.dp.roundToPx() else ((width - naturalTotal) / gaps).coerceIn(minimumGap, 26.dp.roundToPx())
        val cellWidth = ((width - gap) / 2).coerceAtLeast(1)
        val placeables = measurables.mapIndexed { index, child -> child.measure(Constraints(maxWidth = if (wrap) cellWidth else naturalWidths[index].coerceAtLeast(1))) }
        val rows = placeables.chunked(if (wrap) 2 else placeables.size.coerceAtLeast(1))
        val rowHeights = rows.map { row -> row.maxOfOrNull { it.height } ?: 0 }
        val rowGap = 12.dp.roundToPx()
        layout(width, rowHeights.sum() + rowGap * (rows.size - 1).coerceAtLeast(0)) {
            var y = 0
            rows.forEachIndexed { rowIndex, row ->
                var x = 0
                row.forEach { placeable ->
                    placeable.placeRelative(x, y)
                    x += (if (wrap) cellWidth else placeable.width) + gap
                }
                y += rowHeights[rowIndex] + rowGap
            }
        }
    }
}

@Composable
private fun PostStat(value: String, unit: String?, title: String) {
    Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(value, color = Theme.ink, fontSize = 18.sp, fontWeight = FontWeight.Black, maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis, style = TextStyle(fontFeatureSettings = "tnum"), modifier = Modifier.weight(1f, fill = false).alignByBaseline())
            if (unit != null) Text(unit, color = Theme.ink.copy(alpha = 0.5f), fontSize = 12.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, softWrap = false, modifier = Modifier.alignByBaseline())
        }
        Text(title, color = Theme.ink.copy(alpha = 0.5f), fontSize = 13.sp)
    }
}

/// Упражнения коротко: «Жим лёжа · 3 подхода · 80 кг × 5».
@Composable
fun WorkoutSummary(workout: SocialWorkout, limit: Int = Int.MAX_VALUE) {
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(20.dp))
            .background(Theme.tone(0xFF171717))
    ) {
        if (workout.exercises.isEmpty()) {
            Text("Без записанных подходов", color = Theme.ink.copy(alpha = 0.5f), fontSize = 14.sp, modifier = Modifier.padding(16.dp))
        }
        val shown = workout.exercises.take(limit)
        shown.forEachIndexed { index, exercise ->
            val tint = if (exercise.hasRecord) Theme.warning else Theme.accent
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(
                    Modifier.size(28.dp).clip(CircleShape).background(tint.copy(alpha = 0.14f)),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        if (exercise.hasRecord) Icons.Filled.EmojiEvents else Icons.Filled.FitnessCenter,
                        contentDescription = null,
                        tint = tint,
                        modifier = Modifier.size(15.dp)
                    )
                }
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(exercise.name, color = Theme.ink, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                        if (exercise.hasRecord) {
                            Text(
                                "PR",
                                color = Theme.canvas,
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Black,
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(Theme.warning)
                                    .padding(horizontal = 6.dp, vertical = 1.dp)
                            )
                        }
                    }
                    Text(
                        "${exercise.sets.size} ${RuPlural.word(exercise.sets.size, "подход", "подхода", "подходов")}",
                        color = Theme.ink.copy(alpha = 0.45f),
                        fontSize = 12.sp
                    )
                }
                exercise.best?.let { Text(it.text, color = Theme.ink, fontSize = 15.sp, fontWeight = FontWeight.Bold) }
            }
            if (index < shown.size - 1) {
                HorizontalDivider(color = Theme.ink.copy(alpha = 0.06f), modifier = Modifier.padding(start = 54.dp))
            }
        }
        if (workout.exercises.size > limit) {
            Text(
                "и ещё ${workout.exercises.size - limit}",
                color = Theme.ink.copy(alpha = 0.45f),
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.padding(start = 14.dp, end = 14.dp, bottom = 12.dp)
            )
        }
    }
}

@Composable
private fun PostActions(
    post: SocialPost, onComments: () -> Unit, onShare: (() -> Unit)? = null, onChange: (SocialPost) -> Unit
) {
    val scope = rememberCoroutineScope()
    val haptics = rememberHapticEngine()
    var busy by remember { mutableStateOf(false) }
    var saveBusy by remember { mutableStateOf(false) }
    val heart = remember { Animatable(1f) }
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(
            Modifier.defaultMinSize(minWidth = 48.dp, minHeight = 48.dp).pressable {
                if (!SocialService.isSignedIn || busy) return@pressable
                haptics.light()
                // Сразу показываем лайк, не дожидаясь сервера; ошибка вернёт как было.
                val optimistic = post.copy(liked = !post.liked, likes = maxOf(0, post.likes + if (post.liked) -1 else 1))
                if (optimistic.liked) {
                    scope.launch {
                        heart.snapTo(0.9f)
                        heart.animateTo(1f, spring(dampingRatio = 0.9f, stiffness = 520f))
                    }
                }
                onChange(optimistic)
                busy = true
                scope.launch {
                    try {
                        onChange(SocialService.setLiked(post.id, optimistic.liked))
                    } catch (e: SocialException) {
                        onChange(post)
                    } finally {
                        busy = false
                    }
                }
            },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally)
        ) {
            Icon(
                if (post.liked) Icons.Filled.Favorite else Icons.Filled.FavoriteBorder,
                contentDescription = if (post.liked) "Убрать лайк" else "Лайк",
                tint = if (post.liked) Theme.record else Theme.ink,
                modifier = Modifier.size(22.dp).graphicsLayer { scaleX = heart.value; scaleY = heart.value }
            )
            if (post.likes > 0) RollingNumber(post.likes, color = Theme.ink, fontSize = 16.sp)
        }
        Row(
            Modifier.defaultMinSize(minWidth = 48.dp, minHeight = 48.dp).pressable(onClick = onComments),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally)
        ) {
            Icon(Icons.Filled.ChatBubbleOutline, contentDescription = "Комментарии", tint = Theme.ink, modifier = Modifier.size(22.dp))
            if (post.comments > 0) RollingNumber(post.comments, color = Theme.ink, fontSize = 16.sp)
        }
        if (onShare != null) {
            Box(
                Modifier.size(48.dp).pressable(onClick = onShare),
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.AutoMirrored.Filled.Send, contentDescription = "Отправить другу",
                    tint = Theme.ink, modifier = Modifier.size(22.dp))
            }
        }
        Spacer(Modifier.weight(1f))
        if (SocialService.isSignedIn) {
            Box(
                Modifier.size(48.dp).pressable {
                    if (saveBusy) return@pressable
                    haptics.light()
                    val optimistic = post.copy(saved = !post.saved)
                    onChange(optimistic)
                    saveBusy = true
                    scope.launch {
                        try {
                            onChange(SocialService.setSaved(post.id, optimistic.saved))
                        } catch (_: SocialException) {
                            onChange(post)
                        } finally {
                            saveBusy = false
                        }
                    }
                },
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    if (post.saved) Icons.Filled.Bookmark else Icons.Filled.BookmarkBorder,
                    contentDescription = if (post.saved) "Убрать из сохранённого" else "Сохранить пост",
                    tint = if (post.saved) Theme.accent else Theme.ink,
                    modifier = Modifier.size(22.dp)
                )
            }
        }
    }
}

private sealed class PostEditPhotoSlot {
    data class Remote(val id: String) : PostEditPhotoSlot()
    data class Local(val uri: Uri) : PostEditPhotoSlot()
}

/// Редактирование своего опубликованного поста: название, описание, усилие и фото.
@Composable
private fun PostEditDialog(
    post: SocialPost,
    onSaved: (SocialPost) -> Unit,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var title by remember(post.id) { mutableStateOf(post.title) }
    var description by remember(post.id) { mutableStateOf(post.description) }
    var effort by remember(post.id) { mutableStateOf(post.effort) }
    val photos = remember(post.id) {
        mutableStateListOf<PostEditPhotoSlot>().apply {
            post.photos.forEach { add(PostEditPhotoSlot.Remote(it)) }
        }
    }
    var saving by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia(6)) { uris ->
        uris.forEach { uri ->
            if (photos.size < 6) photos.add(PostEditPhotoSlot.Local(uri))
        }
    }

    Dialog(
        onDismissRequest = { if (!saving) onDismiss() },
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Column(
            Modifier
                .fillMaxSize()
                .background(Theme.canvas)
                .statusBarsPadding()
                .navigationBarsPadding()
                .imePadding()
        ) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(
                    Modifier.size(40.dp).clip(CircleShape).background(Theme.surfaceSoft).clickable(enabled = !saving, onClick = onDismiss),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.Filled.Close, contentDescription = "Закрыть", tint = Theme.ink, modifier = Modifier.size(18.dp))
                }
                Text(
                    "Редактировать пост",
                    color = Theme.ink,
                    fontSize = 18.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.weight(1f).padding(horizontal = 12.dp)
                )
                if (saving) {
                    CircularProgressIndicator(color = Theme.accent, strokeWidth = 2.dp, modifier = Modifier.size(22.dp))
                } else {
                    TextButton(
                        enabled = title.trim().isNotEmpty(),
                        onClick = {
                            saving = true
                            error = null
                            val cleanTitle = title.trim().take(80).ifEmpty { "Тренировка" }
                            val cleanDesc = description.trim().take(1000)
                            scope.launch {
                                try {
                                    val finalPhotos = mutableListOf<String>()
                                    for (slot in photos.toList()) {
                                        when (slot) {
                                            is PostEditPhotoSlot.Remote -> finalPhotos.add(slot.id)
                                            is PostEditPhotoSlot.Local -> finalPhotos.add(SocialService.uploadImage(context, slot.uri))
                                        }
                                    }
                                    val updated = SocialService.editPost(post.id, cleanTitle, cleanDesc, effort, finalPhotos)
                                    onSaved(updated)
                                    onDismiss()
                                } catch (e: SocialException) {
                                    error = e.message
                                } catch (_: Exception) {
                                    error = "Не удалось сохранить изменения"
                                } finally {
                                    saving = false
                                }
                            }
                        }
                    ) {
                        Text("Сохранить", color = Theme.accent, fontWeight = FontWeight.Bold, fontSize = 15.sp)
                    }
                }
            }

            LazyColumn(
                modifier = Modifier.weight(1f).fillMaxWidth().padding(horizontal = 16.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                item(key = "fields") {
                    Column(
                        Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(Theme.tone(0xFF161617)).padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Text("НАЗВАНИЕ", color = Theme.ink.copy(alpha = 0.5f), fontSize = 11.sp, fontWeight = FontWeight.Bold)
                        BasicTextField(
                            value = title,
                            onValueChange = { title = it.take(80) },
                            singleLine = true,
                            textStyle = TextStyle(color = Theme.ink, fontSize = 16.sp, fontWeight = FontWeight.Bold),
                            cursorBrush = SolidColor(Theme.accent),
                            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Theme.surfaceSoft).padding(12.dp),
                            decorationBox = { inner ->
                                if (title.isEmpty()) Text("Название тренировки", color = Theme.ink.copy(alpha = 0.4f), fontSize = 16.sp)
                                inner()
                            }
                        )
                        Text("ОПИСАНИЕ", color = Theme.ink.copy(alpha = 0.5f), fontSize = 11.sp, fontWeight = FontWeight.Bold)
                        BasicTextField(
                            value = description,
                            onValueChange = { description = it.take(1000) },
                            textStyle = TextStyle(color = Theme.ink, fontSize = 15.sp),
                            cursorBrush = SolidColor(Theme.accent),
                            modifier = Modifier.fillMaxWidth().defaultMinSize(minHeight = 96.dp).clip(RoundedCornerShape(12.dp)).background(Theme.surfaceSoft).padding(12.dp),
                            decorationBox = { inner ->
                                if (description.isEmpty()) Text("Описание тренировки", color = Theme.ink.copy(alpha = 0.4f), fontSize = 15.sp)
                                inner()
                            }
                        )
                    }
                }

                item(key = "effort") {
                    Column(
                        Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(Theme.tone(0xFF161617)).padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Text("УСИЛИЕ (RPE)", color = Theme.ink.copy(alpha = 0.5f), fontSize = 11.sp, fontWeight = FontWeight.Bold)
                        Row(
                            Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Box(
                                Modifier
                                    .height(34.dp)
                                    .clip(CircleShape)
                                    .background(if (effort == null) Theme.ink else Theme.surfaceSoft)
                                    .clickable { effort = null }
                                    .padding(horizontal = 12.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                Text("Нет", color = if (effort == null) Theme.canvas else Theme.ink, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                            }
                            (1..10).forEach { level ->
                                val selected = effort == level
                                Box(
                                    Modifier
                                        .size(34.dp)
                                        .clip(CircleShape)
                                        .background(if (selected) Theme.accent else Theme.surfaceSoft)
                                        .clickable { effort = level },
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text("$level", color = if (selected) Theme.canvas else Theme.ink, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                                }
                            }
                        }
                    }
                }

                item(key = "photos") {
                    Column(
                        Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(Theme.tone(0xFF161617)).padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Text("ФОТО (${photos.size}/6)", color = Theme.ink.copy(alpha = 0.5f), fontSize = 11.sp, fontWeight = FontWeight.Bold)
                        Row(
                            Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            photos.forEachIndexed { index, slot ->
                                Box(Modifier.size(84.dp)) {
                                    when (slot) {
                                        is PostEditPhotoSlot.Remote -> RemoteImage(slot.id, Modifier.fillMaxSize().clip(RoundedCornerShape(12.dp)))
                                        is PostEditPhotoSlot.Local -> AsyncImage(
                                            model = slot.uri,
                                            contentDescription = null,
                                            contentScale = ContentScale.Crop,
                                            modifier = Modifier.fillMaxSize().clip(RoundedCornerShape(12.dp))
                                        )
                                    }
                                    Box(
                                        Modifier
                                            .align(Alignment.TopEnd)
                                            .padding(4.dp)
                                            .size(22.dp)
                                            .clip(CircleShape)
                                            .background(Color.Black.copy(alpha = 0.72f))
                                            .clickable { photos.removeAt(index) },
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(Icons.Filled.Close, contentDescription = "Убрать фото", tint = Color.White, modifier = Modifier.size(14.dp))
                                    }
                                }
                            }
                            if (photos.size < 6) {
                                Column(
                                    Modifier
                                        .size(84.dp)
                                        .clip(RoundedCornerShape(12.dp))
                                        .background(Theme.surfaceSoft)
                                        .clickable {
                                            picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                                        },
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Center
                                ) {
                                    Icon(Icons.Filled.Add, contentDescription = "Добавить фото", tint = Theme.accent, modifier = Modifier.size(22.dp))
                                    Text("Фото", color = Theme.accent, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                }
                            }
                        }
                    }
                }

                error?.let { msg ->
                    item(key = "err") {
                        Text(msg, color = Theme.warning, fontSize = 13.sp)
                    }
                }
            }
        }
    }
}

// MARK: - Пост целиком

@Composable
fun SocialTopBar(title: String, onBack: () -> Unit, trailing: @Composable (() -> Unit)? = null) {
    Row(
        Modifier.fillMaxWidth().padding(vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            Modifier.size(40.dp).pressable(onClick = onBack).clip(CircleShape).background(Theme.ink.copy(alpha = 0.1f)),
            contentAlignment = Alignment.Center
        ) {
            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Назад", tint = Theme.ink, modifier = Modifier.size(20.dp))
        }
        Text(
            title,
            color = Theme.ink,
            fontSize = 17.sp,
            fontWeight = FontWeight.Bold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f).padding(horizontal = 12.dp)
        )
        trailing?.invoke()
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PostDetailScreen(
    initial: SocialPost,
    contentPadding: PaddingValues,
    navigator: SocialNavigator,
    onChange: (SocialPost?) -> Unit
) {
    val scope = rememberCoroutineScope()
    var post by remember(initial.id) { mutableStateOf(initial) }
    val comments = remember(initial.id) { mutableStateListOf<SocialComment>().apply { SocialService.commentCache[initial.id]?.let { addAll(it) } } }
    val removedCommentIDs = remember(initial.id) { mutableSetOf<String>() }
    var deletingIds by remember(initial.id) { mutableStateOf(emptySet<String>()) }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    var draft by rememberSaveable(initial.id) { mutableStateOf("") }
    var sending by remember { mutableStateOf(false) }
    var composerError by remember { mutableStateOf<String?>(null) }
    val commentFocus = remember { FocusRequester() }
    val listState = rememberLazyListState()
    val keyboard = LocalSoftwareKeyboardController.current
    var confirmDelete by remember { mutableStateOf(false) }
    var editing by remember { mutableStateOf(false) }
    var showingSets by remember { mutableStateOf(false) }
    /// На какой комментарий отвечаем; `null` — обычный комментарий к посту.
    var replyingTo by remember { mutableStateOf<SocialComment?>(null) }
    val me = SocialService.me
    // Карусель фото собирается кадром позже: первый кадр въезда экрана —
    // самый тяжёлый, и делить его с фото и слайдом тренировки незачем.
    // Подложка того же размера стоит сразу, поэтому ничего не прыгает.
    var mediaReady by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        withFrameNanos { }
        mediaReady = true
    }

    fun update(value: SocialPost) {
        post = value
        SocialService.updateCachedPost(value.id, value)
        onChange(value)
    }

    LaunchedEffect(initial.id) {
        loading = true
        val initialIDs = comments.map { it.id }.toSet()
        try {
            val loaded = SocialService.comments(initial.id)
            val removed = (initialIDs - comments.map { it.id }.toSet()) + removedCommentIDs
            val loadedIDs = loaded.map { it.id }.toSet()
            val added = comments.filter { it.id !in initialIDs && it.id !in loadedIDs }
            comments.clear()
            comments.addAll(loaded.filterNot { it.id in removed || it.replyTo?.let { parent -> parent in removed } == true } + added)
            SocialService.commentCache[initial.id] = comments.toList()
            if (loaded.size < 500 && post.comments != comments.size) update(post.copy(comments = comments.size))
            error = null
        } catch (e: SocialException) {
            error = e.message
        } finally {
            loading = false
        }
    }

    Column(Modifier.fillMaxSize().background(Theme.canvas)
        .padding(top = contentPadding.calculateTopPadding())
        .navigationBarsPadding().imePadding()) {
        LazyColumn(
            modifier = Modifier.weight(1f).fillMaxWidth(),
            state = listState,
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            item { SocialTopBar(post.title, onBack = { navigator.pop() }) }
            item {
                PostHeader(
                    post,
                    onOpenAuthor = { navigator.push(SocialRoute.User(post.author.username)) },
                    onEdit = if (me?.id == post.author.id) ({ editing = true }) else null,
                    onDelete = { confirmDelete = true }
                )
            }
            item { PostTitleBlock(post) }
            item { PostStatsRow(post) }
            // Тренировка — последним слайдом, как в REBRN; все подходы — по нажатию.
            item {
                if (mediaReady || post.photos.isEmpty()) {
                    PostMedia(post, onTap = { showingSets = true })
                } else {
                    Box(Modifier.fillMaxWidth().aspectRatio(4f / 5f).clip(RoundedCornerShape(22.dp)).background(Theme.tone(0xFF1F1F22)))
                }
            }
            item {
                PostActions(post, onComments = {
                    if (SocialService.isSignedIn) {
                        replyingTo = null
                        composerError = null
                        commentFocus.requestFocus()
                    }
                }, onChange = { update(post.copy(liked = it.liked, likes = it.likes, saved = it.saved)) })
            }
            // Чужую тренировку можно взять себе: её саму или программу автора.
            if (me?.id != post.author.id && post.workout.exercises.isNotEmpty()) {
                item(key = "copy") {
                    CopyProgramButton(
                        days = emptyList(),
                        author = post.author.username,
                        navigator = navigator,
                        workout = post.title to post.workout,
                        loadsAuthorProgram = true
                    )
                }
            }
            item {
                SectionCaption(if (comments.isEmpty()) "КОММЕНТАРИИ" else "КОММЕНТАРИИ · ${comments.size}", Modifier.padding(top = 6.dp))
            }
            if (loading && comments.isEmpty()) {
                item { Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = Theme.ink, modifier = Modifier.size(24.dp)) } }
            } else if (comments.isEmpty()) {
                item { Text("Пока тихо. Напиши первым — поддержи или спроси про технику.", color = Theme.ink.copy(alpha = 0.5f), fontSize = 14.sp) }
            }
            val ordered = SocialComment.threads(comments).flatMap { listOf(it.root) + it.replies }
            items(ordered, key = { it.id }) { comment ->
                CommentRow(
                    comment,
                    modifier = Modifier.animateItem(fadeInSpec = tween(220), placementSpec = Motion.snappy(), fadeOutSpec = tween(160)),
                    canDelete = me != null && (comment.author.id == me.id || post.author.id == me.id),
                    canReply = SocialService.isSignedIn,
                    onOpenAuthor = { navigator.push(SocialRoute.User(comment.author.username)) },
                    onReply = {
                        replyingTo = comment
                        composerError = null
                        commentFocus.requestFocus()
                    },
                    onDelete = {
                        if (comment.id in deletingIds) return@CommentRow
                        deletingIds = deletingIds + comment.id
                        scope.launch {
                            try {
                                SocialService.deleteComment(comment.id)
                                // С корнем ветки на сервере уходят и ответы на него.
                                removedCommentIDs.add(comment.id)
                                removedCommentIDs.addAll(comments.filter { it.id == comment.id || it.replyTo == comment.id }.map { it.id })
                                if (replyingTo?.id in removedCommentIDs) replyingTo = null
                                val removed = comments.count { it.id == comment.id || it.replyTo == comment.id }
                                comments.removeAll { it.id == comment.id || it.replyTo == comment.id }
                                SocialService.commentCache[initial.id] = comments.toList()
                                update(post.copy(comments = maxOf(0, post.comments - removed)))
                            } catch (e: SocialException) {
                                error = e.message
                            } finally {
                                deletingIds = deletingIds - comment.id
                            }
                        }
                    }
                )
            }
            error?.let { message -> item { Text(message, color = Theme.warning, fontSize = 12.sp) } }
            if (!SocialService.isSignedIn) {
                item { Text("Создай профиль, чтобы комментировать", color = Theme.ink.copy(alpha = 0.5f), fontSize = 14.sp) }
            }
        }
        if (SocialService.isSignedIn) {
            CommentInput(
                text = draft, onTextChange = { draft = it }, focus = commentFocus,
                replyingTo = replyingTo, onCancelReply = { replyingTo = null },
                sending = sending, error = composerError,
                onSend = {
                    if (!sending && draft.isNotBlank()) {
                        val submitted = draft
                        val replyID = replyingTo?.id
                        sending = true
                        composerError = null
                        scope.launch {
                            try {
                                val comment = SocialService.addComment(post.id, submitted.trim(), replyID)
                                if (comment.id in removedCommentIDs || comment.replyTo in removedCommentIDs) return@launch
                                val existing = comments.indexOfFirst { it.id == comment.id }
                                if (existing >= 0) comments[existing] = comment else comments.add(comment)
                                SocialService.commentCache[initial.id] = comments.toList()
                                if (existing < 0) update(post.copy(comments = post.comments + 1))
                                if (draft == submitted && replyingTo?.id == replyID) {
                                    draft = ""
                                    replyingTo = null
                                    keyboard?.hide()
                                }
                                withFrameNanos { }
                                val last = listState.layoutInfo.totalItemsCount - 1
                                if (last >= 0) listState.animateScrollToItem(last)
                            } catch (e: SocialException) {
                                composerError = e.message
                            } finally { sending = false }
                        }
                    }
                }
            )
        }
    }

    if (confirmDelete) {
        AlertDialog(
            modifier = Modifier.popIn(),
            onDismissRequest = { confirmDelete = false },
            containerColor = Theme.dialog,
            title = { Text(if (SocialService.me?.id == post.author.id) "Удалить тренировку из ленты?" else "Удалить пост @${post.author.username} из ленты?", color = Theme.textPrimary, fontWeight = FontWeight.Bold) },
            confirmButton = {
                TextButton(onClick = {
                    confirmDelete = false
                    scope.launch {
                        try {
                            SocialService.deletePost(post.id)
                            onChange(null)
                            navigator.pop()
                        } catch (e: SocialException) {
                            error = e.message
                        }
                    }
                }) { Text("Удалить", color = Theme.record) }
            },
            dismissButton = { TextButton(onClick = { confirmDelete = false }) { Text("Отмена", color = Theme.textSecondary) } }
        )
    }

    if (editing) {
        PostEditDialog(post = post, onSaved = { update(it) }, onDismiss = { editing = false })
    }

    if (showingSets) {
        ModalBottomSheet(
            onDismissRequest = { showingSets = false },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = Theme.tone(0xFF121212)
        ) {
            LazyColumn(
                Modifier.fillMaxWidth().navigationBarsPadding(),
                contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 24.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                item { Text(post.title, color = Theme.ink, fontSize = 20.sp, fontWeight = FontWeight.Black) }
                item { SectionCaption(post.workout.program?.let { "ТРЕНИРОВКА · ${it.uppercase()}" } ?: "ТРЕНИРОВКА") }
                items(post.workout.exercises.size) { index -> WorkoutSetsCard(post.workout.exercises[index]) }
            }
        }
    }


}

@Composable
private fun CommentRow(
    comment: SocialComment,
    canDelete: Boolean,
    canReply: Boolean,
    onOpenAuthor: () -> Unit,
    onReply: () -> Unit,
    onDelete: () -> Unit,
    modifier: Modifier = Modifier
) {
    var menu by remember { mutableStateOf(false) }
    // Ответы — со сдвигом под своим комментарием, как в Instagram.
    Row(modifier.padding(start = if (comment.isReply) 44.dp else 0.dp), verticalAlignment = Alignment.Top) {
        Box(Modifier.pressable(onClick = onOpenAuthor)) { Avatar(comment.author.avatar, comment.author.username, if (comment.isReply) 28.dp else 34.dp) }
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("@${comment.author.username}", color = Theme.ink, fontSize = 14.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                Text(SocialFormat.ago(comment.instant), color = Theme.ink.copy(alpha = 0.4f), fontSize = 12.sp, maxLines = 1, softWrap = false)
            }
            Text(
                buildAnnotatedString {
                    comment.replyToUsername?.let { withStyle(SpanStyle(color = Theme.accent)) { append("@$it ") } }
                    append(comment.text)
                },
                color = Theme.ink.copy(alpha = 0.88f),
                fontSize = 15.sp
            )
            if (canReply) {
                Text(
                    "Ответить",
                    color = Theme.ink.copy(alpha = 0.5f),
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.padding(top = 2.dp).pressable(onClick = onReply)
                )
            }
        }
        if (canDelete) {
            Box {
                Box(Modifier.size(30.dp).pressable { menu = true }, contentAlignment = Alignment.Center) {
                    Icon(Icons.Filled.MoreHoriz, contentDescription = "Действия с комментарием", tint = Theme.ink.copy(alpha = 0.4f), modifier = Modifier.size(18.dp))
                }
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    DropdownMenuItem(
                        text = { Text("Удалить комментарий", color = Theme.record) },
                        onClick = {
                            menu = false
                            onDelete()
                        }
                    )
                }
            }
        }
    }
}

/// Лист с полем комментария: перекрывает панель вкладок, а клавиатура
/// поднимает его целиком.
// MARK: - Фото и тренировка

/// Карусель поста: сначала фото, последним слайдом — сама тренировка.
/// Карусель фото → тренировка внутри поста с зумом щипком и открытием на весь экран.
/// Без фото — только тренировка.
@Composable
fun PostMedia(post: SocialPost, modifier: Modifier = Modifier, onTap: () -> Unit = {}) {
    val hasWorkout = post.workout.exercises.isNotEmpty()
    if (post.photos.isEmpty()) {
        Box(modifier.fillMaxWidth().clickable(onClick = onTap).padding(vertical = 6.dp)) { PostWorkoutSlide(post.workout) }
        return
    }
    val count = post.photos.size + if (hasWorkout) 1 else 0
    val pager = androidx.compose.foundation.pager.rememberPagerState { count }
    val scope = rememberCoroutineScope()
    var pinchScale by remember { mutableFloatStateOf(1f) }
    var pinchPan by remember { mutableStateOf(Offset.Zero) }
    var pinchJob by remember { mutableStateOf<kotlinx.coroutines.Job?>(null) }
    var viewerPage by remember { mutableStateOf<Int?>(null) }

    Box(
        modifier
            .fillMaxWidth()
            .aspectRatio(4f / 5f)
            .clip(RoundedCornerShape(22.dp))
            .zIndex(if (pinchScale > 1.01f) 20f else 0f)
    ) {
        androidx.compose.foundation.pager.HorizontalPager(
            state = pager,
            userScrollEnabled = pinchScale <= 1.01f,
            modifier = Modifier.fillMaxSize()
        ) { page ->
            if (page < post.photos.size) {
                SaveableSocialPhoto(post.photos[page], Modifier.fillMaxSize(), { viewerPage = page }) {
                    RemoteImage(
                        post.photos[page],
                        Modifier
                            .fillMaxSize()
                            .pointerInput(page) {
                                awaitEachGesture {
                                    awaitFirstDown(requireUnconsumed = false)
                                    pinchJob?.cancel()
                                    var pinching = false
                                    do {
                                        val event = awaitPointerEvent()
                                        if (event.changes.count { it.pressed } >= 2 || pinching) {
                                            pinching = true
                                            val zoom = event.calculateZoom()
                                            val delta = event.calculatePan()
                                            pinchScale = (pinchScale * zoom).coerceIn(1f, 3.5f)
                                            if (pinchScale > 1.01f) {
                                                val maxX = size.width * (pinchScale - 1f) / 2f
                                                val maxY = size.height * (pinchScale - 1f) / 2f
                                                pinchPan = Offset(
                                                    (pinchPan.x + delta.x).coerceIn(-maxX, maxX),
                                                    (pinchPan.y + delta.y).coerceIn(-maxY, maxY)
                                                )
                                            } else {
                                                pinchPan = Offset.Zero
                                            }
                                            event.changes.forEach { if (it.positionChanged()) it.consume() }
                                        }
                                    } while (event.changes.any { it.pressed })
                                    if (pinchScale != 1f || pinchPan != Offset.Zero) {
                                        val fromScale = pinchScale
                                        val fromPan = pinchPan
                                        pinchJob = scope.launch {
                                            animate(1f, 0f, animationSpec = spring(stiffness = Spring.StiffnessMedium)) { v, _ ->
                                                pinchScale = 1f + (fromScale - 1f) * v
                                                pinchPan = fromPan * v
                                            }
                                            pinchScale = 1f
                                            pinchPan = Offset.Zero
                                        }
                                    }
                                }
                            }
                            .graphicsLayer {
                                if (pager.currentPage == page && pinchScale > 1.001f) {
                                    scaleX = pinchScale
                                    scaleY = pinchScale
                                    translationX = pinchPan.x
                                    translationY = pinchPan.y
                                }
                            }
                    )
                }
            } else {
                Box(Modifier.fillMaxSize().clickable(onClick = onTap).background(Theme.canvas).padding(start = 4.dp, end = 4.dp, top = 8.dp, bottom = 34.dp)) {
                    PostWorkoutSlide(post.workout)
                }
            }
        }
        if (count > 1) PageDots(pager, count, Modifier.align(Alignment.BottomCenter).padding(bottom = 12.dp))
    }

    viewerPage?.let { initial ->
        PostPhotoViewer(photos = post.photos, initialPage = initial, onClose = { viewerPage = null })
    }
}

/// Полноэкранный просмотр фото поста с зумом щипком, двойным тапом и свайпом закрытия.
@Composable
private fun PostPhotoViewer(photos: List<String>, initialPage: Int, onClose: () -> Unit) {
    Dialog(
        onDismissRequest = onClose,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        val scope = rememberCoroutineScope()
        val haptics = rememberHapticEngine()
        val touchSlop = LocalViewConfiguration.current.touchSlop
        val pager = androidx.compose.foundation.pager.rememberPagerState(
            initialPage = initialPage.coerceIn(0, (photos.size - 1).coerceAtLeast(0))
        ) { photos.size }
        val appear = remember { Animatable(0f) }
        var scale by remember { mutableFloatStateOf(1f) }
        var pan by remember { mutableStateOf(Offset.Zero) }
        var pull by remember { mutableStateOf(Offset.Zero) }
        var closing by remember { mutableStateOf(false) }
        var animJob by remember { mutableStateOf<kotlinx.coroutines.Job?>(null) }

        fun close() {
            if (closing) return
            closing = true
            animJob?.cancel()
            scope.launch {
                appear.animateTo(0f, tween(180, easing = FastOutLinearInEasing))
                onClose()
            }
        }

        LaunchedEffect(Unit) { appear.animateTo(1f, spring(dampingRatio = 0.86f, stiffness = Spring.StiffnessMediumLow)) }
        LaunchedEffect(pager.currentPage) {
            animJob?.cancel()
            scale = 1f
            pan = Offset.Zero
            pull = Offset.Zero
        }

        BoxWithConstraints(Modifier.fillMaxSize()) {
            val widthPx = constraints.maxWidth.toFloat()
            val heightPx = constraints.maxHeight.toFloat()
            val pullProgress = if (heightPx > 0f) (kotlin.math.abs(pull.y) / (heightPx * 0.4f)).coerceIn(0f, 1f) else 0f

            fun clamp(offset: Offset, zoom: Float): Offset {
                val maxX = (widthPx * (zoom - 1f) / 2f).coerceAtLeast(0f)
                val maxY = (heightPx * (zoom - 1f) / 2f).coerceAtLeast(0f)
                return Offset(offset.x.coerceIn(-maxX, maxX), offset.y.coerceIn(-maxY, maxY))
            }

            Box(
                Modifier
                    .fillMaxSize()
                    .graphicsLayer { alpha = appear.value.coerceIn(0f, 1f) * (1f - pullProgress * 0.75f) }
                    .background(Color.Black)
            )

            androidx.compose.foundation.pager.HorizontalPager(
                state = pager,
                userScrollEnabled = scale <= 1.01f,
                modifier = Modifier.fillMaxSize()
            ) { page ->
                SaveableSocialPhoto(
                    photos[page],
                    Modifier.fillMaxSize(),
                    onTap = {},
                    onDoubleTap = {
                        if (closing) return@SaveableSocialPhoto
                        haptics.light()
                        val target = if (scale > 1.01f) 1f else 2.5f
                        val fromScale = scale
                        val fromPan = pan
                        pull = Offset.Zero
                        animJob?.cancel()
                        animJob = scope.launch {
                            animate(0f, 1f, animationSpec = spring(stiffness = Spring.StiffnessMediumLow)) { v, _ ->
                                scale = fromScale + (target - fromScale) * v
                                pan = fromPan * (1f - v)
                            }
                        }
                    }
                ) {
                    Box(
                        Modifier
                            .fillMaxSize()
                            .pointerInput(page, widthPx, heightPx) {
                                awaitEachGesture {
                                    awaitFirstDown(requireUnconsumed = false)
                                    animJob?.cancel()
                                    var totalPan = Offset.Zero
                                    var pinched = false
                                    // 0 = undecided, 1 = vertical dismiss, -1 = horizontal pager
                                    var lockAxis = 0
                                    do {
                                        val event = awaitPointerEvent()
                                        if (closing) break
                                        val zoom = event.calculateZoom()
                                        val delta = event.calculatePan()
                                        val fingers = event.changes.count { it.pressed }
                                        totalPan += delta
                                        if (fingers > 1 || zoom != 1f) {
                                            pinched = true
                                            lockAxis = 0
                                            pull = Offset.Zero
                                            scale = (scale * zoom).coerceIn(1f, 4f)
                                            pan = clamp(pan + delta, scale)
                                            event.changes.forEach { if (it.positionChanged()) it.consume() }
                                        } else if (totalPan.getDistance() > touchSlop) {
                                            if (scale > 1.01f) {
                                                pan = clamp(pan + delta, scale)
                                                event.changes.forEach { if (it.positionChanged()) it.consume() }
                                            } else if (!pinched) {
                                                if (lockAxis == 0) {
                                                    lockAxis = if (kotlin.math.abs(totalPan.y) > kotlin.math.abs(totalPan.x)) 1 else -1
                                                }
                                                if (lockAxis == 1) {
                                                    pull += delta
                                                    event.changes.forEach { if (it.positionChanged()) it.consume() }
                                                }
                                            }
                                        }
                                    } while (event.changes.any { it.pressed })

                                    if (closing) return@awaitEachGesture
                                    if (scale <= 1.01f) {
                                        scale = 1f
                                        pan = Offset.Zero
                                    }
                                    if (pull != Offset.Zero) {
                                        if (kotlin.math.abs(pull.y) > 120.dp.toPx()) close()
                                        else {
                                            val from = pull
                                            animJob = scope.launch {
                                                animate(1f, 0f, animationSpec = spring(stiffness = Spring.StiffnessMediumLow)) { v, _ ->
                                                    pull = from * v
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            .graphicsLayer {
                                if (pager.currentPage == page) {
                                    val grow = 0.85f + 0.15f * appear.value
                                    val z = grow * scale * (1f - pullProgress * 0.16f)
                                    scaleX = z
                                    scaleY = z
                                    translationX = pan.x
                                    translationY = pan.y + pull.y
                                }
                                alpha = appear.value.coerceIn(0f, 1f)
                            }
                    ) {
                        coil.compose.AsyncImage(
                            model = SocialService.imageUrl(photos[page]),
                            contentDescription = null,
                            contentScale = ContentScale.Fit,
                            modifier = Modifier.fillMaxSize()
                        )
                    }
                }
            }

            Row(
                Modifier
                    .fillMaxWidth()
                    .statusBarsPadding()
                    .padding(horizontal = 16.dp, vertical = 12.dp)
                    .graphicsLayer { alpha = appear.value.coerceIn(0f, 1f) * (1f - (pullProgress * 3f).coerceAtMost(1f)) },
                verticalAlignment = Alignment.CenterVertically
            ) {
                if (photos.size > 1) {
                    Box(
                        Modifier
                            .background(Color.White.copy(alpha = 0.14f), CircleShape)
                            .padding(horizontal = 12.dp, vertical = 6.dp)
                    ) {
                        Text("${pager.currentPage + 1} / ${photos.size}", color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.Bold)
                    }
                }
                Spacer(Modifier.weight(1f))
                Box(
                    Modifier
                        .size(40.dp)
                        .pressable { close() }
                        .chatGlass(CircleShape),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.Filled.Close, contentDescription = "Закрыть", tint = Color.White, modifier = Modifier.size(18.dp))
                }
            }
        }
    }
}

/// Точки страниц: активная вытягивается в капсулу и едет за пальцем прямо
/// во время свайпа. Положение читается только в отрисовке — карточка поста
/// при листании не перекомпонуется.
@Composable
internal fun PageDots(pager: androidx.compose.foundation.pager.PagerState, count: Int, modifier: Modifier) {
    val dot = 7.dp
    val gap = 6.dp
    val stretch = 9.dp
    Spacer(
        modifier
            .size(width = dot * count + gap * (count - 1) + stretch, height = dot)
            .drawBehind {
                val d = dot.toPx()
                val g = gap.toPx()
                val extra = stretch.toPx()
                val position = (pager.currentPage + pager.currentPageOffsetFraction).coerceIn(0f, (count - 1).toFloat())
                var x = 0f
                for (index in 0 until count) {
                    val near = (1f - kotlin.math.abs(position - index)).coerceIn(0f, 1f)
                    val width = d + extra * near
                    drawRoundRect(
                        Theme.ink.copy(alpha = 0.45f + 0.55f * near),
                        topLeft = Offset(x, 0f),
                        size = Size(width, d),
                        cornerRadius = CornerRadius(d / 2)
                    )
                    x += width + g
                }
            }
    )
}

/// Слайд тренировки как в REBRN: картинка упражнения, название и подходы.
@Composable
fun PostWorkoutSlide(workout: SocialWorkout, limit: Int = 4) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        if (workout.exercises.isEmpty()) {
            Text("Без записанных подходов", color = Theme.ink.copy(alpha = 0.5f), fontSize = 14.sp)
        }
        workout.exercises.take(limit).forEach { exercise ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                ExerciseThumb(exercise.name, 54.dp)
                Spacer(Modifier.width(14.dp))
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            exercise.name,
                            color = Theme.ink,
                            fontSize = 16.sp,
                            fontWeight = FontWeight.Bold,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f, fill = false)
                        )
                        if (exercise.hasRecord) {
                            Spacer(Modifier.width(6.dp))
                            Icon(Icons.Filled.EmojiEvents, contentDescription = "Рекорд", tint = Theme.warning, modifier = Modifier.size(14.dp))
                        }
                    }
                    // «4 подхода · 80 кг × 5» — лучший подход виден сразу.
                    val sets = "${exercise.sets.size} ${RuPlural.word(exercise.sets.size, "подход", "подхода", "подходов")}"
                    Text(
                        exercise.best?.let { "$sets · ${it.text}" } ?: sets,
                        color = Theme.ink.copy(alpha = 0.5f),
                        fontSize = 14.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
        }
        if (workout.exercises.size > limit) {
            val rest = workout.exercises.size - limit
            Text(
                "ещё $rest ${RuPlural.word(rest, "упражнение", "упражнения", "упражнений")}",
                color = Theme.ink.copy(alpha = 0.5f),
                fontSize = 15.sp,
                fontWeight = FontWeight.Bold,
                textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                modifier = Modifier.fillMaxWidth().padding(top = 4.dp)
            )
        }
    }
}

/// Все подходы упражнения — в листе, который открывается по нажатию на слайд.
@Composable
internal fun WorkoutSetsCard(exercise: SocialWorkout.Exercise) {
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(Theme.tone(0xFF171717))
            .padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            ExerciseThumb(exercise.name, 40.dp)
            Spacer(Modifier.width(12.dp))
            Text(exercise.name, color = Theme.ink, fontSize = 16.sp, fontWeight = FontWeight.Bold)
        }
        exercise.sets.forEachIndexed { setIndex, set ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("${setIndex + 1}", color = Theme.ink.copy(alpha = 0.4f), fontSize = 13.sp, fontWeight = FontWeight.Bold, modifier = Modifier.width(22.dp))
                Text(set.text, color = Theme.ink, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                if (set.record) {
                    Spacer(Modifier.width(8.dp))
                    Icon(Icons.Filled.EmojiEvents, contentDescription = null, tint = Theme.warning, modifier = Modifier.size(13.dp))
                    Text(" рекорд", color = Theme.warning, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun CommentInput(
    text: String, onTextChange: (String) -> Unit, focus: FocusRequester,
    replyingTo: SocialComment?, onCancelReply: () -> Unit,
    sending: Boolean, error: String?, onSend: () -> Unit
) {
    val inputStyle = MaterialTheme.typography.bodyLarge.copy(color = Theme.ink)
    val canSend = !sending && text.isNotBlank()
    Column(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(horizontal = 12.dp, vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            replyingTo?.let { reply ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f).padding(start = 8.dp)) {
                        Text("Ответ @${reply.author.username}", color = Theme.accent, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        RawText(reply.text, color = Theme.ink.copy(alpha = 0.6f), fontSize = 13.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    }
                    Box(Modifier.size(48.dp).pressable(onClick = onCancelReply), contentAlignment = Alignment.Center) {
                        Icon(Icons.Filled.Close, contentDescription = "Не отвечать, а написать к посту", tint = Theme.ink.copy(alpha = 0.6f), modifier = Modifier.size(18.dp))
                    }
                }
            }
            Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                BasicTextField(
                    value = text, onValueChange = { onTextChange(it.take(500)) },
                    textStyle = inputStyle, cursorBrush = SolidColor(Theme.accent), maxLines = 5,
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                    modifier = Modifier.weight(1f).defaultMinSize(minHeight = 48.dp).focusRequester(focus)
                        .clip(RoundedCornerShape(24.dp)).background(Theme.tone(0xFF222222)).padding(horizontal = 14.dp, vertical = 12.dp),
                    decorationBox = { inner ->
                        Box {
                            if (text.isEmpty()) Text(if (replyingTo == null) "Написать комментарий…" else "Твой ответ", style = inputStyle, color = Theme.ink.copy(alpha = 0.45f))
                            inner()
                        }
                    }
                )
                Box(Modifier.size(48.dp).clip(CircleShape).background(if (canSend || sending) Theme.ink else Theme.tone(0xFF303030))
                    .pressable(enabled = canSend, onClick = onSend), contentAlignment = Alignment.Center) {
                    if (sending) CircularProgressIndicator(color = Theme.canvas, strokeWidth = 2.dp, modifier = Modifier.size(20.dp))
                    else Icon(Icons.Filled.ArrowUpward, contentDescription = "Отправить", tint = if (canSend) Theme.canvas else Theme.ink.copy(alpha = 0.4f))
                }
            }
            error?.let { Text(it, color = Theme.warning, fontSize = 13.sp) }
        }
    }
}
