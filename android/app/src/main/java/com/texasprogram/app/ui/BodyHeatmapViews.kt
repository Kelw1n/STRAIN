package com.texasprogram.app.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.DirectionsWalk
import androidx.compose.material.icons.filled.AccessibilityNew
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.LocalFireDepartment
import androidx.compose.material.icons.filled.Restaurant
import androidx.compose.material.icons.filled.TrackChanges
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.data.NutritionStore
import com.texasprogram.app.model.BodyRecoverySnapshot
import com.texasprogram.app.model.BodyRegion
import com.texasprogram.app.model.HomeTelemetrySlot
import com.texasprogram.app.model.LimarMethod
import com.texasprogram.app.model.MuscleRecoveryEngine
import com.texasprogram.app.model.MuscleRecoveryState
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.ReadinessMood
import com.texasprogram.app.model.WeeklyStatsBuilder
import com.texasprogram.app.model.WorkoutTemplate
import com.texasprogram.app.service.L
import com.texasprogram.app.service.L10n
import com.texasprogram.app.service.RuPlural
import com.texasprogram.app.service.StepsTracker
import java.time.LocalDate
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

enum class BodySide { FRONT, BACK }

private data class NormPt(val x: Float, val y: Float)

private val frontRegions = listOf(
    BodyRegion.SHOULDERS, BodyRegion.CHEST, BodyRegion.BICEPS,
    BodyRegion.FOREARMS, BodyRegion.ABS, BodyRegion.QUADS, BodyRegion.CALVES
)

private val backRegions = listOf(
    BodyRegion.SHOULDERS, BodyRegion.BACK, BodyRegion.TRICEPS,
    BodyRegion.FOREARMS, BodyRegion.GLUTES, BodyRegion.HAMSTRINGS, BodyRegion.CALVES
)

private fun mirror(poly: List<NormPt>): List<NormPt> = poly.map { NormPt(1f - it.x, it.y) }

private fun bilateralAll(heads: List<List<NormPt>>): List<List<NormPt>> = heads + heads.map(::mirror)

