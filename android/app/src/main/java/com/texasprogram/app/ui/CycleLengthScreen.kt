package com.texasprogram.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.model.*
import com.texasprogram.app.service.L
import com.texasprogram.app.service.RuPlural
import com.texasprogram.app.service.WorkoutSessionManager

@Composable
internal fun CycleWeekPicker(
    weeks: Int, minimum: Int = 1, upper: Boolean = false, initial: Int? = null, select: (Int) -> Unit
) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("Длительность цикла", color = Theme.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(weeks.toString() + " " + RuPlural.word(weeks, "неделя", "недели", "недель"),
                modifier = Modifier.weight(1f), color = Theme.accent, fontSize = 21.sp, fontWeight = FontWeight.Bold)
            CycleChip("−", Modifier.width(48.dp), false, weeks > minimum) { select(weeks - 1) }
            CycleChip("+", Modifier.width(48.dp), false, weeks < 52) { select(weeks + 1) }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            val options = if (initial == null) listOf(4, if (upper) 7 else 6, 8, 12) else listOf(2, 4, 8)
            options.forEach { n ->
                val target = (initial ?: 0) + n
                CycleChip((if (initial == null) "" else "+") + n, Modifier.weight(1f), weeks == target,
                    target in minimum..52) { select(target) }
            }
        }
        if (upper) Text("После 14 жимовых тренировок волна повторяется с тем же 1ПМ.",
            color = Theme.textSecondary, fontSize = 12.sp)
    }
}

@Composable
private fun CycleChip(label: String, modifier: Modifier, selected: Boolean, enabled: Boolean, tap: () -> Unit) {
    Box(modifier.height(48.dp).clip(RoundedCornerShape(12.dp))
        .background(if (selected) Theme.accent.copy(alpha = 0.16f) else Theme.surfaceSoft)
        .pressable(enabled = enabled, onClick = tap), contentAlignment = Alignment.Center) {
        Text(label, color = if (!enabled) Theme.textTertiary else if (selected) Theme.accent else Theme.textPrimary,
            fontWeight = FontWeight.Bold, fontSize = 16.sp)
    }
}

private val LiftProgress.positionText: String
    get() = when {
        paused -> L("На паузе")
        finished -> L("Цикл завершён")
        next == null -> L("Настроить")
        else -> L("Неделя") + " " + next?.week + "/" + stages.last().week
    }

@Composable
internal fun CyclePlanControl(
    profile: ProgramProfile, onUpdate: (ProgramProfile) -> Unit, finishing: Boolean = false,
    didResize: () -> Unit = {}
) {
    if (!profile.flexibleCycle) return
    val count = profile.workoutPlan.weeks.size
    val rows = remember(profile) { profile.liftProgress() }
    var showing by remember(profile.id, profile.cycleNumber, count) { mutableStateOf(false) }
    val running = WorkoutSessionManager.isRunning
    CardView(Modifier.pressable(enabled = !running) { showing = true }) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(if (finishing && count < 52) "Продлить цикл" else "Длительность цикла",
                color = Theme.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
            Text(L("Неделя") + " " + profile.currentWeek + "/" + count, color = Theme.accent, fontSize = 13.sp)
            Icon(Icons.Filled.ChevronRight, null, tint = Theme.textSecondary)
        }
        LineMeter(profile.completedDayCount.toFloat() / profile.totalDays.coerceAtLeast(1), height = 5.dp)
        rows.forEach { row ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(L(row.name) + " · " + L(PersonalRule.title(row.rule.source)), modifier = Modifier.weight(1f),
                    color = Theme.textSecondary, fontSize = 13.sp)
                Text(row.positionText, color = Theme.accent, fontSize = 12.sp)
            }
        }
        if (rows.any { !it.paused && !it.finished && (it.finishWeek ?: 53) > count })
            Text("Есть схемы, которые не успеют завершиться за этот цикл.", color = Theme.warning, fontSize = 12.sp)
        if (running) Text("Заверши тренировку, чтобы изменить цикл.", color = Theme.textSecondary, fontSize = 12.sp)
    }
    if (showing && !running) CycleLengthDialog(profile, rows, count, onUpdate, { showing = false }, didResize)
}

