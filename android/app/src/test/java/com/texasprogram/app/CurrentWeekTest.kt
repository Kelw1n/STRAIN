package com.texasprogram.app

import com.texasprogram.app.model.ProgramInput
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.ScheduleMode
import com.texasprogram.app.model.isProgramFinished
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

/// Неделя, на которой открывается план.
class CurrentWeekTest {

    private fun texas() = ProgramProfile.texas(ProgramInput.demo)

    /// Закрывает всю неделю целиком.
    private fun ProgramProfile.closeWeek(week: Int): ProgramProfile {
        val days = workoutPlan.weeks.first { it.number == week }.days
        return days.fold(this) { profile, day -> profile.toggleCompleted(week, day.number) }
    }

    @Test
    fun freshProfileStartsOnTheFirstWeek() {
        assertEquals(1, texas().currentWeek)
    }

    /// Тот самый случай: понедельник и среда отмечены, пятница нет.
    /// Неделя не закрыта — значит она и текущая, какой бы день ни был на календаре.
    @Test
    fun weekWithAnUnmarkedDayStaysCurrent() {
        val profile = texas().toggleCompleted(1, 1).toggleCompleted(1, 2)
        assertEquals(1, profile.currentWeek)
    }

    @Test
    fun closedWeekMovesToTheNextOne() {
        assertEquals(2, texas().closeWeek(1).currentWeek)
        assertEquals(3, texas().closeWeek(1).closeWeek(2).currentWeek)
    }

    /// Пропуск отмечен сознательно — он неделю не держит.
    @Test
    fun deliberateSkipDoesNotHoldTheWeek() {
        val profile = texas()
            .toggleCompleted(1, 1)
            .toggleCompleted(1, 2)
            .markSkipped(1, 3, holdsProgression = true)

        assertEquals(2, profile.currentWeek)
    }

    /// Дыра в середине важнее свежих отметок: возвращаемся к незакрытой неделе.
    @Test
    fun anOlderUnfinishedWeekWinsOverALaterOne() {
        val profile = texas().closeWeek(1).closeWeek(2).toggleCompleted(2, 1)
        assertEquals(2, profile.currentWeek)
    }

    @Test
    fun finishedProgrammeStaysOnTheLastWeek() {
        val plan = texas().workoutPlan
        val profile = plan.weeks.fold(texas()) { value, week -> value.closeWeek(week.number) }
        assertEquals(plan.weeks.last().number, profile.currentWeek)
    }

    /// Болел во 2-й неделе (отметил только пятницу), дальше пошёл по 3-й и 4-й неделе:
    /// в среду 4-й недели должна запускаться 4-я неделя, а не пропущенная среда 2-й.
    @Test
    fun skippedSickWeekDoesNotHijackWeek4Wednesday() {
        var profile = texas().copy(scheduleMode = ScheduleMode.WEEKDAY)
        profile = profile
            .toggleCompleted(1, 1, today = LocalDate.of(2026, 7, 6))
            .toggleCompleted(1, 2, today = LocalDate.of(2026, 7, 8))
            .toggleCompleted(1, 3, today = LocalDate.of(2026, 7, 10))
            .toggleCompleted(2, 3, today = LocalDate.of(2026, 7, 17))
            .toggleCompleted(3, 1, today = LocalDate.of(2026, 7, 20))
            .toggleCompleted(3, 2, today = LocalDate.of(2026, 7, 22))
            .toggleCompleted(3, 3, today = LocalDate.of(2026, 7, 24))
            .toggleCompleted(4, 1, today = LocalDate.of(2026, 7, 27))

        val wednesday = LocalDate.of(2026, 7, 29)
        assertEquals(4, profile.currentWeek)

        val weekdayFocus = profile.schedule(wednesday).focus
        assertEquals(4, weekdayFocus?.week)
        assertEquals(2, weekdayFocus?.day?.number)

        val queueFocus = profile.copy(scheduleMode = ScheduleMode.QUEUE).schedule(wednesday).focus
        assertEquals(4, queueFocus?.week)
        assertEquals(2, queueFocus?.day?.number)
    }

    /// Болел пн и ср во 2-й неделе, сделал только пятницу на прошлой календарной неделе:
    /// в понедельник следующей календарной недели открывается 3-я неделя.
    @Test
    fun sickWeekOnlyFridayDoneLastWeekAdvancesToNextWeekOnMonday() {
        val profile = texas().copy(scheduleMode = ScheduleMode.WEEKDAY)
            .toggleCompleted(1, 1, today = LocalDate.of(2026, 7, 6))
            .toggleCompleted(1, 2, today = LocalDate.of(2026, 7, 8))
            .toggleCompleted(1, 3, today = LocalDate.of(2026, 7, 10))
            .toggleCompleted(2, 3, today = LocalDate.of(2026, 7, 17))

        val nextMonday = LocalDate.of(2026, 7, 20)
        assertEquals(3, profile.schedulingFloorWeek(nextMonday))

        val weekdayFocus = profile.schedule(nextMonday).focus
        assertEquals(3, weekdayFocus?.week)
        assertEquals(1, weekdayFocus?.day?.number)

        val queueFocus = profile.copy(scheduleMode = ScheduleMode.QUEUE).schedule(nextMonday).focus
        assertEquals(3, queueFocus?.week)
        assertEquals(1, queueFocus?.day?.number)
    }

    @Test
    fun programFinishesEvenWithUnmarkedSickDaysInEarlierWeek() {
        val plan = texas().workoutPlan
        var profile = texas().closeWeek(1).toggleCompleted(2, 3)
        for (week in plan.weeks) {
            if (week.number >= 3) profile = profile.closeWeek(week.number)
        }
        assertTrue(profile.isProgramFinished)
        assertTrue(profile.schedule().allPending.isEmpty())
    }

    @Test
    fun setCurrentWorkoutClearsStaleSkippedEntry() {
        val skipped = texas().markSkipped(3, 2, holdsProgression = false)
        assertTrue(skipped.isSkipped(3, 2))

        val updated = skipped.setCurrentWorkout(3, 2)
        assertFalse(updated.isSkipped(3, 2))
    }
}
