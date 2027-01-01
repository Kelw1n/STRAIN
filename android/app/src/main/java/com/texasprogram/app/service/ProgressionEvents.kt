package com.texasprogram.app.service

import com.texasprogram.app.model.AchievementProgress
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/// Сколько опыта принесла тренировка. Показываем, когда экран тренировки уже
/// закрылся: поверх него праздновать нечего — его сейчас уберут.
object ProgressionEvents {
    data class Gain(val before: Int, val after: Int, val id: Long = System.nanoTime(),
                    val earned: List<AchievementProgress> = emptyList())

    var pending by mutableStateOf<Gain?>(null)

    fun celebrate(before: Int, after: Int, earned: List<AchievementProgress> = emptyList()) {
        if (after > before || earned.isNotEmpty()) pending = Gain(before, maxOf(before, after), earned = earned)
    }
}
