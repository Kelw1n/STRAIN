package com.texasprogram.app

import com.texasprogram.app.model.BodyRegion
import com.texasprogram.app.model.CompletionRecord
import com.texasprogram.app.model.MuscleRecoveryEngine
import com.texasprogram.app.model.PlanEdit
import com.texasprogram.app.model.PlanEditKind
import com.texasprogram.app.model.ProgramInput
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.ReadinessMood
import com.texasprogram.app.model.SetEntry
import com.texasprogram.app.model.TrainingRecap
import com.texasprogram.app.service.MuscleCategory
import com.texasprogram.app.service.MuscleGroupAnalytics
import com.texasprogram.app.service.WeeklyMuscleVolume
import com.texasprogram.app.service.WorkoutSessionManager
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class MuscleRecoveryTest {

    @Test
    fun regionsMapCoreLifts() {
        val bench = MuscleRecoveryEngine.regions("Жим лёжа")
        assertTrue(BodyRegion.CHEST in bench.primary)
        assertTrue(BodyRegion.TRICEPS in bench.secondary)

        val squat = MuscleRecoveryEngine.regions("Приседания со штангой")
        assertTrue(BodyRegion.QUADS in squat.primary)

        val deadlift = MuscleRecoveryEngine.regions("Становая тяга")
        assertTrue(BodyRegion.BACK in deadlift.primary)
        assertTrue(BodyRegion.HAMSTRINGS in deadlift.primary)
    }

    @Test
    fun snapshotTracksLoggedSetsAndMoodDelta() {
        val today = LocalDate.of(2026, 12, 18)
        var profile = ProgramProfile.texas(ProgramInput.demo)
        val workout = profile.schedule(today).allPending.first()
        val ex = profile.exercises(workout).first()
        repeat(5) { idx ->
            profile = profile.recordSet(workout.week, workout.day.number, ex, idx, reps = 5, weight = 100.0)
        }
        profile = profile.toggleCompleted(workout.week, workout.day.number, today = today)

        val base = MuscleRecoveryEngine.snapshot(profile, today = today, checkin = null)
        val peak = MuscleRecoveryEngine.snapshot(profile, today = today, checkin = ReadinessMood.PEAK)
        val low = MuscleRecoveryEngine.snapshot(profile, today = today, checkin = ReadinessMood.LOW)

        assertTrue(base.mostFatigued.isNotEmpty())
        assertTrue(base.orderedStates.first().recoveryPercent < 100)
        assertTrue(peak.readinessScore >= base.readinessScore)
        assertTrue(low.readinessScore <= base.readinessScore)
    }

    @Test
    fun snapshotFallsBackToPlannedExercisesWhenQuickCompleted() {
        val today = LocalDate.of(2026, 12, 18)
        val base = ProgramProfile.texas(ProgramInput.demo)
        val workout = base.schedule(today).allPending.first()
        val key = base.dayKey(workout.week, workout.day.number)
        val profile = base.copy(
            completionLog = listOf(CompletionRecord(key = key, epochDay = today.toEpochDay(), week = workout.week, day = workout.day.number))
        )

        val snapshot = MuscleRecoveryEngine.snapshot(profile, today = today)
        assertTrue(snapshot.orderedStates.any { it.weeklySets > 0.0 })
        assertTrue(snapshot.orderedStates.any { it.recoveryPercent < 100 })
    }

    @Test
    fun analyticsAndRecapResolveCustomExerciseIds() {
        val today = LocalDate.of(2026, 12, 18)
        val base = ProgramProfile.texas(ProgramInput.demo)
        val workout = base.schedule(today).allPending.first()
        val dayKey = base.dayKey(workout.week, workout.day.number)
        val customId = "custom-test-squat"
        val profile = base.copy(
            planEdits = listOf(
                PlanEdit(id = customId, kind = PlanEditKind.ADD, day = workout.day.number, name = "Приседания в гакке", sets = 4, reps = "8")
            ),
            completionLog = listOf(CompletionRecord(key = dayKey, epochDay = today.toEpochDay(), week = workout.week, day = workout.day.number)),
            setLog = mapOf(
                "$dayKey|$customId|0" to SetEntry(8, 100.0),
                "$dayKey|$customId|1" to SetEntry(8, 100.0),
                "$dayKey|$customId|2" to SetEntry(8, 100.0)
            )
        )

        val analytics = MuscleGroupAnalytics.calculate(profile)
        val legs = analytics.items.first { it.category == MuscleCategory.LEGS }
        assertEquals(3, legs.sets)
        assertTrue(legs.exercises.contains("Приседания в гакке"))

        val weekly = WeeklyMuscleVolume.calculate(profile, today = today)
        assertEquals(3, weekly.first { it.id == "legs" }.sets)

        val recap = TrainingRecap.build(profile, TrainingRecap.Period.Month(today.year, today.monthValue))
        assertTrue(recap.topByVolume.any { it.name == "Приседания в гакке" })
    }

    @Test
    fun deleteSetClearsForgottenTimerWhenLastCompletedSetRemoved() {
        var profile = ProgramProfile.texas(ProgramInput.demo)
        val workout = profile.schedule().allPending.first()
        WorkoutSessionManager.startWorkout(workout, profile)
        WorkoutSessionManager.addSet(0)
        val exIdx = 0
        WorkoutSessionManager.toggleSetDone(exIdx, 0, profile, restTimer = null) { profile = it }
        assertTrue(WorkoutSessionManager.totalCompletedSets == 1)

        WorkoutSessionManager.deleteSet(exIdx, 0, profile, onUpdateProfile = { profile = it })
        assertEquals(0, WorkoutSessionManager.totalCompletedSets)
        assertEquals(0L, WorkoutSessionManager.lastActivityMillis)

        WorkoutSessionManager.discardWorkout(profile) { profile = it }
    }

    @Test
    fun effortRatioParsesLeadingScoreInsteadOfAllDigits() {
        val today = LocalDate.of(2026, 12, 18)
        fun withEffort(effort: String): ProgramProfile {
            var profile = ProgramProfile.texas(ProgramInput.demo)
            val workout = profile.schedule(today).allPending.first()
            val squat = profile.exercises(workout).first()
            repeat(5) { idx ->
                profile = profile.recordSet(workout.week, workout.day.number, squat, idx, reps = 5, weight = 100.0)
            }
            return profile.toggleCompleted(workout.week, workout.day.number, today = today, effort = effort)
        }

        val easy = MuscleRecoveryEngine.snapshot(withEffort("3/10"), today = today, checkin = null)
        val hard = MuscleRecoveryEngine.snapshot(withEffort("9/10"), today = today, checkin = null)

        assertTrue(easy.state(BodyRegion.QUADS).recoveryPercent > hard.state(BodyRegion.QUADS).recoveryPercent)
    }
}
