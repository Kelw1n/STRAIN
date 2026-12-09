package com.texasprogram.app.ui

import android.content.Context
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.CalendarToday
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material.icons.filled.UnfoldMore
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.LocalFireDepartment
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.RemoveCircleOutline
import androidx.compose.material.icons.filled.TrackChanges
import androidx.compose.material.icons.filled.ViewAgenda
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.TextButton
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.ExerciseLibrary
import com.texasprogram.app.model.LoadPrescription
import com.texasprogram.app.model.formatWeight
import com.texasprogram.app.model.goalWeek
import com.texasprogram.app.model.isProgramFinished
import com.texasprogram.app.service.L
import com.texasprogram.app.service.L10n
import com.texasprogram.app.service.RuPlural
import com.texasprogram.app.service.ScheduledWorkout
import com.texasprogram.app.service.WorkoutSessionManager
import androidx.lifecycle.repeatOnLifecycle
import java.time.LocalDate
import kotlin.math.roundToInt

@Composable
fun WorkoutHubScreen(
    profile: ProgramProfile,
    contentPadding: PaddingValues,
    onStartWorkout: (ScheduledWorkout) -> Unit,
    onOpenPlan: () -> Unit,
    onOpenToday: () -> Unit = {},
    onUpdateProfile: (ProgramProfile) -> Unit = {}
) {
    val haptics = rememberHapticEngine()
    var showingMenu by remember { mutableStateOf(false) }
    var editing by rememberSaveable { mutableStateOf(false) }
    var showingStreak by remember { mutableStateOf(false) }
    var showingGoal by remember { mutableStateOf(false) }
    var showingTemplates by remember { mutableStateOf(false) }
    var showingLibrary by remember { mutableStateOf(false) }
    var showingCycleFinish by remember { mutableStateOf(false) }
    var showingPlateCalc by remember { mutableStateOf(false) }
    var recoveryWorkout by remember { mutableStateOf<ScheduledWorkout?>(null) }
    var showingResumeDialog by remember { mutableStateOf(false) }
    val context = LocalContext.current
    val preferences = remember(context) { context.getSharedPreferences("workout_hub", Context.MODE_PRIVATE) }
    var layout by remember(preferences) {
        val entries = WorkoutHubCard.entries.associateBy { it.key }
        val saved = preferences.getString("cards", "").orEmpty().split(",").mapNotNull(entries::get).distinct()
        mutableStateOf(if (WorkoutHubCard.TODAY_PLAN in saved) saved else listOf(WorkoutHubCard.TODAY_PLAN) + saved)
    }
    var compactCards by remember(preferences) {
        mutableStateOf(preferences.getStringSet("compact_cards", emptySet()).orEmpty().toSet())
    }
    fun saveCards(cards: List<WorkoutHubCard>) {
        layout = cards
        preferences.edit().putString("cards", cards.joinToString(",") { it.key }).apply()
    }
    fun toggleSize(card: WorkoutHubCard) {
        compactCards = if (card.key in compactCards) compactCards - card.key else compactCards + card.key
        preferences.edit().putStringSet("compact_cards", compactCards).apply()
    }
    fun openCard(card: WorkoutHubCard) {
        when (card) {
            WorkoutHubCard.TODAY_PLAN -> onOpenToday()
            WorkoutHubCard.STREAK -> showingStreak = true
            WorkoutHubCard.GOAL -> showingGoal = true
            WorkoutHubCard.PROGRAM -> onOpenPlan()
            WorkoutHubCard.TEMPLATES -> showingTemplates = true
            WorkoutHubCard.EXERCISES -> showingLibrary = true
        }
    }
    ExerciseLibrary.load(context)
    val lifecycle = androidx.compose.ui.platform.LocalLifecycleOwner.current.lifecycle
    var today by remember(lifecycle) { mutableStateOf(LocalDate.now()) }
    LaunchedEffect(lifecycle) {
        lifecycle.repeatOnLifecycle(androidx.lifecycle.Lifecycle.State.STARTED) {
            while (true) {
                val now = java.time.ZonedDateTime.now()
                today = now.toLocalDate()
                val midnight = today.plusDays(1).atStartOfDay(now.zone)
                kotlinx.coroutines.delay(java.time.Duration.between(now, midnight).toMillis().coerceIn(1, 60_000))
            }
        }
    }
    val schedule = remember(profile, today) { profile.schedule(today) }
    val focus = schedule.focus
    val isRunning = WorkoutSessionManager.isRunning
    val listState = rememberLazyListState()
    BackHandler(enabled = editing && LocalTabActive.current) { editing = false }
    OnTabReselect(MainTabItem.WORKOUT) { listState.scrollToTop() }

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        state = listState,
        contentPadding = contentPadding,
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        if (editing) {
            stickyHeader(key = "editor") {
                val available = WorkoutHubCard.entries.filter { it !in layout }
                WorkoutLayoutToolbar(available, onAdd = { card ->
                    val index = layout.indexOf(WorkoutHubCard.TODAY_PLAN).coerceAtLeast(0)
                    saveCards(layout.toMutableList().apply { add(index, card) })
                }, onDone = { editing = false })
            }
        } else {
            item(key = "title") {
                ScreenTitle("Тренировка") {
                    IconButton(onClick = { editing = true }) {
                        Icon(Icons.Filled.Tune, L10n.tr("Настроить экран тренировки"), tint = Theme.ink)
                    }
                    Box {
                        IconButton(onClick = { showingMenu = true }) {
                            Icon(Icons.Filled.MoreHoriz, L10n.tr("Ещё"), tint = Theme.ink)
                        }
                        DropdownMenu(expanded = showingMenu, onDismissRequest = { showingMenu = false }) {
                            val items = listOf(
                                "План" to onOpenPlan,
                                "План на сегодня" to onOpenToday,
                                "Калькулятор блинов" to { showingPlateCalc = true }
                            ) +
                                WorkoutHubCard.entries
                                    .filter { it != WorkoutHubCard.TODAY_PLAN && it != WorkoutHubCard.PROGRAM && it !in layout }
                                    .map { card -> card.title to { openCard(card) } }
                            items.forEach { (label, action) ->
                                DropdownMenuItem(
                                    text = { Text(label) },
                                    onClick = {
                                        showingMenu = false
                                        action()
                                    }
                                )
                            }
                        }
                    }
                }
            }
        }

        items(layout, key = { it.key }) { card ->
            val index = layout.indexOf(card)
            val compact = card.key in compactCards
            Column(
                Modifier.animateItem().fillMaxWidth().clip(RoundedCornerShape(22.dp))
                    .background(if (editing) Theme.tone(0xFF161616) else Color.Transparent)
            ) {
                if (editing) {
                    WorkoutWidgetControls(
                        card = card,
                        compact = compact,
                        canMoveUp = index > 0,
                        canMoveDown = index < layout.lastIndex,
                        onToggleSize = { toggleSize(card) },
                        onRemove = { saveCards(layout - card) },
                        onMove = { direction ->
                            val from = layout.indexOf(card)
                            val to = from + direction
                            if (from in layout.indices && to in layout.indices) {
                                haptics.selection()
                                saveCards(layout.toMutableList().apply { add(to, removeAt(from)) })
                            }
                        }
                    )
                    HorizontalDivider(Modifier.padding(horizontal = 16.dp), color = Theme.hairline)
                }

                if (card == WorkoutHubCard.TODAY_PLAN) {
                    when {
                        profile.isPaused -> PausedWorkoutCard(
                            profile = profile,
                            enabled = !editing,
                            onResume = { showingResumeDialog = true }
                        )
                        focus != null -> TodaysWorkoutPreviewCard(
                            profile = profile,
                            workout = focus,
                            subtitle = schedule.relativeTitle(focus),
                            canStart = !editing,
                            onStart = if (isRunning) null else {
                                {
                                    haptics.light()
                                    onStartWorkout(focus)
                                }
                            },
                            onRecovery = if (isRunning) null else {
                                {
                                    haptics.light()
                                    recoveryWorkout = focus
                                }
                            }
                        )
                        profile.isProgramFinished -> ProgramFinishedCard(profile) {
                            if (!editing) showingCycleFinish = true
                        }
                        else -> RestDayCard()
                    }
                } else {
                    WorkoutHubWidget(card, profile, today, focus?.week, compact, editing) { openCard(card) }
                }
            }
        }

    }

    if (showingStreak) {
        StreakCalendarSheet(profile, today) { showingStreak = false }
    }
    if (showingTemplates) {
        TemplatesSheet(
            profile = profile,
            onUpdateProfile = onUpdateProfile,
            onStart = { template -> WorkoutSessionManager.startTemplate(template, profile, onUpdateProfile) },
            onDismiss = { showingTemplates = false }
        )
    }
    if (showingLibrary) {
        ExerciseLibrarySheet(profile, onUpdateProfile, onDismiss = { showingLibrary = false })
    }
    if (showingGoal) {
        GoalSheet(profile, onSave = onUpdateProfile) { showingGoal = false }
    }
    if (showingCycleFinish) {
        CycleFinishSheet(profile, onUpdate = onUpdateProfile) { showingCycleFinish = false }
    }
    if (showingPlateCalc) {
        PlateCalculatorDialog(initialWeight = 60.0, onDismiss = { showingPlateCalc = false })
    }
    recoveryWorkout?.let { target ->
        WorkoutRecoveryDialog(
            profile = profile,
            workout = target,
            onUpdateProfile = onUpdateProfile,
            onDismiss = { recoveryWorkout = null }
        )
    }
    if (showingResumeDialog) {
        ResumePauseDialog(profile, onUpdateProfile) { showingResumeDialog = false }
    }
}