private fun musclePolygons(region: BodyRegion, side: BodySide): List<List<NormPt>> = when (side to region) {
    BodySide.FRONT to BodyRegion.SHOULDERS -> bilateralAll(
        listOf(
            listOf(NormPt(0.308f, 0.175f), NormPt(0.242f, 0.186f), NormPt(0.218f, 0.232f), NormPt(0.258f, 0.256f), NormPt(0.312f, 0.212f)),
            listOf(NormPt(0.240f, 0.188f), NormPt(0.184f, 0.205f), NormPt(0.168f, 0.255f), NormPt(0.204f, 0.274f), NormPt(0.224f, 0.232f)),
            listOf(NormPt(0.432f, 0.136f), NormPt(0.352f, 0.162f), NormPt(0.318f, 0.176f), NormPt(0.402f, 0.178f))
        )
    )
    BodySide.FRONT to BodyRegion.CHEST -> bilateralAll(
        listOf(
            listOf(NormPt(0.490f, 0.188f), NormPt(0.352f, 0.184f), NormPt(0.308f, 0.214f), NormPt(0.348f, 0.232f), NormPt(0.486f, 0.226f)),
            listOf(NormPt(0.486f, 0.230f), NormPt(0.342f, 0.234f), NormPt(0.296f, 0.224f), NormPt(0.304f, 0.280f), NormPt(0.398f, 0.298f), NormPt(0.486f, 0.286f))
        )
    )
    BodySide.FRONT to BodyRegion.ABS -> bilateralAll(
        listOf(
            listOf(NormPt(0.492f, 0.306f), NormPt(0.412f, 0.308f), NormPt(0.410f, 0.352f), NormPt(0.492f, 0.350f)),
            listOf(NormPt(0.492f, 0.358f), NormPt(0.412f, 0.360f), NormPt(0.414f, 0.404f), NormPt(0.492f, 0.402f)),
            listOf(NormPt(0.492f, 0.410f), NormPt(0.418f, 0.412f), NormPt(0.432f, 0.474f), NormPt(0.492f, 0.488f)),
            listOf(NormPt(0.394f, 0.308f), NormPt(0.302f, 0.294f), NormPt(0.308f, 0.356f), NormPt(0.392f, 0.368f)),
            listOf(NormPt(0.396f, 0.376f), NormPt(0.312f, 0.368f), NormPt(0.312f, 0.440f), NormPt(0.398f, 0.464f))
        )
    )
    BodySide.FRONT to BodyRegion.BICEPS -> bilateralAll(
        listOf(
            listOf(NormPt(0.205f, 0.278f), NormPt(0.160f, 0.274f), NormPt(0.142f, 0.340f), NormPt(0.174f, 0.368f), NormPt(0.202f, 0.328f)),
            listOf(NormPt(0.258f, 0.268f), NormPt(0.214f, 0.278f), NormPt(0.184f, 0.358f), NormPt(0.218f, 0.362f), NormPt(0.246f, 0.312f))
        )
    )
    BodySide.FRONT to BodyRegion.FOREARMS -> bilateralAll(
        listOf(
            listOf(NormPt(0.158f, 0.372f), NormPt(0.126f, 0.372f), NormPt(0.090f, 0.456f), NormPt(0.114f, 0.468f), NormPt(0.144f, 0.415f)),
            listOf(NormPt(0.194f, 0.374f), NormPt(0.164f, 0.376f), NormPt(0.122f, 0.464f), NormPt(0.142f, 0.474f), NormPt(0.178f, 0.422f))
        )
    )
    BodySide.FRONT to BodyRegion.QUADS -> bilateralAll(
        listOf(
            listOf(NormPt(0.320f, 0.486f), NormPt(0.268f, 0.520f), NormPt(0.260f, 0.618f), NormPt(0.292f, 0.692f), NormPt(0.326f, 0.682f), NormPt(0.336f, 0.575f)),
            listOf(NormPt(0.398f, 0.502f), NormPt(0.338f, 0.492f), NormPt(0.338f, 0.612f), NormPt(0.354f, 0.692f), NormPt(0.388f, 0.684f), NormPt(0.408f, 0.585f)),
            listOf(NormPt(0.448f, 0.558f), NormPt(0.412f, 0.592f), NormPt(0.394f, 0.686f), NormPt(0.428f, 0.710f), NormPt(0.446f, 0.662f))
        )
    )
    BodySide.FRONT to BodyRegion.CALVES -> bilateralAll(
        listOf(
            listOf(NormPt(0.318f, 0.742f), NormPt(0.284f, 0.780f), NormPt(0.294f, 0.878f), NormPt(0.328f, 0.888f), NormPt(0.336f, 0.798f)),
            listOf(NormPt(0.392f, 0.742f), NormPt(0.348f, 0.744f), NormPt(0.344f, 0.848f), NormPt(0.372f, 0.878f), NormPt(0.408f, 0.798f))
        )
    )
    BodySide.BACK to BodyRegion.SHOULDERS -> bilateralAll(
        listOf(
            listOf(NormPt(0.308f, 0.178f), NormPt(0.232f, 0.186f), NormPt(0.205f, 0.236f), NormPt(0.258f, 0.258f), NormPt(0.318f, 0.220f)),
            listOf(NormPt(0.232f, 0.188f), NormPt(0.182f, 0.208f), NormPt(0.168f, 0.256f), NormPt(0.204f, 0.270f), NormPt(0.214f, 0.236f))
        )
    )
    BodySide.BACK to BodyRegion.BACK -> listOf(
        listOf(
            NormPt(0.500f, 0.138f), NormPt(0.388f, 0.162f), NormPt(0.342f, 0.200f), NormPt(0.422f, 0.264f),
            NormPt(0.500f, 0.286f), NormPt(0.578f, 0.264f), NormPt(0.658f, 0.200f), NormPt(0.612f, 0.162f)
        )
    ) + bilateralAll(
        listOf(
            listOf(NormPt(0.408f, 0.232f), NormPt(0.324f, 0.224f), NormPt(0.304f, 0.278f), NormPt(0.388f, 0.296f), NormPt(0.426f, 0.268f)),
            listOf(NormPt(0.436f, 0.282f), NormPt(0.302f, 0.278f), NormPt(0.284f, 0.335f), NormPt(0.320f, 0.415f), NormPt(0.404f, 0.438f), NormPt(0.432f, 0.365f)),
            listOf(NormPt(0.490f, 0.298f), NormPt(0.440f, 0.306f), NormPt(0.436f, 0.428f), NormPt(0.490f, 0.442f))
        )
    )
    BodySide.BACK to BodyRegion.TRICEPS -> bilateralAll(
        listOf(
            listOf(NormPt(0.206f, 0.274f), NormPt(0.162f, 0.274f), NormPt(0.140f, 0.338f), NormPt(0.172f, 0.368f), NormPt(0.206f, 0.328f)),
            listOf(NormPt(0.258f, 0.264f), NormPt(0.214f, 0.276f), NormPt(0.184f, 0.362f), NormPt(0.218f, 0.364f), NormPt(0.250f, 0.312f))
        )
    )
    BodySide.BACK to BodyRegion.FOREARMS -> bilateralAll(
        listOf(
            listOf(NormPt(0.162f, 0.372f), NormPt(0.126f, 0.374f), NormPt(0.090f, 0.456f), NormPt(0.114f, 0.468f), NormPt(0.146f, 0.415f)),
            listOf(NormPt(0.194f, 0.376f), NormPt(0.166f, 0.378f), NormPt(0.124f, 0.466f), NormPt(0.142f, 0.474f), NormPt(0.178f, 0.422f))
        )
    )
    BodySide.BACK to BodyRegion.GLUTES -> bilateralAll(
        listOf(
            listOf(NormPt(0.486f, 0.448f), NormPt(0.332f, 0.440f), NormPt(0.296f, 0.478f), NormPt(0.428f, 0.482f)),
            listOf(NormPt(0.486f, 0.486f), NormPt(0.312f, 0.482f), NormPt(0.278f, 0.532f), NormPt(0.322f, 0.570f), NormPt(0.446f, 0.562f), NormPt(0.486f, 0.532f))
        )
    )
    BodySide.BACK to BodyRegion.HAMSTRINGS -> bilateralAll(
        listOf(
            listOf(NormPt(0.372f, 0.576f), NormPt(0.302f, 0.576f), NormPt(0.282f, 0.652f), NormPt(0.318f, 0.716f), NormPt(0.366f, 0.708f)),
            listOf(NormPt(0.448f, 0.574f), NormPt(0.382f, 0.578f), NormPt(0.378f, 0.708f), NormPt(0.422f, 0.716f), NormPt(0.446f, 0.646f))
        )
    )
    BodySide.BACK to BodyRegion.CALVES -> bilateralAll(
        listOf(
            listOf(NormPt(0.342f, 0.742f), NormPt(0.296f, 0.752f), NormPt(0.282f, 0.818f), NormPt(0.324f, 0.876f), NormPt(0.346f, 0.838f)),
            listOf(NormPt(0.408f, 0.746f), NormPt(0.352f, 0.744f), NormPt(0.354f, 0.842f), NormPt(0.372f, 0.878f), NormPt(0.410f, 0.808f))
        )
    )
    else -> emptyList()
}

private fun smoothPolygonPath(points: List<NormPt>, width: Float, height: Float): Path {
    val path = Path()
    if (points.size < 3) return path
    val last = points.last()
    val first = points.first()
    path.moveTo((last.x + first.x) * 0.5f * width, (last.y + first.y) * 0.5f * height)
    for (i in points.indices) {
        val current = points[i]
        val next = points[(i + 1) % points.size]
        path.quadraticTo(
            current.x * width,
            current.y * height,
            (current.x + next.x) * 0.5f * width,
            (current.y + next.y) * 0.5f * height
        )
    }
    path.close()
    return path
}

private fun headOutlinePath(w: Float, h: Float): Path = Path().apply {
    moveTo(0.50f * w, 0.018f * h)
    cubicTo(0.575f * w, 0.018f * h, 0.620f * w, 0.036f * h, 0.618f * w, 0.064f * h)
    cubicTo(0.616f * w, 0.095f * h, 0.592f * w, 0.114f * h, 0.562f * w, 0.118f * h)
    quadraticTo(0.50f * w, 0.130f * h, 0.438f * w, 0.118f * h)
    cubicTo(0.408f * w, 0.114f * h, 0.384f * w, 0.095f * h, 0.382f * w, 0.064f * h)
    cubicTo(0.380f * w, 0.036f * h, 0.425f * w, 0.018f * h, 0.50f * w, 0.018f * h)
    close()
}

