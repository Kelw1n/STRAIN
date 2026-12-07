package com.texasprogram.app.ui

import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.zIndex
import com.texasprogram.app.model.ShowcaseBadgePosition
import kotlin.math.roundToInt
import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Matrix
import android.view.TextureView
import android.widget.FrameLayout
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.TextButton
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalInspectionMode
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.media3.common.Player
import androidx.media3.common.VideoSize
import androidx.media3.exoplayer.ExoPlayer
import coil.compose.AsyncImage
import coil.decode.GifDecoder
import coil.decode.ImageDecoderDecoder
import coil.request.ImageRequest
import com.texasprogram.app.model.SocialBadge
import com.texasprogram.app.model.AchievementKind
import com.texasprogram.app.service.SocialService

fun showcaseColor(key: String): Color = when (key) {
    "violet" -> Color(0xFFB391FF)
    "blue" -> Color(0xFF5AB8FF)
    "mint" -> Color(0xFF4DD6AA)
    "gold" -> Color(0xFFF0C456)
    else -> Color(0xFFFF6B2B)
}

@Composable
fun ProfileMotionLayer(id: String?, modifier: Modifier = Modifier) {
    if (id == null || LocalInspectionMode.current || !LocalTabActive.current) return
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    var active by remember(lifecycle) { mutableStateOf(lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) }
    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, _ -> active = lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED) }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    if (!active || !ValueAnimator.areAnimatorsEnabled()) return
    val context = LocalContext.current
    val url = SocialService.profileMediaUrl(id)
    key(id) {
        if (id.startsWith("gif-")) {
            val request = remember(url, context) {
                ImageRequest.Builder(context).data(url).decoderFactory(
                    if (android.os.Build.VERSION.SDK_INT >= 28) ImageDecoderDecoder.Factory() else GifDecoder.Factory()
                ).build()
            }
            AsyncImage(request, contentDescription = null, contentScale = ContentScale.Crop, modifier = modifier)
        } else {
            val player = remember(url, context) {
                ExoPlayer.Builder(context).build().apply {
                    volume = 0f
                    repeatMode = Player.REPEAT_MODE_ONE
                    setMediaItem(androidx.media3.common.MediaItem.fromUri(url))
                    prepare()
                    playWhenReady = true
                }
            }
            DisposableEffect(player) { onDispose { player.release() } }
            AndroidView(factory = { ProfileVideoFrame(it, player) }, modifier = modifier,
                onReset = null, onRelease = { it.detach() })
        }
    }
}

private class ProfileVideoFrame(context: Context, private val player: ExoPlayer) : FrameLayout(context) {
    private val texture = TextureView(context)
    private var videoWidth = 1f
    private var videoHeight = 1f
    private val listener = object : Player.Listener {
        override fun onVideoSizeChanged(videoSize: VideoSize) {
            videoWidth = videoSize.width * videoSize.pixelWidthHeightRatio
            videoHeight = videoSize.height.toFloat()
            crop()
        }
    }
    init {
        clipChildren = true
        texture.isOpaque = false
        addView(texture, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        player.addListener(listener)
        player.setVideoTextureView(texture)
    }
    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) { super.onSizeChanged(w, h, oldw, oldh); crop() }
    private fun crop() {
        if (width <= 0 || height <= 0 || videoWidth <= 0 || videoHeight <= 0) return
        val source = videoWidth / videoHeight
        val target = width.toFloat() / height
        val sx = if (source > target) source / target else 1f
        val sy = if (source < target) target / source else 1f
        texture.setTransform(Matrix().apply { setScale(sx, sy, width / 2f, height / 2f) })
    }
    fun detach() { runCatching { player.removeListener(listener); player.clearVideoTextureView(texture) } }
}

private fun initialBadgePosition(index: Int) = when (index) {
    0 -> ShowcaseBadgePosition(-0.8, 0.06)
    1 -> ShowcaseBadgePosition(0.8, -0.40)
    else -> ShowcaseBadgePosition(0.85, 0.26)
}

