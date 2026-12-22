package com.texasprogram.app.ui

import android.app.Activity
import android.graphics.BitmapFactory
import android.view.TextureView
import android.view.WindowManager
import androidx.camera.view.PreviewView
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.Cameraswitch
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.FlashOff
import androidx.compose.material.icons.filled.FlashOn
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Videocam
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import com.texasprogram.app.model.SocialCircle
import com.texasprogram.app.model.SocialVoice
import com.texasprogram.app.service.CirclePlayer
import com.texasprogram.app.service.CircleRecorder
import com.texasprogram.app.service.L

/// Оверлей записи кружка:
/// - круг 264.dp с живым превью CameraX (`ImplementationMode.COMPATIBLE` для идеальной обрезки в круг);
/// - переключение камеры без остановки записи (двойной тап или кнопка);
/// - вспышка: настоящий LED-фонарик сзади + подсветка экрана на максимуме спереди;
/// - в режиме замка (`isLocked`) доступны Удалить, Вспышка, Сменить камеру и Отправить.
@Composable
internal fun CircleRecordOverlay(
    recorder: CircleRecorder,
    previewView: PreviewView,
    isLocked: Boolean,
    dragX: Float,
    cancelPx: Float,
    onCancel: () -> Unit,
    onSend: () -> Unit
) {
    val context = LocalContext.current
    val haptics = rememberHapticEngine()
    var flipTurns by remember { mutableFloatStateOf(0f) }
    val flipRotation by animateFloatAsState(flipTurns * 180f, Motion.snappy(), label = "circleFlip")
    val screenFlashActive = recorder.flashEnabled && recorder.isFrontCamera
    val bgColor by animateColorAsState(
        if (screenFlashActive) Color.White.copy(alpha = 0.94f) else Color.Black.copy(alpha = 0.64f),
        tween(200),
        label = "circleBg"
    )
    val cancelPull = (-dragX / cancelPx).coerceIn(0f, 1f)
    val progress = (recorder.elapsedMs.toFloat() / CircleRecorder.MAX_MS.toFloat()).coerceIn(0f, 1f)

    val pulse = rememberInfiniteTransition(label = "circleRecPulse")
    val dotAlpha by pulse.animateFloat(1f, 0.3f, infiniteRepeatable(tween(550), RepeatMode.Reverse), label = "dot")

    // Яркость экрана на максимум, пока включена селфи-вспышка.
    DisposableEffect(screenFlashActive) {
        val window = (context as? Activity)?.window
        val prev = window?.attributes?.screenBrightness ?: WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
        if (screenFlashActive && window != null) {
            window.attributes = window.attributes.apply { screenBrightness = 1f }
        }
        onDispose {
            if (screenFlashActive && window != null) {
                window.attributes = window.attributes.apply { screenBrightness = prev }
            }
        }
    }

    fun flip() {
        if (!recorder.canSwitchCamera) return
        haptics.selection()
        flipTurns += 1f
        recorder.flipCamera()
    }

    Box(
        Modifier
            .fillMaxSize()
            .background(bgColor)
            .then(
                if (isLocked) Modifier.pointerInput(Unit) { detectTapGestures { } } else Modifier
            )
    ) {
        Column(
            Modifier
                .fillMaxSize()
                .padding(horizontal = 20.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Spacer(Modifier.weight(1f))

            // Плашка с красной точкой и таймером.
            Row(
                Modifier
                    .clip(CircleShape)
                    .background(if (screenFlashActive) Color.Black.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.5f))
                    .padding(horizontal = 14.dp, vertical = 7.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Box(Modifier.size(9.dp).graphicsLayer { alpha = dotAlpha }.clip(CircleShape).background(Theme.record))
                Text(
                    SocialVoice.format(recorder.elapsedMs),
                    color = if (screenFlashActive) Color.Black else Color.White,
                    style = TextStyle(fontSize = 16.sp, fontWeight = FontWeight.Bold, fontFeatureSettings = "tnum")
                )
            }

            Spacer(Modifier.height(22.dp))

            // Круглое превью + кольцо прогресса.
            Box(Modifier.size(286.dp), contentAlignment = Alignment.Center) {
                if (screenFlashActive) {
                    Box(
                        Modifier
                            .size(286.dp)
                            .shadow(28.dp, CircleShape, ambientColor = Color.White, spotColor = Color.White)
                            .clip(CircleShape)
                            .background(Color.White)
                    )
                }
                Canvas(Modifier.size(274.dp)) {
                    val stroke = Stroke(width = 4.dp.toPx(), cap = StrokeCap.Round)
                    drawCircle(
                        color = if (screenFlashActive) Color.Black.copy(alpha = 0.14f) else Color.White.copy(alpha = 0.22f),
                        style = stroke
                    )
                    if (progress > 0f) {
                        drawArc(
                            color = Theme.accent,
                            startAngle = -90f,
                            sweepAngle = progress * 360f,
                            useCenter = false,
                            style = stroke
                        )
                    }
                }
                Box(
                    Modifier
                        .size(262.dp)
                        .graphicsLayer {
                            alpha = 1f - cancelPull * 0.45f
                            val s = 1f - cancelPull * 0.08f
                            scaleX = s
                            scaleY = s
                        }
                        .clip(CircleShape)
                        .background(Color.Black)
                        .then(
                            if (isLocked) Modifier.pointerInput(Unit) {
                                detectTapGestures(onDoubleTap = { flip() })
                            } else Modifier
                        ),
                    contentAlignment = Alignment.Center
                ) {
                    AndroidView(
                        factory = { previewView },
                        update = { recorder.attachPreview(it) },
                        modifier = Modifier.fillMaxSize()
                    )
                    if (recorder.isPreparing) {
                        CircularProgressIndicator(color = Color.White, strokeWidth = 2.5.dp, modifier = Modifier.size(32.dp))
                    }
                }
            }

            Spacer(Modifier.height(22.dp))

            if (isLocked) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(16.dp)
                ) {
                    CircleControlButton(
                        tint = Theme.record,
                        bg = if (screenFlashActive) Color.Black.copy(alpha = 0.08f) else Color.White.copy(alpha = 0.16f),
                        onClick = onCancel
                    ) {
                        Icon(Icons.Filled.Delete, contentDescription = L("Удалить кружок"), tint = Theme.record, modifier = Modifier.size(22.dp))
                    }
                    CircleControlButton(
                        tint = if (recorder.flashEnabled) Color.Yellow else if (screenFlashActive) Color.Black else Color.White,
                        bg = if (recorder.flashEnabled) {
                            Color.Black.copy(alpha = if (screenFlashActive) 0.85f else 0.42f)
                        } else {
                            if (screenFlashActive) Color.Black.copy(alpha = 0.08f) else Color.White.copy(alpha = 0.16f)
                        },
                        onClick = {
                            haptics.light()
                            recorder.toggleFlash()
                        }
                    ) {
                        Icon(
                            if (recorder.flashEnabled) Icons.Filled.FlashOn else Icons.Filled.FlashOff,
                            contentDescription = if (recorder.flashEnabled) L("Выключить вспышку") else L("Включить вспышку"),
                            tint = if (recorder.flashEnabled) Color.Yellow else if (screenFlashActive) Color.Black else Color.White,
                            modifier = Modifier.size(22.dp)
                        )
                    }
                    if (recorder.canSwitchCamera) {
                        CircleControlButton(
                            tint = if (screenFlashActive) Color.Black else Color.White,
                            bg = if (screenFlashActive) Color.Black.copy(alpha = 0.08f) else Color.White.copy(alpha = 0.16f),
                            onClick = ::flip
                        ) {
                            Icon(
                                Icons.Filled.Cameraswitch,
                                contentDescription = L("Сменить камеру"),
                                tint = if (screenFlashActive) Color.Black else Color.White,
                                modifier = Modifier.size(22.dp).graphicsLayer { rotationY = flipRotation }
                            )
                        }
                    }
                    Box(
                        Modifier
                            .size(58.dp)
                            .shadow(10.dp, CircleShape, ambientColor = Theme.accent, spotColor = Theme.accent)
                            .pressable(onClick = onSend)
                            .clip(CircleShape)
                            .background(Theme.accent),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Filled.ArrowUpward, contentDescription = L("Отправить кружок"), tint = Color.White, modifier = Modifier.size(26.dp))
                    }
                }
            } else {
                Text(
                    L("↑ замок · ← отмена"),
                    color = if (screenFlashActive) Color.Black.copy(alpha = 0.6f) else Color.White.copy(alpha = 0.8f),
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(if (screenFlashActive) Color.Black.copy(alpha = 0.07f) else Color.Black.copy(alpha = 0.35f))
                        .padding(horizontal = 14.dp, vertical = 6.dp)
                )
            }

            Spacer(Modifier.weight(1f))
            Spacer(Modifier.height(if (isLocked) 36.dp else 96.dp))
        }
    }
}

