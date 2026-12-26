package com.texasprogram.app.service

import android.content.Context
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.TextureView
import androidx.annotation.OptIn
import androidx.camera.core.Camera
import androidx.camera.core.CameraSelector
import androidx.camera.core.MirrorMode
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.video.ExperimentalPersistentRecording
import androidx.camera.video.FileOutputOptions
import androidx.camera.video.Quality
import androidx.camera.video.QualitySelector
import androidx.camera.video.Recorder
import androidx.camera.video.Recording
import androidx.camera.video.VideoCapture
import androidx.camera.video.VideoRecordEvent
import androidx.camera.view.PreviewView
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.Presentation
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.transformer.Composition
import androidx.media3.transformer.DefaultEncoderFactory
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.Transformer
import androidx.media3.transformer.VideoEncoderSettings
import com.texasprogram.app.model.SocialCircle
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.util.UUID
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/// Записанный кружок: временный MP4, длительность и JPEG-постер 240×240.
class CircleRecording(val file: File, val durationMs: Int, val poster: ByteArray?)

/// Аппаратная обработка кружка: квадратное превью и сжатый MP4 360×360 H.264/AAC (~750 кбит/с).
@OptIn(UnstableApi::class)
object CircleMediaProcessor {
    const val OUTPUT_SIDE = 360
    const val POSTER_SIDE = 240
    const val VIDEO_BITRATE = 850_000

    fun extractSquarePoster(file: File): ByteArray? {
        val reader = MediaMetadataRetriever()
        return try {
            reader.setDataSource(file.absolutePath)
            // Берём кадр ~0.35с, когда автоэкспозиция уже выровнялась; иначе 0.
            val raw = reader.getFrameAtTime(350_000L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                ?: reader.getFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                ?: return null
            val side = minOf(raw.width, raw.height)
            val x = (raw.width - side) / 2
            val y = (raw.height - side) / 2
            val square = Bitmap.createBitmap(raw, x, y, side, side)
            val scaled = Bitmap.createScaledBitmap(square, POSTER_SIDE, POSTER_SIDE, true)
            val out = ByteArrayOutputStream().use { stream ->
                scaled.compress(Bitmap.CompressFormat.JPEG, 72, stream)
                stream.toByteArray()
            }
            if (scaled !== square) scaled.recycle()
            if (square !== raw) square.recycle()
            raw.recycle()
            out
        } catch (_: Exception) {
            null
        } finally {
            runCatching { reader.release() }
        }
    }

    suspend fun prepareSquareMp4(context: Context, input: File): File {
        val outputDir = File(context.cacheDir, "circles_tmp").apply { mkdirs() }
        val output = File(outputDir, "circle-out-${UUID.randomUUID()}.mp4")
        val encoderFactory = DefaultEncoderFactory.Builder(context)
            .setRequestedVideoEncoderSettings(
                VideoEncoderSettings.Builder()
                    .setBitrate(VIDEO_BITRATE)
                    .build()
            )
            .build()

        withContext(Dispatchers.Main.immediate) {
            suspendCancellableCoroutine<Unit> { continuation ->
                val item = MediaItem.Builder().setUri(input.toURI().toString()).build()
                val edited = EditedMediaItem.Builder(item)
                    .setEffects(
                        Effects(
                            emptyList(),
                            listOf(
                                Presentation.createForWidthAndHeight(
                                    OUTPUT_SIDE,
                                    OUTPUT_SIDE,
                                    Presentation.LAYOUT_SCALE_TO_FIT_WITH_CROP
                                )
                            )
                        )
                    )
                    .build()

                val transformer = Transformer.Builder(context)
                    .setVideoMimeType(MimeTypes.VIDEO_H264)
                    .setAudioMimeType(MimeTypes.AUDIO_AAC)
                    .setEncoderFactory(encoderFactory)
                    .addListener(object : Transformer.Listener {
                        override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                            if (continuation.isActive) continuation.resume(Unit)
                        }

                        override fun onError(
                            composition: Composition,
                            exportResult: ExportResult,
                            exportException: ExportException
                        ) {
                            if (continuation.isActive) {
                                continuation.resumeWithException(IOException(exportException.message ?: "Export failed"))
                            }
                        }
                    })
                    .build()

                continuation.invokeOnCancellation {
                    Handler(Looper.getMainLooper()).post { transformer.cancel() }
                    output.delete()
                }
                transformer.start(edited, output.absolutePath)
            }
        }
        return output
    }
}

