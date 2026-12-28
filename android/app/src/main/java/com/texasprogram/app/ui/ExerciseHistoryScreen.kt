package com.texasprogram.app.ui

import com.texasprogram.app.model.historyTitle
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.History
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.model.ExerciseHistoryPoint
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.formatWeight

// Count one workout even if a movement appears in several blocks.
private fun workoutPoints(points: List<ExerciseHistoryPoint>): List<ExerciseHistoryPoint> =
    points.groupBy { point ->
        point.archiveKey?.let { "past:" + it.substringBefore('|') } ?: "${point.week}-${point.day}"
    }.values.map { group ->
        val first = group.first()
        if (group.size == 1) first else first.copy(
            planned = group.mapNotNull { it.planned }.maxOrNull(),
            entries = group.flatMap { it.entries }
        )
    }

/// Весь путь одного движения по текущему циклу.
///
/// Записанные подходы копились ради этого экрана: без него они лежат по дням
/// и увидеть, что присед за десять недель прибавил двадцать кило, нельзя.
@Composable
fun ExerciseHistoryScreen(
    profile: ProgramProfile,
    name: String,
    contentPadding: PaddingValues
) {
    val points = remember(profile, name) { workoutPoints(profile.fullHistory(name)) }

    LazyColumn(
        modifier = Modifier.fillMaxWidth(),
        contentPadding = contentPadding,
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        item(key = "title") { ScreenTitle(name) }

        if (points.isEmpty()) {
            item(key = "empty") {
                CardView(Modifier.appearIn(0)) {
                    Text("Здесь пока пусто", color = Theme.textPrimary, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                    Text(
                        "Нажми на счётчик подходов в карточке упражнения и впиши, сколько получилось. Ещё быстрее: «Всё прошло по плану» под таймером отдыха.",
                        color = Theme.textSecondary,
                        fontSize = 12.sp
                    )
                }
            }
            return@LazyColumn
        }

        item(key = "summary") { SummaryCard(points, Modifier.appearIn(0)) }
        item(key = "chart") { HistoryChart(profile, points, Modifier.appearIn(1)) }

        // Одно движение дважды в дне даёт две точки с одной датой — ключ с номером.
        itemsIndexed(points, key = { index, it -> "${it.week}-${it.day}-$index" }) { _, point ->
            val title = if (point.archiveKey == null) profile.historyTitle(point.week, point.day)
            else "Прошлый цикл · Неделя ${point.week}, день ${point.day}"
            PointRow(point, title)
        }
    }
}

/// Первый и последний рабочий вес: главный ответ этого экрана.
@Composable
private fun SummaryCard(points: List<ExerciseHistoryPoint>, modifier: Modifier = Modifier) {
    val first = points.first().best
    val last = points.last().best
    val delta = last - first

    HighlightCard(modifier) {
        Text(
            "ЛУЧШИЙ ПОДХОД",
            color = Theme.accent,
            fontSize = 11.sp,
            fontWeight = FontWeight.Bold,
            letterSpacing = 1.3.sp
        )
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(
                "${formatWeight(last)} кг",
                color = Theme.textPrimary,
                fontSize = 34.sp,
                fontWeight = FontWeight.Bold
            )
            if (delta != 0.0) {
                Text(
                    (if (delta > 0) "+" else "") + "${formatWeight(delta)} кг",
                    color = if (delta > 0) Theme.success else Theme.record,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.padding(bottom = 4.dp)
                )
            }
        }
        Text(
            if (delta > 0) "было ${formatWeight(first)} кг — за ${points.size} ${workoutWord(points.size)}"
            else "записано ${points.size} ${workoutWord(points.size)}",
            color = Theme.textSecondary,
            fontSize = 12.sp
        )
        Row(horizontalArrangement = Arrangement.spacedBy(18.dp)) {
            Stat("Всего подходов", "${points.sumOf { it.entries.size }}")
            Stat("Повторов", "${points.sumOf { it.totalReps }}")
        }
    }
}

