package com.texasprogram.app.service

import android.content.Context
import com.texasprogram.app.model.formatWeight
import kotlin.math.round

/// Калькулятор блинов на штангу: распределяет целевой вес по сторонам грифа
/// и подбирает разминочные шаги под доступные в зале блины.
object PlateCalculator {
    val standardPlates = listOf(25.0, 20.0, 15.0, 10.0, 5.0, 2.5, 1.25)

    val barOptions = listOf(
        20.0 to "20 кг · Олимпийский",
        15.0 to "15 кг · Короткий",
        10.0 to "10 кг · EZ / лёгкий",
        0.0 to "0 кг · Без грифа"
    )

    private const val PREFS = "plate_calc"
    private const val KEY_BAR = "bar_weight"
    private const val KEY_PLATES = "enabled_plates"

    data class Breakdown(
        val target: Double,
        val bar: Double,
        val perSide: List<Double>,
        val actual: Double,
        val remainder: Double
    )

    data class WarmupStep(
        val id: Int,
        val label: String,
        val weight: Double,
        val perSide: List<Double>
    )

    fun savedBarWeight(context: Context): Double {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        return if (!prefs.contains(KEY_BAR)) 20.0 else prefs.getFloat(KEY_BAR, 20f).toDouble()
    }

    fun saveBarWeight(context: Context, weight: Double) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putFloat(KEY_BAR, weight.toFloat()).apply()
    }

    fun savedEnabledPlates(context: Context): Set<Double> {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val raw = prefs.getStringSet(KEY_PLATES, null)?.mapNotNull { it.toDoubleOrNull() }?.toSet()
        return raw?.takeIf { it.isNotEmpty() } ?: standardPlates.toSet()
    }

    fun saveEnabledPlates(context: Context, plates: Set<Double>) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putStringSet(KEY_PLATES, plates.map { it.toString() }.toSet()).apply()
    }

    fun calculate(target: Double, bar: Double, available: List<Double> = standardPlates): Breakdown {
        val plates = available.filter { it > 0 }.sortedDescending()
        val safeBar = maxOf(0.0, bar)
        val safeTarget = maxOf(safeBar, target)
        var remaining = (safeTarget - safeBar) / 2.0
        val chosen = mutableListOf<Double>()
        for (plate in plates) {
            while (remaining + 0.001 >= plate) {
                chosen.add(plate)
                remaining -= plate
            }
        }
        val actual = safeBar + chosen.sum() * 2.0
        return Breakdown(
            target = safeTarget,
            bar = safeBar,
            perSide = chosen,
            actual = actual,
            remainder = safeTarget - actual
        )
    }

    fun warmupSteps(target: Double, bar: Double, available: List<Double>): List<WarmupStep> {
        if (target <= bar + 10.0) return emptyList()
        val raw = buildList {
            if (bar > 0) add("Пустой гриф" to bar)
            add("50%" to maxOf(bar, round((target * 0.5) / 2.5) * 2.5))
            add("70%" to maxOf(bar, round((target * 0.7) / 2.5) * 2.5))
            add("85%" to maxOf(bar, round((target * 0.85) / 2.5) * 2.5))
            add("Рабочий" to target)
        }
        val seen = mutableListOf<Double>()
        val result = mutableListOf<WarmupStep>()
        raw.forEachIndexed { idx, (label, w) ->
            val b = calculate(w, bar, available)
            if (seen.none { kotlin.math.abs(it - b.actual) < 0.01 }) {
                seen.add(b.actual)
                result.add(WarmupStep(idx, label, b.actual, b.perSide))
            }
        }
        return result
    }

    fun formatPerSide(plates: List<Double>): String {
        if (plates.isEmpty()) return L("Только гриф")
        return plates.joinToString(" + ") { formatWeight(it) } + " " + L("кг")
    }
}