private fun bodyShellOutlinePath(w: Float, h: Float): Path = Path().apply {
    moveTo(0.432f * w, 0.120f * h)
    quadraticTo(0.426f * w, 0.140f * h, 0.398f * w, 0.152f * h)
    quadraticTo(0.285f * w, 0.158f * h, 0.195f * w, 0.184f * h)
    quadraticTo(0.152f * w, 0.212f * h, 0.145f * w, 0.255f * h)
    quadraticTo(0.126f * w, 0.300f * h, 0.118f * w, 0.345f * h)
    quadraticTo(0.092f * w, 0.395f * h, 0.080f * w, 0.448f * h)
    quadraticTo(0.056f * w, 0.478f * h, 0.052f * w, 0.510f * h)
    quadraticTo(0.062f * w, 0.532f * h, 0.086f * w, 0.528f * h)
    quadraticTo(0.106f * w, 0.518f * h, 0.118f * w, 0.492f * h)
    quadraticTo(0.156f * w, 0.445f * h, 0.182f * w, 0.390f * h)
    quadraticTo(0.222f * w, 0.335f * h, 0.258f * w, 0.278f * h)
    quadraticTo(0.272f * w, 0.336f * h, 0.292f * w, 0.390f * h)
    quadraticTo(0.304f * w, 0.418f * h, 0.298f * w, 0.446f * h)
    quadraticTo(0.248f * w, 0.496f * h, 0.248f * w, 0.562f * h)
    quadraticTo(0.246f * w, 0.630f * h, 0.268f * w, 0.695f * h)
    quadraticTo(0.278f * w, 0.718f * h, 0.280f * w, 0.742f * h)
    quadraticTo(0.254f * w, 0.778f * h, 0.266f * w, 0.818f * h)
    quadraticTo(0.274f * w, 0.870f * h, 0.290f * w, 0.916f * h)
    quadraticTo(0.268f * w, 0.946f * h, 0.254f * w, 0.968f * h)
    quadraticTo(0.302f * w, 0.980f * h, 0.356f * w, 0.974f * h)
    quadraticTo(0.376f * w, 0.952f * h, 0.382f * w, 0.922f * h)
    quadraticTo(0.402f * w, 0.868f * h, 0.412f * w, 0.808f * h)
    quadraticTo(0.422f * w, 0.768f * h, 0.412f * w, 0.735f * h)
    quadraticTo(0.446f * w, 0.642f * h, 0.466f * w, 0.542f * h)
    quadraticTo(0.500f * w, 0.520f * h, 0.534f * w, 0.542f * h)
    quadraticTo(0.554f * w, 0.642f * h, 0.588f * w, 0.735f * h)
    quadraticTo(0.578f * w, 0.768f * h, 0.588f * w, 0.808f * h)
    quadraticTo(0.598f * w, 0.868f * h, 0.618f * w, 0.922f * h)
    quadraticTo(0.624f * w, 0.952f * h, 0.644f * w, 0.974f * h)
    quadraticTo(0.698f * w, 0.980f * h, 0.746f * w, 0.968f * h)
    quadraticTo(0.732f * w, 0.946f * h, 0.710f * w, 0.916f * h)
    quadraticTo(0.726f * w, 0.870f * h, 0.734f * w, 0.818f * h)
    quadraticTo(0.746f * w, 0.778f * h, 0.720f * w, 0.742f * h)
    quadraticTo(0.722f * w, 0.718f * h, 0.732f * w, 0.695f * h)
    quadraticTo(0.754f * w, 0.630f * h, 0.752f * w, 0.562f * h)
    quadraticTo(0.752f * w, 0.496f * h, 0.702f * w, 0.446f * h)
    quadraticTo(0.696f * w, 0.418f * h, 0.708f * w, 0.390f * h)
    quadraticTo(0.728f * w, 0.336f * h, 0.742f * w, 0.278f * h)
    quadraticTo(0.778f * w, 0.335f * h, 0.818f * w, 0.390f * h)
    quadraticTo(0.844f * w, 0.445f * h, 0.882f * w, 0.492f * h)
    quadraticTo(0.894f * w, 0.518f * h, 0.914f * w, 0.528f * h)
    quadraticTo(0.938f * w, 0.532f * h, 0.948f * w, 0.510f * h)
    quadraticTo(0.944f * w, 0.478f * h, 0.920f * w, 0.448f * h)
    quadraticTo(0.908f * w, 0.395f * h, 0.882f * w, 0.345f * h)
    quadraticTo(0.874f * w, 0.300f * h, 0.855f * w, 0.255f * h)
    quadraticTo(0.848f * w, 0.212f * h, 0.805f * w, 0.184f * h)
    quadraticTo(0.715f * w, 0.158f * h, 0.602f * w, 0.152f * h)
    quadraticTo(0.574f * w, 0.140f * h, 0.568f * w, 0.120f * h)
    close()
}

private fun pointInPolygon(x: Float, y: Float, poly: List<NormPt>): Boolean {
    var inside = false
    var j = poly.size - 1
    for (i in poly.indices) {
        val xi = poly[i].x
        val yi = poly[i].y
        val xj = poly[j].x
        val yj = poly[j].y
        val intersects = ((yi > y) != (yj > y)) && (x < (xj - xi) * (y - yi) / ((yj - yi).takeIf { it != 0f } ?: 1e-6f) + xi)
        if (intersects) inside = !inside
        j = i
    }
    return inside
}

