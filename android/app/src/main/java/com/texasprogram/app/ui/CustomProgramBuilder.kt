package com.texasprogram.app.ui

import com.texasprogram.app.service.L
import com.texasprogram.app.model.parseTrainingNumber

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ArrowDownward
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.KeyboardArrowLeft
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.model.suggestedCycle
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.PersonalRule
import com.texasprogram.app.model.CustomDay
import com.texasprogram.app.model.CustomExercise
import com.texasprogram.app.model.CustomProgram
import com.texasprogram.app.model.SplitTemplate
import com.texasprogram.app.model.formatWeight

/// Сборка своей программы: схема разбивки, число недель и упражнения по дням.
@Composable
fun CustomProgramBuilder(
    contentPadding: PaddingValues,
    onBack: () -> Unit,
    /// Готовая программа, например скопированная у друга из ленты.
    carryRules: List<PersonalRule> = emptyList(),
    initial: CustomProgram? = null,
    title: String = "Своя программа",
    saveTitle: String = "Запустить программу",
    onSave: (CustomProgram) -> Unit
) {
    var program by remember {
        mutableStateOf(initial?.copy(weeks = initial.weeks.coerceIn(1, 52)) ?: CustomProgram.skeleton(SplitTemplate.FULL_BODY, "Своя программа", 8))
    }
    var editing by remember { mutableStateOf<Pair<String, CustomExercise?>?>(null) }
    var pendingTemplate by remember { mutableStateOf<SplitTemplate?>(null) }

    var editingLift by remember { mutableStateOf<CustomExercise?>(null) }
    val lifts = program.days.flatMap { it.exercises }
        .mapNotNull { row -> PersonalRule.liftID(row.name)?.let { it to row } }
        .distinctBy { it.first }
    editingLift?.let { row ->
        val lift = PersonalRule.liftID(row.name) ?: return@let
        PersonalRuleDialog(row.name, lift, program.liftRules?.firstOrNull { it.lift == lift }, true,
            onSave = { rule ->
                val rules = program.liftRules.orEmpty().filterNot { it.lift == lift } + listOfNotNull(rule)
                program = program.copy(liftRules = rules.takeIf { it.isNotEmpty() })
                true
            }, dismiss = { editingLift = null })
    }
    var choosingDay by remember { mutableStateOf<String?>(null) }
    var initialName by remember { mutableStateOf("") }
    choosingDay?.let { dayId ->
        val catalog = remember { ProgramProfile() }
        ExerciseLibrarySheet(catalog, onUpdateProfile = {}, onDismiss = { choosingDay = null },
            onChoose = { name ->
                initialName = name
                editing = dayId to null
            })
    }
    val suggestion = remember(program) { program.suggestedCycle }
    val draft = editing
    if (draft != null) {
        androidx.activity.compose.BackHandler { editing = null }
        CustomExerciseForm(
            contentPadding = contentPadding,
            existing = draft.second,
            initialName = initialName,
            onCancel = { editing = null },
            onDelete = { exerciseId ->
                program = program.copy(days = program.days.map { day ->
                    if (day.id == draft.first) day.copy(exercises = day.exercises.filterNot { it.id == exerciseId }) else day
                })
                editing = null
            },
            onSave = { exercise ->
                program = program.copy(days = program.days.map { day ->
                    if (day.id != draft.first) day
                    else if (day.exercises.any { it.id == exercise.id }) {
                        day.copy(exercises = day.exercises.map { if (it.id == exercise.id) exercise else it })
                    } else {
                        day.copy(exercises = day.exercises + exercise)
                    }
                })
                editing = null
            }
        )
        return
    }

    LazyColumn(
        modifier = Modifier.fillMaxWidth(),
        contentPadding = contentPadding,
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        item(key = "title") {
            ScreenTitle(title) {
                Box(
                    Modifier
                        .size(40.dp)
                        .pressable(onClick = onBack)
                        .clip(CircleShape)
                        .background(Theme.surfaceSoft),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.Filled.KeyboardArrowLeft, contentDescription = "Назад", tint = Theme.textPrimary, modifier = Modifier.size(22.dp))
                }
            }
        }

        item(key = "base") {
            CardView(Modifier.appearIn(0)) {
                SectionLabel("Разбивка")
                TextRow(program.name, "Название") { program = program.copy(name = it) }
                SegmentedControl(
                    options = SplitTemplate.entries.map { it.title },
                    selectedIndex = SplitTemplate.entries.indexOf(program.template)
                ) { index ->
                    val template = SplitTemplate.entries[index]
                    if (template == program.template) return@SegmentedControl
                    // Смена схемы пересобирает дни: у неё своё число и свои названия.
                    // Если упражнения уже добавлены — спрашиваем подтверждение.
                    if (program.days.map { it.title } == template.dayTitles) {
                        program = program.copy(template = template)
                    } else if (program.days.any { it.exercises.isNotEmpty() }) {
                        pendingTemplate = template
                    } else {
                        program = CustomProgram.skeleton(template, program.name, program.weeks)
                    }
                }
                Text(program.template.explanation, color = Theme.textTertiary, fontSize = 11.sp)
                CycleWeekPicker(program.weeks) { program = program.copy(weeks = it) }
            }
        }

        items(program.days, key = { it.number }) { day ->
            CardView {
                SectionLabel("День ${day.number}")
                TextRow(day.title, "Название дня") { title ->
                    program = program.copy(days = program.days.map { if (it.id == day.id) it.copy(title = title) else it })
                }
                day.exercises.forEachIndexed { index, exercise ->
                    ExerciseRow(
                        exercise = exercise,
                        scheme = program.liftRules?.firstOrNull { it.lift == PersonalRule.liftID(exercise.name) }
                            ?.let { PersonalRule.title(it.source) },
                        canMoveUp = index > 0,
                        canMoveDown = index < day.exercises.size - 1,
                        onOpen = { editing = day.id to exercise },
                        onMove = { offset ->
                            program = program.copy(days = program.days.map {
                                if (it.id == day.id) it.copy(exercises = it.exercises.moved(index, index + offset)) else it
                            })
                        }
                    )
                }
                SecondaryButton("Добавить упражнение", icon = Icons.Filled.Add) { choosingDay = day.id }
            }
        }

        if (lifts.isNotEmpty()) item(key = "load") {
            CardView {
                SectionLabel("Программа нагрузки")
                lifts.forEach { (lift, row) ->
                    val code = program.liftRules?.firstOrNull { it.lift == lift }?.source.orEmpty()
                    Column(Modifier.fillMaxWidth().pressable { editingLift = row }.padding(vertical = 8.dp)) {
                        Text(row.name, color = Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Bold)
                        Text(PersonalRule.title(code), color = Theme.accent, fontSize = 13.sp)
                    }
                    val saved = carryRules.firstOrNull { it.lift == lift }
                    if (code.isEmpty() && saved != null) {
                        SecondaryButton(L("Продолжить схему") + " · " + L(PersonalRule.title(saved.source)) +
                            " · " + formatWeight(saved.maximum) + " " + L("кг")) {
                            program = program.copy(liftRules = program.liftRules.orEmpty() + saved)
                        }
                    }
                }
            }
        }

        if (suggestion != null) item(key = "extend") {
            CardView { CycleExtensionOffer(suggestion) { program = program.copy(weeks = suggestion) } }
        }
        item(key = "start") {
            CardView(Modifier.appearIn(program.days.size + 1)) {
                GradientButton(saveTitle, enabled = program.isRunnable) {
                    val active = lifts.map { it.first }
                    onSave(program.copy(liftRules = program.liftRules?.filter { it.lift in active }))
                }
                Text(
                    if (program.isRunnable)
                        "Дни лягут на календарь по настройкам расписания. Программу можно будет править из «Своих упражнений»."
                    else
                        "Чтобы запустить, добавь хотя бы одно упражнение в каждый день.",
                    color = Theme.textTertiary,
                    fontSize = 11.sp
                )
            }
        }
    }

    pendingTemplate?.let { next ->
        androidx.compose.material3.AlertDialog(
            modifier = Modifier.popIn(),
            onDismissRequest = { pendingTemplate = null },
            containerColor = Theme.dialog,
            title = { Text("Сменить схему?", color = Theme.textPrimary, fontWeight = FontWeight.Bold) },
            text = { Text("Добавленные упражнения будут удалены, так как у новой схемы другой набор дней.", color = Theme.textSecondary) },
            confirmButton = {
                androidx.compose.material3.TextButton(onClick = {
                    program = CustomProgram.skeleton(next, program.name, program.weeks)
                    pendingTemplate = null
                }) { Text("Сменить и очистить", color = Theme.record, fontWeight = FontWeight.Bold) }
            },
            dismissButton = {
                androidx.compose.material3.TextButton(onClick = { pendingTemplate = null }) { Text("Отмена") }
            }
        )
    }
}

