package com.texasprogram.app.ui

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.ContextCompat
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.DirectionsWalk
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.service.L
import com.texasprogram.app.service.L10n
import com.texasprogram.app.service.RuPlural
import com.texasprogram.app.service.StepsDayPoint
import com.texasprogram.app.service.StepsMath
import com.texasprogram.app.service.StepsReminderLogic
import com.texasprogram.app.service.StepsReminders
import com.texasprogram.app.service.StepsStatus
import com.texasprogram.app.service.StepsTracker
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.max
import kotlin.math.roundToInt

@Composable
fun StepsPreviewCard(
    onOpen: () -> Unit,
    modifier: Modifier = Modifier,
    interactive: Boolean = true
) {
    val context = LocalContext.current
    val haptics = rememberHapticEngine()
    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted ->
        StepsTracker.onPermissionResult(context, granted)
    }

    LaunchedEffect(Unit) {
        if (interactive) {
            StepsTracker.startIfAuthorized(context)
        } else {
            StepsTracker.init(context)
        }
    }

    val status = StepsTracker.status
    val steps = StepsTracker.todaySteps
    val goal = StepsTracker.dailyGoal
    val progress = StepsTracker.progress
    val pct = (progress * 100f).roundToInt()
    val ringColor = if (steps >= goal) Theme.success else Theme.accent
    val animProgress by animateFloatAsState(
        targetValue = if (status == StepsStatus.AUTHORIZED) progress else 0f,
        animationSpec = tween(300),
        label = "steps-ring"
    )
    val track = Theme.ink.copy(alpha = 0.10f)

    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(20.dp))
            .background(Theme.tone(0xFF161616))
            .then(
                if (interactive && status != StepsStatus.NEEDS_PERMISSION) {
                    Modifier.pressable {
                        haptics.light()
                        onOpen()
                    }
                } else {
                    Modifier
                }
            )
            .padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Text(
                text = L("ШАГИ"),
                color = Theme.accent,
                fontSize = 10.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = 1.0.sp
            )
            Spacer(Modifier.weight(1f))
            when (status) {
                StepsStatus.AUTHORIZED -> {
                    Box(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(ringColor.copy(alpha = 0.14f))
                            .padding(horizontal = 7.dp, vertical = 2.dp)
                    ) {
                        Text(
                            text = "$pct%",
                            color = ringColor,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Black
                        )
                    }
                    Icon(
                        imageVector = Icons.Filled.ChevronRight,
                        contentDescription = null,
                        tint = Theme.ink.copy(alpha = 0.38f),
                        modifier = Modifier.size(15.dp)
                    )
                }
                StepsStatus.NEEDS_PERMISSION -> {
                    Text(
                        text = L("Не включены"),
                        color = Theme.ink.copy(alpha = 0.45f),
                        fontSize = 10.5.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }
                StepsStatus.DENIED, StepsStatus.UNAVAILABLE -> {
                    Icon(
                        imageVector = Icons.Filled.ChevronRight,
                        contentDescription = null,
                        tint = Theme.ink.copy(alpha = 0.38f),
                        modifier = Modifier.size(15.dp)
                    )
                }
            }
        }

        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            if (interactive && status == StepsStatus.NEEDS_PERMISSION) {
                Row(
                    modifier = Modifier
                        .weight(1f)
                        .pressable {
                            haptics.light()
                            onOpen()
                        },
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    StepsRingIcon(animProgress, track, ringColor, active = false)
                    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(
                            text = L("Шаги за день"),
                            color = Theme.ink,
                            fontSize = 15.sp,
                            fontWeight = FontWeight.Bold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                        Text(
                            text = L("Работает с датчиком телефона"),
                            color = Theme.ink.copy(alpha = 0.55f),
                            fontSize = 12.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
                Box(
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(Theme.accent)
                        .pressable {
                            haptics.light()
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                                permissionLauncher.launch(Manifest.permission.ACTIVITY_RECOGNITION)
                            } else {
                                StepsTracker.onPermissionResult(context, true)
                            }
                        }
                        .padding(horizontal = 13.dp, vertical = 7.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = L("Включить"),
                        color = Color.White,
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.Bold
                    )
                }
            } else {
                StepsRingIcon(animProgress, track, ringColor, active = status == StepsStatus.AUTHORIZED)
                when (status) {
                    StepsStatus.AUTHORIZED -> {
                        Column(
                            modifier = Modifier.weight(1f),
                            verticalArrangement = Arrangement.spacedBy(2.dp)
                        ) {
                            Text(
                                text = StepsMath.formatSteps(steps),
                                color = Theme.ink,
                                fontSize = 22.sp,
                                fontWeight = FontWeight.Black,
                                maxLines = 1
                            )
                            Text(
                                text = L("из ${StepsMath.formatSteps(goal)} · ${StepsMath.formatKm(StepsTracker.todayDistanceKm)} км"),
                                color = Theme.ink.copy(alpha = 0.55f),
                                fontSize = 12.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                        MiniStepsBars(
                            points = StepsTracker.series(7),
                            goal = goal
                        )
                    }
                    StepsStatus.NEEDS_PERMISSION -> {
                        Column(
                            modifier = Modifier.weight(1f),
                            verticalArrangement = Arrangement.spacedBy(2.dp)
                        ) {
                            Text(L("Шаги за день"), color = Theme.ink, fontSize = 15.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                            Text(L("Работает с датчиком телефона"), color = Theme.ink.copy(alpha = 0.55f), fontSize = 12.sp, maxLines = 1)
                        }
                    }
                    StepsStatus.DENIED -> {
                        Column(
                            modifier = Modifier.weight(1f),
                            verticalArrangement = Arrangement.spacedBy(2.dp)
                        ) {
                            Text(L("Доступ к движению выключен"), color = Theme.ink, fontSize = 14.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                            Text(L("Нажми, чтобы открыть настройки"), color = Theme.ink.copy(alpha = 0.55f), fontSize = 12.sp, maxLines = 1)
                        }
                    }
                    StepsStatus.UNAVAILABLE -> {
                        Column(
                            modifier = Modifier.weight(1f),
                            verticalArrangement = Arrangement.spacedBy(2.dp)
                        ) {
                            Text(L("Датчик шагов недоступен"), color = Theme.ink, fontSize = 14.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                            Text(L("На этом устройстве нет шагомера"), color = Theme.ink.copy(alpha = 0.55f), fontSize = 12.sp, maxLines = 1)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun StepsRingIcon(
    progress: Float,
    trackColor: Color,
    ringColor: Color,
    active: Boolean
) {
    Box(Modifier.size(50.dp), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val stroke = 5.5.dp.toPx()
            drawArc(trackColor, 0f, 360f, false, style = Stroke(stroke, cap = StrokeCap.Round))
            if (progress > 0f) {
                drawArc(ringColor, -90f, 360f * progress, false, style = Stroke(stroke, cap = StrokeCap.Round))
            }
        }
        Icon(
            imageVector = Icons.AutoMirrored.Filled.DirectionsWalk,
            contentDescription = null,
            tint = if (active) ringColor else Theme.ink.copy(alpha = 0.45f),
            modifier = Modifier.size(20.dp)
        )
    }
}

@Composable
private fun MiniStepsBars(
    points: List<StepsDayPoint>,
    goal: Int
) {
    val peak = max(goal, points.maxOfOrNull { it.steps } ?: 0).coerceAtLeast(1).toFloat()
    Row(
        modifier = Modifier.width(62.dp).height(34.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp, Alignment.End),
        verticalAlignment = Alignment.Bottom
    ) {
        points.forEach { point ->
            val ratio = (point.steps / peak).coerceIn(0f, 1f)
            val barH = max(4f, 34f * ratio).dp
            val fill = when {
                point.isToday -> if (point.steps >= goal) Theme.success else Theme.accent
                point.steps >= goal -> Theme.success.copy(alpha = 0.65f)
                else -> Theme.ink.copy(alpha = if (point.steps > 0) 0.20f else 0.09f)
            }
            Box(
                modifier = Modifier
                    .width(5.5.dp)
                    .height(barH)
                    .clip(CircleShape)
                    .background(fill)
            )
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun StepsSheet(
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val haptics = rememberHapticEngine()
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted ->
        StepsTracker.onPermissionResult(context, granted)
    }

    LaunchedEffect(Unit) {
        StepsTracker.startIfAuthorized(context)
        StepsReminders.init(context)
    }

    val notificationPermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted ->
        if (granted) StepsReminders.setEnabled(context, true)
    }

    var rangeDays by remember { mutableIntStateOf(7) }
    var selectedDayKey by remember { mutableStateOf<String?>(null) }

    val status = StepsTracker.status
    val steps = StepsTracker.todaySteps
    val goal = StepsTracker.dailyGoal
    val progress = StepsTracker.progress
    val pct = (progress * 100f).roundToInt()
    val ringColor = if (steps >= goal) Theme.success else Theme.accent
    val streak = StepsTracker.streakDays
    val points = remember(StepsTracker.history, rangeDays, StepsTracker.todayKey) {
        StepsTracker.series(rangeDays)
    }
    val selectedPoint = points.firstOrNull { it.dayKey == selectedDayKey }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = Theme.canvas
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp)
                .padding(bottom = 28.dp)
                .navigationBarsPadding(),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(L("Шаги"), color = Theme.ink, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.weight(1f))
                Text(
                    text = L("Готово"),
                    color = Theme.accent,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.pressable(onClick = onDismiss).padding(horizontal = 6.dp, vertical = 4.dp)
                )
            }

            if (status != StepsStatus.AUTHORIZED) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(22.dp))
                        .background(Theme.surface)
                        .padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Icon(
                            imageVector = if (status == StepsStatus.UNAVAILABLE) Icons.Filled.Warning else Icons.AutoMirrored.Filled.DirectionsWalk,
                            contentDescription = null,
                            tint = if (status == StepsStatus.UNAVAILABLE) Theme.warning else Theme.accent,
                            modifier = Modifier.size(26.dp)
                        )
                        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(
                                text = when (status) {
                                    StepsStatus.NEEDS_PERMISSION -> L("Подключить шагомер")
                                    StepsStatus.DENIED -> L("Доступ к движению выключен")
                                    StepsStatus.UNAVAILABLE -> L("Датчик шагов недоступен")
                                    StepsStatus.AUTHORIZED -> ""
                                },
                                color = Theme.ink,
                                fontSize = 16.sp,
                                fontWeight = FontWeight.Bold
                            )
                            Text(
                                text = when (status) {
                                    StepsStatus.NEEDS_PERMISSION -> L("Считает шаги в фоне с датчика телефона и не тратит лишний заряд.")
                                    StepsStatus.DENIED -> L("Разреши физическую активность в настройках приложения, чтобы видеть шаги.")
                                    StepsStatus.UNAVAILABLE -> L("На этом устройстве отсутствует аппаратный счётчик шагов.")
                                    StepsStatus.AUTHORIZED -> ""
                                },
                                color = Theme.ink.copy(alpha = 0.6f),
                                fontSize = 12.5.sp
                            )
                        }
                    }

                    if (status == StepsStatus.NEEDS_PERMISSION) {
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(44.dp)
                                .clip(CircleShape)
                                .background(Theme.accent)
                                .pressable {
                                    haptics.light()
                                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                                        permissionLauncher.launch(Manifest.permission.ACTIVITY_RECOGNITION)
                                    } else {
                                        StepsTracker.onPermissionResult(context, true)
                                    }
                                },
                            contentAlignment = Alignment.Center
                        ) {
                            Text(L("Включить шаги"), color = Color.White, fontSize = 14.5.sp, fontWeight = FontWeight.Bold)
                        }
                    } else if (status == StepsStatus.DENIED) {
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(44.dp)
                                .clip(CircleShape)
                                .background(Theme.accent)
                                .pressable {
                                    val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                        data = Uri.fromParts("package", context.packageName, null)
                                    }
                                    runCatching { context.startActivity(intent) }
                                },
                            contentAlignment = Alignment.Center
                        ) {
                            Text(L("Открыть Настройки"), color = Color.White, fontSize = 14.5.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                }
            }

            // Hero card
            val animProgress by animateFloatAsState(progress, tween(300), label = "steps-hero")
            val track = Theme.ink.copy(alpha = 0.10f)
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(22.dp))
                    .background(Theme.surface)
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                    Box(Modifier.size(84.dp), contentAlignment = Alignment.Center) {
                        Canvas(Modifier.fillMaxSize()) {
                            val stroke = 9.dp.toPx()
                            drawArc(track, 0f, 360f, false, style = Stroke(stroke, cap = StrokeCap.Round))
                            if (animProgress > 0f) {
                                drawArc(ringColor, -90f, 360f * animProgress, false, style = Stroke(stroke, cap = StrokeCap.Round))
                            }
                        }
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Text("$pct%", color = Theme.ink, fontSize = 20.sp, fontWeight = FontWeight.Black)
                            Text(L("ЦЕЛИ"), color = Theme.ink.copy(alpha = 0.48f), fontSize = 8.5.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                    Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text(L("СЕГОДНЯ"), color = ringColor, fontSize = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.1.sp)
                        Text(StepsMath.formatSteps(steps), color = Theme.ink, fontSize = 34.sp, fontWeight = FontWeight.Black)
                        Text(L("из ${StepsMath.formatSteps(goal)} шагов"), color = Theme.ink.copy(alpha = 0.56f), fontSize = 13.sp)
                    }
                }

                HorizontalDivider(color = Theme.ink.copy(alpha = 0.08f))

                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    StepStatTile(L("ДИСТАНЦИЯ"), "${StepsMath.formatKm(StepsTracker.todayDistanceKm)} ${L("км")}", Modifier.weight(1f))
                    StepStatTile(L("КАЛОРИИ"), "${StepsMath.formatSteps(StepsTracker.todayKcal)} ${L("ккал")}", Modifier.weight(1f))
                    StepStatTile(L("СЕРИЯ"), "$streak ${RuPlural.word(streak, "день", "дня", "дней")}", Modifier.weight(1f))
                }
            }

            // Chart card
            val maxValue = max(goal, points.maxOfOrNull { it.steps } ?: 0).coerceAtLeast(1).toFloat()
            val activeDays = points.filter { it.steps > 0 }
            val average = if (activeDays.isEmpty()) 0 else activeDays.sumOf { it.steps } / activeDays.size
            val best = points.maxOfOrNull { it.steps } ?: 0
            val hitDays = points.count { it.steps >= goal }
            val goalLineColor = Theme.ink.copy(alpha = 0.22f)

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(22.dp))
                    .background(Theme.surface)
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(L("АКТИВНОСТЬ"), color = Theme.ink.copy(alpha = 0.45f), fontSize = 10.5.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.0.sp)
                        val subtitle = if (selectedPoint != null) {
                            val km = StepsMath.formatKm(StepsMath.distanceKm(selectedPoint.steps, selectedPoint.distanceMeters))
                            "${formatStepDayLabel(selectedPoint.date)} · ${StepsMath.formatSteps(selectedPoint.steps)} · $km ${L("км")}"
                        } else {
                            L("Среднее: ${StepsMath.formatSteps(average)} шагов/день")
                        }
                        Text(subtitle, color = Theme.ink, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Row(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(Theme.ink.copy(alpha = 0.07f))
                            .padding(3.dp),
                        horizontalArrangement = Arrangement.spacedBy(3.dp)
                    ) {
                        listOf(7 to L("7 дн"), 30 to L("30 дн")).forEach { (days, label) ->
                            val active = rangeDays == days
                            Box(
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(if (active) Theme.accent else Color.Transparent)
                                    .clickable {
                                        haptics.selection()
                                        rangeDays = days
                                        selectedDayKey = null
                                    }
                                    .padding(horizontal = 10.dp, vertical = 5.dp)
                            ) {
                                Text(label, color = if (active) Color.White else Theme.ink.copy(alpha = 0.65f), fontSize = 11.5.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                    }
                }

                Box(Modifier.fillMaxWidth().height(148.dp)) {
                    Canvas(Modifier.fillMaxSize()) {
                        val goalY = size.height * (1f - (goal / maxValue).coerceIn(0f, 1f))
                        drawLine(
                            color = goalLineColor,
                            start = Offset(0f, goalY),
                            end = Offset(size.width, goalY),
                            strokeWidth = 1.dp.toPx(),
                            pathEffect = PathEffect.dashPathEffect(floatArrayOf(10f, 10f))
                        )
                    }
                    Row(
                        modifier = Modifier.fillMaxSize(),
                        horizontalArrangement = Arrangement.spacedBy(if (rangeDays == 7) 10.dp else 2.5.dp),
                        verticalAlignment = Alignment.Bottom
                    ) {
                        points.forEach { point ->
                            val ratio = (point.steps / maxValue).coerceIn(0f, 1f)
                            val frac = if (point.steps > 0) ratio.coerceAtLeast(0.04f) else 0.02f
                            val isSelected = selectedDayKey == point.dayKey
                            val barColor = when {
                                isSelected -> Theme.accent
                                point.steps >= goal -> Theme.success
                                point.isToday -> Theme.accent
                                else -> Theme.ink.copy(alpha = if (point.steps > 0) 0.24f else 0.08f)
                            }.let { c -> if (selectedDayKey != null && !isSelected) c.copy(alpha = c.alpha * 0.45f) else c }

                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .fillMaxHeight()
                                    .clickable {
                                        haptics.selection()
                                        selectedDayKey = if (isSelected) null else point.dayKey
                                    },
                                contentAlignment = Alignment.BottomCenter
                            ) {
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .fillMaxHeight(frac)
                                        .clip(RoundedCornerShape(if (rangeDays == 7) 7.dp else 3.dp))
                                        .background(barColor)
                                )
                            }
                        }
                    }
                }

                if (rangeDays == 7) {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        points.forEach { point ->
                            Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                                Text(
                                    text = shortStepWeekday(point.date),
                                    color = if (point.isToday) Theme.ink else Theme.ink.copy(alpha = 0.45f),
                                    fontSize = 10.5.sp,
                                    fontWeight = if (point.isToday) FontWeight.Bold else FontWeight.Medium
                                )
                            }
                        }
                    }
                } else if (points.isNotEmpty()) {
                    val indices = listOf(0, points.size / 3, (points.size * 2) / 3, points.lastIndex).distinct()
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        indices.forEach { idx ->
                            Text(
                                text = shortStepDate(points[idx].date),
                                color = if (idx == points.lastIndex) Theme.ink else Theme.ink.copy(alpha = 0.45f),
                                fontSize = 10.5.sp,
                                fontWeight = if (idx == points.lastIndex) FontWeight.Bold else FontWeight.Medium
                            )
                        }
                    }
                }

                HorizontalDivider(color = Theme.ink.copy(alpha = 0.08f))

                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    StepStatTile(L("СРЕДНЕЕ"), StepsMath.formatSteps(average), Modifier.weight(1f))
                    StepStatTile(L("РЕКОРД"), StepsMath.formatSteps(best), Modifier.weight(1f))
                    StepStatTile(L("В ЦЕЛИ"), "$hitDays/$rangeDays", Modifier.weight(1f))
                }
            }

            // Daily goal card
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(22.dp))
                    .background(Theme.surface)
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(L("ДНЕВНАЯ ЦЕЛЬ"), color = Theme.ink.copy(alpha = 0.45f), fontSize = 10.5.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.0.sp)
                        Text(L("${StepsMath.formatSteps(goal)} шагов"), color = Theme.ink, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold)
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        val canMinus = goal > StepsMath.MIN_GOAL
                        val canPlus = goal < StepsMath.MAX_GOAL
                        Box(
                            modifier = Modifier
                                .size(36.dp)
                                .clip(CircleShape)
                                .background(Theme.ink.copy(alpha = if (canMinus) 0.09f else 0.04f))
                                .then(if (canMinus) Modifier.pressable { haptics.light(); StepsTracker.setGoal(context, goal - 500) } else Modifier),
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(Icons.Filled.Remove, L("Уменьшить цель"), tint = Theme.ink.copy(alpha = if (canMinus) 1f else 0.35f), modifier = Modifier.size(16.dp))
                        }
                        Box(
                            modifier = Modifier
                                .size(36.dp)
                                .clip(CircleShape)
                                .background(Theme.ink.copy(alpha = if (canPlus) 0.09f else 0.04f))
                                .then(if (canPlus) Modifier.pressable { haptics.light(); StepsTracker.setGoal(context, goal + 500) } else Modifier),
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(Icons.Filled.Add, L("Увеличить цель"), tint = Theme.ink.copy(alpha = if (canPlus) 1f else 0.35f), modifier = Modifier.size(16.dp))
                        }
                    }
                }

                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    StepsMath.PRESET_GOALS.forEach { preset ->
                        val active = goal == preset
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .height(36.dp)
                                .clip(RoundedCornerShape(12.dp))
                                .background(if (active) Theme.accent else Theme.ink.copy(alpha = 0.07f))
                                .pressable {
                                    haptics.selection()
                                    StepsTracker.setGoal(context, preset)
                                },
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text = StepsMath.formatGoalShort(preset),
                                color = if (active) Color.White else Theme.ink.copy(alpha = 0.75f),
                                fontSize = 12.5.sp,
                                fontWeight = FontWeight.Bold
                            )
                        }
                    }
                }
            }

            // Evening reminder card
            val reminderEnabled = StepsReminders.enabled
            val reminderHour = StepsReminders.hour
            val reminderMinute = StepsReminders.minute
            val remaining = StepsReminderLogic.remainingSteps(steps, goal)
            val timeText = StepsReminderLogic.formatTime(reminderHour, reminderMinute)
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(22.dp))
                    .background(Theme.surface)
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(L("Вечернее напоминание"), color = Theme.ink, fontSize = 15.5.sp, fontWeight = FontWeight.Bold)
                        Text(L("Тихо напомнит, если цель не закрыта"), color = Theme.ink.copy(alpha = 0.55f), fontSize = 12.sp)
                    }
                    Switch(
                        checked = reminderEnabled,
                        onCheckedChange = { checked ->
                            if (!checked) {
                                StepsReminders.setEnabled(context, false)
                            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                                ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                            ) {
                                notificationPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
                            } else {
                                StepsReminders.setEnabled(context, true)
                            }
                        },
                        colors = SwitchDefaults.colors(
                            checkedThumbColor = Color.White,
                            checkedTrackColor = Theme.accent
                        )
                    )
                }

                if (reminderEnabled) {
                    HorizontalDivider(color = Theme.ink.copy(alpha = 0.08f))
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        StepsReminderLogic.PRESET_TIMES.forEach { (h, m) ->
                            val active = reminderHour == h && reminderMinute == m
                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .height(32.dp)
                                    .clip(RoundedCornerShape(10.dp))
                                    .background(if (active) Theme.accent else Theme.ink.copy(alpha = 0.07f))
                                    .pressable {
                                        haptics.selection()
                                        StepsReminders.setTime(context, h, m)
                                    },
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    text = StepsReminderLogic.formatTime(h, m),
                                    color = if (active) Color.White else Theme.ink.copy(alpha = 0.75f),
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Bold
                                )
                            }
                        }
                    }

                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Text(L("Время: $timeText"), color = Theme.ink.copy(alpha = 0.65f), fontSize = 13.sp, fontWeight = FontWeight.Medium, modifier = Modifier.weight(1f))
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Box(
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(Theme.ink.copy(alpha = 0.08f))
                                    .pressable { haptics.light(); StepsReminders.shiftMinutes(context, -30) }
                                    .padding(horizontal = 10.dp, vertical = 5.dp)
                            ) {
                                Text("−30 м", color = Theme.ink, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                            }
                            Box(
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(Theme.ink.copy(alpha = 0.08f))
                                    .pressable { haptics.light(); StepsReminders.shiftMinutes(context, 30) }
                                    .padding(horizontal = 10.dp, vertical = 5.dp)
                            ) {
                                Text("+30 м", color = Theme.ink, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                    }

                    if (remaining == 0) {
                        Text(
                            L("Цель на сегодня закрыта — вечером тишина"),
                            color = Theme.success,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold
                        )
                    } else {
                        Text(
                            L("Сегодня в $timeText: осталось ${StepsMath.formatSteps(remaining)} ${RuPlural.word(remaining, "шаг", "шага", "шагов")}"),
                            color = Theme.ink.copy(alpha = 0.58f),
                            fontSize = 12.sp
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun StepStatTile(title: String, value: String, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .background(Theme.ink.copy(alpha = 0.05f))
            .padding(horizontal = 10.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(2.dp)
    ) {
        Text(title, color = Theme.ink.copy(alpha = 0.45f), fontSize = 9.5.sp, fontWeight = FontWeight.Bold, maxLines = 1)
        Text(value, color = Theme.ink, fontSize = 14.sp, fontWeight = FontWeight.ExtraBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

private fun formatStepDayLabel(date: LocalDate): String {
    val today = LocalDate.now()
    if (date == today) return L("Сегодня")
    if (date == today.minusDays(1)) return L("Вчера")
    return shortStepDate(date)
}

private fun shortStepWeekday(date: LocalDate): String {
    val ru = listOf("", "Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс")
    val en = listOf("", "Mo", "Tu", "We", "Th", "Fr", "Sa", "Su")
    val list = if (L10n.isEnglish) en else ru
    return list.getOrElse(date.dayOfWeek.value) { "" }
}

private fun shortStepDate(date: LocalDate): String {
    val locale = if (L10n.isEnglish) Locale.ENGLISH else Locale.forLanguageTag("ru")
    return date.format(DateTimeFormatter.ofPattern("d MMM", locale))
}