@Composable
fun AnatomicalBodyCanvas(
    side: BodySide,
    snapshot: BodyRecoverySnapshot,
    selected: BodyRegion?,
    modifier: Modifier = Modifier,
    onSelect: ((BodyRegion) -> Unit)? = null
) {
    val regions = if (side == BodySide.FRONT) frontRegions else backRegions
    val ink = Theme.ink
    val accent = Theme.accent
    val accentDeep = Theme.accentDeep
    val warning = Theme.warning
    val success = Theme.success

    val tapModifier = if (onSelect != null) {
        Modifier.pointerInput(side, regions) {
            detectTapGestures { offset ->
                if (size.width <= 0 || size.height <= 0) return@detectTapGestures
                val nx = offset.x / size.width.toFloat()
                val ny = offset.y / size.height.toFloat()
                val hit = regions.asReversed().firstOrNull { region ->
                    musclePolygons(region, side).any { poly -> pointInPolygon(nx, ny, poly) }
                }
                if (hit != null) onSelect(hit)
            }
        }
    } else {
        Modifier
    }

    Canvas(modifier.aspectRatio(0.48f).then(tapModifier)) {
        val w = size.width
        val h = size.height
        val lineScale = max(0.45f, min(1.3f, h / 180f))

        val shellBrush = Brush.verticalGradient(listOf(ink.copy(alpha = 0.105f), ink.copy(alpha = 0.048f)))
        val shellRim = ink.copy(alpha = 0.16f)
        val head = headOutlinePath(w, h)
        val body = bodyShellOutlinePath(w, h)

        drawPath(head, shellBrush)
        drawPath(head, shellRim, style = Stroke(width = max(0.55f, 0.9f * lineScale)))
        drawPath(body, shellBrush)
        drawPath(body, shellRim, style = Stroke(width = max(0.55f, 0.9f * lineScale)))
        if (side == BodySide.BACK) {
            drawLine(
                color = Color.Black.copy(alpha = 0.26f),
                start = Offset(w * 0.5f, h * 0.145f),
                end = Offset(w * 0.5f, h * 0.495f),
                strokeWidth = max(0.6f, 1.1f * lineScale)
            )
        }

        val darkSeam = Color.Black.copy(alpha = 0.34f)
        val seamWidth = max(0.45f, 0.75f * lineScale)

        for (region in regions) {
            val state = snapshot.state(region)
            val isSelected = selected == region
            val fill = when {
                state.recoveryPercent < 55 -> Brush.linearGradient(
                    listOf(accent.copy(alpha = 0.98f), accentDeep.copy(alpha = 0.86f))
                )
                state.recoveryPercent < 85 -> Brush.linearGradient(
                    listOf(warning.copy(alpha = 0.90f), warning.copy(alpha = 0.60f))
                )
                state.weeklySets >= 1.0 -> Brush.linearGradient(
                    listOf(success.copy(alpha = 0.46f), success.copy(alpha = 0.22f))
                )
                else -> Brush.linearGradient(
                    listOf(ink.copy(alpha = 0.20f), ink.copy(alpha = 0.10f))
                )
            }
            val rimColor = when {
                isSelected -> ink
                state.inTodayPlan -> accent.copy(alpha = 0.72f)
                state.recoveryPercent < 55 -> Color.White.copy(alpha = 0.24f)
                state.recoveryPercent < 85 -> Color.White.copy(alpha = 0.16f)
                state.weeklySets >= 1.0 -> success.copy(alpha = 0.28f)
                else -> ink.copy(alpha = 0.06f)
            }
            val rimWidth = when {
                isSelected -> max(1.1f, 1.8f * lineScale)
                state.inTodayPlan -> max(0.65f, 1.0f * lineScale)
                else -> max(0.25f, 0.45f * lineScale)
            }

            for (poly in musclePolygons(region, side)) {
                val path = smoothPolygonPath(poly, w, h)
                drawPath(path, fill)
                drawPath(path, darkSeam, style = Stroke(width = seamWidth))
                if (rimWidth > 0f) {
                    drawPath(path, rimColor, style = Stroke(width = rimWidth))
                }
            }
        }
    }
}

private data class TelemetryMetricData(
    val value: String,
    val label: String,
    val progress: Float,
    val color: Color
)

private fun telemetrySlotIcon(slot: HomeTelemetrySlot) = when (slot) {
    HomeTelemetrySlot.STEPS -> Icons.AutoMirrored.Filled.DirectionsWalk
    HomeTelemetrySlot.PLAN -> Icons.Filled.TrackChanges
    HomeTelemetrySlot.VOLUME -> Icons.Filled.FitnessCenter
    HomeTelemetrySlot.PROTEIN -> Icons.Filled.Restaurant
    HomeTelemetrySlot.READINESS -> Icons.Filled.AccessibilityNew
    HomeTelemetrySlot.STREAK -> Icons.Filled.LocalFireDepartment
}

@Composable
private fun rememberTelemetryMetric(
    slot: HomeTelemetrySlot,
    profile: ProgramProfile,
    snapshot: BodyRecoverySnapshot,
    today: LocalDate
): TelemetryMetricData {
    val context = LocalContext.current
    val nutrition = NutritionStore.get(context)
    return when (slot) {
        HomeTelemetrySlot.PLAN -> {
            val goal = remember(profile, today) { profile.weekGoal(today) }
            TelemetryMetricData(
                value = "${goal.first}/${goal.second}",
                label = L(slot.shortLabel),
                progress = (goal.first.toFloat() / max(goal.second, 1).toFloat()).coerceIn(0f, 1f),
                color = Theme.accent
            )
        }
        HomeTelemetrySlot.VOLUME -> {
            val weekVol = remember(profile, today) { WeeklyStatsBuilder.stats(profile, today).volumeKg }
            val prevVolTarget = remember(profile, today) {
                max(8_000.0, WeeklyStatsBuilder.stats(profile, today.minusDays(7)).volumeKg)
            }
            val text = if (weekVol >= 1000.0) {
                String.format(java.util.Locale.ROOT, "%.1fт", weekVol / 1000.0).replace('.', ',')
            } else {
                weekVol.roundToInt().toString()
            }
            TelemetryMetricData(
                value = text,
                label = L(slot.shortLabel),
                progress = (weekVol / max(prevVolTarget, 1.0)).toFloat().coerceIn(0f, 1f),
                color = Theme.accentDeep
            )
        }
        HomeTelemetrySlot.PROTEIN -> {
            val eaten = remember(nutrition.data, today) {
                LimarMethod.entries(nutrition.data.entries, today).sumOf { it.nutrients.protein }
            }
            val target = nutrition.data.plan?.target?.protein?.takeIf { it > 10.0 } ?: 120.0
            TelemetryMetricData(
                value = "${eaten.roundToInt()}г",
                label = L(slot.shortLabel),
                progress = (eaten / max(target, 1.0)).toFloat().coerceIn(0f, 1f),
                color = Theme.success
            )
        }
        HomeTelemetrySlot.READINESS -> {
            val readyColor = when {
                snapshot.readinessScore >= 82 -> Theme.success
                snapshot.readinessScore >= 60 -> Theme.warning
                else -> Theme.accent
            }
            TelemetryMetricData(
                value = "${snapshot.readinessScore}%",
                label = L(slot.shortLabel),
                progress = (snapshot.readinessScore / 100f).coerceIn(0f, 1f),
                color = readyColor
            )
        }
        HomeTelemetrySlot.STEPS -> {
            val steps = StepsTracker.todaySteps
            val goal = StepsTracker.dailyGoal.coerceAtLeast(1)
            val text = if (steps >= 1000) {
                val formatted = String.format(java.util.Locale.US, "%.1f", steps / 1000.0)
                (if (L10n.isEnglish) formatted else formatted.replace('.', ',')) + (if (L10n.isEnglish) "k" else "к")
            } else {
                steps.toString()
            }
            TelemetryMetricData(
                value = text,
                label = L(slot.shortLabel),
                progress = (steps.toFloat() / goal.toFloat()).coerceIn(0f, 1f),
                color = if (steps >= goal) Theme.success else Theme.accent
            )
        }
        HomeTelemetrySlot.STREAK -> {
            val weeks = remember(profile.completionLog, profile.frozenWeeks, profile.pauseStartEpochDay, today) {
                profile.calendarStreak(today).weeks
            }
            TelemetryMetricData(
                value = "$weeks ${L("нед")}",
                label = L(slot.shortLabel),
                progress = if (weeks > 0) (weeks / 4f).coerceIn(0f, 1f) else 0.05f,
                color = Theme.accent
            )
        }
    }
}

