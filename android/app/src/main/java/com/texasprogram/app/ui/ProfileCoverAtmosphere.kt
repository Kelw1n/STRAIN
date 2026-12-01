package com.texasprogram.app.ui

import android.graphics.Bitmap
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import coil.compose.AsyncImage
import coil.request.ImageRequest
import coil.size.Size
import coil.transform.Transformation
import com.texasprogram.app.service.SocialService

/** A tiny blurred poster works on all supported Android versions, including API 26–30. */
@Composable
internal fun ProfileCoverAtmosphere(imageId: String?, accent: String, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val url = SocialService.imageUrl(imageId)
    val request = remember(context, url) {
        ImageRequest.Builder(context).data(url).size(192, 192).allowHardware(false)
            .transformations(ProfileCoverBlur).crossfade(180).build()
    }
    Box(modifier.background(Theme.canvas).clipToBounds().clearAndSetSemantics {}) {
        Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(showcaseColor(accent).copy(alpha = 0.38f), Theme.canvas))))
        if (url != null) AsyncImage(request, contentDescription = null, contentScale = ContentScale.Crop,
            modifier = Modifier.fillMaxSize().graphicsLayer { scaleX = 1.16f; scaleY = 1.16f })
        Box(Modifier.fillMaxSize().background(Theme.canvas.copy(alpha = if (Theme.isLight) 0.74f else 0.52f)))
        Box(Modifier.fillMaxSize().background(Brush.verticalGradient(
            0f to Color.Transparent, 0.45f to Theme.canvas.copy(alpha = 0.08f),
            0.82f to Theme.canvas.copy(alpha = 0.64f), 1f to Theme.canvas)))
    }
}

/** Coil runs this once on its transformation dispatcher and caches the result. */
private object ProfileCoverBlur : Transformation {
    override val cacheKey = "strain.profileCoverAtmosphere.v1.96px.box6x3"
    override suspend fun transform(input: Bitmap, size: Size): Bitmap {
        val scale = minOf(1f, 96f / maxOf(input.width, input.height))
        val width = (input.width * scale).toInt().coerceAtLeast(1)
        val height = (input.height * scale).toInt().coerceAtLeast(1)
        val small = Bitmap.createScaledBitmap(input, width, height, true)
        var pixels = IntArray(width * height)
        var scratch = IntArray(pixels.size)
        small.getPixels(pixels, 0, width, 0, 0, width, height)
        if (small !== input) small.recycle()
        repeat(3) {
            blurPass(pixels, scratch, width, height, horizontal = true)
            val swap = pixels; pixels = scratch; scratch = swap
            blurPass(pixels, scratch, width, height, horizontal = false)
            val swapBack = pixels; pixels = scratch; scratch = swapBack
        }
        return Bitmap.createBitmap(pixels, width, height, Bitmap.Config.ARGB_8888)
    }

    private fun blurPass(source: IntArray, destination: IntArray, width: Int, height: Int, horizontal: Boolean) {
        val radius = 6
        val span = radius * 2 + 1
        val lines = if (horizontal) height else width
        val length = if (horizontal) width else height
        val step = if (horizontal) 1 else width
        for (line in 0 until lines) {
            val base = if (horizontal) line * width else line
            var a = 0; var r = 0; var g = 0; var b = 0
            for (i in -radius..radius) {
                val c = source[base + i.coerceIn(0, length - 1) * step]
                a += c ushr 24; r += (c ushr 16) and 255; g += (c ushr 8) and 255; b += c and 255
            }
            for (i in 0 until length) {
                destination[base + i * step] = ((a / span) shl 24) or ((r / span) shl 16) or ((g / span) shl 8) or (b / span)
                val leaving = source[base + (i - radius).coerceIn(0, length - 1) * step]
                val entering = source[base + (i + radius + 1).coerceIn(0, length - 1) * step]
                a += (entering ushr 24) - (leaving ushr 24)
                r += ((entering ushr 16) and 255) - ((leaving ushr 16) and 255)
                g += ((entering ushr 8) and 255) - ((leaving ushr 8) and 255)
                b += (entering and 255) - (leaving and 255)
            }
        }
    }
}
