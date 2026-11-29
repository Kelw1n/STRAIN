import XCTest
@testable import TexasProgram

/// Серия по календарю, цель недели и объём дня из записанных подходов.
final class StreakAndGoalTests: XCTestCase {

    private func texas() -> ProgramProfile { ProgramProfile(input: .demo) }

    private var calendar: Calendar { WorkoutScheduler.trainingCalendar() }

    /// Дата: понедельник 12 октября 2026 плюс смещение в днях, полдень — без краёв суток.
    private func day(_ offset: Int) -> Date {
        let monday = calendar.date(from: DateComponents(year: 2026, month: 10, day: 12, hour: 12))!
        return calendar.date(byAdding: .day, value: offset, to: monday)!
    }

    /// Отмечает тренировки плана подряд, каждую в свою дату.
    private func complete(_ profile: ProgramProfile, on dates: [Date]) {
        var slots: [(Int, Int)] = []
        for week in profile.workoutPlan.weeks {
            for plan in week.days { slots.append((week.number, plan.number)) }
        }
        for (index, date) in dates.enumerated() {
            let (week, dayNumber) = slots[index]
            profile.toggleCompleted(week: week, day: dayNumber, now: date)
        }
    }

    func testStreakAndRankingCountOnlyThroughToday() {
        let profile = texas()
        complete(profile, on: [day(-7), day(4)])
        XCTAssertEqual(profile.calendarStreak(now: day(1)).workouts, 1)
        let stats = WeeklyStatsBuilder.stats(for: profile, now: day(1))
        XCTAssertEqual(stats.workouts, 0)
        XCTAssertEqual(stats.streakWeeks, 1)
    }

    func testMonthTitleSupportsThirteenthMonth() throws {
        let cal = Calendar(identifier: .hebrew)
        let date = try XCTUnwrap(cal.date(from: DateComponents(year: 5784, month: 13, day: 1)))
        XCTAssertEqual(cal.component(.month, from: date), 13)
        XCTAssertFalse(StreakCalendarSheet.monthTitle(date, calendar: cal).isEmpty)
    }

    func testNoWorkoutsNoStreak() {
        let streak = texas().calendarStreak(now: day(2))
        XCTAssertEqual(streak.weeks, 0)
        XCTAssertEqual(streak.workouts, 0)
    }

    /// Неделя с одной тренировкой засчитана; тренировки суммируются по всем неделям серии.
    func testConsecutiveWeeksCount() {
        let profile = texas()
        complete(profile, on: [day(-14), day(-12), day(-7), day(0)])
        let streak = profile.calendarStreak(now: day(1))
        XCTAssertEqual(streak.weeks, 3)
        XCTAssertEqual(streak.workouts, 4)
    }

    /// Начатая неделя без тренировки серию не обрывает — считаем от прошлой.
    func testEmptyCurrentWeekKeepsStreak() {
        let profile = texas()
        complete(profile, on: [day(-14), day(-7)])
        XCTAssertEqual(profile.calendarStreak(now: day(3)).weeks, 2)
    }

    /// Пропущенная целая неделя обрывает серию.
    func testGapBreaksStreak() {
        let profile = texas()
        complete(profile, on: [day(-21), day(-7)])
        XCTAssertEqual(profile.calendarStreak(now: day(2)).weeks, 1)
    }

    func testUndoReopensScheduleAndBenchWaveUsesHistory() {
        let profile = ProgramProfile(upperLowerInput: .demo)
        profile.toggleCompleted(week: 1, day: 1, now: day(0))
        profile.toggleBenchCompleted(2, now: day(3))
        XCTAssertEqual(profile.weekGoal(now: day(3)).done, 2)
        profile.toggleBenchCompleted(2, now: day(3))
        XCTAssertEqual(profile.lastCompletionDate, day(0))
        XCTAssertEqual(profile.weekGoal(now: day(3)).done, 1)
        profile.toggleCompleted(week: 1, day: 1, now: day(0))
        XCTAssertNil(profile.lastCompletionDate)
        XCTAssertTrue(profile.completionLog.isEmpty)
    }

    func testEditingAnOlderCycleDoesNotCloseTodayInTheNewCycle() throws {
        let profile = texas()
        profile.toggleCompleted(week: 1, day: 1, now: day(-7))
        let old = try XCTUnwrap(profile.completionLog.first)
        profile.startNewCycle(squat: 100, bench: 100, deadlift: 100, now: day(0))
        profile.toggleCompleted(week: 1, day: 1, now: day(0))
        profile.correctWorkoutDate(old, to: day(2), now: day(2))
        XCTAssertEqual(profile.lastCompletionDate, day(0))
        XCTAssertEqual(profile.weekGoal(now: day(2)).done, 2)
    }

    func testWeekGoalCountsOnlyThisWeek() {
        let profile = texas()
        complete(profile, on: [day(-3), day(0), day(2)])
        let goal = profile.weekGoal(now: day(4))
        XCTAssertEqual(goal.done, 2)
        XCTAssertEqual(goal.target, profile.weekdays.count)
    }

    func testWeekGoalCountsRestoredAndNewWorkoutOnTheSameDayOnce() {
        let profile = texas()
        profile.setCurrentWorkout(week: 2, day: 1)
        profile.toggleCompleted(week: 2, day: 1, now: day(0))
        profile.toggleCompleted(week: 2, day: 2, now: day(2))

        // У восстановленной и записанной тренировок разные ключи и время.
        let restored = profile.dayKey(week: 1, day: 3)
        let dates = [restored: calendar.startOfDay(for: day(2))]
        XCTAssertEqual(profile.restoreWorkoutDates(dates, now: day(2)), 1)
        XCTAssertEqual(profile.completionLog.count, 3)
        XCTAssertEqual(profile.weekGoal(now: day(2)).done, 2)
        XCTAssertEqual(profile.weekGoal(now: day(2)).target, 3)

        profile.toggleCompleted(week: 2, day: 3, now: day(4))
        XCTAssertEqual(profile.weekGoal(now: day(2)).done, 2)
        XCTAssertEqual(profile.weekGoal(now: day(4)).done, 3)
    }