private fun ShowcaseBadgePosition.constrained(width: Float, size: Float): ShowcaseBadgePosition {
    val edge = minOf(1.4, maxOf(0.73, width / (2 * size) - 0.29))
    var x = x.coerceIn(-edge, edge)
    var y = y.coerceIn(-0.85, 0.26)
    if (kotlin.math.hypot(x, y) < 0.72) {
        if (y < -0.12) y = -kotlin.math.sqrt(maxOf(0.0, 0.72 * 0.72 - x * x))
        else x = (if (x < 0) -1 else 1) * kotlin.math.sqrt(maxOf(0.0, 0.72 * 0.72 - y * y))
    }
    return ShowcaseBadgePosition(x, y)
}

private fun ShowcaseBadgePosition.settled(others: List<ShowcaseBadgePosition>, width: Float, size: Float): ShowcaseBadgePosition {
    val target = constrained(width, size)
    fun free(p: ShowcaseBadgePosition) = others.all { kotlin.math.hypot(p.x - it.x, p.y - it.y) >= 0.47 }
    if (free(target)) return target
    return listOf(0.78, 1.05, 1.3).flatMap { radius ->
        (0 until 72).map { i ->
            val angle = i * Math.PI / 36
            ShowcaseBadgePosition(kotlin.math.cos(angle) * radius, kotlin.math.sin(angle) * radius).constrained(width, size)
        }
    }.filter(::free).minByOrNull { kotlin.math.hypot(it.x - target.x, it.y - target.y) } ?: target
}

@Composable
fun ShowcaseAvatar(poster: String?, motion: String?, username: String, badges: List<SocialBadge>, accent: String,
                   size: androidx.compose.ui.unit.Dp = 118.dp, modifier: Modifier = Modifier,
                   positions: Map<String, ShowcaseBadgePosition> = emptyMap(),
                   onMove: ((String, ShowcaseBadgePosition) -> Unit)? = null, onAvatarTap: () -> Unit = {}, animateIdle: Boolean = true) {
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    var resumed by remember(lifecycle) { mutableStateOf(lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) }
    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, _ -> resumed = lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED) }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    val canFloat = animateIdle && LocalTabActive.current && resumed && ValueAnimator.areAnimatorsEnabled()
    BoxWithConstraints(modifier.fillMaxWidth().height(size + 82.dp)) {
        val width = maxWidth.value
        val layout = mutableMapOf<String, ShowcaseBadgePosition>()
        badges.take(3).forEachIndexed { index, badge ->
            layout[badge.id] = (positions[badge.id] ?: initialBadgePosition(index)).settled(layout.values.toList(), width, size.value)
        }
        SaveableSocialPhoto(poster, Modifier.align(Alignment.BottomCenter).size(size), onTap = onAvatarTap) {
            Box(Modifier.size(size).shadow(10.dp, CircleShape, ambientColor = showcaseColor(accent).copy(alpha = 0.25f), spotColor = showcaseColor(accent).copy(alpha = 0.25f))
                .clip(CircleShape).border(2.dp, showcaseColor(accent).copy(alpha = 0.8f), CircleShape)) {
                Avatar(poster, username, size, Modifier.border(4.dp, Theme.canvas, CircleShape))
                ProfileMotionLayer(motion, Modifier.fillMaxSize().clip(CircleShape))
                Box(Modifier.matchParentSize().border(4.dp, Theme.canvas, CircleShape))
            }
        }
        badges.take(3).forEachIndexed { index, badge ->
            key(badge.id) {
                val point = layout[badge.id] ?: initialBadgePosition(index)
                val others = badges.take(3).mapIndexedNotNull { i, other ->
                    if (other.id == badge.id) null else layout[other.id] ?: initialBadgePosition(i)
                }
                ShowcaseBadgeBubble(badge, point, others, width, size.value, onMove?.let { move -> { p: ShowcaseBadgePosition -> move(badge.id, p) } }, canFloat)
            }
        }
    }
}