/// Запись видеосообщения-кружка через CameraX `asPersistentRecording()`:
/// переключение камер (фронт ↔ основная) происходит ПРЯМО ВО ВРЕМЯ записи в тот же MP4!
/// Вспышка: LED-фонарик (`enableTorch`) на основной камере + подсветка экрана на фронталке.
class CircleRecorder(private val context: Context) {
    var isRecording by mutableStateOf(false)
        private set
    var isPreparing by mutableStateOf(false)
        private set
    var isFrontCamera by mutableStateOf(true)
        private set
    var flashEnabled by mutableStateOf(false)
        private set
    var canSwitchCamera by mutableStateOf(false)
        private set
    var elapsedMs by mutableLongStateOf(0L)
        private set

    var onLimit: (() -> Unit)? = null

    private var provider: ProcessCameraProvider? = null
    private var camera: Camera? = null
    private var preview: Preview? = null
    private var videoCapture: VideoCapture<Recorder>? = null
    private var activeRecording: Recording? = null
    private var currentFile: File? = null
    private var startedAt = 0L
    private var timerJob: Job? = null
    private var pendingStopCallback: ((CircleRecording?) -> Unit)? = null
    private var discarded = false
    private var boundPreviewView: PreviewView? = null
    private var boundLifecycleOwner: LifecycleOwner? = null
    private var startGeneration = 0

