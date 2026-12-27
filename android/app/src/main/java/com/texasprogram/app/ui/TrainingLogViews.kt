package com.texasprogram.app.ui

import com.texasprogram.app.model.parseTrainingNumber

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.EventBusy
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.model.ExercisePrescription
import com.texasprogram.app.model.plannedLoad
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.isSetMarked
import com.texasprogram.app.model.formatWeight

/// Какой подход записываем.
data class SetEntryTarget(
    val week: Int,
    val day: Int,
    val exercise: ExercisePrescription,
    val index: Int
)

/// Ввод фактического результата подхода: сколько повторов и с каким весом.
///
/// План говорит, что делать, а это — что получилось. Поля заполняются
/// предписанными значениями, чтобы в обычном случае хватило одного нажатия.
@Composable
fun SetEntryDialog(
    profile: ProgramProfile,
    target: SetEntryTarget,
    onDismiss: () -> Unit,
    onUpdate: (ProgramProfile) -> Unit
) {
    val existing = profile.setEntry(target.week, target.day, target.exercise, target.index)
    val waveSet = profile.benchSets(target.exercise, target.week).getOrNull(target.index)
    val plannedWeight = waveSet?.weight ?: profile.plannedLoad(target.exercise, target.week, target.day)
    val plannedReps = if (waveSet != null) waveSet.reps.trim().toIntOrNull() else plannedReps(target.exercise.reps, target.index)
    val done = profile.completedSets(target.week, target.day, target.exercise)

    var reps by remember(target) {
        mutableStateOf(existing?.reps?.toString() ?: plannedReps?.toString() ?: "")
    }
    var weight by remember(target) {
        mutableStateOf(existing?.weight?.let { formatWeight(it) } ?: plannedWeight?.let { formatWeight(it) } ?: "")
    }

    val repsValue = reps.trim().toIntOrNull()?.takeIf { it in 1..999 }
    val weightValue = weight.replace(',', '.').trim().toDoubleOrNull()?.takeIf { it.isFinite() && it in 0.0..1000.0 }

    AlertDialog(
        modifier = Modifier.popIn(),
        onDismissRequest = onDismiss,
        title = { Text("Подход ${target.index + 1}") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(target.exercise.name, color = Theme.textPrimary, fontWeight = FontWeight.SemiBold)
                Text(
                    "По плану: " + (if (target.exercise.sets > 0) "${target.exercise.sets} × ${target.exercise.reps}" else target.exercise.reps) +
                        " · " + target.exercise.load.displayText,
                    color = Theme.textSecondary,
                    fontSize = 12.sp
                )
                TextRow(reps, "Повторов") { reps = it }
                DecimalField(value = weight, label = "Вес, кг", onValueChange = { weight = it })
                Text(
                    "Записанные подходы попадают в историю упражнения и в график рабочих весов.",
                    color = Theme.textTertiary,
                    fontSize = 11.sp
                )
            }
        },
        confirmButton = {
            TextButton(
                enabled = repsValue != null && weightValue != null,
                onClick = {
                    if (repsValue != null && weightValue != null) {
                        val logged = profile.loggedSets(target.week, target.day, target.exercise)
                        val alreadyMarked = isSetMarked(target.index, done, logged)
                        val count = maxOf(done, logged.size) + if (alreadyMarked) 0 else 1
                        onUpdate(profile.recordSet(target.week, target.day, target.exercise, target.index, repsValue, weightValue,
                            completedCount = count))
                    }
                    onDismiss()
                }
            ) { Text("Записать") }
        },
        dismissButton = {
            Row {
                if (existing != null) {
                    TextButton(onClick = {
                        onUpdate(profile.clearSetEntry(target.week, target.day, target.exercise, target.index)
                            .updateCompletedSets(target.week, target.day, target.exercise, done - 1))
                        onDismiss()
                    }) { Text("Убрать", color = Theme.record) }
                }
                TextButton(onClick = onDismiss) { Text("Отмена") }
            }
        },
        containerColor = Theme.dialog,
        titleContentColor = Theme.textPrimary,
        textContentColor = Theme.textPrimary
    )
}

/// Предписанные повторы: из «5» берём 5, из «6 / 5 / 5 / 4 / 4» — нужный подход,
/// из «8–12» — первое число. Диапазон вписать нельзя, поэтому берём разумное.
private fun plannedReps(raw: String, index: Int): Int? {
    val parts = raw.split("/").map { it.trim() }
    if (parts.size > 1 && index < parts.size) {
        parts[index].toIntOrNull()?.let { return it }
    }
    return Regex("\\d+").find(raw)?.value?.toIntOrNull()
}