@Composable
internal fun ResumePauseDialog(
    profile: ProgramProfile,
    onUpdateProfile: (ProgramProfile) -> Unit,
    onDismiss: () -> Unit
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = Theme.dialog,
        title = { Text("Возвращение к тренировкам", color = Theme.textPrimary, fontWeight = FontWeight.Bold) },
        text = {
            Text(
                "После болезни или перерыва можно начать эту неделю с весами легче на 20%, чтобы мягко втянуться.",
                color = Theme.textSecondary
            )
        },
        confirmButton = {
            TextButton(onClick = {
                onDismiss()
                onUpdateProfile(profile.endPause(withDeload = true))
            }) {
                Text("Разгрузка −20%", color = Theme.accent, fontWeight = FontWeight.Bold)
            }
        },
        dismissButton = {
            Row {
                TextButton(onClick = onDismiss) {
                    Text("Отмена", color = Theme.textSecondary)
                }
                TextButton(onClick = {
                    onDismiss()
                    onUpdateProfile(profile.endPause(withDeload = false))
                }) {
                    Text("Обычные веса", color = Theme.textPrimary, fontWeight = FontWeight.Bold)
                }
            }
        }
    )
}

private enum class WorkoutHubCard(val key: String, val title: String, val icon: ImageVector) {
    TODAY_PLAN("todayPlan", "План на сегодня", Icons.Filled.ViewAgenda),
    STREAK("streak", "Серия активностей", Icons.Filled.LocalFireDepartment),
    GOAL("goal", "Цель", Icons.Filled.TrackChanges),
    PROGRAM("program", "Программы", Icons.Filled.CalendarToday),
    TEMPLATES("templates", "Мои тренировки", Icons.Filled.ViewAgenda),
    EXERCISES("exercises", "Упражнения", Icons.Filled.FitnessCenter)
}

