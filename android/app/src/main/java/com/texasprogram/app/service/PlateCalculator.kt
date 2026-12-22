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
        val safeBar = if (bar.isFinite()) maxOf(0.0, bar) else 0.0
        if (!target.isFinite()) {
            return Breakdown(target = safeBar, bar = safeBar, perSide = emptyList(), actual = safeBar, remainder = 0.0)
        }
        val requested = minOf(maxOf(0.0, target), 2000.0)
        if (requested <= safeBar) {
            return Breakdown(
                target = requested,
                bar = safeBar,
                perSide = emptyList(),
                actual = safeBar,
                remainder = requested - safeBar
            )
        }
        val plates = available.filter { it.isFinite() && it >= 0.05 }.sortedDescending()
        val perSideTarget = (requested - safeBar) / 2.0
        val chosen = solvePerSide(perSideTarget, plates)
        val actual = safeBar + chosen.sum() * 2.0
        return Breakdown(
            target = requested,
            bar = safeBar,
            perSide = chosen,
            actual = actual,
            remainder = requested - actual
        )
    }

    private fun solvePerSide(target: Double, plates: List<Double>): List<Double> {
        if (target < 0.001 || plates.isEmpty()) return emptyList()
        val scale = 20.0
        val capUnits = minOf(kotlin.math.round(target * scale + 0.001).toInt(), 20_000)
        val plateUnits = plates.map { maxOf(1, kotlin.math.round(it * scale).toInt()) }
        val maxPlates = 40

        if (capUnits <= 8_000) {
            val bestCount = IntArray(capUnits + 1) { Int.MAX_VALUE }
            val prevSum = IntArray(capUnits + 1) { -1 }
            val pickedIndex = IntArray(capUnits + 1) { -1 }
            bestCount[0] = 0

            for (pIdx in plateUnits.indices) {
                val u = plateUnits[pIdx]
                if (u > capUnits) continue
                for (s in u..capUnits) {
                    val prev = bestCount[s - u]
                    if (prev < maxPlates && prev + 1 < bestCount[s]) {
                        bestCount[s] = prev + 1
                        prevSum[s] = s - u
                        pickedIndex[s] = pIdx
                    }
                }
            }
            for (s in capUnits downTo 0) {
                if (bestCount[s] < Int.MAX_VALUE) {
                    val out = mutableListOf<Double>()
                    var cur = s
                    while (cur > 0 && pickedIndex[cur] >= 0) {
                        out.add(plates[pickedIndex[cur]])
                        cur = prevSum[cur]
                    }
                    return out.sortedDescending()
                }
            }
        }

        var remaining = target
        val chosen = mutableListOf<Double>()
        for (plate in plates) {
            while (remaining + 0.001 >= plate && chosen.size < maxPlates) {
                chosen.add(plate)
                remaining -= plate
            }
        }
        return chosen
    }

    fun warmupSteps(target: Double, bar: Double, available: List<Double>): List<WarmupStep> {
        if (!target.isFinite() || !bar.isFinite()) return emptyList()
        val safeBar = maxOf(0.0, bar)
        if (target <= safeBar + 10.0) return emptyList()
        val raw = buildList {
            if (safeBar > 0) add("Пустой гриф" to safeBar)
            add("50%" to maxOf(safeBar, kotlin.math.floor((target * 0.5) / 2.5 + 0.5) * 2.5))
            add("70%" to maxOf(safeBar, kotlin.math.floor((target * 0.7) / 2.5 + 0.5) * 2.5))
            add("85%" to maxOf(safeBar, kotlin.math.floor((target * 0.85) / 2.5 + 0.5) * 2.5))
            add("Рабочий" to target)
        }
        val result = mutableListOf<WarmupStep>()
        raw.forEachIndexed { idx, (label, w) ->
            val b = calculate(w, safeBar, available)
            val existingIdx = result.indexOfFirst { kotlin.math.abs(it.weight - b.actual) < 0.01 }
            if (existingIdx >= 0) {
                if (label == "Рабочий") {
                    val existing = result[existingIdx]
                    result[existingIdx] = existing.copy(label = label, weight = b.actual, perSide = b.perSide)
                }
                return@forEachIndexed
            }
            result.add(WarmupStep(idx, label, b.actual, b.perSide))
        }
        return result
    }

    fun formatPerSide(plates: List<Double>, bar: Double = 20.0): String {
        if (plates.isEmpty()) return L(if (bar > 0.0) "Только гриф" else "Без блинов")
        return plates.joinToString(" + ") { formatWeight(it) } + " " + L("кг")
    }

    fun isBarbellExercise(name: String, custom: List<com.texasprogram.app.model.LibraryExercise> = emptyList()): Boolean {
        com.texasprogram.app.model.ExerciseLibrary.find(name, custom)?.let { entry ->
            when (entry.equipment.lowercase()) {
                "barbell", "ez", "smith" -> return true
                "dumbbell", "cable", "machine", "body", "kettlebell", "band" -> return false
            }
        }
        val norm = com.texasprogram.app.model.ExerciseLibrary.normalized(name)
        val excluded = listOf("гантел", "блок", "кроссовер", "тренажер", "гир", "отжимани", "подтягиван", "планк", "махи", "dumbbell", "cable", "machine")
        if (excluded.any { norm.contains(it) }) return false
        val included = listOf("штанг", "гриф", "жим лежа", "присед", "становая", "румынск", "армейск", "французск", "смит", "barbell", "squat", "deadlift", "bench press")
        return included.any { norm.contains(it) }
    }

    fun compactPerSideHint(
        weight: Double,
        exerciseName: String,
        bar: Double = 20.0,
        available: List<Double> = standardPlates,
        custom: List<com.texasprogram.app.model.LibraryExercise> = emptyList()
    ): String? {
        if (!isBarbellExercise(exerciseName, custom) || !weight.isFinite() || weight <= 0.0) return null
        val b = calculate(target = weight, bar = bar, available = available)
        if (weight + 0.001 < b.bar) return null
        if (b.perSide.isEmpty()) return if (b.bar > 0.0) L("гриф") else null
        val core = if (b.perSide.size <= 4) {
            b.perSide.joinToString(" + ") { formatWeight(it) }
        } else {
            val groups = mutableListOf<Pair<Double, Int>>()
            for (p in b.perSide) {
                val last = groups.lastOrNull()
                if (last != null && kotlin.math.abs(last.first - p) < 0.001) {
                    groups[groups.lastIndex] = last.first to (last.second + 1)
                } else {
                    groups.add(p to 1)
                }
            }
            groups.joinToString(" + ") { (plate, count) ->
                val label = formatWeight(plate)
                if (count > 1) "$label×$count" else label
            }
        }
        return if (kotlin.math.abs(b.remainder) >= 0.05) "≈$core" else core
    }
}