@Composable
private fun ShowcaseBadgeBubble(badge: SocialBadge, point: ShowcaseBadgePosition, others: List<ShowcaseBadgePosition>,
                                width: Float, size: Float, onMove: ((ShowcaseBadgePosition) -> Unit)?, canFloat: Boolean) {
    val density = LocalDensity.current.density
    val haptics = LocalHapticFeedback.current
    var lifted by remember { mutableStateOf(false) }
    var delta by remember { mutableStateOf(Offset.Zero) }
    var origin by remember { mutableStateOf(point) }
    val seed = remember(badge.id) { badge.id.hashCode().toLong() and 0x7fffffffL }
    val shift = (seed % 1024).toFloat() / 1024 * (2 * Math.PI).toFloat()
    val floatCycle = if (canFloat) {
        val transition = rememberInfiniteTransition(label = "showcaseFloat")
        transition.animateFloat(0f, (2 * Math.PI).toFloat(),
            infiniteRepeatable(tween(6500 + (seed % 1800).toInt(), easing = LinearEasing), RepeatMode.Restart), label = "showcaseFloatPhase")
    } else null
    val floatBlend = animateFloatAsState(if (canFloat && !lifted) 1f else 0f,
        tween(220, easing = FastOutSlowInEasing), label = "showcaseFloatBlend")
    val latestPoint by rememberUpdatedState(point)
    val latestOthers by rememberUpdatedState(others)
    val latestMove by rememberUpdatedState(onMove)
    val scale by animateFloatAsState(if (lifted && ValueAnimator.areAnimatorsEnabled()) 1.14f else 1f,
        spring(dampingRatio = 0.72f, stiffness = 550f), label = "showcaseBubbleLift")
    val displayed = if (lifted) ShowcaseBadgePosition(origin.x + delta.x / (size * density), origin.y + delta.y / (size * density)).constrained(width, size) else point
    val bubble = 52 * size / 118
    val dragModifier = if (onMove == null) Modifier else Modifier.pointerInput(badge.id, width, size, density) {
        detectDragGesturesAfterLongPress(
            onDragStart = {
                origin = latestPoint; delta = Offset.Zero; lifted = true
                haptics.performHapticFeedback(HapticFeedbackType.LongPress)
            },
            onDragEnd = {
                val final = ShowcaseBadgePosition(origin.x + delta.x / (size * density), origin.y + delta.y / (size * density)).settled(latestOthers, width, size)
                latestMove?.invoke(final)
                lifted = false; delta = Offset.Zero
            },
            onDragCancel = { lifted = false; delta = Offset.Zero },
            onDrag = { change, amount -> change.consume(); delta += amount }
        )
    }
    val kind = AchievementKind.entries.firstOrNull { it.id == badge.id }
    Box(Modifier.offset {
        IntOffset(((width / 2 + displayed.x * size - bubble / 2) * density).roundToInt(),
            ((size + 82 - size / 2 + displayed.y * size - bubble / 2) * density).roundToInt())
    }.size(bubble.dp).zIndex(if (lifted) 10f else 0f)
        .graphicsLayer {
            scaleX = scale; scaleY = scale
            val gain = floatBlend.value
            val phase = if (gain > 0) floatCycle?.value else null
            val unit = size / 118 * density
            translationX = if (phase != null) (kotlin.math.sin(phase + shift) - kotlin.math.sin(shift)) * 1.6f * unit * gain else 0f
            translationY = if (phase != null) (kotlin.math.cos(phase) - 1) * 2.8f * unit * gain else 0f
        }
        .shadow(if (lifted) 14.dp else 5.dp, CircleShape)
        .background(Brush.radialGradient(listOf(Theme.ink.copy(alpha = 0.16f), Theme.tone(0xFF202022).copy(alpha = 0.88f))), CircleShape)
        .border(1.dp, Theme.ink.copy(alpha = 0.18f), CircleShape)
        .then(dragModifier).semantics {
            contentDescription = kind?.title ?: badge.id
            if (onMove != null) {
                stateDescription = "Удерживай и перетащи награду рядом с аватаркой"
                customActions = listOf(
                    "Сдвинуть влево" to ShowcaseBadgePosition(point.x - 0.12, point.y),
                    "Сдвинуть вправо" to ShowcaseBadgePosition(point.x + 0.12, point.y),
                    "Сдвинуть вверх" to ShowcaseBadgePosition(point.x, point.y - 0.12),
                    "Сдвинуть вниз" to ShowcaseBadgePosition(point.x, point.y + 0.12)
                ).map { (title, p) -> CustomAccessibilityAction(title) { onMove(p.settled(others, width, size)); true } }
            }
        }, contentAlignment = Alignment.Center) {
        MedalView(kind, badge.level, (36 * size / 118).dp)
    }
}

private val coverPresetItems = listOf(
    null to "Узор",
    "ember" to "Огонь",
    "midnight" to "Ночь",
    "steel" to "Сталь",
    "aurora" to "Неон",
    "gold" to "Золото"
)