@Composable
private fun WorkoutWidgetControls(
    card: WorkoutHubCard,
    compact: Boolean,
    canMoveUp: Boolean,
    canMoveDown: Boolean,
    onToggleSize: () -> Unit,
    onRemove: () -> Unit,
    onMove: (Int) -> Unit
) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        val title = L10n.tr(card.title)
        if (card != WorkoutHubCard.TODAY_PLAN) {
            IconButton(onClick = onRemove) {
                Icon(Icons.Filled.RemoveCircleOutline, "$title, ${L10n.tr("Убрать карточку")}", tint = Theme.record)
            }
            TextButton(onClick = onToggleSize, contentPadding = PaddingValues(horizontal = 6.dp)) {
                Text(if (compact) "Компактная" else "Подробная", color = Theme.ink, fontSize = 13.sp)
                Icon(Icons.Filled.UnfoldMore, null, Modifier.padding(start = 3.dp).size(15.dp), tint = Theme.textSecondary)
            }
        } else {
            Text("План на сегодня", Modifier.padding(start = 10.dp), color = Theme.ink, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
        }
        Spacer(Modifier.weight(1f))
        IconButton(onClick = { onMove(-1) }, enabled = canMoveUp) {
            Icon(Icons.Filled.KeyboardArrowUp, "$title, ${L10n.tr("Выше")}")
        }
        IconButton(onClick = { onMove(1) }, enabled = canMoveDown) {
            Icon(Icons.Filled.KeyboardArrowDown, "$title, ${L10n.tr("Ниже")}")
        }
    }
}

