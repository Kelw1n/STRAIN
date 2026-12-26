package com.texasprogram.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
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
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.SwapHoriz
import androidx.compose.material3.HorizontalDivider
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.model.BodyRecoverySnapshot
import com.texasprogram.app.model.ExerciseSwap
import com.texasprogram.app.model.MuscleRecoveryEngine
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.ReadinessMood
import com.texasprogram.app.model.SwapScope
import com.texasprogram.app.model.isProgramLift
import androidx.compose.ui.platform.LocalContext
import java.time.LocalDate
import com.texasprogram.app.service.RuPlural
import com.texasprogram.app.service.ScheduledWorkout
import com.texasprogram.app.service.WorkoutSessionManager

/// «Тренажёр занят»: похожие упражнения на ту же мышцу с весом по истории.
@Composable
fun ExerciseSwapSheet(
    profile: ProgramProfile,
    workout: ScheduledWorkout,
    index: Int,
    onSwap: (ExerciseSwap.Suggestion, SwapScope) -> Unit,
    onDismiss: () -> Unit
) {
    val exercise = WorkoutSessionManager.exercises.getOrNull(index)
    if (exercise == null) {
        LaunchedEffect(Unit) { onDismiss() }
        return
    }
    val currentWeight = exercise.sets.firstOrNull { !it.isDone }?.weight ?: exercise.sets.firstOrNull()?.weight ?: 0.0
    val context = LocalContext.current
    val found = remember(exercise.key) {
        ExerciseSwap.suggestions(exercise.prescription.name, currentWeight, profile, workout.week, workout.day.number)
    }
    val snapshot = remember(profile) {
        MuscleRecoveryEngine.snapshot(profile, LocalDate.now(), ReadinessMood.today(context))
    }
    val freshItems = remember(exercise.key, snapshot) {
        MuscleRecoveryEngine.freshSwapSuggestions(exercise.prescription.name, snapshot, profile, workout.week, workout.day.number)
    }
    val currentStatus = remember(exercise.key, snapshot) {
        MuscleRecoveryEngine.exerciseReadiness(exercise.prescription.name, snapshot, profile.customExercises)
    }
    val programLift = profile.isProgramLift(exercise.prescription)
    var scope by remember { mutableStateOf(SwapScope.TODAY) }
    var custom by remember { mutableStateOf("") }
    val trimmed = custom.trim()

    NutritionSheet(
        title = "Заменить упражнение",
        onDismiss = onDismiss,
        action = "Заменить",
        actionEnabled = trimmed.isNotEmpty(),
        onAction = { close ->
            onSwap(
                ExerciseSwap.suggestion(trimmed.take(60), exercise.prescription.name, currentWeight, profile, workout.week, workout.day.number),
                scope
            )
            close()
        }
    ) { close ->
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            ExerciseThumb(exercise.prescription.name, 52.dp)
            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text("Вместо «${exercise.prescription.name}»", color = Theme.ink, fontSize = 17.sp, fontWeight = FontWeight.Bold, maxLines = 2)
                Text(
                    "${RuPlural.sets(exercise.sets.size)} по ${exercise.prescription.reps} — схема остаётся",
                    color = Theme.ink.copy(alpha = 0.5f),
                    fontSize = 13.sp
                )
                if (currentStatus != null && currentStatus.recoveryPercent < 70) {
                    val color = if (currentStatus.recoveryPercent < 55) Theme.accent else Theme.warning
                    Row(
                        Modifier
                            .clip(CircleShape)
                            .background(color.copy(alpha = 0.14f))
                            .padding(horizontal = 8.dp, vertical = 3.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(5.dp)
                    ) {
                        Box(Modifier.size(6.dp).clip(CircleShape).background(color))
                        Text("${currentStatus.region.title} · ${currentStatus.recoveryPercent}%", color = color, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                    }
                }
            }
        }

        if (found.done.isNotEmpty()) SwapSection("Уже делал", found.done, snapshot, profile.customExercises) { onSwap(it, scope); close() }
        if (found.similar.isNotEmpty()) SwapSection(if (found.done.isEmpty()) "Похожие" else "Ещё похожие", found.similar, snapshot, profile.customExercises) { onSwap(it, scope); close() }
        if (freshItems.isNotEmpty()) SwapSection("На свежие мышцы", freshItems, snapshot, profile.customExercises) { onSwap(it, scope); close() }

        NutritionCaption("Своё упражнение")
        Box(
            Modifier
                .fillMaxWidth()
                .height(46.dp)
                .clip(RoundedCornerShape(14.dp))
                .background(Theme.tone(0xFF212121))
                .padding(horizontal = 14.dp),
            contentAlignment = Alignment.CenterStart
        ) {
            if (custom.isEmpty()) Text("Название — и «Заменить» сверху", color = Theme.ink.copy(alpha = 0.4f), fontSize = 16.sp)
            BasicTextField(
                value = custom,
                onValueChange = { custom = it.take(60) },
                singleLine = true,
                textStyle = TextStyle(fontFamily = Theme.fontFamily, color = Theme.ink, fontSize = 16.sp),
                cursorBrush = SolidColor(Theme.accent),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions(onDone = {
                    if (trimmed.isNotEmpty()) {
                        onSwap(
                            ExerciseSwap.suggestion(trimmed.take(60), exercise.prescription.name, currentWeight, profile, workout.week, workout.day.number),
                            scope
                        )
                        close()
                    }
                }),
                modifier = Modifier.fillMaxWidth()
            )
        }

        if (programLift) {
            Text(
                "Это основное движение программы — его меняем только на сегодня, в следующий раз оно вернётся.",
                color = Theme.ink.copy(alpha = 0.45f),
                fontSize = 12.sp
            )
        } else {
            SegmentedControl(options = SwapScope.entries.map { it.title }, selectedIndex = scope.ordinal) { scope = SwapScope.entries[it] }
            Text(scope.explanation, color = Theme.ink.copy(alpha = 0.45f), fontSize = 12.sp)
        }
        val marked = exercise.doneCount
        if (marked > 0) {
            Text(
                "Отмеченные подходы этого упражнения ($marked) снимутся — их место займёт новое.",
                color = Theme.warning,
                fontSize = 12.sp
            )
        }
    }
}