    @OptIn(ExperimentalPersistentRecording::class)
    fun start(scope: CoroutineScope, lifecycleOwner: LifecycleOwner, previewView: PreviewView) {
        if (isRecording || pendingStopCallback != null) return
        VoicePlayer.stop()
        CirclePlayer.stop()

        val gen = ++startGeneration
        boundLifecycleOwner = lifecycleOwner
        boundPreviewView = previewView
        discarded = false
        pendingStopCallback = null
        isPreparing = true
        isRecording = true
        elapsedMs = 0L
        startedAt = 0L

        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            if (gen != startGeneration || !isRecording || discarded) return@addListener
            val cameras = runCatching { future.get() }.getOrNull()
            if (cameras == null) {
                cancel()
                return@addListener
            }
            provider = cameras
            val hasFront = runCatching { cameras.hasCamera(CameraSelector.DEFAULT_FRONT_CAMERA) }.getOrDefault(false)
            val hasBack = runCatching { cameras.hasCamera(CameraSelector.DEFAULT_BACK_CAMERA) }.getOrDefault(false)
            canSwitchCamera = hasFront && hasBack
            if (isFrontCamera && !hasFront && hasBack) isFrontCamera = false
            if (!isFrontCamera && !hasBack && hasFront) isFrontCamera = true

            val recorder = Recorder.Builder()
                .setQualitySelector(QualitySelector.from(Quality.SD))
                .build()
            val vc = VideoCapture.Builder(recorder)
                .setMirrorMode(MirrorMode.MIRROR_MODE_ON_FRONT_ONLY)
                .build()
            val pv = Preview.Builder().build().also { it.setSurfaceProvider(previewView.surfaceProvider) }
            videoCapture = vc
            preview = pv

            if (!bindCamera(cameras, lifecycleOwner, isFrontCamera)) {
                cancel()
                return@addListener
            }

            val dir = File(context.cacheDir, "circles_tmp").apply { mkdirs() }
            val file = File(dir, "raw-${UUID.randomUUID()}.mp4")
            currentFile = file

            // Разрешение могло измениться, пока запускалась камера.
            if (ContextCompat.checkSelfPermission(context, android.Manifest.permission.RECORD_AUDIO) !=
                android.content.pm.PackageManager.PERMISSION_GRANTED) {
                cancel()
                return@addListener
            }
            val recording = runCatching {
                recorder.prepareRecording(context, FileOutputOptions.Builder(file).build())
                    .asPersistentRecording()
                    .withAudioEnabled()
                    .start(ContextCompat.getMainExecutor(context)) listener@{ event ->
                        // После отмены CameraX ещё может прислать Finalize для старого файла.
                        if (gen != startGeneration) {
                            if (event is VideoRecordEvent.Finalize) file.delete()
                            return@listener
                        }
                        when (event) {
                            is VideoRecordEvent.Start -> {
                                if (isRecording && startedAt == 0L) {
                                    isPreparing = false
                                    startedAt = SystemClock.elapsedRealtime()
                                    startTimer(scope, gen)
                                }
                            }
                            is VideoRecordEvent.Finalize -> {
                                val cb = pendingStopCallback
                                pendingStopCallback = null
                                val wasDiscarded = discarded
                                val duration = if (startedAt > 0L) {
                                    SystemClock.elapsedRealtime() - startedAt
                                } else {
                                    event.recordingStats.recordedDurationNanos / 1_000_000L
                                }
                                currentFile = null
                                cleanupCamera()
                                if (cb == null || wasDiscarded || event.hasError() || duration < MIN_MS || !file.exists() || file.length() == 0L) {
                                    file.delete()
                                    cb?.invoke(null)
                                } else {
                                    scope.launch {
                                        val poster = withContext(Dispatchers.IO) {
                                            CircleMediaProcessor.extractSquarePoster(file)
                                        }
                                        cb.invoke(
                                            CircleRecording(
                                                file = file,
                                                durationMs = duration.coerceAtMost(MAX_MS).toInt(),
                                                poster = poster
                                            )
                                        )
                                    }
                                }
                            }
                        }
                    }
            }.getOrNull()

            if (recording == null) {
                file.delete()
                cancel()
                return@addListener
            }
            activeRecording = recording
        }, ContextCompat.getMainExecutor(context))
    }

    fun attachPreview(previewView: PreviewView) {
        boundPreviewView = previewView
        preview?.setSurfaceProvider(previewView.surfaceProvider)
    }

    /// Переключает камеру ПРЯМО во время активной записи — файл MP4 продолжается бесшовно.
    fun flipCamera() {
        val cameras = provider ?: return
        val lifecycleOwner = boundLifecycleOwner ?: return
        if (!isRecording || !canSwitchCamera) return
        val nextFront = !isFrontCamera
        isFrontCamera = nextFront
        runCatching { camera?.cameraControl?.enableTorch(false) }
        bindCamera(cameras, lifecycleOwner, nextFront)
    }

    fun toggleFlash() {
        flashEnabled = !flashEnabled
        applyTorch()
    }

    fun stop(onReady: (CircleRecording?) -> Unit) {
        if (!isRecording) {
            onReady(null)
            return
        }
        timerJob?.cancel()
        timerJob = null
        val rec = activeRecording
        if (rec == null) {
            cancel()
            onReady(null)
            return
        }
        isRecording = false
        isPreparing = false
        flashEnabled = false
        pendingStopCallback = onReady
        runCatching { camera?.cameraControl?.enableTorch(false) }
        runCatching { rec.stop() }.onFailure {
            cancel()
            onReady(null)
        }
    }

    fun cancel() {
        startGeneration++
        discarded = true
        timerJob?.cancel()
        timerJob = null
        pendingStopCallback = null
        isRecording = false
        isPreparing = false
        elapsedMs = 0L
        startedAt = 0L
        flashEnabled = false
        val rec = activeRecording
        activeRecording = null
        runCatching { camera?.cameraControl?.enableTorch(false) }
        if (rec != null) {
            runCatching { rec.close() }
        }
        currentFile?.delete()
        currentFile = null
        cleanupCamera()
    }

    private fun bindCamera(cameras: ProcessCameraProvider, lifecycleOwner: LifecycleOwner, front: Boolean): Boolean {
        val pv = preview ?: return false
        val vc = videoCapture ?: return false
        val selector = if (front) CameraSelector.DEFAULT_FRONT_CAMERA else CameraSelector.DEFAULT_BACK_CAMERA
        return runCatching {
            cameras.unbindAll()
            camera = cameras.bindToLifecycle(lifecycleOwner, selector, pv, vc)
            applyTorch()
            true
        }.getOrDefault(false)
    }

    private fun applyTorch() {
        val cam = camera ?: return
        val wantTorch = flashEnabled && !isFrontCamera && cam.cameraInfo.hasFlashUnit()
        runCatching { cam.cameraControl.enableTorch(wantTorch) }
    }

    private fun startTimer(scope: CoroutineScope, gen: Int) {
        timerJob?.cancel()
        timerJob = scope.launch {
            while (isActive && isRecording && gen == startGeneration) {
                delay(33)
                elapsedMs = (SystemClock.elapsedRealtime() - startedAt).coerceAtMost(MAX_MS)
                if (elapsedMs >= MAX_MS) {
                    onLimit?.invoke()
                    break
                }
            }
        }
    }

    private fun cleanupCamera() {
        runCatching { camera?.cameraControl?.enableTorch(false) }
        runCatching { provider?.unbindAll() }
        activeRecording = null
        camera = null
        preview = null
        videoCapture = null
        provider = null
        boundPreviewView = null
        boundLifecycleOwner = null
        isRecording = false
        isPreparing = false
        flashEnabled = false
        elapsedMs = 0L
        startedAt = 0L
    }

    companion object {
        const val MAX_MS = 60_000L
        const val MIN_MS = 450L
    }
}