@Composable
private fun WorkoutLayoutToolbar(
    available: List<WorkoutHubCard>,
    onAdd: (WorkoutHubCard) -> Unit,
    onDone: () -> Unit
) {
    var showingCatalog by remember { mutableStateOf(false) }
    Row(
        Modifier.fillMaxWidth().background(Theme.canvas).heightIn(min = 54.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text("Карточки тренировки", Modifier.weight(1f), color = Theme.ink, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
        if (available.isNotEmpty()) {
            Box {
                IconButton(onClick = { showingCatalog = true }) {
                    Icon(Icons.Filled.Add, L10n.tr("Добавить карточку"), tint = Theme.ink)
                }
                DropdownMenu(expanded = showingCatalog, onDismissRequest = { showingCatalog = false }) {
                    available.forEach { card ->
                        DropdownMenuItem(
                            text = { Text(card.title) },
                            leadingIcon = { Icon(card.icon, null) },
                            onClick = {
                                showingCatalog = false
                                onAdd(card)
                            }
                        )
                    }
                }
            }
        }
        TextButton(onClick = onDone) { Text("Готово", color = Theme.ink) }
    }
}

@Composable
private fun WorkoutHubWidget(
    card: WorkoutHubCard,
    profile: ProgramProfile,
    today: LocalDate,
    focusWeek: Int?,
    compact: Boolean,
    editing: Boolean,
    onOpen: () -> Unit
) {
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(Theme.tone(0xFF161616))
            .clickable(enabled = !editing, onClick = onOpen).padding(if (compact) 13.dp else 16.dp),
        verticalArrangement = Arrangement.spacedBy(if (compact) 6.dp else 12.dp)
    ) {
        Row(
            Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Box(Modifier.size(28.dp).background(Theme.accent.copy(alpha = 0.11f), CircleShape), contentAlignment = Alignment.Center) {
                Icon(card.icon, null, Modifier.size(16.dp), tint = Theme.accent)
            }
            Text(card.title, Modifier.weight(1f), color = Theme.ink, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            if (!editing) Icon(Icons.Filled.ChevronRight, null, Modifier.size(15.dp), tint = Theme.textSecondary)
        }

        when (card) {
            WorkoutHubCard.TODAY_PLAN -> Unit
            WorkoutHubCard.STREAK -> {
                val weeks = remember(profile.completionLog, profile.frozenWeeks, profile.pauseStartEpochDay, today) {
                    profile.calendarStreak(today).weeks
                }
                val value = "$weeks ${RuPlural.word(weeks, "неделя", "недели", "недель")}"
                if (compact) {
                    WorkoutWidgetMetric(value, compact = true)
                } else if (LocalDensity.current.fontScale >= 1.5f) {
                    WorkoutWidgetMetric(value, detail = "Этот месяц", streak = true)
                    WorkoutMonthCalendar(profile, today)
                } else {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Column(Modifier.weight(1f)) { WorkoutWidgetMetric(value, detail = "Этот месяц", streak = true) }
                        WorkoutMonthCalendar(profile, today)
                    }
                }
            }
            WorkoutHubCard.GOAL -> {
                val (done, target) = remember(profile, today) { profile.weekGoal(today) }
                val value = "$done из $target ${RuPlural.word(target, "тренировки", "тренировок", "тренировок")}"
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    if (!compact) {
                        Box(Modifier.size(44.dp), contentAlignment = Alignment.Center) {
                            SegmentedRing(target, done, Modifier.fillMaxSize())
                            Icon(
                                if (done >= target) Icons.Filled.Check else Icons.Filled.TrackChanges,
                                null, Modifier.size(18.dp), tint = Theme.accent
                            )
                        }
                    }
                    val term = if (compact) null else profile.goalWeek(today)?.let { (week, total) -> "Неделя $week из $total" }
                    WorkoutWidgetMetric(value, detail = term, compact = compact)
                }
            }
            WorkoutHubCard.PROGRAM ->
                WorkoutWidgetMetric(profile.programKind.title, detail = focusWeek?.let { "Неделя $it" }, compact = compact)
            WorkoutHubCard.TEMPLATES -> {
                val latest = profile.workoutTemplates.maxByOrNull { it.createdAt }?.name ?: "Свои и каталог"
                WorkoutWidgetMetric(profile.workoutTemplates.size.toString(), detail = latest, compact = compact)
            }
            WorkoutHubCard.EXERCISES -> {
                val count = remember(profile.customExercises) { ExerciseLibrary.all(profile.customExercises).size }
                WorkoutWidgetMetric(count.toString(), detail = "Техника и мышцы", compact = compact)
            }
        }
    }
}