@Composable
private fun Stat(title: String, value: String) {
    Column {
        Text(value, color = Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Bold)
        Text(title, color = Theme.textSecondary, fontSize = 11.sp)
    }
}

/// План пунктиром, факт точками: видно и то, что назначено, и то, что вышло.
@Composable
private fun HistoryChart(profile: ProgramProfile, points: List<ExerciseHistoryPoint>, modifier: Modifier = Modifier) {
    var scrubbedIndex by remember(points) { mutableStateOf<Int?>(null) }
    val haptics = rememberHapticEngine()
    val scrubbed = scrubbedIndex?.let { points.getOrNull(it) }
    val accent = Theme.accent
    val hairline = Theme.hairline
    val tertiary = Theme.textTertiary
    val guideColor = Theme.textSecondary.copy(alpha = 0.55f)

    CardView(modifier) {
        // Строим по порядковому номеру тренировки, как на iOS: свободные и шаблонные
        // тренировки имеют week == 0, а в одной неделе движение бывает дважды.
        fun position(index: Int) = index + 1
        val facts = points.mapIndexed { index, point -> position(index) to point.best }
        val plans = points.mapIndexedNotNull { index, point -> point.planned?.let { position(index) to it } }
        val all = facts.map { it.second } + plans.map { it.second }
        val minWeight = all.minOrNull() ?: 0.0
        val maxWeight = all.maxOrNull() ?: 1.0
        val minWeek = facts.minOf { it.first }
        val maxWeek = facts.maxOf { it.first }

        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(
                "Вес по тренировкам",
                color = Theme.textPrimary,
                fontSize = 18.sp,
                fontWeight = FontWeight.Bold
            )
            Spacer(Modifier.weight(1f))
            if (scrubbed != null) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    RollingText(
                        "${formatWeight(scrubbed.best)} кг",
                        TextStyle(fontFamily = Theme.fontFamily, color = Theme.accent, fontSize = 14.sp, fontWeight = FontWeight.Bold)
                    )
                    Text(
                        if (scrubbed.archiveKey == null) profile.historyTitle(scrubbed.week, scrubbed.day)
                        else "#${scrubbedIndex!! + 1}",
                        color = Theme.textSecondary,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1
                    )
                }
            }
        }

        fun nearestIndex(touchX: Float, width: Float): Int? {
            if (facts.isEmpty()) return null
            if (maxWeek == minWeek) return 0
            var bestIdx = 0
            var bestDist = Float.MAX_VALUE
            facts.forEachIndexed { idx, (week, _) ->
                val px = ((week - minWeek).toFloat() / (maxWeek - minWeek).toFloat()) * width
                val dist = kotlin.math.abs(px - touchX)
                if (dist < bestDist) {
                    bestDist = dist
                    bestIdx = idx
                }
            }
            return bestIdx
        }

        Canvas(
            Modifier
                .fillMaxWidth()
                .height(170.dp)
                .pointerInput(points) {
                    detectTapGestures { offset ->
                        val next = nearestIndex(offset.x, size.width.toFloat())
                        if (next != null) {
                            val resolved = if (next == scrubbedIndex) null else next
                            if (resolved != null) haptics.selection()
                            scrubbedIndex = resolved
                        }
                    }
                }
                .pointerInput(points) {
                    detectHorizontalDragGestures(
                        onDragStart = { offset ->
                            val next = nearestIndex(offset.x, size.width.toFloat())
                            if (next != null && next != scrubbedIndex) {
                                haptics.selection()
                                scrubbedIndex = next
                            }
                        },
                        onHorizontalDrag = { change, _ ->
                            change.consume()
                            val next = nearestIndex(change.position.x, size.width.toFloat())
                            if (next != null && next != scrubbedIndex) {
                                haptics.selection()
                                scrubbedIndex = next
                            }
                        },
                        onDragEnd = { scrubbedIndex = null },
                        onDragCancel = { scrubbedIndex = null }
                    )
                }
        ) {
            fun x(week: Int): Float =
                if (maxWeek == minWeek) size.width / 2
                else ((week - minWeek).toFloat() / (maxWeek - minWeek).toFloat()) * size.width

            fun y(weight: Double): Float {
                val span = (maxWeight - minWeight).takeIf { it > 0.5 } ?: 1.0
                val ratio = ((weight - minWeight) / span).toFloat()
                return size.height - ratio * (size.height - 14f) - 7f
            }

            for (i in 0..3) {
                val gy = size.height * i / 3f
                drawLine(hairline, Offset(0f, gy), Offset(size.width, gy), strokeWidth = 1f)
            }

            if (plans.size >= 2) {
                val path = Path()
                plans.forEachIndexed { index, (week, weight) ->
                    if (index == 0) path.moveTo(x(week), y(weight)) else path.lineTo(x(week), y(weight))
                }
                drawPath(
                    path,
                    tertiary,
                    style = Stroke(width = 3f, pathEffect = PathEffect.dashPathEffect(floatArrayOf(10f, 8f)))
                )
            }

            if (facts.size >= 2) {
                val linePath = Path()
                facts.forEachIndexed { index, (week, weight) ->
                    val px = x(week)
                    val py = y(weight)
                    if (index == 0) linePath.moveTo(px, py) else linePath.lineTo(px, py)
                }
                val areaPath = Path().apply {
                    addPath(linePath)
                    lineTo(x(facts.last().first), size.height)
                    lineTo(x(facts.first().first), size.height)
                    close()
                }
                drawPath(areaPath, Brush.verticalGradient(listOf(accent.copy(alpha = 0.24f), Color.Transparent)))
                drawPath(linePath, accent, style = Stroke(width = 2.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
            }

            val scrubbedFact = scrubbedIndex?.let { facts.getOrNull(it) }
            if (scrubbedFact != null) {
                val sx = x(scrubbedFact.first)
                drawLine(
                    guideColor,
                    Offset(sx, 0f),
                    Offset(sx, size.height),
                    strokeWidth = 1.dp.toPx(),
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(8f, 6f))
                )
            }

            facts.forEachIndexed { index, (week, weight) ->
                val center = Offset(x(week), y(weight))
                if (index == scrubbedIndex) {
                    drawCircle(accent.copy(alpha = 0.25f), radius = 16f, center = center)
                    drawCircle(accent, radius = 9f, center = center)
                } else {
                    drawCircle(accent, radius = 6f, center = center)
                }
            }
        }

        Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
            Legend(Theme.accent, "факт")
            Legend(Theme.textTertiary, "план")
            Spacer(Modifier.weight(1f))
            Text(
                "${formatWeight(minWeight)}–${formatWeight(maxWeight)} кг",
                color = Theme.textTertiary,
                fontSize = 11.sp
            )
        }
    }
}