@Composable
fun HomeTelemetryStrip(
    profile: ProgramProfile,
    snapshot: BodyRecoverySnapshot,
    rawSlots: String = "",
    today: LocalDate = LocalDate.now(),
    onTapPlan: () -> Unit = {},
    onTapVolume: () -> Unit = {},
    onTapProtein: (() -> Unit)? = null,
    onTapBody: () -> Unit = {},
    onTapSteps: () -> Unit = {},
    onTapStreak: () -> Unit = {},
    onCustomize: ((Int) -> Unit)? = null
) {
    val context = LocalContext.current
    val haptics = rememberHapticEngine()
    val nutrition = NutritionStore.get(context)
    val hasProteinToday = remember(nutrition.data, today) {
        val eaten = LimarMethod.entries(nutrition.data.entries, today).sumOf { it.nutrients.protein }
        val target = nutrition.data.plan?.target?.protein
        (target != null && target > 10.0) || eaten > 0.0
    }
    val slots = remember(rawSlots, hasProteinToday) {
        HomeTelemetrySlot.resolve(rawSlots, hasProteinToday)
    }

    androidx.compose.runtime.LaunchedEffect(slots) {
        if (HomeTelemetrySlot.STEPS in slots) {
            StepsTracker.startIfAuthorized(context)
        }
    }

    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        slots.forEachIndexed { idx, slot ->
            val data = rememberTelemetryMetric(slot, profile, snapshot, today)
            TelemetryPill(
                value = data.value,
                label = data.label,
                progress = data.progress,
                color = data.color,
                modifier = Modifier.weight(1f),
                onClick = {
                    haptics.light()
                    when (slot) {
                        HomeTelemetrySlot.PLAN -> onTapPlan()
                        HomeTelemetrySlot.VOLUME -> onTapVolume()
                        HomeTelemetrySlot.PROTEIN -> onTapProtein?.invoke()
                        HomeTelemetrySlot.READINESS -> onTapBody()
                        HomeTelemetrySlot.STEPS -> onTapSteps()
                        HomeTelemetrySlot.STREAK -> onTapStreak()
                    }
                },
                onLongClick = onCustomize?.let { open ->
                    {
                        haptics.medium()
                        open(idx)
                    }
                }
            )
        }
    }
}

