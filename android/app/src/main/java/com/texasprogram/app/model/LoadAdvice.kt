package com.texasprogram.app.model

import kotlinx.serialization.Serializable
import kotlin.math.round

@Serializable
data class LoadAdvice(val base: Double, val proposed: Double, val easing: Boolean, val accepted: Boolean = false) {
    data class Sample(val day: Long, val sets: List<SetEntry>, val effort: Int?)

    companion object {
        fun recommend(history: List<Sample>, count: Int, target: Int, step: Double, today: Long): LoadAdvice? {
            if (count < 1 || target < 1 || !step.isFinite() || step <= 0) return null
            val recent = history.filter { it.day <= today }.sortedBy { it.day }.takeLast(3)
            if (recent.distinctBy { it.day }.size != 3 || recent.last().day < today - 21) return null
            val base = recent.first().sets.firstOrNull()?.weight ?: return null
            if (!base.isFinite() || base <= 0 || recent.any { sample ->
                    sample.sets.size != count || sample.sets.any { it.weight != base || it.reps < target } ||
                        (sample.effort != null && sample.effort !in 1..8)
                }) return null
            val next = round((base + step) * 100) / 100
            if (next <= base || next > 1000) return null
            val scores = recent.mapNotNull { it.effort }
            val easing = scores.size == 3 && scores.first() > scores.last() && scores.zipWithNext().all { it.first >= it.second }
            return LoadAdvice(base, next, easing)
        }
    }
}

// Один целевой вес для карточки дня и ещё не заполненных подходов.
fun ProgramProfile.plannedLoad(ex: ExercisePrescription, week: Int, day: Int): Double? =
    (ex.load as? LoadPrescription.Kilograms)?.value ?: accessoryHint(ex, week, day)?.weight
