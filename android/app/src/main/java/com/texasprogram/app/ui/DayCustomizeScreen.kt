package com.texasprogram.app.ui

import com.texasprogram.app.model.parseTrainingNumber
import com.texasprogram.app.model.dayPlan
import com.texasprogram.app.model.suggestedCycle
import com.texasprogram.app.model.resizeCycle
import com.texasprogram.app.model.updatingAddition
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
import com.texasprogram.app.model.PersonalRule
import com.texasprogram.app.model.TrainingProgramKind
import com.texasprogram.app.model.personalRule
import com.texasprogram.app.service.L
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
    val loadText: String = "",
    val changedLift: String? = null,
    val rule: PersonalRule? = null
) {
    val trimmedName: String get() = name.trim()

    val kilograms: Double?
        get() = parseTrainingNumber(weightText)?.takeIf { it > 0 }

    val load: String? get() = loadText.trim().ifBlank { null }
}

private fun ProgramProfile.withDraft(draft: ProgramProfile): ProgramProfile =
    copy(planEdits = draft.planEdits, customProgram = draft.customProgram, cycleWeeks = draft.cycleWeeks)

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
    var baseline by remember(sourceProfile.id, week, dayNumber) { mutableStateOf(sourceProfile) }
    var undoHistory by remember(sourceProfile.id, week, dayNumber) { mutableStateOf<List<ProgramProfile>>(emptyList()) }
    var savedUndo by remember(sourceProfile.id, week, dayNumber) { mutableStateOf<ProgramProfile?>(null) }
    var reviewing by remember(sourceProfile.id, week, dayNumber) { mutableStateOf(false) }
    var confirmingExit by remember(sourceProfile.id, week, dayNumber) { mutableStateOf(false) }
    var saveError by remember(sourceProfile.id, week, dayNumber) { mutableStateOf<String?>(null) }
    var scope by remember(sourceProfile.id, week, dayNumber) { mutableStateOf(PlanEditScope.EVERY_WEEK) }
    var draft by remember(sourceProfile.id, week, dayNumber) { mutableStateOf<ExerciseDraft?>(null) }
    var choosing by remember(sourceProfile.id, week, dayNumber) { mutableStateOf(false) }
    if (choosing) ExerciseLibrarySheet(sourceProfile, onUpdateProfile = {}, onDismiss = { choosing = false },
        onChoose = { name -> draft = ExerciseDraft(name = name) })
    val changed = profile.planEdits != baseline.planEdits || profile.customProgram != baseline.customProgram
    val canCommit = sourceProfile.planEdits == baseline.planEdits && sourceProfile.completedDayKeys == baseline.completedDayKeys &&
        sourceProfile.hasSamePlanSettings(baseline)

    // restrictedPlanEdits сохранит варианты этой строки за пределами выбранных недель.
    fun removeFromDraft(edit: PlanEdit): ProgramProfile {
        if (edit.kind != PlanEditKind.ADD) return profile.removeEdit(edit)
        val rowID = edit.addedRowID ?: edit.id
        return profile.copy(planEdits = profile.planEdits.filterNot {
            it.kind == PlanEditKind.ADD && it.day == edit.day && it.isPeaking == edit.isPeaking &&
                (it.addedRowID ?: it.id) == rowID
        })
    }

    fun updateDraft(candidate: ProgramProfile, selected: PlanEditScope = scope, editing: PlanEdit? = null) {
        if (sourceProfile.isCompleted(week, dayNumber)) return
        val replacement = candidate.planEdits.lastOrNull()
        val edits = if (editing?.kind == PlanEditKind.ADD && replacement?.kind == PlanEditKind.ADD &&
            ProgramProfile.weightStepKey(editing.name) == ProgramProfile.weightStepKey(replacement.name)) {
            profile.updatingAddition(editing, replacement, week, selected)
        } else sourceProfile.restrictedPlanEdits(profile.planEdits, candidate.planEdits, week, dayNumber, selected)
        if (edits == profile.planEdits) return
        undoHistory = undoHistory + profile
        // Discard any changes to logs made by the underlying edit operations.
        val custom = candidate.customProgram
        val initial = baseline.customProgram?.liftRules
        val next = if (custom != null && custom.liftRules != initial) {
            val saved = baseline.planEdits.map { it.addedRowID ?: it.id }.toSet()
            val pending = edits.filter { it.kind == PlanEditKind.ADD && (it.addedRowID ?: it.id) !in saved }
                .mapNotNull { PersonalRule.liftID(it.name) }.toSet()
            val rules = initial.orEmpty().filterNot { it.lift in pending } + custom.liftRules.orEmpty().filter { it.lift in pending }
            custom.copy(liftRules = if (pending.isEmpty()) initial else rules.takeIf { it.isNotEmpty() })
        } else custom
        profile = profile.copy(planEdits = edits, customProgram = next)
    }

    fun requestClose() {
        when {
            choosing -> choosing = false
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

    val comparisons = remember(profile, baseline) {
        val before = baseline.workoutPlan
        profile.workoutPlan.weeks.flatMap { item ->
            val previous = before.weeks.firstOrNull { it.number == item.number }
            item.days.mapNotNull { day ->
                val old = previous?.days?.firstOrNull { it.number == day.number }?.exercises.orEmpty()
                if (old == day.exercises || profile.isCompleted(item.number, day.number)) null
                else Triple(L("Неделя") + " " + item.number + " · " + L("День") + " " + day.number, old, day.exercises)
            }
        }
    }
    if (reviewing) {
        DayPlanReview(comparisons, contentPadding, onBack = { reviewing = false }, onSave = {
            if (!canCommit) {
                reviewing = false
                saveError = "План изменился на другом экране. Закрой редактор и открой его заново — черновик не перезапишет новые данные."
            } else {
                savedUndo = baseline
                onUpdate(sourceProfile.withDraft(profile))
                baseline = profile
                undoHistory = emptyList()
                reviewing = false
            }
        })
        return
    }

    val generated = profile.generatedExercises(week, dayNumber)
    val dayEdits = profile.edits(week, dayNumber)
    val planned = profile.dayPlan(week, dayNumber)?.exercises.orEmpty()
    val added = dayEdits.filter { it.kind == PlanEditKind.ADD }

    val current = draft
    if (current != null) {
        ExerciseForm(
            draft = current,
            initialScope = if (current.existingEdit?.scope == PlanEditScope.SINGLE) PlanEditScope.SINGLE else scope,
            profile = profile,
            dayNumber = dayNumber,
            week = week,
            contentPadding = contentPadding,
            onCancel = { draft = null },
            onSave = { value, selected ->
                scope = selected
                if (value.trimmedName.isNotEmpty()) {
                    val target = value.target
                    var next = if (target != null) {
                        profile.replaceExercise(target, value.trimmedName, value.sets, value.reps,
                            value.kilograms, value.load, week, dayNumber, selected)
                    } else {
                        val base = value.existingEdit?.let { removeFromDraft(it) } ?: profile
                        base.addExercise(value.trimmedName, value.sets, value.reps,
                            value.kilograms, value.load, week, dayNumber, selected)
                    }
                    val lift = value.changedLift
                    val custom = next.customProgram
                    if (lift != null && custom != null && PersonalRule.liftID(value.trimmedName) == lift) {
                        val rules = custom.liftRules.orEmpty().filterNot { it.lift == lift } + listOfNotNull(value.rule)
                        next = next.copy(customProgram = custom.copy(liftRules = rules.takeIf { it.isNotEmpty() }))
                    }
                    updateDraft(next, selected, value.existingEdit)
                }
                draft = null
            },
            onDelete = { selected ->
                val target = current.target
                val edit = current.existingEdit
                if (target != null) {
                    var next = if (edit != null) profile.removeEdit(edit) else profile
                    next = next.hideExercise(target, week, dayNumber, selected)
                    updateDraft(next, selected)
                } else if (edit != null) {
                    updateDraft(removeFromDraft(edit), selected)
                }
                draft = null
            },
            onReset = if (current.target != null && current.existingEdit != null) {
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
                    profile = undoHistory.last()
                    undoHistory = undoHistory.dropLast(1)
                }
                if (savedUndo != null && !changed) SecondaryButton("Отменить сохранение", icon = Icons.Filled.Undo) {
                    if (!canCommit) saveError = "План уже изменился. Открой редактор заново, чтобы не потерять новые правки."
                    else savedUndo?.let { previous ->
                        onUpdate(sourceProfile.withDraft(previous))
                        profile = previous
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

        if (changed && !com.texasprogram.app.service.WorkoutSessionManager.isRunning) item(key = "extend") {
            val target = remember(profile) { profile.suggestedCycle() }
            if (target != null) CardView {
                CycleExtensionOffer(target) {
                    undoHistory = undoHistory + profile
                    profile = profile.resizeCycle(target)
                }
            }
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
                        ExerciseThumb(edit.name, 44.dp)
                        Spacer(Modifier.width(10.dp))
                        Column(Modifier.weight(1f, fill = false)) {
                            Text(edit.name, color = Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                            val row = planned.firstOrNull { it.id == edit.prescription.id && it.personal != null }
                            Text(
                                (row?.let { subtitle(it) } ?: edit.detail) + " · " + edit.scope.title.lowercase(),
                                color = Theme.textSecondary,
                                fontSize = 11.sp
                            )
                        }
                        Spacer(Modifier.width(10.dp))
                        IconAction(Icons.Filled.Delete, "Удалить", Theme.record) {
                            updateDraft(removeFromDraft(edit))
                        }
                    }
                }
                SecondaryButton("Добавить новое упражнение", icon = Icons.Filled.Add) {
                    choosing = true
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
    comparisons: List<Triple<String, List<ExercisePrescription>, List<ExercisePrescription>>>,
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
                Text(week, color = Theme.ink, fontSize = 18.sp, fontWeight = FontWeight.Bold)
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
    initialScope: PlanEditScope,
    profile: ProgramProfile,
    week: Int,
    dayNumber: Int,
    contentPadding: PaddingValues,
    onCancel: () -> Unit,
    onSave: (ExerciseDraft, PlanEditScope) -> Unit,
    onDelete: (PlanEditScope) -> Unit,
    onReset: (() -> Unit)? = null
) {
    var value by remember(draft) { mutableStateOf(draft) }
    var scope by remember(draft) { mutableStateOf(initialScope) }
    var configuring by remember(draft) { mutableStateOf(false) }
    val adding = draft.target == null && draft.existingEdit == null
    val lift = if (adding && profile.programKind == TrainingProgramKind.CUSTOM && profile.customProgram != null)
        PersonalRule.liftID(value.trimmedName) else null
    val duplicate = lift != null && profile.workoutPlan.weeks.firstOrNull { it.number == week }
        ?.days?.firstOrNull { it.number == dayNumber }?.exercises?.any { PersonalRule.liftID(it.name) == lift } == true
    val selected = if (lift == null) null else if (lift == value.changedLift) value.rule else profile.personalRule(lift)
    if (configuring && lift != null && !duplicate) {
        PersonalRuleDialog(value.trimmedName, lift, selected, true,
            onSave = { rule ->
                value = value.copy(changedLift = lift, rule = rule)
                true
            }, dismiss = { configuring = false })
    }
    var setsText by remember(draft) { mutableStateOf(draft.sets.toString()) }
    val sets = (setsText.toIntOrNull() ?: draft.sets).coerceIn(1, 15)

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
                if (value.trimmedName.isNotEmpty()) ExerciseThumb(value.trimmedName, 64.dp)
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

        if (lift != null) item(key = "rule") {
            CardView {
                SectionLabel("Программа нагрузки")
                if (duplicate) {
                    Text("Это движение уже есть в этом дне. Схема применяется только к первому блоку.",
                        color = Theme.warning, fontSize = 13.sp)
                } else {
                    SecondaryButton(PersonalRule.title(selected?.source.orEmpty()), icon = Icons.Filled.ChevronRight) {
                        configuring = true
                    }
                    if (selected != null) Text(
                        "Схема задаёт вес, подходы и повторы во все дни с этим движением. Ручные значения останутся на случай отключения схемы.",
                        color = Theme.textSecondary, fontSize = 13.sp)
                }
            }
        }
        if (draft.target == null) item(key = "scope") {
            CardView {
                SectionLabel("Куда применить")
                SegmentedControl(PlanEditScope.entries.map { it.title }, PlanEditScope.entries.indexOf(scope)) {
                    scope = PlanEditScope.entries[it]
                }
            }
        }

        item(key = "save") {
            CardView(Modifier.appearIn(2)) {
                SecondaryButton(
                    if (adding) "Добавить в черновик" else "Сохранить изменения",
                    icon = Icons.Filled.Check,
                    enabled = value.trimmedName.isNotEmpty() && value.reps.isNotBlank() &&
                        (setsText.toIntOrNull() ?: 0) in 1..15 && (value.weightText.isBlank() || value.kilograms != null)
                ) { onSave(value.copy(sets = sets), scope) }

                if (draft.target != null || draft.existingEdit != null) {
                    SecondaryButton(
                        "Удалить упражнение",
                        icon = Icons.Filled.Delete,
                        tint = Theme.record,
                        onClick = { onDelete(scope) }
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
    exercise.personal?.let { stage ->
        return L(PersonalRule.title(stage.source)) + " · " +
            (if (stage.mixed) L("По подходам") else volume + " · " + exercise.load.displayText)
    }
    return volume + " · " + exercise.load.displayText
}