@Composable
private fun TelemetryPill(
    value: String,
    label: String,
    progress: Float,
    color: Color,
    modifier: Modifier = Modifier,
    isSelected: Boolean = false,
    onClick: (() -> Unit)? = null,
    onLongClick: (() -> Unit)? = null
) {
    val animatedProgress by animateFloatAsState(
        targetValue = max(0.05f, progress),
        animationSpec = tween(260),
        label = "telemetry"
    )
    val track = Theme.ink.copy(alpha = 0.10f)
    val clickableMod = when {
        onClick != null && onLongClick != null -> Modifier.combinedClickable(onClick = onClick, onLongClick = onLongClick)
        onClick != null -> Modifier.pressable(onClick = onClick)
        else -> Modifier
    }
    val borderMod = if (isSelected) Modifier.border(1.8.dp, Theme.accent, RoundedCornerShape(16.dp)) else Modifier

    Row(
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .background(Theme.surface)
            .then(borderMod)
            .then(clickableMod)
            .padding(horizontal = 10.dp, vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Canvas(Modifier.size(24.dp)) {
            val stroke = 3.dp.toPx()
            drawArc(
                color = track,
                startAngle = 0f,
                sweepAngle = 360f,
                useCenter = false,
                style = Stroke(width = stroke, cap = StrokeCap.Round)
            )
            drawArc(
                color = color,
                startAngle = -90f,
                sweepAngle = 360f * animatedProgress,
                useCenter = false,
                style = Stroke(width = stroke, cap = StrokeCap.Round)
            )
        }
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = value,
                color = Theme.ink,
                fontSize = 13.5.sp,
                fontWeight = FontWeight.Black,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                text = label,
                color = Theme.ink.copy(alpha = 0.48f),
                fontSize = 8.5.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = 0.6.sp,
                maxLines = 1
            )
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HomeTelemetryPickerSheet(
    profile: ProgramProfile,
    snapshot: BodyRecoverySnapshot,
    rawSlots: String,
    initialPosition: Int = 0,
    today: LocalDate = LocalDate.now(),
    onSave: (String) -> Unit,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val haptics = rememberHapticEngine()
    val nutrition = NutritionStore.get(context)
    val hasProteinToday = remember(nutrition.data, today) {
        val eaten = LimarMethod.entries(nutrition.data.entries, today).sumOf { it.nutrients.protein }
        val target = nutrition.data.plan?.target?.protein
        (target != null && target > 10.0) || eaten > 0.0
    }
    var selectedPosition by remember(initialPosition) { mutableStateOf(initialPosition.coerceIn(0, 2)) }
    val slots = remember(rawSlots, hasProteinToday) {
        HomeTelemetrySlot.resolve(rawSlots, hasProteinToday)
    }

    androidx.compose.runtime.LaunchedEffect(Unit) {
        StepsTracker.startIfAuthorized(context)
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = Theme.canvas
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp)
                .padding(bottom = 28.dp)
                .navigationBarsPadding(),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(L("Верхние виджеты"), color = Theme.ink, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.weight(1f))
                Text(
                    L("Готово"),
                    color = Theme.accent,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.pressable(onClick = onDismiss).padding(horizontal = 6.dp, vertical = 4.dp)
                )
            }

            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(L("ПРЕДПРОСМОТР"), color = Theme.ink.copy(alpha = 0.45f), fontSize = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.0.sp)
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    slots.forEachIndexed { idx, slot ->
                        val data = rememberTelemetryMetric(slot, profile, snapshot, today)
                        TelemetryPill(
                            value = data.value,
                            label = data.label,
                            progress = data.progress,
                            color = data.color,
                            isSelected = selectedPosition == idx,
                            modifier = Modifier.weight(1f),
                            onClick = {
                                haptics.selection()
                                selectedPosition = idx
                            }
                        )
                    }
                }
                Text(
                    L("Выбрано место №${selectedPosition + 1} — нажми на показатель ниже, чтобы поставить его сюда."),
                    color = Theme.ink.copy(alpha = 0.5f),
                    fontSize = 12.sp
                )
            }

            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(L("ПОКАЗАТЕЛИ"), color = Theme.ink.copy(alpha = 0.45f), fontSize = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.0.sp)
                Column(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(20.dp))
                        .background(Theme.surface)
                ) {
                    HomeTelemetrySlot.entries.forEachIndexed { idx, option ->
                        val assignedPos = slots.indexOf(option).takeIf { it >= 0 }
                        val data = rememberTelemetryMetric(option, profile, snapshot, today)
                        val isActivePos = assignedPos == selectedPosition
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable {
                                    haptics.selection()
                                    val updated = HomeTelemetrySlot.assign(slots, selectedPosition, option)
                                    onSave(HomeTelemetrySlot.encode(updated))
                                    if (option == HomeTelemetrySlot.STEPS) {
                                        StepsTracker.startIfAuthorized(context)
                                    }
                                }
                                .padding(horizontal = 14.dp, vertical = 11.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(34.dp)
                                    .clip(RoundedCornerShape(10.dp))
                                    .background(if (isActivePos) Theme.accent else data.color.copy(alpha = 0.14f)),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(
                                    imageVector = telemetrySlotIcon(option),
                                    contentDescription = null,
                                    tint = if (isActivePos) Color.White else data.color,
                                    modifier = Modifier.size(18.dp)
                                )
                            }
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                                Text(L(option.fullTitle), color = Theme.ink, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                                Text(data.value, color = Theme.ink.copy(alpha = 0.52f), fontSize = 12.sp)
                            }
                            if (assignedPos != null) {
                                Box(
                                    modifier = Modifier
                                        .size(24.dp)
                                        .clip(CircleShape)
                                        .background(if (isActivePos) Theme.accent else Theme.accent.copy(alpha = 0.14f)),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text(
                                        text = "${assignedPos + 1}",
                                        color = if (isActivePos) Color.White else Theme.accent,
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.Black
                                    )
                                }
                            }
                        }
                        if (idx < HomeTelemetrySlot.entries.lastIndex) {
                            HorizontalDivider(Modifier.padding(start = 60.dp), color = Theme.ink.copy(alpha = 0.07f))
                        }
                    }
                }
            }

            if (rawSlots.isNotEmpty()) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(44.dp)
                        .clip(RoundedCornerShape(14.dp))
                        .background(Theme.ink.copy(alpha = 0.06f))
                        .pressable {
                            haptics.selection()
                            onSave("")
                        },
                    contentAlignment = Alignment.Center
                ) {
                    Text(L("Сбросить по умолчанию"), color = Theme.ink.copy(alpha = 0.65f), fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }
    }
}

