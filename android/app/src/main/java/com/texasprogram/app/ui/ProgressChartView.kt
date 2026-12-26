package com.texasprogram.app.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.RemoveCircle
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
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
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.texasprogram.app.model.SetEntry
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
                    TextStyle(fontFamily = Theme.fontFamily, color = Theme.accent, fontSize = 13.sp, fontWeight = FontWeight.Bold)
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
                            TextStyle(fontFamily = Theme.fontFamily, color = Theme.textPrimary, fontSize = 11.sp, fontWeight = FontWeight.Bold)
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

/// Список последних тренировок с датами и быстрым переходом к редактированию.
@Composable
fun HistoryCard(
    records: List<CompletionRecord>,
    modifier: Modifier = Modifier,
    freeTitles: Map<Int, String> = emptyMap(),
    onEditDate: (CompletionRecord) -> Unit
) {
    var expanded by remember { mutableStateOf(false) }
    val sorted = remember(records) { records.sortedByDescending { it.epochDay } }
    val shown = if (expanded) sorted else sorted.take(8)
    if (shown.isEmpty()) return

    CardView(modifier) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text("Последние тренировки", color = Theme.textPrimary, fontSize = 18.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
            if (sorted.size > 8) {
                Text(
                    if (expanded) "Свернуть" else "Все (${sorted.size})",
                    color = Theme.accent,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.clickable { expanded = !expanded }.padding(horizontal = 4.dp, vertical = 2.dp)
                )
            }
        }
        shown.forEach { record ->
            val date = LocalDate.ofEpochDay(record.epochDay)
            val isProgram = record.week != ProgramProfile.FREE_WEEK
            Row(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .background(Theme.surfaceSoft)
                    .clickable(onClickLabel = "Редактировать тренировку", role = Role.Button) {
                        onEditDate(record)
                    }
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
                    if (!isProgram) freeTitles[record.day] ?: "Своя тренировка"
                    else "Неделя ${record.week} · день ${record.day}",
                    color = Theme.textPrimary,
                    fontSize = 12.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f)
                )
                Spacer(Modifier.width(6.dp))
                Text(RuDate.shortDayMonth(date), color = Theme.textSecondary, fontSize = 10.sp)
                Spacer(Modifier.width(6.dp))
                Icon(Icons.Filled.Edit, contentDescription = null, tint = Theme.textSecondary, modifier = Modifier.size(14.dp))
            }
        }
    }
}

private data class DraftEditSet(var weightText: String, var repsText: String) {
    fun toEntry(): SetEntry? {
        val reps = repsText.trim().toIntOrNull() ?: return null
        if (reps <= 0) return null
        val wStr = weightText.trim().replace(',', '.')
        val weight = if (wStr.isEmpty()) 0.0 else (wStr.toDoubleOrNull() ?: return null)
        if (!weight.isFinite() || weight < 0.0) return null
        return SetEntry(reps = reps, weight = weight)
    }
}

private data class DraftEditExercise(val id: String, val name: String, val sets: List<DraftEditSet>)

private fun formatEditWeight(value: Double): String =
    if (value <= 0.0) "" else if (value % 1.0 == 0.0) value.toInt().toString() else String.format(java.util.Locale.US, "%.1f", value)

