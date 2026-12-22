package com.texasprogram.app

import com.texasprogram.app.model.BodyRegion
import com.texasprogram.app.model.HomeTelemetrySlot
import com.texasprogram.app.model.MuscleRecoveryEngine
import com.texasprogram.app.model.ProgramInput
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.service.PlateCalculator
import com.texasprogram.app.service.StepsReminderLogic
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.LocalDateTime

class StepsAndFeaturesTest {

    @Test
    fun bodyMapExerciseReadinessAndFreshTemplate() {
        val today = LocalDate.of(2026, 12, 22)
        var profile = ProgramProfile.texas(ProgramInput.demo)
        val workout = profile.schedule(today).allPending.first()
        val ex = profile.exercises(workout).first()
        repeat(5) { idx ->
            profile = profile.recordSet(workout.week, workout.day.number, ex, idx, reps = 5, weight = 100.0)
        }
        profile = profile.toggleCompleted(workout.week, workout.day.number, today = today)

        val snapshot = MuscleRecoveryEngine.snapshot(profile, today = today)
        val readiness = MuscleRecoveryEngine.exerciseReadiness(ex.name, snapshot)
        assertNotNull(readiness)
        assertTrue(readiness!!.recoveryPercent < 100)

        val fresh = MuscleRecoveryEngine.freshRegions(snapshot, limit = 3)
        assertEquals(3, fresh.size)
        assertTrue(fresh[0].recoveryPercent >= fresh[1].recoveryPercent)
        assertTrue(fresh[1].recoveryPercent >= fresh[2].recoveryPercent)

        val template = MuscleRecoveryEngine.freshWorkoutTemplate(profile, snapshot)
        assertTrue(template.exercises.isNotEmpty())
        assertTrue(template.name.startsWith("Свежие:"))
    }

    @Test
    fun homeTelemetrySlotResolveAndAssign() {
        assertEquals(
            listOf(HomeTelemetrySlot.PLAN, HomeTelemetrySlot.VOLUME, HomeTelemetrySlot.READINESS),
            HomeTelemetrySlot.resolve("", hasProteinToday = false)
        )
        assertEquals(
            listOf(HomeTelemetrySlot.PLAN, HomeTelemetrySlot.VOLUME, HomeTelemetrySlot.PROTEIN),
            HomeTelemetrySlot.resolve("", hasProteinToday = true)
        )
        assertEquals(
            listOf(HomeTelemetrySlot.STEPS, HomeTelemetrySlot.PLAN, HomeTelemetrySlot.STREAK),
            HomeTelemetrySlot.resolve("steps,bad_key,plan,plan,streak", hasProteinToday = false)
        )

        val initial = listOf(HomeTelemetrySlot.PLAN, HomeTelemetrySlot.VOLUME, HomeTelemetrySlot.STEPS)
        // Swap when choosing an already-assigned metric
        val swapped = HomeTelemetrySlot.assign(initial, position = 0, choice = HomeTelemetrySlot.STEPS)
        assertEquals(
            listOf(HomeTelemetrySlot.STEPS, HomeTelemetrySlot.VOLUME, HomeTelemetrySlot.PLAN),
            swapped
        )
        // Replace with a new metric
        val replaced = HomeTelemetrySlot.assign(swapped, position = 1, choice = HomeTelemetrySlot.STREAK)
        assertEquals(
            listOf(HomeTelemetrySlot.STEPS, HomeTelemetrySlot.STREAK, HomeTelemetrySlot.PLAN),
            replaced
        )
    }

    @Test
    fun plateCalculatorCompactHintAndBarbellDetection() {
        assertTrue(PlateCalculator.isBarbellExercise("Жим лёжа"))
        assertTrue(PlateCalculator.isBarbellExercise("Приседания со штангой"))
        assertFalse(PlateCalculator.isBarbellExercise("Жим гантелей лёжа"))
        assertFalse(PlateCalculator.isBarbellExercise("Тяга верхнего блока"))

        assertEquals(
            "20 + 20",
            PlateCalculator.compactPerSideHint(100.0, "Жим лёжа", bar = 20.0)
        )
        assertEquals(
            "20 + 15",
            PlateCalculator.compactPerSideHint(90.0, "Жим лёжа", bar = 20.0, available = listOf(20.0, 15.0, 5.0))
        )
        assertEquals(
            "гриф",
            PlateCalculator.compactPerSideHint(20.0, "Жим лёжа", bar = 20.0)
        )
        assertNull(PlateCalculator.compactPerSideHint(15.0, "Жим лёжа", bar = 20.0))
        assertNull(PlateCalculator.compactPerSideHint(30.0, "Жим гантелей лёжа", bar = 20.0))

        // Grouping when >4 plates per side (192.5 kg on 20 kg bar = 86.25 kg/side -> 25+25+25+10+1.25)
        val grouped = PlateCalculator.compactPerSideHint(192.5, "Становая тяга", bar = 20.0, available = listOf(25.0, 10.0, 1.25))
        assertEquals("25×3 + 10 + 1.25", grouped)

        // Approximate marker when exact weight cannot be loaded with available plates
        val approx = PlateCalculator.compactPerSideHint(61.0, "Жим лёжа", bar = 20.0, available = listOf(20.0, 10.0, 5.0))
        assertEquals("≈20", approx)
    }

    @Test
    fun stepsReminderLogicHandlesGoalAndNextOccurrence() {
        assertTrue(StepsReminderLogic.shouldNotify(enabled = true, todaySteps = 8_400, goal = 10_000))
        assertFalse(StepsReminderLogic.shouldNotify(enabled = true, todaySteps = 10_000, goal = 10_000))
        assertFalse(StepsReminderLogic.shouldNotify(enabled = true, todaySteps = 12_500, goal = 10_000))
        assertFalse(StepsReminderLogic.shouldNotify(enabled = false, todaySteps = 2_000, goal = 10_000))

        val body = StepsReminderLogic.notificationBody(todaySteps = 8_400, goal = 10_000)
        assertEquals("До цели осталось 1 600 шагов — ~16 мин прогулки", body)

        val beforeEvening = LocalDateTime.of(2026, 12, 22, 18, 0)
        val afterEvening = LocalDateTime.of(2026, 12, 22, 20, 0)
        assertEquals(
            LocalDateTime.of(2026, 12, 22, 19, 30),
            StepsReminderLogic.nextOccurrence(19, 30, beforeEvening)
        )
        assertEquals(
            LocalDateTime.of(2026, 12, 23, 19, 30),
            StepsReminderLogic.nextOccurrence(19, 30, afterEvening)
        )
    }
}