@Composable
private fun CycleLengthDialog(
    profile: ProgramProfile, rows: List<LiftProgress>, original: Int, update: (ProgramProfile) -> Unit,
    dismiss: () -> Unit, didResize: () -> Unit
) {
    val minimum = remember(profile) { profile.minimumCycleWeeks }
    var weeks by remember { mutableIntStateOf(original) }
    var confirming by remember { mutableStateOf(false) }
    var editing by remember { mutableStateOf<LiftProgress?>(null) }
    val unfinished = rows.filter { !it.finished && !it.paused }
    val suggested = unfinished.mapNotNull { it.finishWeek }.maxOrNull()
    fun commit() {
        if (WorkoutSessionManager.isRunning) return
        val changed = profile.resizeCycle(weeks)
        if (changed === profile) return
        update(changed)
        dismiss()
        didResize()
    }
    AlertDialog(
        onDismissRequest = dismiss,
        containerColor = Theme.surface,
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                CycleWeekPicker(weeks, minimum, profile.programKind == TrainingProgramKind.UPPER_LOWER, original) { weeks = it }
                if (minimum > 1) Text(L("Минимум с учётом записей и текущей недели") + " · " + minimum,
                    color = Theme.textSecondary, fontSize = 12.sp)
                if (suggested != null && suggested > weeks && unfinished.all { it.finishWeek != null })
                    SecondaryButton(L("До завершения всех схем") + " · " + suggested) { weeks = suggested }
                if (rows.isNotEmpty()) {
                    Text("Индивидуальные программы", color = Theme.textPrimary, fontWeight = FontWeight.Bold)
                    rows.forEach { row ->
                        Column(Modifier.clip(RoundedCornerShape(16.dp)).background(Theme.surfaceSoft).padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text(row.name, color = Theme.textPrimary, fontWeight = FontWeight.Bold)
                            Text(L(PersonalRule.title(row.rule.source)) + " · " + row.positionText,
                                color = Theme.textSecondary, fontSize = 13.sp)
                            LineMeter(row.done.toFloat() / row.stages.size.coerceAtLeast(1), height = 5.dp)
                            Text(L("Выполнено тренировок") + " · " + row.done + "/" + row.stages.size,
                                color = Theme.textSecondary, fontSize = 12.sp)
                            row.next?.let { stage ->
                                Text(stage.position + " · " + stage.detail, color = Theme.textPrimary, fontSize = 13.sp)
                                val end = row.finishWeek
                                when {
                                    row.available == 0 -> Text("Нет подходящих дней. Добавь это упражнение в программу.",
                                        color = Theme.textSecondary, fontSize = 12.sp)
                                    end == null -> Text("Потребуется ещё один цикл или больше дней с этим упражнением.",
                                        color = Theme.warning, fontSize = 12.sp)
                                    else -> {
                                        Text(L("Прогноз завершения") + " · " + L("Неделя") + " " + end,
                                            color = if (end > weeks) Theme.warning else Theme.success, fontSize = 12.sp)
                                        if (end > weeks && !row.paused)
                                            SecondaryButton("Продлить до этой недели") { weeks = end }
                                    }
                                }
                            }
                            if (row.paused) SecondaryButton("Продолжить схему", enabled = row.available > 0) {
                                update(profile.withPlanRule(row.rule.lift, row.rule))
                            } else SecondaryButton(if (row.finished) "Новый цикл или смена схемы" else "Настроить") {
                                editing = row
                            }
                        }
                    }
                    Text("Считаем по дням с этим движением. Пропуски не расходуют этапы. Незавершённые схемы продолжатся в следующем цикле своей программы.",
                        fontSize = 12.sp, color = Theme.textSecondary)
                }
            }
        },
        confirmButton = {
            TextButton(enabled = weeks != original && weeks >= minimum,
                onClick = { if (weeks < original) confirming = true else commit() }) { Text("Сохранить") }
        },
        dismissButton = { TextButton(onClick = dismiss) { Text("Закрыть") } }
    )
    if (confirming) AlertDialog(
        onDismissRequest = { confirming = false }, title = { Text("Сократить цикл?") },
        text = { Text("Дни за новой границей исчезнут из плана. Записи и прогресс схем сохранятся.") },
        confirmButton = { TextButton(onClick = { confirming = false; commit() }) { Text("Сократить цикл") } },
        dismissButton = { TextButton(onClick = { confirming = false }) { Text("Отмена") } }
    )
    editing?.let { row ->
        PersonalRuleDialog(row.name, row.rule.lift, row.rule, true, onSave = { value ->
            if (WorkoutSessionManager.isRunning || profile.personalRule(row.rule.lift) != row.rule) false
            else { update(profile.withPlanRule(row.rule.lift, value)); true }
        }, dismiss = { editing = null })
    }
}

@Composable
internal fun CycleExtensionOffer(count: Int, apply: () -> Unit) {
    Text("Есть схемы, которые не успеют завершиться за этот цикл.", color = Theme.warning, fontSize = 13.sp)
    if (count <= 52) SecondaryButton(L("Продлить цикл до недели") + " " + count, onClick = apply)
    else Text("Потребуется ещё один цикл или больше дней с этим упражнением.", color = Theme.textSecondary, fontSize = 12.sp)
}
