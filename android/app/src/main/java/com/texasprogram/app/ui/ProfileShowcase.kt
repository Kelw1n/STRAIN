package com.texasprogram.app.ui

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

@Composable
fun ShowcaseAvatar(poster: String?, motion: String?, username: String, badges: List<SocialBadge>, accent: String, size: androidx.compose.ui.unit.Dp = 118.dp, modifier: Modifier = Modifier) {
    Box(modifier.fillMaxWidth().height(size), contentAlignment = Alignment.Center) {
        Box(Modifier.size(size).shadow(10.dp, CircleShape, ambientColor = showcaseColor(accent).copy(alpha = 0.25f), spotColor = showcaseColor(accent).copy(alpha = 0.25f))
            .clip(CircleShape).border(2.dp, showcaseColor(accent).copy(alpha = 0.8f), CircleShape)) {
            Avatar(poster, username, size, Modifier.border(4.dp, Theme.canvas, CircleShape))
            ProfileMotionLayer(motion, Modifier.fillMaxSize().clip(CircleShape))
            Box(Modifier.matchParentSize().border(4.dp, Theme.canvas, CircleShape))
        }
        badges.take(3).forEachIndexed { index, badge ->
            Box(Modifier.offset(x = (if (index == 0) -94 else 94).dp, y = (if (index == 0) 8 else if (index == 1) -31 else 35).dp)
                .rotate(if (index == 0) -10f else if (index == 1) 9f else -5f)
                .shadow(8.dp, RoundedCornerShape(16.dp)).background(Theme.tone(0xFF202022), RoundedCornerShape(16.dp))
                .border(1.dp, Theme.ink.copy(alpha = 0.15f), RoundedCornerShape(16.dp)).padding(6.dp)) {
                MedalView(kind = AchievementKind.entries.firstOrNull { it.id == badge.id }, level = badge.level, size = 42.dp)
            }
        }
    }
}

@Composable
fun ShowcaseEditor(badges: List<SocialBadge>, selected: List<String>, onSelected: (List<String>) -> Unit, accent: String, onAccent: (String) -> Unit) {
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
