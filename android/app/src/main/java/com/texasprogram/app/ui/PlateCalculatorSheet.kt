package com.texasprogram.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.texasprogram.app.model.formatWeight
import com.texasprogram.app.service.L
import com.texasprogram.app.service.PlateCalculator
import kotlin.math.abs
import kotlin.math.round

/// Визуальный калькулятор блинов на одну сторону грифа и разминочных шагов.
@Composable
fun PlateCalculatorDialog(
    initialWeight: Double,
    exerciseName: String? = null,
    onApplyWeight: ((Double) -> Unit)? = null,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val haptic = LocalHapticFeedback.current
    val safeInitial = maxOf(0.0, initialWeight)

    var targetWeight by remember { mutableDoubleStateOf(safeInitial) }
    var weightText by remember { mutableStateOf(formatWeight(safeInitial)) }
    var barWeight by remember { mutableDoubleStateOf(PlateCalculator.savedBarWeight(context)) }
    var enabledPlates by remember { mutableStateOf(PlateCalculator.savedEnabledPlates(context)) }

    val available = remember(enabledPlates) { PlateCalculator.standardPlates.filter { it in enabledPlates } }
    val parsedWeight = remember(weightText) {
        weightText.replace(',', '.').toDoubleOrNull()?.takeIf { it.isFinite() && it in 0.0..1000.0 }
    }
    val breakdown = remember(targetWeight, barWeight, available) {
        PlateCalculator.calculate(targetWeight, barWeight, available)
    }
    val warmups = remember(targetWeight, barWeight, available) {
        PlateCalculator.warmupSteps(targetWeight, barWeight, available)
    }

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
                    Text("Калькулятор блинов", color = Theme.textPrimary, fontSize = 19.sp, fontWeight = FontWeight.Black)
                    if (!exerciseName.isNullOrBlank()) {
                        Text(exerciseName, color = Theme.accent, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                    }
                }
                IconButton(onClick = onDismiss) {
                    Icon(Icons.Filled.Close, contentDescription = "Закрыть", tint = Theme.textSecondary)
                }
            }

            // Ввод веса + шаги +-2.5
            Row(
                Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                StepPill("−2,5", highlight = false) {
                    haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                    val next = maxOf(barWeight, minOf(1000.0, round((targetWeight - 2.5) * 4.0) / 4.0))
                    targetWeight = next
                    weightText = formatWeight(next)
                }
                OutlinedTextField(
                    value = weightText,
                    onValueChange = { raw ->
                        var dotSeen = false
                        val cleaned = buildString {
                            for (ch in raw) {
                                if (ch.isDigit()) append(ch)
                                else if ((ch == ',' || ch == '.') && !dotSeen) {
                                    dotSeen = true
                                    append(ch)
                                }
                                if (length >= 6) break
                            }
                        }
                        weightText = cleaned
                        cleaned.replace(',', '.').toDoubleOrNull()?.takeIf { it.isFinite() && it in 0.0..1000.0 }?.let {
                            targetWeight = it
                        }
                    },
                    singleLine = true,
                    textStyle = TextStyle(fontFamily = Theme.fontFamily,
                        color = Theme.textPrimary,
                        fontSize = 24.sp,
                        fontWeight = FontWeight.Black,
                        textAlign = TextAlign.Center
                    ),
                    suffix = { Text(L("кг"), color = Theme.textSecondary, fontSize = 13.sp, fontWeight = FontWeight.Bold) },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedBorderColor = Theme.accent,
                        unfocusedBorderColor = Theme.hairline
                    ),
                    modifier = Modifier.weight(1f)
                )
                StepPill("+2,5", highlight = true) {
                    haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                    val next = maxOf(barWeight, minOf(1000.0, round((targetWeight + 2.5) * 4.0) / 4.0))
                    targetWeight = next
                    weightText = formatWeight(next)
                }
            }

            // Визуальная схема грифа
            Column(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(20.dp))
                    .background(Theme.tone(0xFF161618))
                    .padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text("На каждую сторону:", color = Theme.textSecondary, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                    Spacer(Modifier.weight(1f))
                    Text(PlateCalculator.formatPerSide(breakdown.perSide, barWeight), color = Theme.accent, fontSize = 14.sp, fontWeight = FontWeight.Black)
                }
                BarbellDiagram(breakdown.perSide, barWeight)
                if (abs(breakdown.remainder) > 0.05) {
                    Text(
                        L("Ближайший возможный вес:") + " ${formatWeight(breakdown.actual)} " + L("кг"),
                        color = Theme.warning,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                } else {
                    Text(
                        L("Итого на штанге:") + " ${formatWeight(breakdown.actual)} " + L("кг"),
                        color = Theme.textSecondary,
                        fontSize = 12.sp
                    )
                }
            }

            // Настройка грифа и блинов
            Column(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(20.dp))
                    .background(Theme.tone(0xFF161618))
                    .padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Text("Гриф", color = Theme.textSecondary, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                Row(
                    Modifier.horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    PlateCalculator.barOptions.forEach { (w, title) ->
                        val active = abs(barWeight - w) < 0.01
                        Box(
                            Modifier
                                .clip(CircleShape)
                                .background(if (active) Theme.accent else Theme.surfaceSoft)
                                .clickable {
                                    barWeight = w
                                    PlateCalculator.saveBarWeight(context, w)
                                }
                                .padding(horizontal = 12.dp, vertical = 7.dp)
                        ) {
                            Text(L(title), color = if (active) Theme.canvas else Theme.textPrimary, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                }
                Text("Доступные блины в зале", color = Theme.textSecondary, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    PlateCalculator.standardPlates.forEach { plate ->
                        val active = plate in enabledPlates
                        Box(
                            Modifier
                                .weight(1f)
                                .height(34.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .background(if (active) plateTileColor(plate) else Theme.surfaceSoft)
                                .clickable {
                                    val next = enabledPlates.toMutableSet()
                                    if (active && next.size > 1) next.remove(plate) else next.add(plate)
                                    enabledPlates = next
                                    PlateCalculator.saveEnabledPlates(context, next)
                                },
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                formatWeight(plate),
                                color = if (active && plate in 5.0..9.9) Color.Black else if (active) Color.White else Theme.textSecondary,
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Black
                            )
                        }
                    }
                }
            }

            if (warmups.isNotEmpty()) {
                Column(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(20.dp))
                        .background(Theme.tone(0xFF161618))
                        .padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Text("Разминка по блинам", color = Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Bold)
                    warmups.forEach { step ->
                        Row(Modifier.fillMaxWidth().padding(vertical = 3.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(L(step.label), color = Theme.textSecondary, fontSize = 12.sp, modifier = Modifier.width(84.dp))
                            Text("${formatWeight(step.weight)} " + L("кг"), color = Theme.textPrimary, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                            Spacer(Modifier.weight(1f))
                            Text(PlateCalculator.formatPerSide(step.perSide, barWeight), color = Theme.accent, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
            }

            if (onApplyWeight != null) {
                val canApply = parsedWeight != null
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(48.dp)
                        .clip(CircleShape)
                        .background(if (canApply) Theme.accent else Theme.accent.copy(alpha = 0.35f))
                        .pressable(enabled = canApply) {
                            haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                            onApplyWeight(breakdown.actual)
                            onDismiss()
                        },
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        L("Поставить вес") + " · ${formatWeight(breakdown.actual)} " + L("кг"),
                        color = Theme.canvas,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Black
                    )
                }
            }
        }
    }
}

@Composable
private fun StepPill(label: String, highlight: Boolean, onClick: () -> Unit) {
    Box(
        Modifier
            .width(60.dp)
            .height(54.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(Theme.surfaceSoft)
            .pressable(onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        Text(label, color = if (highlight) Theme.accent else Theme.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Bold)
    }
}

@Composable
private fun BarbellDiagram(perSide: List<Double>, barWeight: Double) {
    Box(
        Modifier
            .fillMaxWidth()
            .height(104.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(Theme.tone(0xFF1F1F23)),
        contentAlignment = Alignment.CenterStart
    ) {
        if (barWeight > 0) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.width(42.dp).height(10.dp).background(Theme.ink.copy(alpha = 0.3f)))
                Box(Modifier.width(10.dp).height(26.dp).clip(RoundedCornerShape(2.dp)).background(Theme.ink.copy(alpha = 0.55f)))
                Box(Modifier.weight(1f).height(14.dp).background(Theme.ink.copy(alpha = 0.32f)))
            }
        }
        Row(
            Modifier
                .fillMaxWidth()
                .horizontalScroll(rememberScrollState())
                .padding(horizontal = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            if (barWeight > 0) Spacer(Modifier.width(48.dp))
            if (perSide.isEmpty()) {
                Text(L(if (barWeight > 0) "Только гриф" else "Без блинов"), color = Theme.textSecondary, fontSize = 13.sp, fontWeight = FontWeight.Bold)
            } else {
                perSide.forEach { plate ->
                    val h = when (plate) {
                        25.0 -> 80.dp
                        20.0 -> 74.dp
                        15.0 -> 64.dp
                        10.0 -> 54.dp
                        5.0 -> 44.dp
                        2.5 -> 36.dp
                        else -> 30.dp
                    }
                    val w = if (plate >= 15.0) 22.dp else 18.dp
                    Box(
                        Modifier
                            .width(w)
                            .height(h)
                            .clip(RoundedCornerShape(5.dp))
                            .background(plateTileColor(plate)),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            formatWeight(plate),
                            color = if (plate in 5.0..9.9) Color.Black else Color.White,
                            fontSize = 8.sp,
                            fontWeight = FontWeight.Black,
                            maxLines = 1
                        )
                    }
                }
            }
        }
    }
}

private fun plateTileColor(weight: Double): Color = when (weight) {
    25.0 -> Color(0xFFDB3D3D)
    20.0 -> Color(0xFF387AE6)
    15.0 -> Color(0xFFEBAE29)
    10.0 -> Color(0xFF38AD66)
    5.0 -> Color(0xFFD1D6E0)
    2.5 -> Color(0xFF8F94A3)
    else -> Color(0xFF73788A)
}
