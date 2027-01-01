package com.texasprogram.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowForward
import androidx.compose.material.icons.filled.Bedtime
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.FastForward
import androidx.compose.material.icons.filled.Flight
import androidx.compose.material.icons.filled.MedicalServices
import androidx.compose.material.icons.filled.PauseCircle
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.ScheduleMode
import com.texasprogram.app.model.SkipReason
import com.texasprogram.app.service.L
import com.texasprogram.app.service.ScheduledWorkout

/// Диалог управления пропуском, паузой (отпуск / болезнь) и разгрузочной неделей (−20%).
@Composable
fun WorkoutRecoveryDialog(
    profile: ProgramProfile,
    workout: ScheduledWorkout,
    onUpdateProfile: (ProgramProfile) -> Unit,
    onOpenPlan: () -> Unit,
    onDismiss: () -> Unit
) {
    var reason by remember { mutableStateOf(SkipReason.ILLNESS) }
    var holdWeights by remember { mutableStateOf(true) }
    val deloadActive = profile.deloadWeek == workout.week

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 24.dp)
                .clip(RoundedCornerShape(26.dp))
                .background(Theme.canvas)
                .verticalScroll(rememberScrollState())
                .padding(18.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("Изменить расписание", color = Theme.textPrimary, fontSize = 19.sp, fontWeight = FontWeight.Black)
                    Text(workout.fullTitle, color = Theme.accent, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                }
                IconButton(onClick = onDismiss) {
                    Icon(Icons.Filled.Close, contentDescription = "Закрыть", tint = Theme.textSecondary)
                }
            }

            RecoveryActionTile(
                icon = Icons.Filled.FastForward,
                title = "Пропустить тренировку",
                subtitle = com.texasprogram.app.service.RuDate.dayMonth(workout.date) + " · " +
                    L("Без паузы и задержки весов. Вернуть можно в плане.")
            ) {
                onUpdateProfile(profile.markSkipped(workout.week, workout.day.number, false))
                onDismiss()
            }
            SecondaryButton("Выбрать другой день в плане") {
                onDismiss()
                onOpenPlan()
            }
            if (workout.date == java.time.LocalDate.now()) {
                RecoveryActionTile(
                    icon = Icons.Filled.ArrowForward,
                    title = "Перенести тренировку",
                    subtitle = "В следующий раз в зале сделаешь именно эту тренировку, ничего из плана не пропадёт."
                ) {
                    onUpdateProfile(profile.deferTodayWorkout())
                    onDismiss()
                }
            }
            Text("ПРИЧИНА ПРОПУСКА ИЛИ ПАУЗЫ", color = Theme.textTertiary, fontSize = 11.sp, fontWeight = FontWeight.Bold)
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                SkipReason.entries.forEach { item ->
                    val selected = reason == item
                    Column(
                        Modifier
                            .weight(1f)
                            .heightIn(min = 66.dp)
                            .clip(RoundedCornerShape(16.dp))
                            .background(if (selected) Theme.accent else Theme.tone(0xFF1A1A1D))
                            .clickable {
                                reason = item
                                holdWeights = (item == SkipReason.ILLNESS)
                            }
                            .padding(horizontal = 6.dp, vertical = 10.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.Center
                    ) {
                        Icon(
                            imageVector = when (item) {
                                SkipReason.ILLNESS -> Icons.Filled.MedicalServices
                                SkipReason.VACATION -> Icons.Filled.Flight
                                SkipReason.BUSY -> Icons.Filled.Bedtime
                            },
                            contentDescription = null,
                            tint = if (selected) Theme.canvas else Theme.textPrimary,
                            modifier = Modifier.size(19.dp)
                        )
                        Text(
                            L(item.title),
                            color = if (selected) Theme.canvas else Theme.textPrimary,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            textAlign = TextAlign.Center
                        )
                    }
                }
            }

            Text("ПРОПУСК И ПАУЗА", color = Theme.textTertiary, fontSize = 11.sp, fontWeight = FontWeight.Bold)

            Column(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(18.dp))
                    .background(Theme.tone(0xFF161618))
                    .padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("Не повышать веса на следующей неделе", color = Theme.textPrimary, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                        Text("Поможет спокойно втянуться после перерыва", color = Theme.textSecondary, fontSize = 11.sp)
                    }
                    Switch(
                        checked = holdWeights,
                        onCheckedChange = { holdWeights = it },
                        colors = SwitchDefaults.colors(checkedTrackColor = Theme.accent)
                    )
                }
                RecoveryActionTile(
                    icon = Icons.Filled.FastForward,
                    title = "Пропустить с указанной причиной",
                    subtitle = "В следующий тренировочный день будет уже следующая по плану тренировка."
                ) {
                    onUpdateProfile(profile.markSkipped(workout.week, workout.day.number, holdWeights, reason))
                    onDismiss()
                }
            }

            RecoveryActionTile(
                icon = Icons.Filled.PauseCircle,
                title = "Поставить программу на паузу",
                subtitle = "Заморозит серию недель и отключит напоминания, пока ты не нажмёшь «Я вернулся в строй»."
            ) {
                onUpdateProfile(profile.startPause(reason))
                onDismiss()
            }

            Column(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(18.dp))
                    .background(Theme.tone(0xFF161618))
                    .padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("Неделя разгрузки (−20% весов)", color = Theme.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                        Text(
                            "Снижает рабочие веса текущей недели на 20%, чтобы восстановиться без потери техники и серии.",
                            color = Theme.textSecondary,
                            fontSize = 12.sp
                        )
                    }
                    Switch(
                        checked = deloadActive,
                        onCheckedChange = { enabled ->
                            onUpdateProfile(profile.withDeloadWeek(if (enabled) workout.week else null))
                        },
                        colors = SwitchDefaults.colors(checkedTrackColor = Theme.accent)
                    )
                }
            }
        }
    }
}

@Composable
private fun RecoveryActionTile(
    icon: ImageVector,
    title: String,
    subtitle: String,
    onClick: () -> Unit
) {
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(Theme.tone(0xFF1F1F23))
            .pressable(onClick = onClick)
            .padding(14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Icon(icon, contentDescription = null, tint = Theme.accent, modifier = Modifier.size(24.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, color = Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Bold)
            Text(subtitle, color = Theme.textSecondary, fontSize = 12.sp)
        }
    }
}
