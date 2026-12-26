package com.texasprogram.app.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.MonitorHeart
import androidx.compose.material.icons.filled.Notes
import androidx.compose.material.icons.filled.ShowChart
import androidx.compose.material.icons.filled.TrackChanges
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.model.CompletionRecord
import com.texasprogram.app.model.MuscleRecoveryEngine
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.ReadinessMood
import com.texasprogram.app.model.TrainingProgramKind
import com.texasprogram.app.model.TrainingRecap
import com.texasprogram.app.model.formatWeight
import com.texasprogram.app.service.L
import com.texasprogram.app.service.MuscleGroupAnalytics
import com.texasprogram.app.service.UpperLowerCalculator
import com.texasprogram.app.service.WeeklyMuscleVolume
import java.time.LocalDate

private enum class ProgressTab(val title: String) {
    OVERVIEW("Сводка"),
    BODY("Мышцы и вес"),
    JOURNAL("Журнал")
}

@Composable
fun ProgressScreen(
    profile: ProgramProfile,
    contentPadding: PaddingValues,
    onOpenHistory: () -> Unit = {},
    onOpenNotes: () -> Unit = {},
    onOpenBodyWeight: () -> Unit = {},
    onUpdate: (ProgramProfile) -> Unit = {},
    onOpenProfile: () -> Unit = {}
) {
    val plan = profile.workoutPlan
    val done = profile.completedDayCount
    val total = profile.totalDays
    val ratio = if (total > 0) done.toFloat() / total else 0f
    var showMuscleDialog by remember { mutableStateOf(false) }
    var showBodyRecovery by remember { mutableStateOf(false) }
    var detail by rememberSaveable(profile.id) { mutableStateOf<Detail?>(null) }
    detail?.let { page ->
        ProgressDetail(page, profile, close = { detail = null },
            map = { detail = null; showBodyRecovery = true },
            measures = { detail = null; onOpenBodyWeight() })
    }
    var showSteps by remember { mutableStateOf(false) }
    var recoveryRefreshTick by remember { mutableIntStateOf(0) }
    val context = LocalContext.current
    var restoringHistory by remember { mutableStateOf(false) }
    var editingWorkoutDate by remember { mutableStateOf<CompletionRecord?>(null) }
    val undated = remember(profile) { profile.undatedWorkouts }
    if (restoringHistory && undated.isNotEmpty()) {
        RestoreWorkoutDatesSheet(undated, onRestore = {
            onUpdate(profile.restoreWorkoutDates(it))
        }, onDismiss = { restoringHistory = false })
    }
    editingWorkoutDate?.let { record ->
        WorkoutEditDialog(
            profile = profile,
            record = record,
            onSave = { updated ->
                onUpdate(updated)
                com.texasprogram.app.service.SocialService.scheduleSync(updated)
            },
            onDismiss = { editingWorkoutDate = null }
        )
    }
    val listState = rememberLazyListState()
    OnTabReselect(MainTabItem.PROGRESS) { listState.scrollToTop() }
    var activeTab by rememberSaveable { mutableStateOf(ProgressTab.OVERVIEW) }
    val hasRecap = remember(profile.completionLog) { TrainingRecap.periods(profile.completionLog).isNotEmpty() }

    LazyColumn(
        modifier = Modifier.fillMaxWidth(),
        state = listState,
        contentPadding = contentPadding,
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item(key = "title") { ScreenTitle("Прогресс") { ProfileAvatarButton(profile, onOpenProfile) } }
        item(key = "level") { LevelCard(profile) }
        item(key = "quick-actions") {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                CoachEntryCard(profile, onUpdate, Modifier.weight(1f), compact = true)
                if (hasRecap) {
                    TrainingRecapEntryCard(profile, Modifier.weight(1f), compact = true)
                }
            }
        }
        item(key = "tabs") {
            Row(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(Theme.tone(0xFF1A1A1D))
                    .padding(4.dp),
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                ProgressTab.entries.forEach { tab ->
                    val selected = activeTab == tab
                    Box(
                        Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(10.dp))
                            .background(if (selected) Theme.ink else Color.Transparent)
                            .pressable { activeTab = tab }
                            .padding(vertical = 8.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            tab.title,
                            color = if (selected) Theme.canvas else Theme.ink.copy(alpha = 0.65f),
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Bold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
            }
        }

        when (activeTab) {
            ProgressTab.OVERVIEW -> {
                item(key = "personal-goals") {
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        ProgressQuickLink("Моя цель", Icons.Filled.TrackChanges, Modifier.weight(1f)) { detail = Detail.GOAL }
                        ProgressQuickLink("Итоги недели", Icons.Filled.BarChart, Modifier.weight(1f)) { detail = Detail.WEEK }
                    }
                }
                item(key = "hero") {
                    HighlightCard(Modifier.appearIn(0)) {
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            RingProgress(ratio, Modifier.size(96.dp)) {
                                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                    Text("${Math.round(ratio * 100)}", color = Theme.textPrimary, fontSize = 24.sp, fontWeight = FontWeight.Bold)
                                    Text("%", color = Theme.textSecondary, fontSize = 11.sp)
                                }
                            }
                            Spacer(Modifier.width(20.dp))
                            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                GradientText("ЦИКЛ", fontSize = 11.sp, weight = FontWeight.Bold, letterSpacing = 1.3f)
                                Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                                    Text("$done", color = Theme.textPrimary, fontSize = 40.sp, fontWeight = FontWeight.Bold)
                                    Text("из $total", color = Theme.textSecondary, fontSize = 14.sp, modifier = Modifier.padding(bottom = 7.dp))
                                }
                                Text("тренировочных дней отмечено", color = Theme.textSecondary, fontSize = 12.sp)
                            }
                        }
                    }
                }

                item(key = "chart") {
                    ProgressChartView(profile.completionLog, Modifier.appearIn(1))
                }

                item(key = "steps") {
                    StepsPreviewCard(
                        onOpen = { showSteps = true },
                        modifier = Modifier.appearIn(1)
                    )
                }

                item(key = "maxes") {
                    CardView(Modifier.appearIn(1)) {
                        Text("Текущие ${profile.maximumLabel}", color = Theme.textPrimary, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                        PRRow("Приседания", profile.squat5RM)
                        PRRow("Жим лёжа", profile.bench5RM)
                        PRRow("Становая тяга", profile.deadlift5RM)
                    }
                }

                if (profile.programKind == TrainingProgramKind.UPPER_LOWER) {
                    item(key = "bench") {
                        val benchTotal = UpperLowerCalculator.benchSessionCount
                        val benchDone = profile.completedBenchCount
                        CardView(Modifier.appearIn(2)) {
                            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Filled.MonitorHeart, contentDescription = null, tint = Theme.record, modifier = Modifier.size(18.dp))
                                Spacer(Modifier.width(8.dp))
                                Text("Волна «Жим 14»", color = Theme.textPrimary, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
                                Spacer(Modifier.weight(1f))
                                GradientText("$benchDone/$benchTotal", fontSize = 17.sp, weight = FontWeight.Bold, gradient = Theme.recordGradient)
                            }
                            LineMeter(
                                value = if (benchTotal > 0) benchDone.toFloat() / benchTotal else 0f,
                                gradient = Theme.recordGradient
                            )
                            val next = profile.nextBenchSession
                            Text(
                                if (next != null) "Следующая жимовая тренировка — №$next" else "Волна пройдена. Пора тестировать новый 1ПМ.",
                                color = if (next != null) Theme.textSecondary else Theme.success,
                                fontSize = 12.sp
                            )
                        }
                    }
                }
            }

            ProgressTab.BODY -> {
                item(key = "body-detail") {
                    NutritionButton("Моё тело", primary = false) { detail = Detail.BODY }
                }
                item(key = "body-map") {
                    val today = remember { LocalDate.now() }
                    val snapshot = remember(profile, today, recoveryRefreshTick) {
                        MuscleRecoveryEngine.snapshot(profile, today, ReadinessMood.today(context, today))
                    }
                    BodyRecoveryPreviewCard(
                        snapshot = snapshot,
                        modifier = Modifier.appearIn(0),
                        onOpen = { showBodyRecovery = true },
                        onMoodChanged = { mood ->
                            ReadinessMood.saveToday(context, mood, today)
                            recoveryRefreshTick++
                        }
                    )
                }

                item(key = "bodyweight") {
                    BodyWeightCard(profile, Modifier.appearIn(0), onOpen = onOpenBodyWeight)
                }

                item(key = "muscles") {
                    MuscleGroupsRadarCard(profile, Modifier.appearIn(1)) {
                        showMuscleDialog = true
                    }
                }

                item(key = "weekly-muscles") {
                    WeeklyMuscleSetsCard(profile, Modifier.appearIn(1))
                }
            }

            ProgressTab.JOURNAL -> {
                if (undated.isNotEmpty()) {
                    item(key = "restore-workout-dates") {
                        NutritionButton("Восстановить историю", primary = false) { restoringHistory = true }
                    }
                }

                item(key = "links") {
                    CardView(Modifier.appearIn(0), padding = 6.dp, spacing = 0.dp) {
                        val pending = profile.backfillableWorkouts
                        LinkRow(
                            title = "История упражнений",
                            subtitle = if (pending > 0) "можно заполнить по отметкам"
                            else countText(profile.loggedExerciseNames.size, "движение", "движения", "движений"),
                            icon = Icons.Filled.ShowChart,
                            onClick = onOpenHistory
                        )
                        Box(
                            Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 12.dp)
                                .height(1.dp)
                                .background(Theme.hairline)
                        )
                        LinkRow(
                            title = "Заметки",
                            subtitle = countText(
                                profile.workoutNotes.size,
                                "запись", "записи", "записей"
                            ),
                            icon = Icons.Filled.Notes,
                            onClick = onOpenNotes
                        )
                    }
                }

                item(key = "streak") {
                    val streak = profile.weekStreak
                    StreakCard(streak.first, streak.second, Modifier.appearIn(1))
                }

                item(key = "history") {
                    HistoryCard(
                        profile.completionLog,
                        Modifier.appearIn(2),
                        freeTitles = remember(profile.freeWorkouts) { profile.freeWorkouts.associate { it.number to it.title } },
                        onEditDate = { editingWorkoutDate = it }
                    )
                }

                item(key = "weeks") {
                    CardView(Modifier.appearIn(3)) {
                        Text("Недели", color = Theme.textPrimary, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            plan.weeks.forEachIndexed { weekIndex, week ->
                                val weekDone = week.days.count { profile.isCompleted(week.number, it.number) }
                                Row(
                                    Modifier.fillMaxWidth(),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    Text(
                                        "${week.number}",
                                        color = Theme.textSecondary,
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        modifier = Modifier.width(18.dp)
                                    )
                                    week.days.forEach { day ->
                                        HeatCell(
                                            isDone = profile.isCompleted(week.number, day.number),
                                            delayMs = weekIndex * 30,
                                            modifier = Modifier.weight(1f)
                                        )
                                    }
                                    Spacer(Modifier.width(4.dp))
                                    Text(
                                        "$weekDone/${week.days.size}",
                                        color = if (weekDone == week.days.size) Theme.success else Theme.textSecondary,
                                        fontSize = 11.sp
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    if (showMuscleDialog) {
        MuscleGroupsDetailDialog(profile) { showMuscleDialog = false }
    }
    if (showBodyRecovery) {
        BodyRecoverySheet(
            profile = profile,
            onChanged = { recoveryRefreshTick++ },
            onStartFreshWorkout = { template ->
                com.texasprogram.app.service.WorkoutSessionManager.startTemplate(template, profile, onUpdate)
            },
            onDismiss = { showBodyRecovery = false }
        )
    }
    if (showSteps) {
        StepsSheet(onDismiss = { showSteps = false })
    }
}

@Composable
private fun ProgressQuickLink(
    title: String,
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    Row(
        modifier
            .clip(RoundedCornerShape(16.dp))
            .background(Theme.surface)
            .pressable(onClick = onClick)
            .padding(horizontal = 13.dp, vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Icon(icon, contentDescription = null, tint = Theme.accent, modifier = Modifier.size(16.dp))
        Text(title, color = Theme.ink, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
        Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = Theme.ink.copy(alpha = 0.32f), modifier = Modifier.size(16.dp))
    }
}

@Composable
private fun HeatCell(isDone: Boolean, delayMs: Int, modifier: Modifier = Modifier) {
    Box(
        modifier
            .height(20.dp)
            .clip(RoundedCornerShape(6.dp))
            .background(if (isDone) Theme.successGradient else androidx.compose.ui.graphics.SolidColor(Theme.surfaceSoft))
    )
}

@Composable
private fun PRRow(title: String, value: Double) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Box(
            Modifier
                .size(32.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(Theme.accent.copy(alpha = 0.12f)),
            contentAlignment = Alignment.Center
        ) {
            Icon(Icons.Filled.FitnessCenter, contentDescription = null, tint = Theme.accent, modifier = Modifier.size(15.dp))
        }
        Spacer(Modifier.width(12.dp))
        Text(title, color = Theme.textPrimary, fontSize = 14.sp)
        Spacer(Modifier.weight(1f))
        Text("${formatWeight(value)} кг", color = Theme.textPrimary, fontSize = 17.sp, fontWeight = FontWeight.Bold)
    }
}

/// Строка-вход в раздел: значок, название и подпись со счётчиком.
@Composable
private fun LinkRow(
    title: String,
    subtitle: String,
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    onClick: () -> Unit
) {
    Row(
        Modifier
            .fillMaxWidth()
            .pressable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            Modifier
                .size(34.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(Theme.ink.copy(alpha = 0.08f)),
            contentAlignment = Alignment.Center
        ) {
            Icon(icon, contentDescription = null, tint = Theme.ink.copy(alpha = 0.85f), modifier = Modifier.size(16.dp))
        }
        Spacer(Modifier.width(13.dp))
        Column(Modifier.weight(1f)) {
            Text(title, color = Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
            Text(subtitle, color = Theme.textSecondary, fontSize = 11.sp)
        }
        Text("›", color = Theme.textSecondary, fontSize = 20.sp)
    }
}

/// Русский счёт: одна запись, две записи, пять записей.
private fun countText(count: Int, one: String, few: String, many: String): String {
    if (count <= 0) return L("пока пусто")
    return "$count ${com.texasprogram.app.service.RuPlural.word(count, one, few, many)}"
}

@Composable
private fun WeeklyMuscleSetsCard(profile: ProgramProfile, modifier: Modifier = Modifier) {
    val rows = remember(profile.completionLog, profile.setLog, profile.customExercises, profile.planEdits, profile.pastExerciseNames) {
        WeeklyMuscleVolume.calculate(profile)
    }
    val total = rows.sumOf { it.sets }
    CardView(modifier, spacing = 12.dp) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text("Подходы за неделю", color = Theme.textPrimary, fontSize = 18.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.weight(1f))
            Text(
                "$total " + L("подх."),
                color = if (total > 0) Theme.accent else Theme.textSecondary,
                fontSize = 13.sp,
                fontWeight = FontWeight.Bold
            )
        }
        if (total == 0) {
            Text(
                "Завершённых тренировок за последние 7 дней пока нет — здесь появится распределение рабочих подходов по группам мышц.",
                color = Theme.textSecondary,
                fontSize = 13.sp
            )
        } else {
            Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                rows.forEach { row ->
                    val fraction = if (row.sets > 0) (row.sets / 20f).coerceIn(0.05f, 1f) else 0f
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Text(L(row.title), color = Theme.textPrimary, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.width(74.dp))
                        Box(
                            Modifier
                                .weight(1f)
                                .height(6.dp)
                                .clip(CircleShape)
                                .background(Theme.ink.copy(alpha = 0.08f))
                        ) {
                            if (fraction > 0f) {
                                Box(
                                    Modifier
                                        .fillMaxWidth(fraction)
                                        .fillMaxHeight()
                                        .clip(CircleShape)
                                        .background(if (row.sets >= 10) Theme.accent else Theme.accent.copy(alpha = 0.72f))
                                )
                            }
                        }
                        Text(
                            "${row.sets}",
                            color = if (row.sets > 0) Theme.textPrimary else Theme.textTertiary,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Bold,
                            modifier = Modifier.width(28.dp),
                            textAlign = TextAlign.End
                        )
                    }
                }
            }
            Text(
                "Ориентир: 10–20 рабочих подходов в неделю на группу мышц.",
                color = Theme.textTertiary,
                fontSize = 11.sp
            )
        }
    }
}

@Composable
fun MuscleGroupsRadarCard(
    profile: ProgramProfile,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    val result = remember(profile) { MuscleGroupAnalytics.calculate(profile) }

    CardView(
        modifier = modifier.pressable { onClick() }
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "Группы мышц",
                color = Theme.textPrimary,
                fontSize = 18.sp,
                fontWeight = FontWeight.Bold
            )
            Spacer(Modifier.weight(1f))
            Text(
                text = "Баланс нагрузки",
                color = Theme.textSecondary,
                fontSize = 12.sp
            )
            Spacer(Modifier.width(4.dp))
            Text(
                text = "›",
                color = Theme.textSecondary,
                fontSize = 20.sp
            )
        }

        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(110.dp),
            contentAlignment = Alignment.Center
        ) {
            RadarWebCanvas(
                values = result.radarValues,
                levels = 3,
                modifier = Modifier.size(100.dp)
            )
        }

        Text(
            text = result.subtitle,
            color = Theme.textSecondary,
            fontSize = 11.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
fun RadarWebCanvas(
    values: List<Float>,
    levels: Int = 3,
    modifier: Modifier = Modifier
) {
    val accent = Theme.accent
    val sides = values.size.coerceAtLeast(3)

    Canvas(modifier = modifier) {
        val center = Offset(size.width / 2f, size.height / 2f)
        val radius = (minOf(size.width, size.height) / 2f) * 0.90f
        val angleStep = (2.0 * Math.PI) / sides.toDouble()

        // 1. Осевые линии
        for (i in 0 until sides) {
            val angle = i * angleStep - (Math.PI / 2.0)
            val px = center.x + (radius * Math.cos(angle)).toFloat()
            val py = center.y + (radius * Math.sin(angle)).toFloat()
            drawLine(
                color = Theme.ink.copy(alpha = 0.12f),
                start = center,
                end = Offset(px, py),
                strokeWidth = 1.dp.toPx()
            )
        }

        // 2. Концентрические кольца паутины
        for (lvl in 1..levels) {
            val curRadius = radius * (lvl.toFloat() / levels.toFloat())
            val path = Path()
            for (i in 0 until sides) {
                val angle = i * angleStep - (Math.PI / 2.0)
                val px = center.x + (curRadius * Math.cos(angle)).toFloat()
                val py = center.y + (curRadius * Math.sin(angle)).toFloat()
                if (i == 0) path.moveTo(px, py) else path.lineTo(px, py)
            }
            path.close()
            drawPath(
                path = path,
                color = Theme.ink.copy(alpha = 0.10f),
                style = Stroke(width = 1.dp.toPx())
            )
        }

        // 3. Данные полигона
        if (values.isNotEmpty()) {
            val dataPath = Path()
            for (i in 0 until sides) {
                val valRatio = values.getOrElse(i) { 0.2f }.coerceIn(0.1f, 1.0f)
                val angle = i * angleStep - (Math.PI / 2.0)
                val curRadius = radius * valRatio
                val px = center.x + (curRadius * Math.cos(angle)).toFloat()
                val py = center.y + (curRadius * Math.sin(angle)).toFloat()
                if (i == 0) dataPath.moveTo(px, py) else dataPath.lineTo(px, py)
            }
            dataPath.close()

            // Заливка
            drawPath(
                path = dataPath,
                color = accent.copy(alpha = 0.25f)
            )
            // Обводка
            drawPath(
                path = dataPath,
                color = accent,
                style = Stroke(width = 2.dp.toPx())
            )
        }
    }
}

@Composable
fun MuscleGroupsDetailDialog(
    profile: ProgramProfile,
    onDismiss: () -> Unit
) {
    val result = remember(profile) { MuscleGroupAnalytics.calculate(profile) }

    AlertDialog(
        modifier = Modifier.popIn(),
        onDismissRequest = onDismiss,
        containerColor = Theme.tone(0xFF161616),
        title = {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "Группы мышц",
                    color = Theme.ink,
                    fontSize = 20.sp,
                    fontWeight = FontWeight.Bold
                )
                Spacer(Modifier.weight(1f))
                Text(
                    text = "Закрыть",
                    color = Theme.accent,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.pressable { onDismiss() }
                )
            }
        },
        text = {
            LazyColumn(
                modifier = Modifier.fillMaxWidth(),
                verticalArrangement = Arrangement.spacedBy(16.dp)
            ) {
                item {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(18.dp))
                            .background(Theme.tone(0xFF1C1C1F))
                            .padding(16.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        Text(
                            text = "Баланс распределения нагрузки",
                            color = Theme.ink,
                            fontSize = 15.sp,
                            fontWeight = FontWeight.Bold
                        )

                        RadarWebCanvas(
                            values = result.radarValues,
                            levels = 4,
                            modifier = Modifier.size(160.dp)
                        )

                        Text(
                            text = result.subtitle,
                            color = Theme.ink.copy(alpha = 0.6f),
                            fontSize = 12.sp,
                            textAlign = TextAlign.Center
                        )
                    }
                }

                items(result.items.size) { idx ->
                    val group = result.items[idx]
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(Theme.tone(0xFF1C1C1F))
                            .padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = group.category.displayName,
                                    color = Theme.ink,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Bold
                                )
                                Text(
                                    text = group.exercises,
                                    color = Theme.ink.copy(alpha = 0.45f),
                                    fontSize = 11.sp,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                            Spacer(Modifier.width(8.dp))
                            Column(horizontalAlignment = Alignment.End) {
                                Text(
                                    text = "${group.percentage}%",
                                    color = Theme.accent,
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.Bold
                                )
                                Text(
                                    text = "${group.sets} подх.",
                                    color = Theme.ink.copy(alpha = 0.45f),
                                    fontSize = 11.sp
                                )
                            }
                        }

                        // Полоса прогресса
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(6.dp)
                                .clip(CircleShape)
                                .background(Theme.ink.copy(alpha = 0.08f))
                        ) {
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth(group.percentage / 100f)
                                    .height(6.dp)
                                    .clip(CircleShape)
                                    .background(Theme.accentGradient)
                            )
                        }
                    }
                }
            }
        },
        confirmButton = {}
    )
}
