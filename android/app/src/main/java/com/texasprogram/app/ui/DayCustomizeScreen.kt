package com.texasprogram.app.ui

import com.texasprogram.app.model.parseTrainingNumber
import com.texasprogram.app.model.restrictedPlanEdits
import com.texasprogram.app.model.hasSamePlanSettings

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Undo
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.compose.material3.Icon
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.TextButton
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.model.ExercisePrescription
import com.texasprogram.app.model.LoadPrescription
import com.texasprogram.app.model.PlanEdit
import com.texasprogram.app.model.PlanEditKind
import com.texasprogram.app.model.PlanEditScope
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.formatWeight

/// Черновик своего упражнения: то, что пользователь набирает в форме.
data class ExerciseDraft(
    val target: ExercisePrescription? = null,
    val existingEdit: PlanEdit? = null,
    val name: String = "",
    val sets: Int = 3,
    val reps: String = "8–12",
    val weightText: String = "",
    val loadText: String = ""
) {
    val trimmedName: String get() = name.trim()

    val kilograms: Double?
        get() = parseTrainingNumber(weightText)?.takeIf { it > 0 }

    val load: String? get() = loadText.trim().ifBlank { null }
}

/// Настройка одного дня программы: нажать на любое упражнение для правки/удаления или добавить своё.
@Composable
fun DayCustomizeScreen(
    sourceProfile: ProgramProfile,
    week: Int,
    dayNumber: Int,
    onUpdate: (ProgramProfile) -> Unit,
    contentPadding: PaddingValues,
    closeRequest: Int = 0,
    onClose: () -> Unit = {}
) {
    var profile by remember(sourceProfile.id, week, dayNumber) { mutableStateOf(sourceProfile) }
    var baseline by remember(sourceProfile.id, week, dayNumber) { mutableStateOf(sourceProfile.planEdits) }
    var undoHistory by remember(sourceProfile.id, week, dayNumber) { mutableStateOf<List<List<PlanEdit>>>(emptyList()) }
    var savedUndo by remember(sourceProfile.id, week, dayNumber) { mutableStateOf<List<PlanEdit>?>(null) }
    var reviewing by remember(sourceProfile.id, week, dayNumber) { mutableStateOf(false) }
    var confirmingExit by remember(sourceProfile.id, week, dayNumber) { mutableStateOf(false) }
    var saveError by remember(sourceProfile.id, week, dayNumber) { mutableStateOf<String?>(null) }
    var scope by remember(sourceProfile.id, week, dayNumber) { mutableStateOf(PlanEditScope.EVERY_WEEK) }
    var draft by remember(sourceProfile.id, week, dayNumber) { mutableStateOf<ExerciseDraft?>(null) }
    val changed = profile.planEdits != baseline
    val canCommit = sourceProfile.planEdits == baseline && sourceProfile.completedDayKeys == profile.completedDayKeys &&
        sourceProfile.hasSamePlanSettings(profile)

    fun updateDraft(candidate: ProgramProfile) {
        val edits = sourceProfile.restrictedPlanEdits(profile.planEdits, candidate.planEdits, week, dayNumber, scope)
        if (edits == profile.planEdits) return
        undoHistory = undoHistory + listOf(profile.planEdits)
        // Existing mutators may clean up set logs. A plan draft changes only planEdits.
        profile = profile.copy(planEdits = edits)
    }

    fun requestClose() {
        when {
            reviewing -> reviewing = false
            draft != null -> draft = null
            changed -> confirmingExit = true
            else -> onClose()
        }
    }
    BackHandler { requestClose() }
    LaunchedEffect(closeRequest) { if (closeRequest > 0) requestClose() }

    if (confirmingExit) AlertDialog(
        onDismissRequest = { confirmingExit = false },
        title = { Text("Закрыть без сохранения?") },
        text = { Text("Черновик изменений будет удалён. Сохранённая программа останется прежней.") },
        confirmButton = { TextButton(onClick = onClose) { Text("Удалить черновик", color = Theme.record) } },
        dismissButton = { TextButton(onClick = { confirmingExit = false }) { Text("Продолжить") } }
    )
    if (saveError != null) AlertDialog(
        onDismissRequest = { saveError = null }, title = { Text("План изменился") },
        text = { Text(saveError.orEmpty()) },
        confirmButton = { TextButton(onClick = { saveError = null }) { Text("Понятно") } }
    )

    val comparisons = remember(profile.planEdits, sourceProfile) {
        val before = sourceProfile.workoutPlan
        profile.workoutPlan.weeks.mapNotNull { item ->
            val old = before.weeks.firstOrNull { it.number == item.number }?.days?.firstOrNull { it.number == dayNumber }?.exercises.orEmpty()
            val next = item.days.firstOrNull { it.number == dayNumber }?.exercises.orEmpty()
            if (old == next) null else Triple(item.number, old, next)
        }
    }
    if (reviewing) {
        DayPlanReview(comparisons, contentPadding, onBack = { reviewing = false }, onSave = {
            if (!canCommit) {
                reviewing = false
                saveError = "План изменился на другом экране. Закрой редактор и открой его заново — черновик не перезапишет новые данные."
            } else {
                savedUndo = sourceProfile.planEdits
                onUpdate(sourceProfile.copy(planEdits = profile.planEdits))
                baseline = profile.planEdits
                undoHistory = emptyList()
                reviewing = false
            }
        })
        return
    }

    val generated = profile.generatedExercises(week, dayNumber)
    val dayEdits = profile.edits(week, dayNumber)
    val added = dayEdits.filter { it.kind == PlanEditKind.ADD }

    val current = draft
    if (current != null) {
        ExerciseForm(
            draft = current,
            scope = scope,
            contentPadding = contentPadding,
            onCancel = { draft = null },
            onSave = { value ->
                if (value.trimmedName.isNotEmpty()) {
                    val target = value.target
                    if (target != null) {
                        updateDraft(
                            profile.replaceExercise(
                                target, value.trimmedName, value.sets, value.reps,
                                value.kilograms, value.load, week, dayNumber, scope
                            )
                        )
                    } else if (value.existingEdit != null) {
                        // Редактирование уже добавленного упражнения: заменяем старый edit на новый
                        val withoutOld = profile.removeEdit(value.existingEdit)
                        updateDraft(
                            withoutOld.addExercise(
                                value.trimmedName, value.sets, value.reps,
                                value.kilograms, value.load, week, dayNumber, scope
                            )
                        )
                    } else {
                        updateDraft(
                            profile.addExercise(
                                value.trimmedName, value.sets, value.reps,
                                value.kilograms, value.load, week, dayNumber, scope
                            )
                        )
                    }
                }
                draft = null
            },
            onDelete = {
                val target = current.target
                val edit = current.existingEdit
                if (target != null) {
                    var next = if (edit != null) profile.removeEdit(edit) else profile
                    next = next.hideExercise(target, week, dayNumber, scope)
                    updateDraft(next)
                } else if (edit != null) {
                    updateDraft(profile.removeEdit(edit))
                }
                draft = null
            },
            onReset = if (current.existingEdit != null) {
                {
                    updateDraft(profile.removeEdit(current.existingEdit))
                    draft = null
                }
            } else null
        )
        return
    }

    LazyColumn(
        modifier = Modifier.fillMaxWidth(),
        contentPadding = contentPadding,
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        item(key = "title") { ScreenTitle("Настройка упражнений") }

        item(key = "draft") {
            CardView {
                Text("Неделя $week · День $dayNumber", color = Theme.ink, fontSize = 17.sp, fontWeight = FontWeight.Bold)
                Text("Изменения пока в черновике. Перед сохранением покажем результат для следующих тренировок.", color = Theme.textSecondary, fontSize = 14.sp)
                if (undoHistory.isNotEmpty()) SecondaryButton("Отменить последнюю правку", icon = Icons.Filled.Undo) {
                    profile = profile.copy(planEdits = undoHistory.last())
                    undoHistory = undoHistory.dropLast(1)
                }
                if (savedUndo != null && !changed) SecondaryButton("Отменить сохранение", icon = Icons.Filled.Undo) {
                    if (!canCommit) saveError = "План уже изменился. Открой редактор заново, чтобы не потерять новые правки."
                    else savedUndo?.let { previous ->
                        onUpdate(sourceProfile.copy(planEdits = previous))
                        profile = profile.copy(planEdits = previous)
                        baseline = previous
                        savedUndo = null
                    }
                }
                GradientButton("Просмотреть изменения", enabled = changed && comparisons.isNotEmpty()) { reviewing = true }
            }
        }
        if (sourceProfile.isCompleted(week, dayNumber)) {
            item(key = "completed") {
                CardView { Text("Тренировка завершена. Для изменения программы открой следующий незавершённый день.", color = Theme.warning, fontSize = 16.sp) }
            }
            return@LazyColumn
        }

        item(key = "scope") {
            CardView(Modifier.appearIn(0)) {
                SectionLabel("Куда применить")
                SegmentedControl(
                    options = PlanEditScope.entries.map { it.title },
                    selectedIndex = PlanEditScope.entries.indexOf(scope)
                ) { scope = PlanEditScope.entries[it] }
                Text(scope.explanation, color = Theme.textTertiary, fontSize = 11.sp)
            }
        }

        item(key = "program") {
            CardView(Modifier.appearIn(1)) {
                SectionLabel("Упражнения программы (нажми для изменения)")
                generated.forEach { exercise ->
                    val currentEdit = dayEdits.firstOrNull { it.targetKey == exercise.key }
                    ProgramExerciseRow(
                        exercise = exercise,
                        edit = currentEdit,
                        onClick = {
                            draft = ExerciseDraft(
                                target = exercise,
                                existingEdit = currentEdit,
                                name = currentEdit?.name?.takeIf { it.isNotBlank() } ?: exercise.name,
                                sets = currentEdit?.sets ?: exercise.sets.coerceAtLeast(1),
                                reps = currentEdit?.reps ?: exercise.reps,
                                weightText = currentEdit?.kilograms?.let { formatWeight(it) } ?: weightText(exercise),
                                loadText = currentEdit?.loadText ?: ""
                            )
                        }
                    )
                }
                Text(
                    "Нажми на любое упражнение, чтобы изменить название, число подходов, повторений, вес или удалить его из дня.",
                    color = Theme.textTertiary,
                    fontSize = 11.sp
                )
            }
        }

        item(key = "added") {
            CardView(Modifier.appearIn(2)) {
                SectionLabel("Свои упражнения")
                added.forEach { edit ->
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .pressable {
                                draft = ExerciseDraft(
                                    existingEdit = edit,
                                    name = edit.name,
                                    sets = edit.sets,
                                    reps = edit.reps,
                                    weightText = edit.kilograms?.let { formatWeight(it) } ?: "",
                                    loadText = edit.loadText ?: ""
                                )
                            }
                            .clip(RoundedCornerShape(10.dp))
                            .padding(vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(Modifier.weight(1f, fill = false)) {
                            Text(edit.name, color = Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                            Text(
                                edit.detail + " · " + edit.scope.title.lowercase(),
                                color = Theme.textSecondary,
                                fontSize = 11.sp
                            )
                        }
                        Spacer(Modifier.width(10.dp))
                        IconAction(Icons.Filled.Delete, "Удалить", Theme.record) {
                            updateDraft(profile.removeEdit(edit))
                        }
                    }
                }
                SecondaryButton("Добавить своё упражнение", icon = Icons.Filled.Add) {
                    draft = ExerciseDraft()
                }
            }
        }

        if (dayEdits.isNotEmpty()) {
            item(key = "reset") {
                CardView(Modifier.appearIn(3)) {
                    SecondaryButton("Вернуть день как было", icon = Icons.Filled.Undo, tint = Theme.record) {
                        updateDraft(profile.removeEdits(week, dayNumber))
                    }
                    Text(
                        "Уберёт все правки этого дня и вернёт оригинальные упражнения программы.",
                        color = Theme.textTertiary,
                        fontSize = 11.sp
                    )
                }
            }
        }
    }
}

@Composable
private fun DayPlanReview(
    comparisons: List<Triple<Int, List<ExercisePrescription>, List<ExercisePrescription>>>,
    contentPadding: PaddingValues, onBack: () -> Unit, onSave: () -> Unit
) {
    LazyColumn(contentPadding = contentPadding, verticalArrangement = Arrangement.spacedBy(14.dp)) {
        item(key = "title") { ScreenTitle("Изменения плана") }
        item(key = "summary") {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("Изменится тренировок: ${comparisons.size}. Записанные подходы и завершённые дни сохранятся.", color = Theme.textSecondary, fontSize = 15.sp)
                SecondaryButton("Назад к редактированию", onClick = onBack)
            }
        }
        items(comparisons.size, key = { comparisons[it].first }) { index ->
            val (week, before, after) = comparisons[index]
            CardView {
                Text("Неделя $week", color = Theme.ink, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                Text("Было", color = Theme.textSecondary, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                PlanExerciseSummary(before)
                Text("Станет", color = Theme.accent, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                PlanExerciseSummary(after)
            }
        }
        item(key = "save") { GradientButton("Сохранить в план", enabled = comparisons.isNotEmpty(), onClick = onSave) }
    }
}

@Composable
private fun PlanExerciseSummary(exercises: List<ExercisePrescription>) {
    if (exercises.isEmpty()) Text("Нет упражнений", color = Theme.textSecondary)
    exercises.forEach { exercise ->
        Column {
            Text(exercise.name, color = Theme.ink, fontSize = 16.sp)
            Text(subtitle(exercise), color = Theme.textSecondary, fontSize = 13.sp)
        }
    }
}

@Composable
private fun ProgramExerciseRow(
    exercise: ExercisePrescription,
    edit: PlanEdit?,
    onClick: () -> Unit
) {
    val hidden = edit?.kind == PlanEditKind.HIDE
    Row(
        Modifier
            .fillMaxWidth()
            .pressable(onClick = onClick)
            .clip(RoundedCornerShape(10.dp))
            .padding(vertical = 8.dp, horizontal = 4.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f)) {
            Text(
                edit?.name?.takeIf { it.isNotBlank() } ?: exercise.name,
                color = if (hidden) Theme.textTertiary else Theme.textPrimary,
                fontSize = 14.sp,
                fontWeight = FontWeight.SemiBold,
                textDecoration = if (hidden) TextDecoration.LineThrough else null,
                maxLines = 2
            )
            Text(
                if (edit != null) edit.summary + " · " + edit.scope.title.lowercase() else subtitle(exercise),
                color = if (edit != null) Theme.warning else Theme.textSecondary,
                fontSize = 11.sp,
                maxLines = 2
            )
        }
        Spacer(Modifier.width(8.dp))
        Icon(
            Icons.Filled.ChevronRight,
            contentDescription = "Редактировать",
            tint = Theme.textTertiary,
            modifier = Modifier.size(18.dp)
        )
    }
}

@Composable
private fun ExerciseForm(
    draft: ExerciseDraft,
    scope: PlanEditScope,
    contentPadding: PaddingValues,
    onCancel: () -> Unit,
    onSave: (ExerciseDraft) -> Unit,
    onDelete: () -> Unit,
    onReset: (() -> Unit)? = null
) {
    var value by remember(draft) { mutableStateOf(draft) }
    var setsText by remember(draft) { mutableStateOf(draft.sets.toString()) }
    val sets = (setsText.toIntOrNull() ?: draft.sets).coerceIn(1, 12)

    LazyColumn(
        modifier = Modifier.fillMaxWidth(),
        contentPadding = contentPadding,
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        item(key = "title") {
            ScreenTitle(if (draft.target != null || draft.existingEdit != null) "Настройка упражнения" else "Своё упражнение")
        }

        item(key = "fields") {
            CardView(Modifier.appearIn(0)) {
                SectionLabel("Упражнение")
                TextRow(value.name, "Название") { value = value.copy(name = it) }
                WeightStepper(label = "Подходов", text = setsText, step = 1.0, unit = null) { setsText = it }
                TextRow(value.reps, "Повторения, например 8–12") { value = value.copy(reps = it) }
            }
        }

        item(key = "load") {
            CardView(Modifier.appearIn(1)) {
                SectionLabel("Нагрузка")
                DecimalField(
                    value = value.weightText,
                    label = "Вес, кг",
                    onValueChange = { value = value.copy(weightText = it) }
                )
                TextRow(value.loadText, "Или подпись: RPE 8, до отказа") { value = value.copy(loadText = it) }
                Text(
                    "Если указать вес, приложение посчитает разминку и подставит его в подходы.",
                    color = Theme.textTertiary,
                    fontSize = 11.sp
                )
            }
        }

        item(key = "save") {
            CardView(Modifier.appearIn(2)) {
                SecondaryButton(
                    if (draft.target != null || draft.existingEdit != null) "Сохранить изменения" else "Добавить упражнение",
                    icon = Icons.Filled.Check,
                    enabled = value.trimmedName.isNotEmpty() && (value.weightText.isBlank() || parseTrainingNumber(value.weightText) != null)
                ) { onSave(value.copy(sets = sets)) }

                if (draft.target != null || draft.existingEdit != null) {
                    SecondaryButton(
                        "Удалить упражнение",
                        icon = Icons.Filled.Delete,
                        tint = Theme.record,
                        onClick = onDelete
                    )
                }

                if (onReset != null) {
                    SecondaryButton(
                        "Вернуть как было",
                        icon = Icons.Filled.Undo,
                        tint = Theme.warning,
                        onClick = onReset
                    )
                }

                SecondaryButton("Отмена", tint = Theme.textSecondary, onClick = onCancel)
                Text(scope.explanation, color = Theme.textTertiary, fontSize = 11.sp)
            }
        }
    }
}

@Composable
private fun IconAction(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    description: String,
    tint: Color,
    onClick: () -> Unit
) {
    Box(
        Modifier
            .size(34.dp)
            .pressable(onClick = onClick)
            .clip(CircleShape),
        contentAlignment = Alignment.Center
    ) {
        Icon(icon, contentDescription = description, tint = tint, modifier = Modifier.size(18.dp))
    }
}

private fun weightText(exercise: ExercisePrescription): String {
    val load = exercise.load
    return if (load is LoadPrescription.Kilograms) formatWeight(load.value) else ""
}

private fun subtitle(exercise: ExercisePrescription): String {
    val volume = if (exercise.sets > 0) "${exercise.sets} × ${exercise.reps}" else exercise.reps
    return volume + " · " + exercise.load.displayText
}
