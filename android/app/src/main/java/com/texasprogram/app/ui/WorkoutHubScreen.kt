package com.texasprogram.app.ui

import android.content.Context
import com.texasprogram.app.model.confirmableWeight
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.DirectionsWalk
import androidx.compose.material.icons.filled.AccessibilityNew
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Bedtime
import androidx.compose.material.icons.filled.CalendarToday
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.DragHandle
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.Flight
import androidx.compose.material.icons.filled.Layers
import androidx.compose.material.icons.filled.LocalFireDepartment
import androidx.compose.material.icons.filled.MedicalServices
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.RemoveCircleOutline
import androidx.compose.material.icons.filled.TrackChanges
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material.icons.filled.UnfoldMore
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
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.ExerciseLibrary
import com.texasprogram.app.model.HomeTelemetrySlot
import com.texasprogram.app.model.LoadPrescription
import com.texasprogram.app.model.MuscleRecoveryEngine
import com.texasprogram.app.model.ReadinessMood
import com.texasprogram.app.model.SkipReason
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
    onUpdateProfile: (ProgramProfile) -> Unit = {},
    onOpenProfile: () -> Unit = {},
    onOpenNutrition: () -> Unit = {}
) {
    val haptics = rememberHapticEngine()
    var showingMenu by remember { mutableStateOf(false) }
    var editing by rememberSaveable { mutableStateOf(false) }
    var showingStreak by remember { mutableStateOf(false) }
    var showingGoal by remember { mutableStateOf(false) }
    var showingBodyMap by remember { mutableStateOf(false) }
    var showingSteps by remember { mutableStateOf(false) }
    var showingTelemetryPicker by remember { mutableStateOf(false) }
    var telemetryPickerPosition by remember { mutableIntStateOf(0) }
    var recoveryRefreshTick by remember { mutableIntStateOf(0) }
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
        val raw = preferences.getString("cards_v2", null)
        val seeded = preferences.getBoolean("bodymap_seeded", false)
        val stepsSeeded = preferences.getBoolean("steps_seeded", false)
        val initial = if (raw == null) {
            preferences.edit().putBoolean("bodymap_seeded", true).putBoolean("steps_seeded", true).apply()
            WorkoutHubCard.entries.toList()
        } else {
            val saved = raw.split(",").mapNotNull(entries::get).distinct().toMutableList()
            if (WorkoutHubCard.TODAY_PLAN !in saved) saved.add(0, WorkoutHubCard.TODAY_PLAN)
            var changed = false
            if (!seeded) {
                if (WorkoutHubCard.BODY_MAP !in saved) {
                    val idx = (saved.indexOf(WorkoutHubCard.TODAY_PLAN) + 1).coerceAtLeast(0)
                    saved.add(idx, WorkoutHubCard.BODY_MAP)
                    changed = true
                }
            }
            if (!stepsSeeded) {
                if (WorkoutHubCard.STEPS !in saved) {
                    val anchor = saved.indexOf(WorkoutHubCard.BODY_MAP).takeIf { it >= 0 }
                        ?: saved.indexOf(WorkoutHubCard.TODAY_PLAN)
                    val idx = (anchor + 1).coerceAtLeast(0)
                    saved.add(idx, WorkoutHubCard.STEPS)
                    changed = true
                }
            }
            if (!seeded || !stepsSeeded) {
                val editor = preferences.edit()
                    .putBoolean("bodymap_seeded", true)
                    .putBoolean("steps_seeded", true)
                if (changed) editor.putString("cards_v2", saved.joinToString(",") { it.key })
                editor.apply()
            }
            saved
        }
        mutableStateOf(initial)
    }
    var compactCards by remember(preferences) {
        mutableStateOf(preferences.getStringSet("compact_cards", emptySet()).orEmpty().toSet())
    }
    var rawTelemetrySlots by remember(preferences) {
        mutableStateOf(HomeTelemetrySlot.loadRaw(context))
    }
    fun saveCards(cards: List<WorkoutHubCard>) {
        layout = cards
        preferences.edit().putString("cards_v2", cards.joinToString(",") { it.key }).apply()
    }
    fun toggleSize(card: WorkoutHubCard) {
        compactCards = if (card.key in compactCards) compactCards - card.key else compactCards + card.key
        preferences.edit().putStringSet("compact_cards", compactCards).apply()
    }
    fun openCard(card: WorkoutHubCard) {
        when (card) {
            WorkoutHubCard.TODAY_PLAN -> onOpenToday()
            WorkoutHubCard.BODY_MAP -> showingBodyMap = true
            WorkoutHubCard.STEPS -> showingSteps = true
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
    val recoverySnapshot = remember(profile, today, recoveryRefreshTick) {
        MuscleRecoveryEngine.snapshot(profile, today, ReadinessMood.today(context, today))
    }
    val focus = schedule.focus
    val isRunning = WorkoutSessionManager.isRunning
    val listState = rememberLazyListState()
    val slotBounds = remember { HashMap<WorkoutHubCard, Rect>() }
    val listOrigin = remember { object { var value = Offset.Zero } }
    val currentLayout by rememberUpdatedState(layout)
    val currentEditing by rememberUpdatedState(editing)
    var draggingCard by remember { mutableStateOf<WorkoutHubCard?>(null) }
    var fingerRoot by remember { mutableStateOf(Offset.Zero) }
    var grabAnchor by remember { mutableStateOf(Offset.Zero) }
    var lastSwapMs by remember { mutableLongStateOf(0L) }
    var dragLayoutVersion by remember { mutableIntStateOf(0) }

    fun reorderIfNeeded(card: WorkoutHubCard) {
        val now = System.currentTimeMillis()
        if (now - lastSwapMs < 170L) return
        val center = fingerRoot - grabAnchor
        val activeLayout = currentLayout
        val isEdit = currentEditing
        val target = slotBounds.entries.firstOrNull { (candidate, rect) ->
            if (candidate == card || candidate !in activeLayout) false
            else if (!isEdit && candidate == WorkoutHubCard.TODAY_PLAN) false
            else if (isEdit) center.y in (rect.top + 14f)..(rect.bottom - 14f)
            else rect.deflate(10f).contains(center)
        }?.key ?: return
        val from = activeLayout.indexOf(card)
        val to = activeLayout.indexOf(target)
        if (from >= 0 && to >= 0 && from != to) {
            lastSwapMs = now
            haptics.selection()
            saveCards(activeLayout.toMutableList().apply { add(to, removeAt(from)) })
        }
    }

    fun startDrag(card: WorkoutHubCard, startRoot: Offset) {
        val center = slotBounds[card]?.center ?: startRoot
        draggingCard = card
        fingerRoot = startRoot
        grabAnchor = startRoot - center
        haptics.medium()
    }

    fun dragCardModifier(card: WorkoutHubCard, corner: Float = 20f): Modifier {
        val isDragging = draggingCard == card
        val anyDragging = draggingCard != null
        return Modifier
            .zIndex(if (isDragging) 50f else 0f)
            .onGloballyPositioned {
                slotBounds[card] = it.boundsInRoot()
                if (draggingCard == card) dragLayoutVersion++
            }
            .graphicsLayer {
                if (isDragging) {
                    @Suppress("UNUSED_VARIABLE")
                    val sync = dragLayoutVersion
                    val slot = slotBounds[card]
                    if (slot != null) {
                        if (!currentEditing) translationX = fingerRoot.x - grabAnchor.x - slot.center.x
                        translationY = fingerRoot.y - grabAnchor.y - slot.center.y
                    }
                    val s = if (currentEditing) 1.03f else 1.045f
                    scaleX = s
                    scaleY = s
                } else if (anyDragging) {
                    scaleX = 0.97f
                    scaleY = 0.97f
                    alpha = 0.88f
                }
            }
            .then(
                if (isDragging) Modifier.border(1.5.dp, Theme.accent.copy(alpha = 0.7f), RoundedCornerShape(corner.dp))
                else Modifier
            )
    }

    DisposableEffect(editing) {
        onDispose {
            draggingCard = null
            slotBounds.clear()
        }
    }
    BackHandler(enabled = editing && LocalTabActive.current) {
        draggingCard = null
        editing = false
    }
    OnTabReselect(MainTabItem.WORKOUT) { listState.scrollToTop() }

    LazyColumn(
        modifier = Modifier
            .fillMaxSize()
            .onGloballyPositioned { listOrigin.value = it.boundsInRoot().topLeft }
            .pointerInput(Unit) {
                var activeCard: WorkoutHubCard? = null
                try {
                    detectDragGesturesAfterLongPress(
                        onDragStart = { local ->
                            if (draggingCard != null) return@detectDragGesturesAfterLongPress
                            val rootStart = listOrigin.value + local
                            val activeLayout = currentLayout
                            val isEdit = currentEditing
                            val hit = slotBounds.entries.firstOrNull { (card, rect) ->
                                card in activeLayout &&
                                    (isEdit || card != WorkoutHubCard.TODAY_PLAN) &&
                                    rect.contains(rootStart)
                            }?.key ?: return@detectDragGesturesAfterLongPress
                            activeCard = hit
                            startDrag(hit, rootStart)
                        },
                        onDrag = { change, dragAmount ->
                            val card = activeCard ?: return@detectDragGesturesAfterLongPress
                            change.consume()
                            fingerRoot += dragAmount
                            reorderIfNeeded(card)
                        },
                        onDragEnd = {
                            activeCard = null
                            draggingCard = null
                        },
                        onDragCancel = {
                            activeCard = null
                            draggingCard = null
                        }
                    )
                } finally {
                    if (activeCard != null && draggingCard == activeCard) draggingCard = null
                }
            },
        state = listState,
        userScrollEnabled = draggingCard == null,
        contentPadding = contentPadding,
        verticalArrangement = Arrangement.spacedBy(if (editing) 12.dp else 10.dp)
    ) {
        if (editing) {
            stickyHeader(key = "editor") {
                val available = WorkoutHubCard.entries.filter { it !in layout }
                WorkoutLayoutToolbar(available, onAdd = { card ->
                    val index = layout.indexOf(WorkoutHubCard.TODAY_PLAN).coerceAtLeast(0)
                    saveCards(layout.toMutableList().apply { add(index, card) })
                }, onDone = {
                    draggingCard = null
                    editing = false
                })
            }
            item(key = "telemetry-editor") {
                val nutrition = com.texasprogram.app.data.NutritionStore.get(context)
                val hasProtein = remember(nutrition.data, today) {
                    val eaten = com.texasprogram.app.model.LimarMethod.entries(nutrition.data.entries, today).sumOf { it.nutrients.protein }
                    val target = nutrition.data.plan?.target?.protein
                    (target != null && target > 10.0) || eaten > 0.0
                }
                val summary = remember(rawTelemetrySlots, hasProtein) {
                    HomeTelemetrySlot.resolve(rawTelemetrySlots, hasProtein).joinToString(" · ") { L(it.fullTitle) }
                }
                Row(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(20.dp))
                        .background(Theme.tone(0xFF161616))
                        .pressable {
                            telemetryPickerPosition = 0
                            showingTelemetryPicker = true
                        }
                        .padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    Box(
                        Modifier
                            .size(36.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(Theme.accent.copy(alpha = 0.12f)),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Filled.Tune, contentDescription = null, tint = Theme.accent, modifier = Modifier.size(18.dp))
                    }
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(L("Верхние показатели"), color = Theme.ink, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                        Text(summary, color = Theme.ink.copy(alpha = 0.55f), fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Text(L("Изменить"), color = Theme.accent, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                    Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = Theme.ink.copy(alpha = 0.35f), modifier = Modifier.size(15.dp))
                }
            }
            items(layout, key = { it.key }) { card ->
                val compact = card.key in compactCards
                val isDragging = draggingCard == card
                Column(
                    Modifier
                        .then(if (isDragging) Modifier else Modifier.animateItem())
                        .fillMaxWidth()
                        .then(dragCardModifier(card, corner = 20f))
                        .clip(RoundedCornerShape(20.dp))
                        .background(Theme.tone(0xFF161616))
                ) {
                    val handleTopLeft = remember(card) { object { var value = Offset.Zero } }
                    WorkoutWidgetControls(
                        card = card,
                        compact = compact,
                        onToggleSize = { toggleSize(card) },
                        onRemove = { saveCards(layout - card) },
                        handleModifier = Modifier
                            .onGloballyPositioned { handleTopLeft.value = it.boundsInRoot().topLeft }
                            .pointerInput(card) {
                                try {
                                    detectDragGestures(
                                        onDragStart = { local ->
                                            startDrag(card, handleTopLeft.value + local)
                                        },
                                        onDrag = { change, dragAmount ->
                                            change.consume()
                                            fingerRoot += dragAmount
                                            reorderIfNeeded(card)
                                        },
                                        onDragEnd = { draggingCard = null },
                                        onDragCancel = { draggingCard = null }
                                    )
                                } finally {
                                    if (draggingCard == card) draggingCard = null
                                }
                            }
                    )
                    HorizontalDivider(Modifier.padding(horizontal = 16.dp), color = Theme.hairline)

                    if (card == WorkoutHubCard.TODAY_PLAN) {
                        when {
                            profile.isPaused -> PausedWorkoutCard(
                                profile = profile,
                                enabled = false,
                                onResume = { showingResumeDialog = true }
                            )
                            focus != null -> TodaysWorkoutPreviewCard(
                                profile = profile,
                                workout = focus,
                                subtitle = schedule.relativeTitle(focus),
                                canStart = false,
                                onStart = null,
                                onRecovery = null
                            )
                            profile.isProgramFinished -> ProgramFinishedCard(profile) {}
                            else -> RestDayCard()
                        }
                    } else if (card == WorkoutHubCard.BODY_MAP) {
                        BodyRecoveryPreviewCard(
                            snapshot = recoverySnapshot,
                            onOpen = {},
                            onMoodChanged = {}
                        )
                    } else if (card == WorkoutHubCard.STEPS) {
                        StepsPreviewCard(onOpen = {}, interactive = false)
                    } else {
                        WorkoutHubWidget(card, profile, today, focus?.week, compact, editing = true) { openCard(card) }
                    }
                }
            }
        } else {
            item(key = "title") {
                ScreenTitle("Тренировка") {
                    Row(verticalAlignment = Alignment.CenterVertically) {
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
                        Spacer(Modifier.width(2.dp))
                        ProfileAvatarButton(profile, onOpenProfile)
                    }
                }
            }

            item(key = "telemetry") {
                HomeTelemetryStrip(
                    profile = profile,
                    snapshot = recoverySnapshot,
                    rawSlots = rawTelemetrySlots,
                    today = today,
                    onTapPlan = { showingGoal = true },
                    onTapVolume = { showingStreak = true },
                    onTapProtein = onOpenNutrition,
                    onTapBody = { showingBodyMap = true },
                    onTapSteps = { showingSteps = true },
                    onTapStreak = { showingStreak = true },
                    onCustomize = { pos ->
                        telemetryPickerPosition = pos
                        showingTelemetryPicker = true
                    }
                )
            }

            val blocks = hubBlocks(layout)
            items(blocks, key = { it.id }) { block ->
                when (block) {
                    is HubBlock.Full -> {
                        when (block.card) {
                            WorkoutHubCard.TODAY_PLAN -> Box(
                                Modifier.animateItem()
                            ) {
                                val finished = profile.completionLog.filter { it.epochDay == today.toEpochDay() }
                                val plan = schedule.today
                                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                    if (isRunning) {
                                        LiveSessionCard()
                                    } else {
                                        val scheduled = plan != null && !plan.isCompleted && !profile.isPaused && finished.isEmpty()
                                        if (scheduled && plan != null) {
                                            TodaysWorkoutPreviewCard(profile = profile, workout = plan, readiness = recoverySnapshot.readinessScore,
                                                subtitle = schedule.relativeTitle(plan), canStart = true,
                                                onStart = { haptics.light(); onStartWorkout(plan) },
                                                onRecovery = { recoveryWorkout = plan })
                                        } else {
                                            HighlightCard {
                                                if (finished.isNotEmpty()) {
                                                    val kg = finished.sumOf { profile.tonnage(it.key) }
                                                    Text("Сегодня выполнено · ${finished.size}", color = Theme.success)
                                                    Text("${formatWeight(kg)} кг · ${finished.sumOf { it.durationSeconds ?: 0 } / 60} мин",
                                                        fontSize = 23.sp, fontWeight = FontWeight.Bold, color = Theme.ink)
                                                    val previous = profile.completionLog.filter { it.epochDay < today.toEpochDay() }.maxByOrNull { it.epochDay }
                                                    if (previous != null && finished.size == 1 && profile.tonnage(previous.key) > 0) {
                                                        val delta = kg - profile.tonnage(previous.key)
                                                        Text("К прошлой тренировке  ${if (delta > 0) "+" else ""}${formatWeight(delta)} кг", color = Theme.ink)
                                                    }
                                                    val dayKeys = finished.map { it.key }.toSet()
                                                    val highlights = remember(profile, dayKeys, today) {
                                                        val names = com.texasprogram.app.model.PersonalRecords.names(profile)
                                                        val logged = com.texasprogram.app.model.TrainingRecap.setsByDay(profile.setLog)
                                                        val before = mutableMapOf<String, Double>()
                                                        val now = mutableMapOf<String, Double>()
                                                        for (record in profile.completionLog) {
                                                            if (record.epochDay > today.toEpochDay()) continue
                                                            val table = if (record.key in dayKeys) now else before
                                                            for ((key, sets) in logged[record.key].orEmpty()) {
                                                                val name = names[key] ?: key
                                                                val best = sets.filter { it.reps > 0 }.maxOfOrNull { it.weight } ?: 0.0
                                                                table[name] = maxOf(table[name] ?: 0.0, best)
                                                            }
                                                        }
                                                        val muscles = MuscleRecoveryEngine.workedRegions(now.keys.toList(), profile.customExercises)
                                                        val records = now.filter { (name, value) -> (before[name] ?: 0.0) > 0 && value > before.getValue(name) }
                                                        muscles.first.joinToString { it.title } to records
                                                    }
                                                    if (highlights.first.isNotBlank()) Text(highlights.first, color = Theme.ink)
                                                    highlights.second.entries.take(3).forEach { (name, kg) ->
                                                        Text("Рекорд · $name  ${formatWeight(kg)} кг", color = Theme.success)
                                                    }
                                                    NutritionButton("Нагрузка на мышцы", primary = false) { showingBodyMap = true }
                                                } else {
                                                    Text(if (profile.isPaused) "Программа на паузе" else "Сегодня отдых",
                                                        color = Theme.ink, fontSize = 23.sp, fontWeight = FontWeight.Bold)
                                                    Text("Готовность · ${recoverySnapshot.readinessScore}%", color = Theme.accent)
                                                    if (focus != null && !profile.isPaused) Text(schedule.relativeTitle(focus), color = Theme.ink)
                                                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                                        NutritionButton("Шаги", Modifier.weight(1f), primary = false) { showingSteps = true }
                                                        NutritionButton("Питание", Modifier.weight(1f), primary = false) { onOpenNutrition() }
                                                    }
                                                }
                                                var choosing by remember { mutableStateOf(false) }
                                                NutritionButton(if (finished.isEmpty()) "Тренироваться сегодня" else "Начать ещё одну тренировку") { choosing = true }
                                                if (choosing) TrainingChoice(
                                                    plan = focus?.takeIf { !profile.isPaused && !it.isCompleted },
                                                    start = onStartWorkout,
                                                    free = { WorkoutSessionManager.startTemplate(com.texasprogram.app.model.WorkoutTemplate(name = "Тренировка"), profile, onUpdateProfile) },
                                                    templates = { showingTemplates = true },
                                                    close = { choosing = false })
                                            }
                                            if (profile.isPaused) PausedWorkoutCard(profile = profile, enabled = true, onResume = { showingResumeDialog = true })
                                            else if (profile.isProgramFinished) ProgramFinishedCard(profile) { showingCycleFinish = true }
                                        }
                                        if (scheduled) {
                                            var options by remember { mutableStateOf(false) }
                                            NutritionButton("Другой вариант", primary = false) { options = true }
                                            if (options) TrainingChoice(null, onStartWorkout,
                                                { WorkoutSessionManager.startTemplate(com.texasprogram.app.model.WorkoutTemplate(name = "Тренировка"), profile, onUpdateProfile) },
                                                { showingTemplates = true }, { options = false })
                                        }
                                    }
                                }
                            }
                            WorkoutHubCard.BODY_MAP -> Box(
                                Modifier
                                    .animateItem()
                                    .then(dragCardModifier(WorkoutHubCard.BODY_MAP, corner = 20f))
                            ) {
                                BodyRecoveryPreviewCard(
                                    snapshot = recoverySnapshot,
                                    onOpen = { if (draggingCard == null) showingBodyMap = true },
                                    onMoodChanged = { mood ->
                                        ReadinessMood.saveToday(context, mood, today)
                                        recoveryRefreshTick++
                                    }
                                )
                            }
                            WorkoutHubCard.STEPS -> Box(
                                Modifier
                                    .animateItem()
                                    .then(dragCardModifier(WorkoutHubCard.STEPS, corner = 20f))
                            ) {
                                StepsPreviewCard(
                                    onOpen = { if (draggingCard == null) showingSteps = true }
                                )
                            }
                            WorkoutHubCard.STREAK -> Box(
                                Modifier
                                    .animateItem()
                                    .then(dragCardModifier(WorkoutHubCard.STREAK, corner = 20f))
                            ) {
                                WorkoutStreakHeroCard(profile = profile, today = today) {
                                    if (draggingCard == null) openCard(WorkoutHubCard.STREAK)
                                }
                            }
                            else -> Unit
                        }
                    }
                    is HubBlock.BentoRow -> {
                        val pair = block.cards
                        val rowDragging = pair.any { it == draggingCard }
                        Row(
                            modifier = Modifier
                                .animateItem()
                                .zIndex(if (rowDragging) 50f else 0f)
                                .fillMaxWidth()
                                .height(IntrinsicSize.Max),
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            pair.forEach { card ->
                                key(card) {
                                    WorkoutHubBentoTile(
                                        card = card,
                                        profile = profile,
                                        today = today,
                                        focusWeek = focus?.week,
                                        modifier = Modifier
                                            .weight(1f)
                                            .fillMaxHeight()
                                            .then(dragCardModifier(card, corner = 20f)),
                                        onClick = { if (draggingCard == null) openCard(card) }
                                    )
                                }
                            }
                            if (pair.size == 1) Spacer(Modifier.weight(1f))
                        }
                    }
                }
            }
        }
    }

    if (showingStreak) {
        StreakCalendarSheet(profile, today) { showingStreak = false }
    }
    if (showingBodyMap) {
        BodyRecoverySheet(
            profile = profile,
            today = today,
            onChanged = { recoveryRefreshTick++ },
            onStartFreshWorkout = { template ->
                WorkoutSessionManager.startTemplate(template, profile, onUpdateProfile)
            },
            onDismiss = { showingBodyMap = false }
        )
    }
    if (showingTelemetryPicker) {
        HomeTelemetryPickerSheet(
            profile = profile,
            snapshot = recoverySnapshot,
            rawSlots = rawTelemetrySlots,
            initialPosition = telemetryPickerPosition,
            today = today,
            onSave = { next ->
                rawTelemetrySlots = next
                HomeTelemetrySlot.saveRaw(context, next)
            },
            onDismiss = { showingTelemetryPicker = false }
        )
    }
    if (showingSteps) {
        StepsSheet(onDismiss = { showingSteps = false })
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

private sealed interface HubBlock {
    val id: String
    data class Full(val card: WorkoutHubCard) : HubBlock {
        override val id = "full-${card.key}"
    }
    data class BentoRow(val index: Int, val cards: List<WorkoutHubCard>) : HubBlock {
        override val id = "bento-$index"
    }
}

private fun hubBlocks(cards: List<WorkoutHubCard>): List<HubBlock> {
    val result = mutableListOf<HubBlock>()
    val pending = mutableListOf<WorkoutHubCard>()
    var rowIndex = 0
    for (card in cards) {
        if (card == WorkoutHubCard.TODAY_PLAN || card == WorkoutHubCard.BODY_MAP || card == WorkoutHubCard.STEPS || card == WorkoutHubCard.STREAK) {
            if (pending.isNotEmpty()) {
                pending.chunked(2).forEach { result.add(HubBlock.BentoRow(rowIndex++, it)) }
                pending.clear()
            }
            result.add(HubBlock.Full(card))
        } else {
            pending.add(card)
        }
    }
    if (pending.isNotEmpty()) {
        pending.chunked(2).forEach { result.add(HubBlock.BentoRow(rowIndex++, it)) }
    }
    return result
}

private enum class WorkoutHubCard(val key: String, val title: String, val icon: ImageVector) {
    TODAY_PLAN("todayPlan", "План на сегодня", Icons.Filled.ViewAgenda),
    BODY_MAP("bodyMap", "Карта тела", Icons.Filled.AccessibilityNew),
    STEPS("steps", "Шаги", Icons.AutoMirrored.Filled.DirectionsWalk),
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
    onToggleSize: () -> Unit,
    onRemove: () -> Unit,
    handleModifier: Modifier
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
        Box(
            handleModifier
                .size(44.dp)
                .clip(CircleShape),
            contentAlignment = Alignment.Center
        ) {
            Icon(Icons.Filled.DragHandle, "$title, ${L10n.tr("Перетащить")}", tint = Theme.ink.copy(alpha = 0.5f))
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
            WorkoutHubCard.TODAY_PLAN, WorkoutHubCard.BODY_MAP, WorkoutHubCard.STEPS -> Unit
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
    onRecovery: (() -> Unit)? = null,
    readiness: Int? = null
) {
    val exercises = remember(profile, workout) { profile.exercises(workout) }
    val totalSets = remember(exercises) { exercises.sumOf { maxOf(it.sets, 1) } }
    val estMinutes = remember(totalSets) { maxOf(15, (((totalSets * 3.5) / 5.0).roundToInt()) * 5) }

    val previewExercises = remember(exercises) { exercises.take(4) }
    val hiddenCount = (exercises.size - previewExercises.size).coerceAtLeast(0)

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(20.dp))
            .background(Theme.tone(0xFF161616))
            .padding(15.dp),
        verticalArrangement = Arrangement.spacedBy(11.dp)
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
                    letterSpacing = 1.1.sp
                )
                Text(
                    text = workout.fullTitle,
                    color = Theme.ink,
                    fontSize = 18.sp,
                    fontWeight = FontWeight.Black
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

        if (readiness != null) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text("Готовность · $readiness%", color = Theme.accent)
                Text("Подходы · $totalSets", color = Theme.ink)
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(7.dp)) {
            previewExercises.forEach { ex ->
                val setsLabel = if (ex.sets > 0) "${ex.sets} × ${ex.reps}" else ex.reps
                val targetWeight = (ex.load as? LoadPrescription.Kilograms)?.value
                    ?: profile.confirmableWeight(ex, workout.week, workout.day.number)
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
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Icon(
                        imageVector = Icons.Filled.FitnessCenter,
                        contentDescription = null,
                        tint = Theme.accent,
                        modifier = Modifier.size(15.dp)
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
            if (hiddenCount > 0) {
                Text(
                    text = "+ ещё $hiddenCount",
                    color = Theme.ink.copy(alpha = 0.55f),
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.padding(start = 12.dp)
                )
            }
        }
        if (onStart != null) {
            Spacer(Modifier.height(2.dp))
            Box(
                Modifier.fillMaxWidth().heightIn(min = 46.dp).clip(CircleShape)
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
                        .padding(vertical = 4.dp),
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
    val reasonIcon = when (reason) {
        SkipReason.ILLNESS -> Icons.Filled.MedicalServices
        SkipReason.VACATION -> Icons.Filled.Flight
        SkipReason.BUSY -> Icons.Filled.Bedtime
        null -> Icons.Filled.Pause
    }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(20.dp))
            .background(Theme.tone(0xFF161616))
            .padding(15.dp),
        verticalArrangement = Arrangement.spacedBy(11.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(11.dp)) {
            Box(
                Modifier
                    .size(38.dp)
                    .clip(CircleShape)
                    .background(Theme.ink.copy(alpha = 0.08f)),
                contentAlignment = Alignment.Center
            ) {
                Icon(reasonIcon, contentDescription = null, tint = Theme.ink.copy(alpha = 0.85f), modifier = Modifier.size(18.dp))
            }
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    L("ПАУЗА") + (reason?.let { " · ${L(it.title)}" } ?: ""),
                    color = Theme.accent,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = 1.1.sp
                )
                Text("Серия недель заморожена", color = Theme.ink, fontSize = 16.sp, fontWeight = FontWeight.Bold)
            }
        }
        Text(
            "Напоминания о тренировках временно отключены. Когда будешь готов вернуться — нажми кнопку ниже.",
            color = Theme.ink.copy(alpha = 0.55f),
            fontSize = 12.5.sp
        )
        Box(
            Modifier
                .fillMaxWidth()
                .heightIn(min = 44.dp)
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
            .clip(RoundedCornerShape(20.dp))
            .background(Theme.tone(0xFF161616))
            .padding(18.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Icon(Icons.Filled.Bedtime, contentDescription = null, tint = Theme.accent, modifier = Modifier.size(28.dp))
        Text(
            text = "Сегодня отдых",
            color = Theme.ink,
            fontSize = 16.sp,
            fontWeight = FontWeight.Bold
        )
        Text(
            text = "Восстановление — неотъемлемая часть прогресса.",
            color = Theme.ink.copy(alpha = 0.5f),
            fontSize = 12.5.sp,
            textAlign = TextAlign.Center
        )
    }
}

@Composable
private fun WorkoutStreakHeroCard(
    profile: ProgramProfile,
    today: LocalDate,
    onClick: () -> Unit
) {
    val weeks = remember(profile.completionLog, profile.frozenWeeks, profile.pauseStartEpochDay, today) {
        profile.calendarStreak(today).weeks
    }
    val accent = Theme.accent
    val accentDeep = Theme.accentDeep
    val idleFill = Theme.ink.copy(alpha = 0.09f)

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(20.dp))
            .background(Theme.tone(0xFF161616))
            .pressable(onClick = onClick)
            .padding(15.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text("Серия активностей", color = Theme.ink, fontSize = 15.5.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.weight(1f))
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                Text("Этот месяц", color = Theme.ink.copy(alpha = 0.45f), fontSize = 12.5.sp, fontWeight = FontWeight.Medium)
                Icon(Icons.Filled.ChevronRight, null, tint = Theme.ink.copy(alpha = 0.45f), modifier = Modifier.size(14.dp))
            }
        }

        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Column(
                modifier = Modifier.widthIn(min = 76.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                Box(Modifier.size(width = 48.dp, height = 58.dp), contentAlignment = Alignment.Center) {
                    Canvas(Modifier.fillMaxSize()) {
                        val w = size.width
                        val h = size.height
                        val path = Path().apply {
                            moveTo(0.54f * w, 0.02f * h)
                            cubicTo(0.76f * w, 0.24f * h, 0.90f * w, 0.46f * h, 0.88f * w, 0.66f * h)
                            cubicTo(0.88f * w, 0.86f * h, 0.72f * w, 0.98f * h, 0.50f * w, 0.98f * h)
                            cubicTo(0.28f * w, 0.98f * h, 0.12f * w, 0.86f * h, 0.12f * w, 0.66f * h)
                            cubicTo(0.12f * w, 0.50f * h, 0.17f * w, 0.38f * h, 0.25f * w, 0.32f * h)
                            cubicTo(0.28f * w, 0.36f * h, 0.31f * w, 0.43f * h, 0.35f * w, 0.44f * h)
                            cubicTo(0.42f * w, 0.28f * h, 0.44f * w, 0.14f * h, 0.54f * w, 0.02f * h)
                            close()
                        }
                        if (weeks > 0) {
                            drawPath(path, Brush.linearGradient(listOf(accent, accentDeep)))
                        } else {
                            drawPath(path, idleFill)
                        }
                    }
                    RollingText(
                        text = "$weeks",
                        style = TextStyle(
                            color = if (weeks > 0) Color.White else Theme.ink.copy(alpha = 0.35f),
                            fontSize = 22.sp,
                            fontWeight = FontWeight.Black,
                            fontFeatureSettings = "tnum"
                        ),
                        modifier = Modifier.padding(top = 12.dp)
                    )
                }
                Text(
                    text = RuPlural.word(weeks, "неделя", "недели", "недель"),
                    color = if (weeks > 0) Theme.ink else Theme.ink.copy(alpha = 0.65f),
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Bold
                )
            }

            Spacer(Modifier.weight(1f))

            WorkoutMonthCalendar(profile, today)
        }

        if (weeks == 0) {
            Text(
                "Запиши тренировку, чтобы начать серию",
                color = Theme.ink.copy(alpha = 0.45f),
                fontSize = 12.5.sp
            )
        }
    }
}