@Composable
fun ShowcaseEditor(
    badges: List<SocialBadge>,
    selected: List<String>,
    onSelected: (List<String>) -> Unit,
    accent: String,
    onAccent: (String) -> Unit,
    coverPreset: String? = null,
    onCoverPreset: (String?) -> Unit = {}
) {
    Column(Modifier.fillMaxWidth().background(Theme.tone(0xFF161617), RoundedCornerShape(22.dp)).padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Text("Витрина атлета", color = Theme.ink, fontSize = 18.sp, fontWeight = FontWeight.Bold)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            listOf("orange", "violet", "blue", "mint", "gold").forEach { key ->
                Box(Modifier.size(44.dp).clickable { onAccent(key) }, contentAlignment = Alignment.Center) {
                    Box(Modifier.size(28.dp).background(showcaseColor(key), CircleShape), contentAlignment = Alignment.Center) {
                        if (accent == key) Icon(Icons.Filled.Check, "Выбранный цвет", tint = Color.Black, modifier = Modifier.size(14.dp))
                    }
                }
            }
        }
        Text("Тема обложки", color = Theme.ink, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
        LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            items(coverPresetItems, key = { it.second }) { (id, title) ->
                val active = coverPreset == id
                Row(
                    Modifier
                        .clip(CircleShape)
                        .background(if (active) showcaseColor(accent).copy(alpha = 0.2f) else Theme.tone(0xFF242426))
                        .border(1.5.dp, if (active) showcaseColor(accent) else Color.Transparent, CircleShape)
                        .clickable { onCoverPreset(id) }
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Box(
                        Modifier
                            .size(18.dp)
                            .clip(RoundedCornerShape(5.dp))
                            .background(Brush.linearGradient(coverPresetColors(id)))
                    )
                    Text(com.texasprogram.app.service.L(title), color = Theme.ink, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                }
            }
        }
        Text("Награды рядом с аватаркой · ${selected.size}/3", color = Theme.ink, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
        if (badges.isEmpty()) Text("Полученные награды появятся здесь.", color = Theme.textSecondary, fontSize = 13.sp)
        LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            items(badges.filter { it.level > 0 }, key = { it.id }) { badge ->
                val chosen = badge.id in selected
                Column(Modifier.width(90.dp).clip(RoundedCornerShape(16.dp))
                    .background(if (chosen) showcaseColor(accent).copy(alpha = 0.15f) else Theme.tone(0xFF242426))
                    .border(1.5.dp, if (chosen) showcaseColor(accent) else Color.Transparent, RoundedCornerShape(16.dp))
                    .clickable(enabled = chosen || selected.size < 3) { onSelected(if (chosen) selected - badge.id else selected + badge.id) }
                    .padding(10.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    val kind = AchievementKind.entries.firstOrNull { it.id == badge.id }
                    MedalView(kind, badge.level, 48.dp)
                    Text(kind?.title ?: badge.id, color = Theme.ink, fontSize = 11.sp, maxLines = 2)
                }
            }
        }
        if (selected.isNotEmpty()) Text("Удерживай пузырёк награды в шапке и перетаскивай рядом с аватаркой.", color = Theme.textSecondary, fontSize = 12.sp)
        Text("Для аватарки и обложки можно выбрать GIF или видео. Видео обрежется до первых 6 секунд и будет без звука.", color = Theme.textSecondary, fontSize = 12.sp)
    }
}

@Composable
fun MotionAvatarViewer(poster: String?, motion: String?, username: String, onDismiss: () -> Unit) {
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        Box(Modifier.fillMaxSize().background(Theme.canvas).statusBarsPadding()) {
            Box(Modifier.align(Alignment.Center).padding(16.dp).fillMaxWidth().aspectRatio(1f).clip(CircleShape)) {
                RemoteImage(poster, Modifier.fillMaxSize())
                ProfileMotionLayer(motion, Modifier.fillMaxSize())
            }
            IconButton(onClick = onDismiss, modifier = Modifier.align(Alignment.TopEnd)) { Icon(Icons.Filled.Close, "Закрыть", tint = Theme.ink) }
            Text("@$username", color = Theme.ink, fontSize = 18.sp, modifier = Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(24.dp))
        }
    }
}
