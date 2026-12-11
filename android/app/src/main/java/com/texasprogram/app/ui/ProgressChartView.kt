package com.texasprogram.app.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.model.CompletionRecord
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.formatWeight
import com.texasprogram.app.service.RuDate
import java.time.LocalDate

private data class ChartData(
    val series: List<Triple<String, Color, List<Pair<Long, Double>>>>,
    val minWeight: Double,
    val maxWeight: Double,
    val minDay: Long,
    val maxDay: Long
)

/// График рабочих весов по датам выполненных тренировок.
///
/// Рисуется вручную на Canvas: тянуть графическую библиотеку ради трёх линий незачем.
@Composable
fun ProgressChartView(records: List<CompletionRecord>, modifier: Modifier = Modifier) {
    val accent = Theme.accent
    val accentDeep = Theme.accentDeep
    val recordColor = Theme.record

    val chartData = remember(records, accent, accentDeep, recordColor) {
        val sorted = records.sortedBy { it.epochDay }
        val days = sorted.map { it.epochDay }.distinct()
        if (days.size < 2) null
        else {
            val series = listOf(
                Triple("Присед", accent, sorted.mapNotNull { r -> r.squat?.let { r.epochDay to it } }),
                Triple("Жим", accentDeep, sorted.mapNotNull { r -> r.bench?.let { r.epochDay to it } }),
                Triple("Тяга", recordColor, sorted.mapNotNull { r -> r.deadlift?.let { r.epochDay to it } })
            ).filter { it.third.size >= 2 }

            if (series.isEmpty()) null
            else {
                val allWeights = series.flatMap { it.third.map { point -> point.second } }
                val minWeight = allWeights.min()
                val maxWeight = allWeights.max()
                val minDay = days.first()
                val maxDay = days.last()
                ChartData(series, minWeight, maxWeight, minDay, maxDay)
            }
        }
    }

    val haptics = rememberHapticEngine()
    val hairline = Theme.hairline
    val guideColor = Theme.textSecondary.copy(alpha = 0.55f)
    var scrubbedDay by remember(chartData) { mutableStateOf<Long?>(null) }
    val reveal = remember(chartData) { Animatable(0f) }
    LaunchedEffect(chartData) {
        reveal.snapTo(0f)
        reveal.animateTo(1f, tween(650))
    }

    CardView(modifier) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text("Рабочие веса", color = Theme.textPrimary, fontSize = 18.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.weight(1f))
            if (scrubbedDay != null) {
                RollingText(
                    RuDate.shortDayMonth(LocalDate.ofEpochDay(scrubbedDay!!)),
                    TextStyle(color = Theme.accent, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                )
            }
        }

        if (chartData == null) {
            Text("Пока нечего показывать", color = Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
            Text(
                "График появится после двух отмеченных тренировок в разные дни.",
                color = Theme.textSecondary,
                fontSize = 12.sp
            )
            return@CardView
        }

        val (series, minWeight, maxWeight, minDay, maxDay) = chartData
        val distinctDays = remember(chartData) {
            series.flatMap { s -> s.third.map { it.first } }.distinct().sorted()
        }

        fun nearestDay(touchX: Float, width: Float): Long? {
            if (distinctDays.isEmpty()) return null
            if (maxDay == minDay) return distinctDays.first()
            var bestDay = distinctDays.first()
            var bestDist = Float.MAX_VALUE
            distinctDays.forEach { day ->
                val px = ((day - minDay).toFloat() / (maxDay - minDay).toFloat()) * width
                val dist = kotlin.math.abs(px - touchX)
                if (dist < bestDist) {
                    bestDist = dist
                    bestDay = day
                }
            }
            return bestDay
        }

        Canvas(
            Modifier
                .fillMaxWidth()
                .height(180.dp)
                .pointerInput(chartData) {
                    detectTapGestures { offset ->
                        val next = nearestDay(offset.x, size.width.toFloat())
                        if (next != null) {
                            val resolved = if (next == scrubbedDay) null else next
                            if (resolved != null) haptics.selection()
                            scrubbedDay = resolved
                        }
                    }
                }
                .pointerInput(chartData) {
                    detectHorizontalDragGestures(
                        onDragStart = { offset ->
                            val next = nearestDay(offset.x, size.width.toFloat())
                            if (next != null && next != scrubbedDay) {
                                haptics.selection()
                                scrubbedDay = next
                            }
                        },
                        onHorizontalDrag = { change, _ ->
                            change.consume()
                            val next = nearestDay(change.position.x, size.width.toFloat())
                            if (next != null && next != scrubbedDay) {
                                haptics.selection()
                                scrubbedDay = next
                            }
                        },
                        onDragEnd = { scrubbedDay = null },
                        onDragCancel = { scrubbedDay = null }
                    )
                }
        ) {
            fun x(day: Long): Float =
                if (maxDay == minDay) size.width / 2
                else ((day - minDay).toFloat() / (maxDay - minDay).toFloat()) * size.width

            fun y(weight: Double): Float {
                val span = (maxWeight - minWeight).takeIf { it > 0.5 } ?: 1.0
                val ratio = ((weight - minWeight) / span).toFloat()
                return size.height - ratio * (size.height - 12f) - 6f
            }

            // Горизонтальная сетка на четверти высоты.
            for (i in 0..3) {
                val gy = size.height * i / 3f
                drawLine(
                    hairline,
                    Offset(0f, gy),
                    Offset(size.width, gy),
                    strokeWidth = 1f
                )
            }

            if (scrubbedDay != null) {
                val sx = x(scrubbedDay!!)
                drawLine(
                    guideColor,
                    Offset(sx, 0f),
                    Offset(sx, size.height),
                    strokeWidth = 1.dp.toPx(),
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(8f, 6f))
                )
            }

            clipRect(right = size.width * reveal.value) {
                for ((_, color, points) in series) {
                    val path = Path()
                    points.forEachIndexed { index, (day, weight) ->
                        val px = x(day)
                        val py = y(weight)
                        if (index == 0) path.moveTo(px, py) else path.lineTo(px, py)
                    }
                    drawPath(path, color, style = Stroke(width = 5f, cap = StrokeCap.Round, join = StrokeJoin.Round))
                    points.forEach { (day, weight) ->
                        val center = Offset(x(day), y(weight))
                        if (day == scrubbedDay) {
                            drawCircle(color.copy(alpha = 0.25f), radius = 14f, center = center)
                            drawCircle(color, radius = 8f, center = center)
                        } else {
                            drawCircle(color, radius = 5f, center = center)
                        }
                    }
                }
            }
        }

        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            series.forEach { (name, color, points) ->
                val matchedWeight = scrubbedDay?.let { day -> points.firstOrNull { it.first == day }?.second }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    Spacer(Modifier.size(8.dp).clip(CircleShape).background(color))
                    if (matchedWeight != null) {
                        RollingText(
                            "$name ${formatWeight(matchedWeight)}",
                            TextStyle(color = Theme.textPrimary, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                        )
                    } else {
                        Text(name, color = Theme.textSecondary, fontSize = 11.sp)
                    }
                }
            }
            Spacer(Modifier.weight(1f))
            if (scrubbedDay == null) {
                Text("${minWeight.toInt()}–${maxWeight.toInt()} кг", color = Theme.textTertiary, fontSize = 11.sp)
            }
        }
    }
}