/// Проигрывание кружков: **строго один `ExoPlayer`** на всё приложение,
/// чтобы список сообщений всегда скроллился на 60/120 FPS без лагов.
/// MP4 кэшируется в `cacheDir/circles/<id>.mp4`.
object CirclePlayer {
    private const val MAX_CACHE_BYTES = 120L * 1024L * 1024L
    private const val MAX_DOWNLOAD_BYTES = 12L * 1024L * 1024L

    var playingId by mutableStateOf<String?>(null)
        private set
    var isPaused by mutableStateOf(false)
        private set
    var loadingId by mutableStateOf<String?>(null)
        private set
    var failedId by mutableStateOf<String?>(null)
        private set

    var onFinish: ((String) -> Unit)? = null

    private val scope = MainScope()
    private val http = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(45, TimeUnit.SECONDS)
        .build()

    private var player: ExoPlayer? = null
    private var attachedView: TextureView? = null
    private var loadJob: Job? = null
    private var generation = 0

    fun cacheFile(context: Context, id: String): File {
        val safe = id.replace(Regex("[^A-Za-z0-9_-]"), "").ifEmpty { "circle" }
        val dir = File(context.cacheDir, "circles").apply { mkdirs() }
        return File(dir, "$safe.mp4")
    }

    fun clearCache(context: Context) {
        runCatching { File(context.cacheDir, "circles").deleteRecursively() }
    }

    fun progress(id: String): Float {
        val p = player ?: return 0f
        if (playingId != id) return 0f
        val dur = p.duration
        return if (dur > 0 && dur != C.TIME_UNSET) {
            (p.currentPosition.toFloat() / dur.toFloat()).coerceIn(0f, 1f)
        } else 0f
    }

    fun positionMs(id: String): Long {
        val p = player ?: return 0L
        return if (playingId == id) p.currentPosition.coerceAtLeast(0L) else 0L
    }

    fun attachTextureView(id: String, view: TextureView) {
        if (playingId != id) return
        attachedView = view
        player?.setVideoTextureView(view)
    }

    fun detachTextureView(id: String, view: TextureView) {
        if (attachedView === view) {
            if (playingId == id) player?.clearVideoTextureView(view)
            attachedView = null
        }
    }

