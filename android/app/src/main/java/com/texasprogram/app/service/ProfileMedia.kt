package com.texasprogram.app.service

import android.content.Context
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.Presentation
import androidx.media3.transformer.Composition
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.Transformer
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

@androidx.annotation.OptIn(UnstableApi::class)
object ProfileMedia {
    data class Prepared(val poster: ByteArray, val motion: ByteArray? = null, val mime: String = "image/jpeg", val durationMs: Long = 0)

    suspend fun prepare(context: Context, uri: Uri, avatar: Boolean): Prepared = try {
        prepareInternal(context, uri, avatar)
    } catch (cancelled: kotlinx.coroutines.CancellationException) {
        throw cancelled
    } catch (error: SocialException) {
        throw error
    } catch (error: Exception) {
        throw SocialException("Не удалось подготовить файл. Выбери другое фото, GIF или видео.")
    }

    private suspend fun prepareInternal(context: Context, uri: Uri, avatar: Boolean): Prepared {
        val mime = context.contentResolver.getType(uri).orEmpty()
        if (mime.startsWith("video/")) return video(context, uri, avatar)
        return withContext(Dispatchers.IO) {
            val poster = SocialService.jpeg(context, uri, if (avatar) 600 else 1280)
                ?: throw SocialException("Не удалось подготовить фото")
            val header = ByteArray(6)
            context.contentResolver.openInputStream(uri)?.use { it.read(header) }
            val gif = String(header, Charsets.US_ASCII).startsWith("GIF8")
            if (!gif) return@withContext Prepared(poster)
            val bytes = context.contentResolver.openInputStream(uri)?.use { stream ->
                val output = ByteArrayOutputStream()
                val buffer = ByteArray(16384)
                while (true) {
                    val count = stream.read(buffer)
                    if (count < 0) break
                    if (output.size() + count > 8 * 1024 * 1024) throw SocialException("GIF — до 8 МБ")
                    output.write(buffer, 0, count)
                }
                output.toByteArray()
            } ?: throw SocialException("Не удалось открыть GIF")
            Prepared(poster, bytes, "image/gif")
        }
    }

    private suspend fun video(context: Context, uri: Uri, avatar: Boolean): Prepared {
        val duration = withContext(Dispatchers.IO) {
            val reader = MediaMetadataRetriever()
            try {
                reader.setDataSource(context, uri)
                reader.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
            } finally { reader.release() }
        }
        if (duration <= 0) throw SocialException("Не удалось открыть видео")
        val length = minOf(duration, 6000L)
        val output = File(context.cacheDir, UUID.randomUUID().toString() + ".mp4")
        try {
            withContext(Dispatchers.Main.immediate) {
                suspendCancellableCoroutine<Unit> { continuation ->
                    val item = MediaItem.Builder().setUri(uri).setClippingConfiguration(
                        MediaItem.ClippingConfiguration.Builder().setEndPositionMs(length).build()
                    ).build()
                    val edited = EditedMediaItem.Builder(item).setRemoveAudio(true)
                        .setEffects(Effects(emptyList(), listOf(Presentation.createForHeight(540)))).build()
                    val transformer = Transformer.Builder(context).setVideoMimeType(MimeTypes.VIDEO_H264)
                        .addListener(object : Transformer.Listener {
                            override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                                if (continuation.isActive) continuation.resume(Unit)
                            }
                            override fun onError(composition: Composition, exportResult: ExportResult, exportException: ExportException) {
                                if (continuation.isActive) continuation.resumeWithException(SocialException("Не удалось подготовить видео. Попробуй другой файл."))
                            }
                        }).build()
                    continuation.invokeOnCancellation { Handler(Looper.getMainLooper()).post { transformer.cancel() } }
                    transformer.start(edited, output.absolutePath)
                }
            }
            return withContext(Dispatchers.IO) {
                if (output.length() > 8 * 1024 * 1024) throw SocialException("Видео получилось больше 8 МБ")
                val reader = MediaMetadataRetriever()
                val frame: Bitmap
                try {
                    reader.setDataSource(output.absolutePath)
                    frame = reader.getFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                        ?: throw SocialException("Не удалось получить кадр видео")
                } finally { reader.release() }
                val side = if (avatar) 600 else 1280
                val scale = minOf(1f, side.toFloat() / maxOf(frame.width, frame.height))
                val scaled = Bitmap.createScaledBitmap(frame, (frame.width * scale).toInt().coerceAtLeast(1), (frame.height * scale).toInt().coerceAtLeast(1), true)
                val jpeg = ByteArrayOutputStream().use { stream -> scaled.compress(Bitmap.CompressFormat.JPEG, 75, stream); stream.toByteArray() }
                if (scaled !== frame) scaled.recycle()
                frame.recycle()
                Prepared(jpeg, output.readBytes(), "video/mp4", length)
            }
        } finally { output.delete() }
    }
}
