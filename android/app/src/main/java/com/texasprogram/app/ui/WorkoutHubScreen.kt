package com.texasprogram.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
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
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.isProgramFinished
import com.texasprogram.app.service.ScheduledWorkout
import com.texasprogram.app.service.WorkoutSessionManager
import androidx.lifecycle.repeatOnLifecycle
import java.time.LocalDate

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
    var showingStreak by remember { mutableStateOf(false) }
    var showingGoal by remember { mutableStateOf(false) }
    var showingTemplates by remember { mutableStateOf(false) }
    var showingLibrary by remember { mutableStateOf(false) }
    var showingCycleFinish by remember { mutableStateOf(false) }
    val context = androidx.compose.ui.platform.LocalContext.current
    com.texasprogram.app.model.ExerciseLibrary.load(context)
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
    OnTabReselect(MainTabItem.WORKOUT) { listState.scrollToTop() }

    Box(Modifier.fillMaxSize()) {
        LazyColumn(
            modifier = Modifier.fillMaxWidth(),
            state = listState,
            contentPadding = contentPadding,
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            item(key = "title") {
                ScreenTitle("Тренировка") {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(
                            Modifier.height(48.dp).pressable(onClick = onOpenPlan).padding(horizontal = 8.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Text("План", color = Theme.ink, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                        }
                        Box {
                            Box(
                                Modifier.size(48.dp).pressable { showingMenu = true },
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(Icons.Filled.MoreHoriz, contentDescription = "Ещё", tint = Theme.ink)
                            }
                            DropdownMenu(expanded = showingMenu, onDismissRequest = { showingMenu = false }) {
                                val items = listOf(
                                    "План на сегодня" to onOpenToday,
                                    "Мои тренировки" to { showingTemplates = true },
                                    "Упражнения" to { showingLibrary = true },
                                    "Серия активностей" to { showingStreak = true },
                                    "Цель" to { showingGoal = true }
                                )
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

            if (focus != null) {
                item(key = "planPreview") {
                    TodaysWorkoutPreviewCard(
                        profile = profile,
                        workout = focus
                    )
                }
            } else if (profile.isProgramFinished) {
                item(key = "finished") {
                    ProgramFinishedCard(profile) { showingCycleFinish = true }
                }
            } else {
                item(key = "rest") {
                    RestDayCard()
                }
            }

            item(key = "bottomSpacer") {
                Spacer(Modifier.height(84.dp))
            }
        }

        // Большая плавающая кнопка «НАЧАТЬ ТРЕНИРОВКУ». Пока тренировка идёт, её место
        // занимает плашка свёрнутой тренировки над панелью вкладок: вдвоём они
        // накладывались, и надпись кнопки просвечивала сквозь стекло плашки.
        if (focus != null && !isRunning) {
            Box(
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .padding(horizontal = 20.dp, vertical = 84.dp) // зазор над LiquidGlassTabBar
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .pressable {
                            haptics.light()
                            onStartWorkout(focus)
                        }
                        .shadow(8.dp, CircleShape)
                        .clip(CircleShape)
                        .background(Theme.ink)
                        .padding(vertical = 16.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = "Начать тренировку",
                        color = Theme.canvas,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.SemiBold
                    )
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
}

// MARK: - Превью сегодняшней тренировки

@Composable
private fun TodaysWorkoutPreviewCard(
    profile: ProgramProfile,
    workout: ScheduledWorkout
) {
    val exercises = remember(profile, workout) { profile.exercises(workout) }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(Theme.tone(0xFF161616))
            .border(1.dp, Theme.ink.copy(alpha = 0.06f), RoundedCornerShape(22.dp))
            .padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(
                text = "СЕГОДНЯШНИЙ ПЛАН",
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

        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            exercises.forEach { ex ->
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
                        text = ex.name,
                        color = Theme.ink,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.weight(1f),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        text = "${ex.sets} подх.",
                        color = Theme.ink.copy(alpha = 0.5f),
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Medium
                    )
                }
            }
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