@Composable
private fun WorkoutWidgetMetric(value: String, detail: String? = null, compact: Boolean = false, streak: Boolean = false) {
    Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Text(value, color = if (compact) Theme.textSecondary else Theme.ink,
            fontSize = if (compact) 12.sp else if (streak) 20.sp else 15.sp,
            fontWeight = if (compact) FontWeight.Normal else if (streak) FontWeight.Black else FontWeight.Bold)
        if (!compact && detail != null) Text(detail, color = Theme.textSecondary, fontSize = 12.sp)
    }
}

@Composable
private fun WorkoutMonthCalendar(profile: ProgramProfile, today: LocalDate) {
    val first = today.withDayOfMonth(1)
    val leading = first.dayOfWeek.value - 1
    val rows = (leading + today.lengthOfMonth() + 6) / 7
    val done = remember(profile.completionLog) { profile.completionLog.map { it.epochDay }.toSet() }
    val ink = Theme.ink
    val accent = Theme.accent
    val startDay = first.toEpochDay()
    val monthCount = done.count { it in startDay until startDay + today.lengthOfMonth() }
    val summary = L10n.tr("Тренировок в этом месяце: $monthCount")
    Canvas(Modifier.width(113.dp).height((rows * 16 + 3).dp).semantics { contentDescription = summary }) {
        val radius = 5.dp.toPx()
        for (day in 0 until today.lengthOfMonth()) {
            val date = first.plusDays(day.toLong())
            val slot = leading + day
            val center = Offset((slot % 7 * 17 + 5).dp.toPx(), (slot / 7 * 16 + 5).dp.toPx())
            val weekday = date.dayOfWeek.value % 7 + 1
            when {
                date.toEpochDay() in done -> drawCircle(accent, radius, center)
                date < today -> drawCircle(ink.copy(alpha = 0.16f), radius, center)
                else -> drawCircle(
                    if (weekday in profile.weekdays) accent else ink.copy(alpha = 0.18f),
                    radius - 0.6.dp.toPx(), center, style = Stroke(1.2.dp.toPx())
                )
            }
            if (date == today) {
                drawLine(ink, center + Offset(-3.dp.toPx(), 8.dp.toPx()), center + Offset(3.dp.toPx(), 8.dp.toPx()), 1.5.dp.toPx())
            }
        }
    }
}

// MARK: - Превью сегодняшней тренировки