@Composable
private fun CircleControlButton(tint: Color, bg: Color, onClick: () -> Unit, content: @Composable () -> Unit) {
    Box(
        Modifier
            .size(52.dp)
            .pressable(onClick = onClick)
            .clip(CircleShape)
            .background(bg),
        contentAlignment = Alignment.Center
    ) { content() }
}

/// Круглое видеосообщение в переписке (216.dp):
/// в покое показывает лёгкий JPEG-постер (0 видеодекодеров при скролле!),
/// по нажатию подключает единственный `ExoPlayer` через `TextureView`.
@Composable
internal fun CircleMessageContent(
    circle: SocialCircle,
    fromMe: Boolean,
    localPoster: ByteArray? = null,
    isLocal: Boolean = false,
    heard: Boolean = true,
    onListen: () -> Unit = {}
) {
    val context = LocalContext.current
    val active = CirclePlayer.playingId == circle.id
    val paused = active && CirclePlayer.isPaused
    val loading = CirclePlayer.loadingId == circle.id
    val failed = CirclePlayer.failedId == circle.id

    val progress = remember { mutableFloatStateOf(0f) }
    var positionMs by remember { mutableLongStateOf(0L) }
    val posterBitmap = remember(localPoster) {
        localPoster?.let { runCatching { BitmapFactory.decodeByteArray(it, 0, it.size)?.asImageBitmap() }.getOrNull() }
    }

    LaunchedEffect(active, paused) {
        if (!active) {
            progress.floatValue = 0f
            positionMs = 0L
            return@LaunchedEffect
        }
        if (paused) return@LaunchedEffect
        while (true) {
            withFrameMillis { }
            progress.floatValue = CirclePlayer.progress(circle.id)
            val pos = CirclePlayer.positionMs(circle.id)
            if (pos / 1000 != positionMs / 1000) positionMs = pos
        }
    }

    DisposableEffect(circle.id) {
        onDispose {
            if (CirclePlayer.playingId == circle.id) {
                CirclePlayer.stop()
            }
        }
    }

    Box(
        Modifier
            .size(216.dp)
            .clip(CircleShape)
            .background(Color.Black.copy(alpha = 0.65f))
            .pressable(enabled = !isLocal) {
                if (!active || paused) onListen()
                CirclePlayer.toggle(context, circle)
            },
        contentAlignment = Alignment.Center
    ) {
        // Постер под видео — мгновенное открытие без чёрного кадра.
        when {
            posterBitmap != null -> Image(
                bitmap = posterBitmap,
                contentDescription = L("Видеосообщение"),
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize()
            )
            circle.poster != null -> RemoteImage(circle.poster, Modifier.fillMaxSize())
            else -> Box(
                Modifier
                    .fillMaxSize()
                    .background(Brush.linearGradient(listOf(Color(0xFF1F1F24), Color(0xFF0E0E12)))),
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.Filled.Videocam, contentDescription = null, tint = Color.White.copy(alpha = 0.35f), modifier = Modifier.size(38.dp))
            }
        }

        // Единственный активный TextureView подключается ТОЛЬКО у играющего кружка.
        if (active) {
            DisposableEffect(circle.id) {
                onDispose { }
            }
            AndroidView(
                factory = { ctx ->
                    TextureView(ctx).also { view ->
                        CirclePlayer.attachTextureView(circle.id, view)
                    }
                },
                update = { view ->
                    CirclePlayer.attachTextureView(circle.id, view)
                },
                onRelease = { view ->
                    CirclePlayer.detachTextureView(circle.id, view)
                },
                modifier = Modifier.fillMaxSize()
            )
        }

        // Рамка и кольцо прогресса.
        Canvas(Modifier.fillMaxSize()) {
            val baseStroke = 2.5.dp.toPx()
            drawCircle(
                color = if (fromMe) Theme.accent.copy(alpha = 0.5f) else Color.White.copy(alpha = 0.16f),
                radius = size.minDimension / 2 - baseStroke / 2,
                style = Stroke(width = baseStroke)
            )
            val p = progress.floatValue
            if (active && p > 0f) {
                val activeStroke = 3.5.dp.toPx()
                drawArc(
                    color = if (fromMe) Color.White else Theme.accent,
                    startAngle = -90f,
                    sweepAngle = p * 360f,
                    useCenter = false,
                    style = Stroke(width = activeStroke, cap = StrokeCap.Round)
                )
            }
        }

        // Центральный значок ▶ / загрузка / повтор.
        if (loading || isLocal) {
            Box(
                Modifier.size(48.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.45f)),
                contentAlignment = Alignment.Center
            ) {
                CircularProgressIndicator(color = Color.White, strokeWidth = 2.5.dp, modifier = Modifier.size(24.dp))
            }
        } else if (!active || paused || failed) {
            Box(
                Modifier.size(48.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.45f)),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    if (failed) Icons.Filled.Refresh else Icons.Filled.PlayArrow,
                    contentDescription = if (failed) L("Повторить") else L("Смотреть кружок"),
                    tint = Color.White,
                    modifier = Modifier.size(26.dp)
                )
            }
        }

        // Плашка с длительностью и точкой «не просмотрено» по центру снизу.
        Row(
            Modifier
                .align(Alignment.BottomCenter)
                .padding(bottom = 10.dp)
                .clip(CircleShape)
                .background(Color.Black.copy(alpha = 0.55f))
                .padding(horizontal = 9.dp, vertical = 3.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(5.dp)
        ) {
            val shown = if (active) positionMs else circle.durationMs.toLong()
            Text(
                SocialVoice.format(shown),
                color = Color.White,
                style = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.Bold, fontFeatureSettings = "tnum")
            )
            if (!heard && !isLocal) {
                Box(Modifier.size(6.dp).clip(CircleShape).background(if (fromMe) Color.White else Theme.accent))
            }
        }
    }
}
