package com.texasprogram.app.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.service.RestTimer
import com.texasprogram.app.service.L10n

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.runtime.getValue
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp

@Composable
fun RebrnRestTimerCard(
    timer: RestTimer,
    modifier: Modifier = Modifier,
    visible: Boolean = timer.isRunning,
    bottomInset: Dp = 0.dp
) {
    val haptics = rememberHapticEngine()
    AnimatedVisibility(
        visible = visible,
        enter = slideInVertically(Motion.sheet()) { it } + fadeIn(),
        exit = slideOutVertically(Motion.sheet()) { it } + fadeOut(),
        modifier = modifier
    ) {
        Column(Modifier.fillMaxWidth().background(Theme.tone(0xFF121212)).padding(bottom = bottomInset)) {
            RemainingLine(timer)
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                AdjustRest(-15, timer)
                Column(Modifier.width(68.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("Отдых", color = Theme.ink.copy(alpha = 0.6f), fontSize = 12.sp, fontWeight = FontWeight.Bold)
                    RollingText(
                        timer.remainingText,
                        TextStyle(fontFamily = Theme.fontFamily, color = Theme.accent, fontSize = 22.sp, fontWeight = FontWeight.Black, fontFeatureSettings = "tnum"),
                        countsDown = true
                    )
                }
                AdjustRest(15, timer)
                Spacer(Modifier.weight(1f))
                Box(
                    Modifier.height(44.dp).pressable {
                        haptics.medium()
                        timer.stop()
                    }.background(Theme.accent, RoundedCornerShape(12.dp)).padding(horizontal = 12.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text("Пропустить", color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                }
            }
        }
    }
}

@Composable
private fun RemainingLine(timer: RestTimer) {
    val fraction by animateFloatAsState(1f - timer.progress, Motion.snappy(), label = "restFraction")
    Box(Modifier.fillMaxWidth(fraction).height(2.dp).background(Theme.accent))
}

@Composable
private fun AdjustRest(delta: Int, timer: RestTimer) {
    val haptics = rememberHapticEngine()
    val label = if (L10n.isEnglish) {
        if (delta < 0) "Minus 15 seconds" else "Plus 15 seconds"
    } else if (delta < 0) "Минус 15 секунд" else "Плюс 15 секунд"
    Box(
        Modifier.size(48.dp).semantics { contentDescription = label }.pressable {
            haptics.selection()
            timer.add(delta.toLong())
        }.background(Theme.tone(0xFF242424), CircleShape),
        contentAlignment = Alignment.Center
    ) {
        Text(if (delta < 0) "−15" else "+15", color = Theme.ink, fontSize = 15.sp, fontWeight = FontWeight.Bold)
    }
}