    func testCorrectingRestoredDateReopensTodaysSlotAndPreservesWorkout() throws {
        let profile = texas()
        let today = day(2)
        profile.setCurrentWorkout(week: 7, day: 1)
        profile.toggleCompleted(week: 7, day: 1, now: day(0))
        let exercise = try XCTUnwrap(profile.plannedExercises(week: 6, day: 3).first)
        profile.recordSet(week: 6, day: 3, exercise: exercise, index: 0, reps: 4, weight: 87)
        let sets = profile.setLog
        let key = profile.dayKey(week: 6, day: 3)
        XCTAssertEqual(profile.restoreWorkoutDates([key: today], now: today), 1)
        let restored = try XCTUnwrap(profile.completionLog.first { $0.key == key })
        XCTAssertEqual(profile.weekGoal(now: today).done, 2)
        XCTAssertTrue(WorkoutScheduler.build(profile: profile, plan: profile.workoutPlan, now: today).todayAlreadyDone)

        profile.correctWorkoutDate(restored, to: day(4), now: today)
        XCTAssertEqual(profile.completionLog.last, restored)
        profile.correctWorkoutDate(restored, to: day(-3), now: today)
        XCTAssertEqual(profile.weekGoal(now: today).done, 1)
        XCTAssertEqual(profile.lastCompletionDate, day(0))
        XCTAssertEqual(profile.setLog, sets)
        XCTAssertTrue(profile.isCompleted(week: 6, day: 3))
        var corrected = restored
        corrected.date = calendar.startOfDay(for: day(-3))
        XCTAssertEqual(profile.completionLog.last, corrected)
        let slot = WorkoutScheduler.build(profile: profile, plan: profile.workoutPlan, now: today).today
        XCTAssertEqual(slot?.week, 7)
        XCTAssertEqual(slot?.day.number, 2)

        profile.toggleCompleted(week: 7, day: 2, now: today)
        XCTAssertEqual(profile.weekGoal(now: today).done, 2)
    }

    /// С понедельника цель снова с нуля.
    func testWeekGoalResetsOnMonday() {
        let profile = texas()
        complete(profile, on: [day(0), day(2), day(4)])
        XCTAssertEqual(profile.weekGoal(now: day(7)).done, 0)
    }

    func testDayTonnageComesFromLoggedSets() throws {
        let profile = texas()
        let squat = try XCTUnwrap(profile.workoutPlan.weeks.first?.days.first?.exercises.first)
        profile.recordSet(week: 1, day: 1, exercise: squat, index: 0, reps: 5, weight: 100)
        profile.recordSet(week: 1, day: 1, exercise: squat, index: 1, reps: 3, weight: 110)
        XCTAssertEqual(profile.tonnage(forDayKey: profile.dayKey(week: 1, day: 1)), 830, accuracy: 0.001)
        XCTAssertEqual(profile.tonnage(forDayKey: profile.dayKey(week: 1, day: 2)), 0)
    }

    /// Копия переносит время и усилие тренировки, а день — по местной дате:
    /// тренировка в половине первого ночи не уезжает во вчера.
    func testBackupKeepsSummaryAndLocalDay() throws {
        let profile = texas()
        var local = Calendar(identifier: .gregorian)
        local.timeZone = .current
        let lateNight = try XCTUnwrap(local.date(from: DateComponents(year: 2026, month: 10, day: 13, hour: 0, minute: 30)))
        profile.toggleCompleted(week: 1, day: 1, now: lateNight, durationSeconds: 3_900, effort: "8")

        let archive = try BackupService.archive(from: try BackupService.export([profile]))
        let record = try XCTUnwrap(archive.profiles.first?.completionLog.first)
        XCTAssertEqual(record.durationSeconds, 3_900)
        XCTAssertEqual(record.effort, "8")

        let restored = BackupService.date(record.epochDay)
        let parts = local.dateComponents([.year, .month, .day], from: restored)
        XCTAssertEqual(parts.day, 13)
        XCTAssertEqual(parts.month, 10)
        XCTAssertEqual(BackupService.epochDay(restored), record.epochDay)
    }

    /// День закрыт раньше экрана завершения — время и усилие всё равно попадают в историю.
    func testSummaryReachesAlreadyCompletedDay() throws {
        let profile = texas()
        profile.toggleCompleted(week: 1, day: 1, now: day(0))
        profile.setWorkoutSummary(week: 1, day: 1, durationSeconds: 2_700, effort: "6")
        let record = try XCTUnwrap(profile.completionLog.first { $0.key == profile.dayKey(week: 1, day: 1) })
        XCTAssertEqual(record.durationSeconds, 2_700)
        XCTAssertEqual(record.effort, "6")
    }

    func testStreakCalendarCoversWholeWeeks() {
        let weeks = StreakCalendarSheet.weeks(of: day(0), calendar: calendar)
        XCTAssertTrue(weeks.allSatisfy { $0.count == 7 })
        // Октябрь 2026: с понедельника 28 сентября по воскресенье 1 ноября.
        XCTAssertEqual(calendar.component(.day, from: weeks.first!.first!), 28)
        XCTAssertEqual(calendar.component(.day, from: weeks.last!.last!), 1)
        XCTAssertEqual(StreakCalendarSheet.monthTitle(day(0), calendar: calendar), "Октябрь 2026")
    }
}