/// Перестановка элемента списка. Компоуз не умеет перетаскивать из коробки,
/// поэтому порядок меняется стрелками — так надёжнее, чем свой жест.
private fun <T> List<T>.moved(from: Int, to: Int): List<T> {
    if (from == to || to !in indices) return this
    val result = toMutableList()
    result.add(to, result.removeAt(from))
    return result
}

@Composable
private fun ExerciseRow(
    exercise: CustomExercise,
    scheme: String?,
    canMoveUp: Boolean,
    canMoveDown: Boolean,
    onOpen: () -> Unit,
    onMove: (Int) -> Unit
) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        ExerciseThumb(exercise.name, 44.dp)
        Spacer(Modifier.width(10.dp))
        Column(
            Modifier
                .weight(1f, fill = false)
                .pressable(onClick = onOpen)
        ) {
            Text(exercise.name, color = Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
            Text(scheme ?: exercise.detail, color = Theme.textSecondary, fontSize = 11.sp)
        }
        Spacer(Modifier.width(8.dp))
        if (canMoveUp) {
            Box(
                Modifier.size(30.dp).pressable { onMove(-1) }.clip(CircleShape),
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.Filled.ArrowUpward, contentDescription = "Выше", tint = Theme.textSecondary, modifier = Modifier.size(16.dp))
            }
        }
        if (canMoveDown) {
            Box(
                Modifier.size(30.dp).pressable { onMove(1) }.clip(CircleShape),
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.Filled.ArrowDownward, contentDescription = "Ниже", tint = Theme.textSecondary, modifier = Modifier.size(16.dp))
            }
        }
    }
}