/// Полноценное редактирование завершённой тренировки: дата, длительность, заметка,
/// веса/повторы подходов, добавление/удаление подходов и удаление самой записи.
@Composable
fun WorkoutEditDialog(
    profile: ProgramProfile,
    record: CompletionRecord,
    onSave: (ProgramProfile) -> Unit,
    onDismiss: () -> Unit
) {
    var date by remember(record) { mutableStateOf(LocalDate.ofEpochDay(record.epochDay)) }
    var pickingDate by remember { mutableStateOf(false) }
    var durationText by remember(record) {
        mutableStateOf(record.durationSeconds?.let { (it / 60).coerceAtLeast(1).toString() } ?: "")
    }
    var note by remember(record) { mutableStateOf(profile.workoutNotes[record.key] ?: "") }
    val exercises = remember(record) {
        mutableStateListOf<DraftEditExercise>().apply {
            profile.editableExercises(record).forEach { ex ->
                add(DraftEditExercise(ex.id, ex.name, ex.sets.map { DraftEditSet(formatEditWeight(it.weight), it.reps.toString()) }))
            }
        }
    }
    var addingExercise by remember { mutableStateOf(false) }
    var newExerciseName by remember { mutableStateOf("") }
    var confirmDelete by remember { mutableStateOf(false) }

    val workoutTitle = if (record.week == ProgramProfile.FREE_WEEK) {
        profile.freeWorkouts.firstOrNull { it.number == record.day }?.title ?: "Своя тренировка"
    } else {
        "Неделя ${record.week} · день ${record.day}"
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Column(
            Modifier
                .fillMaxSize()
                .background(Theme.canvas)
                .statusBarsPadding()
                .navigationBarsPadding()
        ) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(
                    Modifier.size(40.dp).clip(CircleShape).background(Theme.surfaceSoft).clickable(onClick = onDismiss),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.Filled.Close, contentDescription = "Закрыть", tint = Theme.textPrimary, modifier = Modifier.size(18.dp))
                }
                Text(
                    "Редактировать",
                    color = Theme.textPrimary,
                    fontSize = 18.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.weight(1f).padding(horizontal = 12.dp)
                )
                TextButton(onClick = {
                    val minutes = durationText.trim().toIntOrNull()
                    val mapped = exercises.map { ex ->
                        ProgramProfile.EditableWorkoutExercise(
                            id = ex.id,
                            name = ex.name,
                            sets = ex.sets.mapNotNull { it.toEntry() }
                        )
                    }
                    onSave(profile.updateCompletedWorkout(record, date, minutes, note, mapped))
                    onDismiss()
                }) {
                    Text("Сохранить", color = Theme.accent, fontWeight = FontWeight.Bold, fontSize = 15.sp)
                }
            }

            LazyColumn(
                modifier = Modifier.weight(1f).fillMaxWidth().padding(horizontal = 16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                item(key = "meta") {
                    CardView {
                        Text(workoutTitle, color = Theme.accent, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                        Row(
                            Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .background(Theme.surfaceSoft)
                                .clickable { pickingDate = true }
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text("Дата", color = Theme.textSecondary, fontSize = 14.sp, modifier = Modifier.weight(1f))
                            Text(RuDate.shortDayMonth(date), color = Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Bold)
                        }
                        Row(
                            Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .background(Theme.surfaceSoft)
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text("Длительность (мин)", color = Theme.textSecondary, fontSize = 14.sp, modifier = Modifier.weight(1f))
                            BasicTextField(
                                value = durationText,
                                onValueChange = { durationText = it.filter(Char::isDigit).take(3) },
                                singleLine = true,
                                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                textStyle = TextStyle(fontFamily = Theme.fontFamily, color = Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.End),
                                cursorBrush = SolidColor(Theme.accent),
                                modifier = Modifier.width(68.dp)
                            )
                        }
                        BasicTextField(
                            value = note,
                            onValueChange = { note = it.take(500) },
                            textStyle = TextStyle(fontFamily = Theme.fontFamily, color = Theme.textPrimary, fontSize = 14.sp),
                            cursorBrush = SolidColor(Theme.accent),
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .background(Theme.surfaceSoft)
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            decorationBox = { inner ->
                                if (note.isEmpty()) Text("Заметка о тренировке", color = Theme.textSecondary, fontSize = 14.sp)
                                inner()
                            }
                        )
                    }
                }

                itemsIndexed(exercises, key = { idx, ex -> "${ex.id}-$idx" }) { exIndex, exercise ->
                    CardView {
                        val tonnage = exercise.sets.mapNotNull { it.toEntry()?.tonnage }.sum()
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                exercise.name,
                                color = Theme.textPrimary,
                                fontSize = 15.sp,
                                fontWeight = FontWeight.Bold,
                                modifier = Modifier.weight(1f)
                            )
                            if (tonnage > 0) {
                                Text("${tonnage.toInt()} кг", color = Theme.textSecondary, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                            }
                        }
                        if (exercise.sets.isEmpty()) {
                            Text("Подходы не записаны", color = Theme.textSecondary, fontSize = 12.sp)
                        }
                        exercise.sets.forEachIndexed { setIndex, set ->
                            Row(
                                Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Text("${setIndex + 1}", color = Theme.textSecondary, fontSize = 12.sp, fontWeight = FontWeight.Bold, modifier = Modifier.width(18.dp))
                                BasicTextField(
                                    value = set.weightText,
                                    onValueChange = { value ->
                                        val nextSets = exercise.sets.toMutableList()
                                        nextSets[setIndex] = set.copy(weightText = value.take(7))
                                        exercises[exIndex] = exercise.copy(sets = nextSets)
                                    },
                                    singleLine = true,
                                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                                    textStyle = TextStyle(fontFamily = Theme.fontFamily, color = Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center),
                                    cursorBrush = SolidColor(Theme.accent),
                                    modifier = Modifier
                                        .width(74.dp)
                                        .clip(RoundedCornerShape(8.dp))
                                        .background(Theme.surfaceSoft)
                                        .padding(vertical = 7.dp, horizontal = 6.dp)
                                )
                                Text("кг ×", color = Theme.textSecondary, fontSize = 12.sp)
                                BasicTextField(
                                    value = set.repsText,
                                    onValueChange = { value ->
                                        val nextSets = exercise.sets.toMutableList()
                                        nextSets[setIndex] = set.copy(repsText = value.filter(Char::isDigit).take(3))
                                        exercises[exIndex] = exercise.copy(sets = nextSets)
                                    },
                                    singleLine = true,
                                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                    textStyle = TextStyle(fontFamily = Theme.fontFamily, color = Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center),
                                    cursorBrush = SolidColor(Theme.accent),
                                    modifier = Modifier
                                        .width(56.dp)
                                        .clip(RoundedCornerShape(8.dp))
                                        .background(Theme.surfaceSoft)
                                        .padding(vertical = 7.dp, horizontal = 6.dp)
                                )
                                Text("повт.", color = Theme.textSecondary, fontSize = 12.sp)
                                Spacer(Modifier.weight(1f))
                                Box(
                                    Modifier.size(32.dp).clip(CircleShape).clickable {
                                        val nextSets = exercise.sets.toMutableList().apply { removeAt(setIndex) }
                                        exercises[exIndex] = exercise.copy(sets = nextSets)
                                    },
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(Icons.Filled.RemoveCircle, contentDescription = "Удалить подход", tint = Theme.warning, modifier = Modifier.size(20.dp))
                                }
                            }
                        }
                        Row(
                            Modifier
                                .clip(RoundedCornerShape(10.dp))
                                .clickable {
                                    val last = exercise.sets.lastOrNull()
                                    val nextSet = DraftEditSet(last?.weightText ?: "", last?.repsText ?: "8")
                                    exercises[exIndex] = exercise.copy(sets = exercise.sets + nextSet)
                                }
                                .padding(vertical = 4.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Icon(Icons.Filled.Add, contentDescription = null, tint = Theme.accent, modifier = Modifier.size(16.dp))
                            Text("Добавить подход", color = Theme.accent, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                }

                item(key = "add-exercise") {
                    CardView {
                        if (addingExercise) {
                            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                BasicTextField(
                                    value = newExerciseName,
                                    onValueChange = { newExerciseName = it.take(60) },
                                    singleLine = true,
                                    textStyle = TextStyle(fontFamily = Theme.fontFamily, color = Theme.textPrimary, fontSize = 14.sp),
                                    cursorBrush = SolidColor(Theme.accent),
                                    modifier = Modifier
                                        .weight(1f)
                                        .clip(RoundedCornerShape(10.dp))
                                        .background(Theme.surfaceSoft)
                                        .padding(horizontal = 12.dp, vertical = 10.dp),
                                    decorationBox = { inner ->
                                        if (newExerciseName.isEmpty()) Text("Название упражнения", color = Theme.textSecondary, fontSize = 14.sp)
                                        inner()
                                    }
                                )
                                TextButton(
                                    enabled = newExerciseName.trim().isNotEmpty(),
                                    onClick = {
                                        val trimmed = newExerciseName.trim()
                                        exercises.add(DraftEditExercise(trimmed, trimmed, listOf(DraftEditSet("", "8"))))
                                        newExerciseName = ""
                                        addingExercise = false
                                    }
                                ) { Text("Добавить", color = Theme.accent, fontWeight = FontWeight.Bold) }
                            }
                        } else {
                            Row(
                                Modifier.fillMaxWidth().clickable { addingExercise = true }.padding(vertical = 4.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Icon(Icons.Filled.Add, contentDescription = null, tint = Theme.accent, modifier = Modifier.size(18.dp))
                                Text("Добавить упражнение", color = Theme.accent, fontSize = 14.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                    }
                }

                item(key = "delete") {
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(Theme.record.copy(alpha = 0.14f))
                            .clickable { confirmDelete = true }
                            .padding(vertical = 14.dp),
                        horizontalArrangement = Arrangement.Center,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(Icons.Filled.Delete, contentDescription = null, tint = Theme.record, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(8.dp))
                        Text("Удалить тренировку", color = Theme.record, fontSize = 14.sp, fontWeight = FontWeight.Bold)
                    }
                    Spacer(Modifier.height(24.dp))
                }
            }
        }
    }

    if (pickingDate) {
        WorkoutDatePickerDialog(
            initial = date,
            onSelect = { date = it; pickingDate = false },
            onDismiss = { pickingDate = false }
        )
    }

    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            containerColor = Theme.dialog,
            title = { Text("Удалить тренировку из истории?", color = Theme.textPrimary, fontWeight = FontWeight.Bold) },
            text = { Text("Все записанные подходы и заметка этой тренировки будут удалены.", color = Theme.textSecondary) },
            confirmButton = {
                TextButton(onClick = {
                    confirmDelete = false
                    onSave(profile.deleteCompletedWorkout(record))
                    onDismiss()
                }) { Text("Удалить", color = Theme.record, fontWeight = FontWeight.Bold) }
            },
            dismissButton = {
                TextButton(onClick = { confirmDelete = false }) { Text("Отмена", color = Theme.textSecondary) }
            }
        )
    }
}