@Composable
private fun TodaysWorkoutPreviewCard(
    profile: ProgramProfile,
    workout: ScheduledWorkout,
    subtitle: String,
    canStart: Boolean,
    onStart: (() -> Unit)?,
    onRecovery: (() -> Unit)? = null
) {
    val exercises = remember(profile, workout) { profile.exercises(workout) }
    val totalSets = remember(exercises) { exercises.sumOf { maxOf(it.sets, 1) } }
    val estMinutes = remember(totalSets) { maxOf(15, (((totalSets * 3.5) / 5.0).roundToInt()) * 5) }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(Theme.tone(0xFF161616))
            .border(1.dp, Theme.ink.copy(alpha = 0.06f), RoundedCornerShape(22.dp))
            .padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.Top
        ) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(
                    text = L10n.tr(subtitle).uppercase(),
                    color = Theme.accent,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = 1.2.sp
                )
                Text(
                    text = workout.fullTitle,
                    color = Theme.ink,
                    fontSize = 18.sp,
                    fontWeight = FontWeight.Bold
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                if (profile.deloadWeek == workout.week) {
                    Text(
                        text = "Разгрузка −20%",
                        color = Theme.canvas,
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Black,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(Theme.warning)
                            .padding(horizontal = 8.dp, vertical = 5.dp)
                    )
                }
                Text(
                    text = "~$estMinutes " + L("мин"),
                    color = Theme.ink.copy(alpha = 0.65f),
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(Theme.ink.copy(alpha = 0.08f))
                        .padding(horizontal = 10.dp, vertical = 5.dp)
                )
            }
        }

        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            exercises.forEach { ex ->
                val setsLabel = if (ex.sets > 0) "${ex.sets} × ${ex.reps}" else ex.reps
                val targetWeight = (ex.load as? LoadPrescription.Kilograms)?.value
                    ?: profile.accessoryHint(ex, workout.week, workout.day.number)?.weight
                val detailLabel = if (targetWeight != null && targetWeight > 0) {
                    "$setsLabel · ${formatWeight(targetWeight)} ${L("кг")}"
                } else {
                    setsLabel
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .background(Theme.tone(0xFF1C1C1F))
                        .padding(horizontal = 12.dp, vertical = 9.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Icon(
                        imageVector = Icons.Filled.FitnessCenter,
                        contentDescription = null,
                        tint = Theme.accent,
                        modifier = Modifier.size(16.dp)
                    )
                    Spacer(Modifier.width(10.dp))
                    Text(
                        text = if (ex.supersetID == null) ex.name else "↔ ${ex.name}",
                        color = Theme.ink,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.weight(1f),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Spacer(Modifier.width(8.dp))
                    Text(
                        text = detailLabel,
                        color = Theme.ink.copy(alpha = 0.65f),
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold
                    )
                }
            }
        }
        if (onStart != null) {
            Spacer(Modifier.height(4.dp))
            Box(
                Modifier.fillMaxWidth().heightIn(min = 50.dp).clip(CircleShape)
                    .background(Theme.ink).clickable(enabled = canStart, onClick = onStart).padding(vertical = 8.dp),
                contentAlignment = Alignment.Center
            ) {
                Text("НАЧАТЬ ТРЕНИРОВКУ", color = Theme.canvas, fontSize = 15.sp, fontWeight = FontWeight.Black, letterSpacing = 1.sp)
            }
            if (onRecovery != null) {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .clip(CircleShape)
                        .clickable(enabled = canStart, onClick = onRecovery)
                        .padding(vertical = 6.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text("Не смог пойти / Пауза", color = Theme.ink.copy(alpha = 0.6f), fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }
    }
}

@Composable
internal fun PausedWorkoutCard(
    profile: ProgramProfile,
    enabled: Boolean,
    onResume: () -> Unit
) {
    val reason = profile.pauseReason
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(Theme.tone(0xFF161616))
            .border(1.dp, Theme.ink.copy(alpha = 0.06f), RoundedCornerShape(22.dp))
            .padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(reason?.emoji ?: "⏸️", fontSize = 26.sp)
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    L("ПАУЗА") + (reason?.let { " · ${L(it.title)}" } ?: ""),
                    color = Theme.accent,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = 1.2.sp
                )
                Text("Серия недель заморожена", color = Theme.ink, fontSize = 18.sp, fontWeight = FontWeight.Bold)
            }
        }
        Text(
            "Напоминания о тренировках временно отключены. Когда будешь готов вернуться — нажми кнопку ниже.",
            color = Theme.ink.copy(alpha = 0.55f),
            fontSize = 13.sp
        )
        Box(
            Modifier
                .fillMaxWidth()
                .heightIn(min = 48.dp)
                .clip(CircleShape)
                .background(Theme.accent)
                .clickable(enabled = enabled, onClick = onResume)
                .padding(vertical = 8.dp),
            contentAlignment = Alignment.Center
        ) {
            Text("Я ВЕРНУЛСЯ В СТРОЙ", color = Theme.canvas, fontSize = 14.sp, fontWeight = FontWeight.Black, letterSpacing = 1.sp)
        }
    }
}

@Composable
private fun RestDayCard() {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(Theme.tone(0xFF161616))
            .border(1.dp, Theme.ink.copy(alpha = 0.06f), RoundedCornerShape(22.dp))
            .padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Text("🌙", fontSize = 36.sp)
        Text(
            text = "Сегодня день отдыха",
            color = Theme.ink,
            fontSize = 18.sp,
            fontWeight = FontWeight.Bold
        )
        Text(
            text = "Восстановление — неотъемлемая часть прогресса.",
            color = Theme.ink.copy(alpha = 0.5f),
            fontSize = 13.sp
        )
    }
}