@Composable
private fun CustomExerciseForm(
    contentPadding: PaddingValues,
    existing: CustomExercise?,
    initialName: String,
    onCancel: () -> Unit,
    onDelete: (String) -> Unit,
    onSave: (CustomExercise) -> Unit
) {
    var name by remember(existing) { mutableStateOf(existing?.name ?: initialName) }
    var setsText by remember(existing) { mutableStateOf((existing?.sets ?: 3).toString()) }
    var reps by remember(existing) { mutableStateOf(existing?.reps ?: "5") }
    var weight by remember(existing) { mutableStateOf(existing?.kilograms?.let { formatWeight(it) } ?: "") }
    var loadText by remember(existing) { mutableStateOf(existing?.loadText ?: "") }
    var increment by remember(existing) {
        mutableStateOf(existing?.weeklyIncrement?.takeIf { it != 0.0 }?.let { formatWeight(it) } ?: "")
    }

    fun number(text: String) = parseTrainingNumber(text, minimum = -1000.0)
    val sets = setsText.toIntOrNull()?.takeIf { it in 1..12 }
    val kilograms = parseTrainingNumber(weight, minimum = 0.5)

    LazyColumn(
        modifier = Modifier.fillMaxWidth(),
        contentPadding = contentPadding,
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        item(key = "title") { ScreenTitle(if (existing == null) "Новое упражнение" else "Упражнение") }

        item(key = "fields") {
            CardView(Modifier.appearIn(0)) {
                SectionLabel("Упражнение")
                if (name.isNotBlank()) ExerciseThumb(name.trim(), 64.dp)
                TextRow(name, "Название") { name = it }
                WeightStepper(label = "Подходов", text = setsText, step = 1.0, unit = null) { setsText = it }
                TextRow(reps, "Повторения, например 5 или 8–12") { reps = it }
            }
        }

        item(key = "load") {
            CardView(Modifier.appearIn(1)) {
                SectionLabel("Нагрузка")
                DecimalField(value = weight, label = "Вес, кг", onValueChange = { weight = it })
                TextRow(loadText, "Или подпись: RPE 8, свой вес") { loadText = it }
                DecimalField(value = increment, label = "Прибавка за неделю, кг", onValueChange = { increment = it })
                Text(
                    "Прибавка работает только вместе с весом: каждую следующую неделю к нему добавится указанное и округлится до блина.",
                    color = Theme.textTertiary,
                    fontSize = 11.sp
                )
            }
        }

        item(key = "actions") {
            CardView(Modifier.appearIn(2)) {
                GradientButton(if (existing == null) "Добавить" else "Сохранить", enabled = name.isNotBlank()
                    && reps.isNotBlank() && sets != null && (weight.isBlank() || kilograms != null)
                    && (increment.isBlank() || number(increment) != null)) {
                    onSave(
                        CustomExercise(
                            id = existing?.id ?: ("own-" + java.util.UUID.randomUUID().toString()),
                            name = name.trim(),
                            sets = sets ?: return@GradientButton,
                            reps = reps,
                            kilograms = kilograms,
                            loadText = loadText.trim().ifBlank { null },
                            weeklyIncrement = number(increment) ?: 0.0
                        )
                    )
                }
                if (existing != null) {
                    SecondaryButton("Убрать из дня", icon = Icons.Filled.Delete, tint = Theme.record) { onDelete(existing.id) }
                }
                SecondaryButton("Отмена", tint = Theme.textSecondary, onClick = onCancel)
            }
        }
    }
}