/// «Не пришёл на тренировку».
///
/// Пропуск сам по себе расписание не ломает — невыполненное едет вперёд. Ломает
/// то, что веса растут по календарю: после перерыва штанга тяжелее, хотя стимула
/// не было. Поэтому пропуск умеет задержать прогрессию до возмещения.
@Composable
fun SkipCard(
    profile: ProgramProfile,
    week: Int,
    day: Int,
    modifier: Modifier = Modifier,
    onUpdate: (ProgramProfile) -> Unit
) {
    var asking by remember { mutableStateOf(false) }
    val held = profile.holdCount(week + 1)

    CardView(modifier) {
        if (profile.isSkipped(week, day)) {
            Text("Тренировка отмечена пропущенной", color = Theme.warning, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
        } else {
            SecondaryButton("Не пришёл на тренировку", icon = Icons.Filled.EventBusy, tint = Theme.warning) { asking = true }
        }
        if (held > 0) {
            Text(
                "Прогрессия задержана на $held нед.: веса не растут, пока не закроешь пропущенное.",
                color = Theme.textSecondary,
                fontSize = 11.sp
            )
        }
    }

    if (asking) {
        AlertDialog(
            modifier = Modifier.popIn(),
            onDismissRequest = { asking = false },
            title = { Text("Пропустил эту тренировку?") },
            text = {
                Text(
                    "Тренировка останется в расписании, её можно закрыть позже. С задержкой следующие недели повторят текущие веса — вернёшься к той же штанге, а не к более тяжёлой.",
                    color = Theme.textSecondary,
                    fontSize = 13.sp
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    onUpdate(profile.markSkipped(week, day, true)); asking = false
                }) { Text("Задержать веса") }
            },
            dismissButton = {
                Row {
                    TextButton(onClick = {
                        onUpdate(profile.markSkipped(week, day, false)); asking = false
                    }) { Text("Просто пропустить") }
                    TextButton(onClick = { asking = false }) { Text("Отмена") }
                }
            },
            containerColor = Theme.dialog,
            titleContentColor = Theme.textPrimary,
            textContentColor = Theme.textPrimary
        )
    }
}

@Composable
fun StreakCard(current: Int, best: Int, modifier: Modifier = Modifier) {
    if (best <= 0) return
    CardView(modifier) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                // Не путать с «Серией активностей» на главном: там неделя засчитана
                // за одну тренировку, а тут — только когда закрыт весь план недели.
                Text("НЕДЕЛИ ПЛАНА", color = Theme.accent, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    Text("$current", color = Theme.textPrimary, fontSize = 30.sp, fontWeight = FontWeight.Bold)
                    Text(com.texasprogram.app.service.RuPlural.word(current, "неделя", "недели", "недель"), color = Theme.textSecondary, fontSize = 13.sp, modifier = Modifier.padding(bottom = 4.dp))
                }
                Text("подряд закрыты целиком", color = Theme.textSecondary, fontSize = 11.sp)
            }
            Spacer(Modifier.weight(1f))
            Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text("ЛУЧШАЯ", color = Theme.textSecondary, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                Text(
                    "$best",
                    color = if (current >= best) Theme.success else Theme.textSecondary,
                    fontSize = 20.sp,
                    fontWeight = FontWeight.Bold
                )
            }
        }
    }
}

/// Новый заход по программе с новыми максимумами.
///
/// Числа вводятся заново, а не пересчитываются из теста 1ПМ: техасская программа
/// считается от пятиповторного максимума, и в самой таблице сказано его протестировать.
@Composable
fun NewCycleDialog(
    profile: ProgramProfile,
    onDismiss: () -> Unit,
    onUpdate: (ProgramProfile) -> Unit,
    /// Подсказанные максимумы — из экрана конца программы.
    suggested: Triple<Double, Double, Double>? = null
) {
    var squat by remember { mutableStateOf(formatWeight(suggested?.first ?: profile.squat5RM)) }
    var bench by remember { mutableStateOf(formatWeight(suggested?.second ?: profile.bench5RM)) }
    var deadlift by remember { mutableStateOf(formatWeight(suggested?.third ?: profile.deadlift5RM)) }

    fun number(text: String) = parseTrainingNumber(text)?.takeIf { it > 0 }
    val isReady = number(squat) != null && number(bench) != null && number(deadlift) != null

    AlertDialog(
        modifier = Modifier.popIn(),
        onDismissRequest = onDismiss,
        title = { Text("Новый цикл") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(
                    "Цикл ${profile.cycleNumber} закрыт. Отметки начнутся заново, история и графики останутся сквозными.",
                    color = Theme.textSecondary,
                    fontSize = 12.sp
                )
                DecimalField(value = squat, label = "Приседания, ${profile.maximumLabel}", onValueChange = { squat = it })
                DecimalField(value = bench, label = "Жим лёжа, ${profile.maximumLabel}", onValueChange = { bench = it })
                DecimalField(value = deadlift, label = "Становая тяга, ${profile.maximumLabel}", onValueChange = { deadlift = it })
                if (profile.programKind.usesFiveRepMax) {
                    Text(
                        "Пятиповторный максимум и результат теста 1ПМ — разные числа. Ориентировочный 5ПМ около 86–89 % от одноповторного, но это прикидка: проверь на первой тяжёлой тренировке.",
                        color = Theme.textTertiary,
                        fontSize = 11.sp
                    )
                }
            }
        },
        confirmButton = {
            TextButton(
                enabled = isReady,
                onClick = {
                    val s = number(squat); val b = number(bench); val d = number(deadlift)
                    if (s != null && b != null && d != null) {
                        com.texasprogram.app.service.WorkoutSessionManager.forgetProfile(profile.id)
                        onUpdate(profile.startNewCycle(s, b, d))
                    }
                    onDismiss()
                }
            ) { Text("Начать цикл ${profile.cycleNumber + 1}") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Отмена") } },
        containerColor = Theme.dialog,
        titleContentColor = Theme.textPrimary,
        textContentColor = Theme.textPrimary
    )
}