/// Список последних тренировок с датами.
@Composable
fun HistoryCard(
    records: List<CompletionRecord>,
    modifier: Modifier = Modifier,
    freeTitles: Map<Int, String> = emptyMap(),
    onEditDate: (CompletionRecord) -> Unit
) {
    val recent = remember(records) { records.sortedByDescending { it.epochDay }.take(8) }
    if (recent.isEmpty()) return

    CardView(modifier) {
        Text("Последние тренировки", color = Theme.textPrimary, fontSize = 18.sp, fontWeight = FontWeight.Bold)
        recent.forEach { record ->
            val date = LocalDate.ofEpochDay(record.epochDay)
            val editable = record.week != ProgramProfile.FREE_WEEK
            val edit = if (editable) Modifier.clickable(onClickLabel = "Изменить дату тренировки", role = Role.Button) {
                onEditDate(record)
            } else Modifier
            Row(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .background(Theme.surfaceSoft)
                    .then(edit)
                    .padding(horizontal = 10.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    RuDate.short(RuDate.weekdayOf(date)).uppercase(),
                    color = Theme.accent,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Black,
                    modifier = Modifier.width(24.dp)
                )
                Text(
                    if (!editable) freeTitles[record.day] ?: "Своя тренировка"
                    else "Неделя ${record.week} · день ${record.day}",
                    color = Theme.textPrimary,
                    fontSize = 12.sp
                )
                Spacer(Modifier.weight(1f))
                Text(RuDate.shortDayMonth(date), color = Theme.textSecondary, fontSize = 10.sp)
                if (editable) {
                    Spacer(Modifier.width(6.dp))
                    Icon(Icons.Filled.Edit, contentDescription = null, tint = Theme.textSecondary, modifier = Modifier.size(14.dp))
                }
            }
        }
    }
}