@Composable
private fun SwapSection(
    title: String,
    items: List<ExerciseSwap.Suggestion>,
    snapshot: BodyRecoverySnapshot,
    custom: List<com.texasprogram.app.model.LibraryExercise>,
    onChoose: (ExerciseSwap.Suggestion) -> Unit
) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        NutritionCaption(title)
        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(Theme.surface)) {
            items.forEachIndexed { position, item ->
                val readiness = remember(item.name, snapshot) {
                    MuscleRecoveryEngine.exerciseReadiness(item.name, snapshot, custom)
                }
                Row(
                    Modifier
                        .fillMaxWidth()
                        .pressable { onChoose(item) }
                        .padding(horizontal = 14.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    ExerciseThumb(item.name, 42.dp)
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(item.name, color = Theme.ink, fontSize = 15.sp, fontWeight = FontWeight.Bold, maxLines = 2)
                        Text(
                            item.detail,
                            color = if (item.source == ExerciseSwap.Source.HISTORY) Theme.accent else Theme.ink.copy(alpha = 0.5f),
                            fontSize = 12.sp,
                            maxLines = 2
                        )
                    }
                    if (readiness != null) {
                        Spacer(Modifier.width(6.dp))
                        val color = when {
                            readiness.recoveryPercent >= 85 -> Theme.success
                            readiness.recoveryPercent >= 55 -> Theme.warning
                            else -> Theme.accent
                        }
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                            Box(Modifier.size(6.dp).clip(CircleShape).background(color))
                            Text("${readiness.recoveryPercent}%", color = color, fontSize = 11.5.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                    Spacer(Modifier.width(8.dp))
                    Icon(Icons.Filled.SwapHoriz, contentDescription = null, tint = Theme.ink.copy(alpha = 0.35f), modifier = Modifier.size(18.dp))
                }
                if (position < items.size - 1) HorizontalDivider(color = Theme.ink.copy(alpha = 0.06f), modifier = Modifier.padding(start = 68.dp))
            }
        }
    }
}