@Composable
fun BodyRecoveryPreviewCard(
    snapshot: BodyRecoverySnapshot,
    modifier: Modifier = Modifier,
    onOpen: () -> Unit,
    onMoodChanged: (ReadinessMood?) -> Unit = {}
) {
    val haptics = rememberHapticEngine()
    val readyColor = when {
        snapshot.readinessScore >= 82 -> Theme.success
        snapshot.readinessScore >= 60 -> Theme.warning
        else -> Theme.accent
    }
    val highlights = remember(snapshot) {
        when {
            snapshot.mostFatigued.isNotEmpty() -> snapshot.mostFatigued
            snapshot.todayPrimary.isNotEmpty() -> snapshot.todayPrimary.take(3).map { snapshot.state(it) }
            else -> snapshot.orderedStates.take(3)
        }
    }

    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(20.dp))
            .background(Theme.surface)
            .padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .pressable {
                    haptics.light()
                    onOpen()
                },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                AnatomicalBodyCanvas(BodySide.FRONT, snapshot, selected = null, modifier = Modifier.height(84.dp))
                AnatomicalBodyCanvas(BodySide.BACK, snapshot, selected = null, modifier = Modifier.height(84.dp))
            }

            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Text(
                        text = "Восстановление мышц",
                        color = Theme.accent,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Bold,
                        letterSpacing = 1.0.sp
                    )
                    Spacer(Modifier.weight(1f))
                    Box(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(readyColor.copy(alpha = 0.14f))
                            .padding(horizontal = 7.dp, vertical = 2.dp)
                    ) {
                        Text(
                            text = "${snapshot.readinessScore}%",
                            color = readyColor,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Black
                        )
                    }
                    Icon(
                        imageVector = Icons.Filled.ChevronRight,
                        contentDescription = null,
                        tint = Theme.ink.copy(alpha = 0.38f),
                        modifier = Modifier.size(15.dp)
                    )
                }

                Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
                    highlights.take(3).forEach { item ->
                        val color = when {
                            item.recoveryPercent < 55 -> Theme.accent
                            item.recoveryPercent < 85 -> Theme.warning
                            else -> Theme.success
                        }
                        Column(verticalArrangement = Arrangement.spacedBy(2.5.dp)) {
                            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    text = item.region.title,
                                    color = Theme.ink,
                                    fontSize = 11.5.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f)
                                )
                                Text(
                                    text = "${item.recoveryPercent}%",
                                    color = color,
                                    fontSize = 10.5.sp,
                                    fontWeight = FontWeight.Bold
                                )
                            }
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(4.dp)
                                    .clip(CircleShape)
                                    .background(Theme.ink.copy(alpha = 0.08f))
                            ) {
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth((item.recoveryPercent / 100f).coerceIn(0f, 1f))
                                        .height(4.dp)
                                        .clip(CircleShape)
                                        .background(color)
                                )
                            }
                        }
                    }
                }
            }
        }

        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Text(
                text = "Самочувствие:",
                color = Theme.ink.copy(alpha = 0.5f),
                fontSize = 10.5.sp,
                fontWeight = FontWeight.SemiBold
            )
            Spacer(Modifier.weight(1f))
            ReadinessMood.entries.forEach { mood ->
                val active = snapshot.checkin == mood
                Box(
                    modifier = Modifier
                        .size(width = 34.dp, height = 26.dp)
                        .clip(CircleShape)
                        .background(if (active) Theme.accent else Theme.ink.copy(alpha = 0.07f))
                        .pressable {
                            haptics.selection()
                            onMoodChanged(if (active) null else mood)
                        },
                    contentAlignment = Alignment.Center
                ) {
                    Text(mood.emoji, fontSize = 13.sp)
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BodyRecoverySheet(
    profile: ProgramProfile,
    today: LocalDate = LocalDate.now(),
    onChanged: () -> Unit = {},
    onStartFreshWorkout: ((WorkoutTemplate) -> Unit)? = null,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val haptics = rememberHapticEngine()
    var checkin by remember(today) { mutableStateOf(ReadinessMood.today(context, today)) }
    val snapshot = remember(profile, today, checkin) {
        MuscleRecoveryEngine.snapshot(profile, today, checkin)
    }
    var selected by remember {
        mutableStateOf(snapshot.mostFatigued.firstOrNull()?.region ?: snapshot.todayPrimary.firstOrNull() ?: BodyRegion.CHEST)
    }
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = Theme.canvas
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp)
                .padding(bottom = 24.dp)
                .navigationBarsPadding(),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text("Карта тела", color = Theme.ink, fontSize = 20.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.weight(1f))
                Text(
                    text = "Готово",
                    color = Theme.accent,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.clickable(onClick = onDismiss).padding(4.dp)
                )
            }

            // Readiness hero card
            val ringColor = when {
                snapshot.readinessScore >= 82 -> Theme.success
                snapshot.readinessScore >= 60 -> Theme.warning
                else -> Theme.accent
            }
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(22.dp))
                    .background(Theme.surface)
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(16.dp)
                ) {
                    val track = Theme.ink.copy(alpha = 0.10f)
                    val animScore by animateFloatAsState(snapshot.readinessScore / 100f, tween(300), label = "ready")
                    Box(Modifier.size(78.dp), contentAlignment = Alignment.Center) {
                        Canvas(Modifier.size(78.dp)) {
                            val stroke = 9.dp.toPx()
                            drawArc(track, 0f, 360f, false, style = Stroke(stroke, cap = StrokeCap.Round))
                            drawArc(ringColor, -90f, 360f * animScore, false, style = Stroke(stroke, cap = StrokeCap.Round))
                        }
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Text("${snapshot.readinessScore}", color = Theme.ink, fontSize = 24.sp, fontWeight = FontWeight.Black)
                            Text("ИЗ 100", color = Theme.ink.copy(alpha = 0.5f), fontSize = 8.5.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text("ГОТОВНОСТЬ ДНЯ", color = ringColor, fontSize = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.0.sp)
                        Text(snapshot.readinessLabel, color = Theme.ink, fontSize = 19.sp, fontWeight = FontWeight.ExtraBold)
                        Text(
                            "Восстановлено групп: ${snapshot.readyCount} из ${BodyRegion.entries.size}",
                            color = Theme.ink.copy(alpha = 0.58f),
                            fontSize = 12.5.sp
                        )
                    }
                }

                HorizontalDivider(color = Theme.ink.copy(alpha = 0.08f))

                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("Как самочувствие сегодня?", color = Theme.ink.copy(alpha = 0.65f), fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        ReadinessMood.entries.forEach { mood ->
                            val active = checkin == mood
                            Column(
                                modifier = Modifier
                                    .weight(1f)
                                    .clip(RoundedCornerShape(13.dp))
                                    .background(if (active) Theme.accent else Theme.ink.copy(alpha = 0.06f))
                                    .pressable {
                                        haptics.selection()
                                        val next = if (active) null else mood
                                        checkin = next
                                        ReadinessMood.saveToday(context, next, today)
                                        onChanged()
                                    }
                                    .padding(vertical = 8.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(2.dp)
                            ) {
                                Text(mood.emoji, fontSize = 18.sp)
                                Text(
                                    text = mood.title,
                                    color = if (active) Color.White else Theme.ink.copy(alpha = 0.75f),
                                    fontSize = 10.5.sp,
                                    fontWeight = if (active) FontWeight.Bold else FontWeight.Medium,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                        }
                    }
                }
            }

            // Interactive body map card
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(22.dp))
                    .background(Theme.surface)
                    .padding(16.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        AnatomicalBodyCanvas(
                            side = BodySide.FRONT,
                            snapshot = snapshot,
                            selected = selected,
                            modifier = Modifier.height(260.dp),
                            onSelect = {
                                haptics.selection()
                                selected = it
                            }
                        )
                        Text("СПЕРЕДИ", color = Theme.ink.copy(alpha = 0.45f), fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.0.sp)
                    }
                    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        AnatomicalBodyCanvas(
                            side = BodySide.BACK,
                            snapshot = snapshot,
                            selected = selected,
                            modifier = Modifier.height(260.dp),
                            onSelect = {
                                haptics.selection()
                                selected = it
                            }
                        )
                        Text("СЗАДИ", color = Theme.ink.copy(alpha = 0.45f), fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.0.sp)
                    }
                }

                Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
                    LegendDot(Theme.accent, "Нагрузка")
                    LegendDot(Theme.warning, "Восстановление")
                    LegendDot(Theme.success.copy(alpha = 0.65f), "Готова")
                }
            }

            if (onStartFreshWorkout != null) {
                val freshSummary = remember(snapshot) { MuscleRecoveryEngine.freshSummary(snapshot, limit = 3) }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(20.dp))
                        .background(Theme.surface)
                        .pressable {
                            haptics.medium()
                            val template = MuscleRecoveryEngine.freshWorkoutTemplate(profile, snapshot)
                            onDismiss()
                            onStartFreshWorkout(template)
                        }
                        .padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    Box(
                        modifier = Modifier
                            .size(38.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(Theme.accent),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Filled.Bolt, contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
                    }
                    Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text("Собрать тренировку на свежие", color = Theme.ink, fontSize = 15.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(freshSummary, color = Theme.success, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = Theme.ink.copy(alpha = 0.38f), modifier = Modifier.size(16.dp))
                }
            }

            // Inspector card
            MuscleInspectorCard(snapshot.state(selected))

            WeeklyMuscleSetsCard(profile)
            var showBalance by remember { mutableStateOf(false) }
            MuscleGroupsRadarCard(profile) { showBalance = true }
            if (showBalance) MuscleGroupsDetailDialog(profile) { showBalance = false }

            // All muscles list
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    "ВСЕ ГРУППЫ МЫШЦ",
                    color = Theme.ink.copy(alpha = 0.45f),
                    fontSize = 11.5.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = 1.0.sp,
                    modifier = Modifier.padding(start = 4.dp)
                )
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(20.dp))
                        .background(Theme.surface)
                ) {
                    val items = snapshot.orderedStates
                    items.forEachIndexed { index, item ->
                        val isSelected = selected == item.region
                        val color = when {
                            item.recoveryPercent < 55 -> Theme.accent
                            item.recoveryPercent < 85 -> Theme.warning
                            else -> Theme.success
                        }
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .background(if (isSelected) Theme.accent.copy(alpha = 0.08f) else Color.Transparent)
                                .clickable {
                                    haptics.selection()
                                    selected = item.region
                                }
                                .padding(horizontal = 14.dp, vertical = 11.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            Box(Modifier.size(9.dp).clip(CircleShape).background(color))
                            Text(
                                text = item.region.title,
                                color = Theme.ink,
                                fontSize = 14.5.sp,
                                fontWeight = if (isSelected) FontWeight.Bold else FontWeight.SemiBold,
                                modifier = Modifier.weight(1f)
                            )
                            Text("${item.weeklySetsRounded} подх.", color = Theme.ink.copy(alpha = 0.45f), fontSize = 12.sp)
                            Text("${item.recoveryPercent}%", color = color, fontSize = 14.sp, fontWeight = FontWeight.Bold)
                        }
                        if (index < items.lastIndex) {
                            HorizontalDivider(Modifier.padding(start = 35.dp), color = Theme.ink.copy(alpha = 0.08f))
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun LegendDot(color: Color, label: String) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        Box(Modifier.size(8.dp).clip(CircleShape).background(color))
        Text(label, color = Theme.ink.copy(alpha = 0.62f), fontSize = 11.sp, fontWeight = FontWeight.Medium)
    }
}

@Composable
private fun MuscleInspectorCard(state: MuscleRecoveryState) {
    val color = when {
        state.recoveryPercent < 55 -> Theme.accent
        state.recoveryPercent < 85 -> Theme.warning
        else -> Theme.success
    }
    val progress = (state.weeklySets / max(1.0, state.region.optimalWeeklyRange.last.toDouble())).toFloat().coerceIn(0f, 1f)
    val lastLabel = state.hoursSinceLastWork?.let { hours ->
        if (hours < 24.0) {
            "Последняя нагрузка: ${max(1, hours.roundToInt())} ч назад"
        } else {
            val days = max(1, (hours / 24.0).roundToInt())
            "Последняя нагрузка: $days ${RuPlural.word(days, "день", "дня", "дней")} назад"
        }
    } ?: "За последние 7 дней не нагружалась"

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(Theme.surface)
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(11.dp)
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(state.region.title, color = Theme.ink, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold)
                Text(lastLabel, color = Theme.ink.copy(alpha = 0.56f), fontSize = 12.sp)
            }
            Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("${state.recoveryPercent}%", color = color, fontSize = 22.sp, fontWeight = FontWeight.Black)
                Text(state.statusTitle, color = color, fontSize = 10.5.sp, fontWeight = FontWeight.Bold)
            }
        }

        if (state.inTodayPlan) {
            Row(
                modifier = Modifier
                    .clip(CircleShape)
                    .background(Theme.accent.copy(alpha = 0.12f))
                    .padding(horizontal = 10.dp, vertical = 5.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(5.dp)
            ) {
                Icon(Icons.Filled.Bolt, null, tint = Theme.accent, modifier = Modifier.size(13.dp))
                Text("В ближайшей запланированной тренировке", color = Theme.accent, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold)
            }
        }

        Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text("Объём за 7 дней", color = Theme.ink.copy(alpha = 0.65f), fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                Spacer(Modifier.weight(1f))
                Text(
                    "${state.weeklySetsRounded} / ${state.region.optimalWeeklyRange.first}–${state.region.optimalWeeklyRange.last} подх.",
                    color = Theme.ink,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold
                )
            }
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(7.dp)
                    .clip(CircleShape)
                    .background(Theme.ink.copy(alpha = 0.08f))
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth(if (progress > 0f) max(0.04f, progress) else 0f)
                        .height(7.dp)
                        .clip(CircleShape)
                        .background(color)
                )
            }
        }

        if (state.recentExercises.isNotEmpty()) {
            Text(
                L("Недавно: ") + state.recentExercises.joinToString(", "),
                color = Theme.ink.copy(alpha = 0.6f),
                fontSize = 12.sp,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}