    fun toggle(context: Context, circle: SocialCircle) {
        val active = player
        if (playingId == circle.id && active != null) {
            if (isPaused) {
                active.play()
                isPaused = false
            } else {
                active.pause()
                isPaused = true
            }
            return
        }
        if (loadingId == circle.id) {
            stop()
            return
        }
        play(context, circle)
    }

    @OptIn(UnstableApi::class)
    fun play(context: Context, circle: SocialCircle) {
        VoicePlayer.stop()
        stop()
        failedId = null
        val app = context.applicationContext
        val gen = generation
        loadingId = circle.id

        loadJob = scope.launch {
            val target = cacheFile(app, circle.id)
            if (!target.exists() || target.length() == 0L) {
                val ok = withContext(Dispatchers.IO) {
                    runCatching { download(SocialService.circleUrl(circle.id), target) }.isSuccess
                }
                if (gen != generation) return@launch
                if (!ok) {
                    loadingId = null
                    failedId = circle.id
                    return@launch
                }
                launch(Dispatchers.IO) { pruneCache(app) }
            }
            if (gen != generation) return@launch
            loadingId = null

            val exo = ExoPlayer.Builder(app).build().apply {
                videoScalingMode = C.VIDEO_SCALING_MODE_SCALE_TO_FIT_WITH_CROPPING
                setMediaItem(MediaItem.fromUri(target.toURI().toString()))
                addListener(object : Player.Listener {
                    override fun onPlaybackStateChanged(state: Int) {
                        if (this@apply !== player) return
                        if (state == Player.STATE_ENDED) {
                            val finishedId = playingId
                            stop()
                            if (finishedId != null) onFinish?.invoke(finishedId)
                        }
                    }

                    override fun onPlayerError(error: androidx.media3.common.PlaybackException) {
                        if (this@apply !== player) return
                        val badId = playingId
                        stop()
                        target.delete()
                        failedId = badId
                    }
                })
                prepare()
                playWhenReady = true
            }
            player = exo
            playingId = circle.id
            isPaused = false
            attachedView?.let { exo.setVideoTextureView(it) }
        }
    }

    fun stop() {
        generation++
        loadJob?.cancel()
        loadJob = null
        loadingId = null
        attachedView?.let { player?.clearVideoTextureView(it) }
        attachedView = null
        player?.release()
        player = null
        playingId = null
        isPaused = false
    }

    private fun download(url: String, target: File) {
        target.parentFile?.mkdirs()
        val part = File.createTempFile("circle-", ".part", target.parentFile)
        val reqBuilder = Request.Builder().url(url)
        SocialService.token?.let { reqBuilder.addHeader("Authorization", "Bearer $it") }
        try {
            http.newCall(reqBuilder.build()).execute().use { response ->
                if (!response.isSuccessful) throw IOException("HTTP ${response.code}")
                val body = response.body ?: throw IOException("Empty body")
                if (body.contentLength() > MAX_DOWNLOAD_BYTES) throw IOException("Circle too large")
                body.byteStream().use { input ->
                    part.outputStream().use { output ->
                        val buffer = ByteArray(32 * 1024)
                        var total = 0L
                        while (true) {
                            val read = input.read(buffer)
                            if (read < 0) break
                            total += read
                            if (total > MAX_DOWNLOAD_BYTES) throw IOException("Circle too large")
                            output.write(buffer, 0, read)
                        }
                    }
                }
            }
            target.delete()
            if (!part.renameTo(target)) throw IOException("Rename failed")
        } finally {
            part.delete()
        }
    }

    private fun pruneCache(context: Context) {
        val dir = File(context.cacheDir, "circles")
        val files = dir.listFiles() ?: return
        var total = files.sumOf { it.length() }
        if (total <= MAX_CACHE_BYTES) return
        files.sortedBy { it.lastModified() }.forEach { f ->
            if (total > MAX_CACHE_BYTES) {
                total -= f.length()
                f.delete()
            }
        }
    }
}
