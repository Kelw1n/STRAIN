package com.texasprogram.app.model

import java.time.LocalDate

object Season {
    fun start(day: LocalDate): LocalDate {
        val origin = LocalDate.of(2026, 1, 1)
        return origin.plusDays(Math.floorDiv(day.toEpochDay() - origin.toEpochDay(), 30L) * 30)
    }
    fun points(days: Set<Int>, improved: Boolean, goal: Boolean): Int =
        days.filter { it in 0..29 }.groupBy { it / 7 }.values.sumOf { minOf(3, it.size) * 10 } +
            (if (improved) 10 else 0) + (if (goal) 10 else 0)

    fun parse(text: String, season: String): Pair<String, Int>? {
        val parts = text.trim().split('|')
        if (parts.size != 4 || parts[0] != "STRAIN32" || parts[1] != season) return null
        val score = parts[2].toIntOrNull() ?: return null
        val name = parts[3].trim()
        if (name.length !in 1..40 || name.any { it.isISOControl() } || score !in 0..160 || score % 10 != 0) return null
        return name to score
    }
}