@Composable
private fun Legend(color: Color, text: String) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        Spacer(Modifier.size(8.dp).clip(CircleShape).background(color))
        Text(text, color = Theme.textSecondary, fontSize = 11.sp)
    }
}

@Composable
private fun PointRow(point: ExerciseHistoryPoint, title: String) {
    CardView(padding = 14.dp, spacing = 7.dp) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(
                title,
                color = Theme.textPrimary,
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold
            )
            Spacer(Modifier.weight(1f))
            Text(
                "${formatWeight(point.best)} кг",
                color = Theme.accent,
                fontSize = 13.sp,
                fontWeight = FontWeight.Bold
            )
        }
        Text(
            point.entries.joinToString("   ") { "${it.reps}×${formatWeight(it.weight)}" },
            color = Theme.textSecondary,
            fontSize = 12.sp
        )
        if (point.planned != null && point.planned != point.best) {
            Text(
                "по плану было ${formatWeight(point.planned)} кг",
                color = if (point.best < point.planned) Theme.warning else Theme.success,
                fontSize = 11.sp
            )
        }
    }
}

/// Список движений, по которым есть записи, — вход в историю с экрана прогресса.
@Composable
fun ExerciseHistoryListScreen(
    profile: ProgramProfile,
    onOpen: (String) -> Unit,
    onUpdate: (ProgramProfile) -> Unit,
    contentPadding: PaddingValues
) {
    val names = remember(profile) { profile.loggedExerciseNames }
    val historyMap = remember(profile, names) { names.associateWith { workoutPoints(profile.fullHistory(it)) } }
    val pending = profile.backfillableWorkouts
    var confirming by remember { mutableStateOf(false) }
    var filledMessage by remember { mutableStateOf<String?>(null) }

    LazyColumn(
        modifier = Modifier.fillMaxWidth(),
        contentPadding = contentPadding,
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item(key = "title") { ScreenTitle("История") }

        if (pending > 0) {
            item(key = "backfill") {
                HighlightCard(Modifier.appearIn(0)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Icon(Icons.Filled.History, contentDescription = null, tint = Theme.accent, modifier = Modifier.size(17.dp))
                        Text("Есть отмеченные тренировки", color = Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Bold)
                    }
                    Text(
                        "$pending ${com.texasprogram.app.service.RuPlural.word(pending, "тренировка", "тренировки", "тренировок")} отмечено, но веса в них не записаны. Можно проставить плановые — история посчитается задним числом.",
                        color = Theme.textSecondary,
                        fontSize = 12.sp
                    )
                    Box(
                        Modifier
                            .fillMaxWidth()
                            .pressable { confirming = true }
                            .clip(RoundedCornerShape(13.dp))
                            .background(Theme.accentGradient)
                            .padding(vertical = 12.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text("Заполнить по отметкам", color = Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Bold)
                    }
                }
            }
        }

        filledMessage?.let { message ->
            item(key = "filled") {
                Text(message, color = Theme.success, fontSize = 12.sp, modifier = Modifier.padding(horizontal = 4.dp))
            }
        }

        if (names.isEmpty()) {
            item(key = "empty") {
                CardView(Modifier.appearIn(1)) {
                    Text("Записей пока нет", color = Theme.textPrimary, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                    Text(
                        "Нажми на счётчик подходов в карточке упражнения и впиши, сколько получилось. Как появятся записи, движения соберутся сюда.",
                        color = Theme.textSecondary,
                        fontSize = 12.sp
                    )
                }
            }
        }

        items(names, key = { it }) { name ->
            val points = historyMap[name].orEmpty()
            CardView(
                Modifier.pressable { onOpen(name) },
                padding = 15.dp,
                spacing = 4.dp
            ) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(name, color = Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                        Text(
                            "${points.size} трен. · лучший ${formatWeight(points.maxOfOrNull { it.best } ?: 0.0)} кг",
                            color = Theme.textSecondary,
                            fontSize = 11.sp
                        )
                    }
                    Spacer(Modifier.width(8.dp))
                    Text("›", color = Theme.textSecondary, fontSize = 20.sp)
                }
            }
        }
    }

    if (confirming) {
        AlertDialog(
            modifier = Modifier.popIn(),
            onDismissRequest = { confirming = false },
            title = { Text("Заполнить историю плановыми весами?") },
            text = {
                Text(
                    "Возьмутся веса из плана этих недель. Там, где ты уже вводил свои числа, ничего не изменится. Упражнения без веса в плане — по РПЕ и на количество — пропустятся."
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    val (updated, filled) = profile.backfillHistoryFromMarks()
                    onUpdate(updated)
                    filledMessage = "Заполнено $filled ${workoutWord(filled)}. Что помнишь иначе — поправь через счётчик подходов."
                    confirming = false
                }) { Text("Заполнить", color = Theme.accent) }
            },
            dismissButton = { TextButton(onClick = { confirming = false }) { Text("Отмена") } },
            containerColor = Theme.dialog,
            titleContentColor = Theme.textPrimary,
            textContentColor = Theme.textSecondary
        )
    }
}

private fun workoutWord(count: Int): String =
    com.texasprogram.app.service.RuPlural.word(count, "тренировка", "тренировки", "тренировок")
