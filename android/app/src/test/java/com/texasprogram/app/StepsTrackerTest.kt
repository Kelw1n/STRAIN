package com.texasprogram.app

import com.texasprogram.app.service.StepsDayRecord
import com.texasprogram.app.service.StepsMath
import com.texasprogram.app.service.StepsSensorAnchor
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.LocalDate

class StepsTrackerTest {

    @Test
    fun initialReadingAnchorsWithoutFabricatingSteps() {
        val (steps, anchor) = StepsMath.processSensorReading(
            totalSinceBoot = 15_000f,
            todayKey = "2026-12-19",
            existingTodaySteps = 0,
            anchor = StepsSensorAnchor()
        )
        assertEquals(0, steps)
        assertEquals("2026-12-19", anchor.dayKey)
        assertEquals(15_000f, anchor.anchorRaw, 0.01f)
        assertEquals(15_000f, anchor.lastRaw, 0.01f)
        assertEquals(0, anchor.baseSteps)
    }

    @Test
    fun subsequentIncrementsAccumulateAccurately() {
        val (_, anchor0) = StepsMath.processSensorReading(10_000f, "2026-12-19", 500, StepsSensorAnchor())
        val (steps1, anchor1) = StepsMath.processSensorReading(10_420f, "2026-12-19", 500, anchor0)
        assertEquals(920, steps1)
        assertEquals(10_420f, anchor1.lastRaw, 0.01f)

        val (steps2, anchor2) = StepsMath.processSensorReading(11_250f, "2026-12-19", steps1, anchor1)
        assertEquals(1_750, steps2)
        assertEquals(11_250f, anchor2.lastRaw, 0.01f)
    }

    @Test
    fun sameDayRebootPreservesPreRebootSteps() {
        val anchorBefore = StepsSensorAnchor(
            dayKey = "2026-12-19",
            anchorRaw = 10_000f,
            lastRaw = 13_200f,
            baseSteps = 1_000
        )
        val (stepsAfterReboot, anchorAfter) = StepsMath.processSensorReading(
            totalSinceBoot = 180f,
            todayKey = "2026-12-19",
            existingTodaySteps = 4_200,
            anchor = anchorBefore
        )
        assertEquals(4_380, stepsAfterReboot)
        assertEquals(0f, anchorAfter.anchorRaw, 0.01f)
        assertEquals(180f, anchorAfter.lastRaw, 0.01f)
        assertEquals(4_200, anchorAfter.baseSteps)

        val (stepsLater, _) = StepsMath.processSensorReading(
            totalSinceBoot = 620f,
            todayKey = "2026-12-19",
            existingTodaySteps = stepsAfterReboot,
            anchor = anchorAfter
        )
        assertEquals(4_820, stepsLater)
    }

    @Test
    fun dayRolloverResetsAnchorForNewDay() {
        val yesterdayAnchor = StepsSensorAnchor(
            dayKey = "2026-12-18",
            anchorRaw = 10_000f,
            lastRaw = 18_000f,
            baseSteps = 0
        )
        val (steps, newAnchor) = StepsMath.processSensorReading(
            totalSinceBoot = 18_250f,
            todayKey = "2026-12-19",
            existingTodaySteps = 0,
            anchor = yesterdayAnchor
        )
        assertEquals(0, steps)
        assertEquals("2026-12-19", newAnchor.dayKey)
        assertEquals(18_250f, newAnchor.anchorRaw, 0.01f)
    }

    @Test
    fun streakCountsConsecutiveGoalDaysFromTodayOrYesterday() {
        val today = LocalDate.of(2026, 12, 19)
        val history = mapOf(
            "2026-12-19" to StepsDayRecord("2026-12-19", 3_000),
            "2026-12-18" to StepsDayRecord("2026-12-18", 10_500),
            "2026-12-17" to StepsDayRecord("2026-12-17", 11_000),
            "2026-12-16" to StepsDayRecord("2026-12-16", 9_999),
            "2026-12-15" to StepsDayRecord("2026-12-15", 12_000)
        )
        assertEquals(2, StepsMath.streakDays(history, goal = 10_000, today = today))

        val withTodayHit = history + ("2026-12-19" to StepsDayRecord("2026-12-19", 10_000))
        assertEquals(3, StepsMath.streakDays(withTodayHit, goal = 10_000, today = today))
    }

    @Test
    fun formattingDistanceCaloriesAndSeries() {
        val today = LocalDate.of(2026, 12, 19)
        val history = mapOf(
            "2026-12-19" to StepsDayRecord("2026-12-19", 10_420),
            "2026-12-13" to StepsDayRecord("2026-12-13", 8_100, distanceMeters = 6_400.0)
        )

        assertEquals("10 420", StepsMath.formatSteps(10_420))
        assertEquals(7.7108, StepsMath.distanceKm(10_420, 0.0), 0.001)
        assertEquals(6.4, StepsMath.distanceKm(8_100, 6_400.0), 0.001)
        assertEquals(417, StepsMath.estimatedKcal(10_420))

        val s7 = StepsMath.series(history, days = 7, today = today)
        assertEquals(7, s7.size)
        assertEquals("2026-12-13", s7.first().dayKey)
        assertEquals(8_100, s7.first().steps)
        assertEquals("2026-12-19", s7.last().dayKey)
        assertEquals(true, s7.last().isToday)
        assertEquals(10_420, s7.last().steps)

        val s30 = StepsMath.series(history, days = 30, today = today)
        assertEquals(30, s30.size)
        assertEquals("2026-11-20", s30.first().dayKey)
    }
}