@Composable
private fun WorkoutHubBentoTile(
    card: WorkoutHubCard,
    profile: ProgramProfile,
    today: LocalDate,
    focusWeek: Int?,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    Column(
        modifier = modifier
            .heightIn(min = 140.dp)
            .clip(RoundedCornerShape(20.dp))
            .background(Theme.tone(0xFF161616))
            .pressable(onClick = onClick)
            .padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = card.title,
                color = Theme.ink,
                fontSize = 15.sp,
                fontWeight = FontWeight.Bold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f)
            )
            Icon(Icons.Filled.ChevronRight, null, tint = Theme.ink.copy(alpha = 0.38f), modifier = Modifier.size(15.dp))
        }

        when (card) {
            WorkoutHubCard.GOAL -> {
                val (done, target) = remember(profile, today) { profile.weekGoal(today) }
                Box(Modifier.size(48.dp), contentAlignment = Alignment.Center) {
                    SegmentedRing(target, done, Modifier.fillMaxSize(), strokeWidth = 4.5.dp)
                    Icon(
                        if (done >= target) Icons.Filled.Check else Icons.Filled.CalendarToday,
                        null,
                        modifier = Modifier.size(17.dp),
                        tint = if (done >= target) Theme.accent else Theme.ink.copy(alpha = 0.75f)
                    )
                }
            }
            WorkoutHubCard.PROGRAM -> TileNeutralBadge(Icons.Filled.Layers)
            WorkoutHubCard.TEMPLATES -> TileNeutralBadge(Icons.Filled.ViewAgenda)
            WorkoutHubCard.EXERCISES -> TileNeutralBadge(Icons.Filled.FitnessCenter)
            WorkoutHubCard.TODAY_PLAN, WorkoutHubCard.BODY_MAP, WorkoutHubCard.STEPS, WorkoutHubCard.STREAK -> Unit
        }

        Spacer(Modifier.weight(1f))

        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            when (card) {
                WorkoutHubCard.GOAL -> {
                    val (done, target) = remember(profile, today) { profile.weekGoal(today) }
                    Text("На этой неделе", color = Theme.ink, fontSize = 15.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                    Text(
                        "$done из $target ${RuPlural.word(target, "тренировки", "тренировок", "тренировок")}",
                        color = Theme.ink.copy(alpha = 0.55f),
                        fontSize = 12.5.sp,
                        maxLines = 1
                    )
                }
                WorkoutHubCard.PROGRAM -> {
                    Text(profile.programKind.title, color = Theme.ink, fontSize = 15.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(focusWeek?.let { "Неделя $it" } ?: "План тренировок", color = Theme.ink.copy(alpha = 0.55f), fontSize = 12.5.sp, maxLines = 1)
                }
                WorkoutHubCard.TEMPLATES -> {
                    val count = profile.workoutTemplates.size
                    val latest = profile.workoutTemplates.maxByOrNull { it.createdAt }?.name ?: "Свои и каталог"
                    Text(
                        "$count ${RuPlural.word(count, "шаблон", "шаблона", "шаблонов")}",
                        color = Theme.ink,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Bold,
                        maxLines = 1
                    )
                    Text(latest, color = Theme.ink.copy(alpha = 0.55f), fontSize = 12.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                WorkoutHubCard.EXERCISES -> {
                    val count = remember(profile.customExercises) { ExerciseLibrary.all(profile.customExercises).size }
                    Text(
                        "$count ${RuPlural.word(count, "упражнение", "упражнения", "упражнений")}",
                        color = Theme.ink,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Bold,
                        maxLines = 1
                    )
                    Text("Техника и мышцы", color = Theme.ink.copy(alpha = 0.55f), fontSize = 12.5.sp, maxLines = 1)
                }
                WorkoutHubCard.TODAY_PLAN, WorkoutHubCard.BODY_MAP, WorkoutHubCard.STEPS, WorkoutHubCard.STREAK -> Unit
            }
        }
    }
}

@Composable
private fun TileNeutralBadge(icon: ImageVector) {
    Box(
        Modifier
            .size(44.dp)
            .clip(CircleShape)
            .background(Theme.ink.copy(alpha = 0.08f)),
        contentAlignment = Alignment.Center
    ) {
        Icon(icon, contentDescription = null, tint = Theme.ink.copy(alpha = 0.8f), modifier = Modifier.size(18.dp))
    }
}

@Composable
private fun LiveSessionCard() {
    val session = WorkoutSessionManager
    var seconds by remember { mutableIntStateOf(session.elapsedSeconds) }
    LaunchedEffect(session.activeWorkout?.id) {
        while (true) {
            seconds = session.elapsedSeconds
            kotlinx.coroutines.delay(1000)
        }
    }
    HighlightCard {
        Text("В зале · ${formatClock(seconds)}", color = Theme.accent, fontWeight = FontWeight.Bold)
        Text(session.activeWorkout?.day?.title.orEmpty(), color = Theme.ink, fontSize = 22.sp, fontWeight = FontWeight.Bold)
        val completed = session.exercises.count { it.sets.isNotEmpty() && it.doneCount == it.sets.size }
        Text("Упражнения  $completed/${session.exercises.size}", color = Theme.ink)
        Box(Modifier.fillMaxWidth().height(6.dp).background(Theme.ink.copy(alpha = .14f))) {
            Box(Modifier.fillMaxHeight().fillMaxWidth(session.totalCompletedSets.toFloat() / maxOf(1, session.totalSetsCount)).background(Theme.accent))
        }
        Text("Подходы  ${session.totalCompletedSets}/${session.totalSetsCount}   ·   ${formatWeight(session.totalTonnage)} кг", color = Theme.ink)
        session.exercises.firstOrNull { it.doneCount < it.sets.size }?.let {
            Text("Дальше · ${it.prescription.name}", color = Theme.ink)
        }
        NutritionButton("Продолжить тренировку") { session.expand() }
    }
}

@Composable
private fun TrainingChoice(plan: ScheduledWorkout?, start: (ScheduledWorkout) -> Unit, free: () -> Unit,
                           templates: () -> Unit, close: () -> Unit) {
    androidx.compose.material3.AlertDialog(
        onDismissRequest = close, containerColor = Theme.canvas,
        title = { Text("Выбери тренировку", color = Theme.ink) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                if (plan != null) NutritionButton("Ближайшая по плану") { close(); start(plan) }
                NutritionButton("Свободная тренировка") { close(); free() }
                NutritionButton("Из шаблона", primary = false) { close(); templates() }
            }
        },
        confirmButton = { androidx.compose.material3.TextButton(onClick = close) { Text("Отмена", color = Theme.accent) } }
    )
}
