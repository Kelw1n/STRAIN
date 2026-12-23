import XCTest
@testable import TexasProgram

/// Неделя, на которой открывается план.
final class CurrentWeekTests: XCTestCase {

    private func texas() -> ProgramProfile { ProgramProfile(input: .demo) }

    /// Закрывает всю неделю целиком.
    private func closeWeek(_ week: Int, in profile: ProgramProfile) {
        let days = profile.workoutPlan.weeks.first { $0.number == week }?.days ?? []
        for day in days {
            profile.toggleCompleted(week: week, day: day.number)
        }
    }

    func testFreshProfileStartsOnTheFirstWeek() {
        XCTAssertEqual(texas().currentWeek, 1)
    }

    /// Тот самый случай: понедельник и среда отмечены, пятница нет.
    /// Неделя не закрыта — значит она и текущая, какой бы день ни был на календаре.
    func testWeekWithAnUnmarkedDayStaysCurrent() {
        let profile = texas()
        profile.toggleCompleted(week: 1, day: 1)
        profile.toggleCompleted(week: 1, day: 2)

        XCTAssertEqual(profile.currentWeek, 1)
    }

    func testClosedWeekMovesToTheNextOne() {
        let profile = texas()
        closeWeek(1, in: profile)
        XCTAssertEqual(profile.currentWeek, 2)

        closeWeek(2, in: profile)
        XCTAssertEqual(profile.currentWeek, 3)
    }

    /// Пропуск отмечен сознательно — он неделю не держит.
    func testDeliberateSkipDoesNotHoldTheWeek() {
        let profile = texas()
        profile.toggleCompleted(week: 1, day: 1)
        profile.toggleCompleted(week: 1, day: 2)
        profile.markSkipped(week: 1, day: 3, holdsProgression: true)

        XCTAssertEqual(profile.currentWeek, 2)
    }

    /// Дыра в середине важнее свежих отметок: возвращаемся к незакрытой неделе.
    func testAnOlderUnfinishedWeekWinsOverALaterOne() {
        let profile = texas()
        closeWeek(1, in: profile)
        closeWeek(2, in: profile)
        profile.toggleCompleted(week: 2, day: 1)

        XCTAssertEqual(profile.currentWeek, 2)
    }

    func testFinishedProgrammeStaysOnTheLastWeek() throws {
        let profile = texas()
        for week in profile.workoutPlan.weeks {
            closeWeek(week.number, in: profile)
        }
        let last = try XCTUnwrap(profile.workoutPlan.weeks.last?.number)

        XCTAssertEqual(profile.currentWeek, last)
    }

    private func date(_ day: Int, _ month: Int, _ year: Int, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    /// Болел во 2-й неделе (отметил только пятницу), дальше пошёл по 3-й и 4-й неделе:
    /// в среду 4-й недели должна запускаться 4-я неделя, а не пропущенная среда 2-й.
    func testSkippedSickWeekDoesNotHijackWeek4Wednesday() {
        let cal = WorkoutScheduler.trainingCalendar()
        let profile = texas()
        profile.scheduleMode = .weekday

        profile.toggleCompleted(week: 1, day: 1, now: date(6, 7, 2026, calendar: cal))
        profile.toggleCompleted(week: 1, day: 2, now: date(8, 7, 2026, calendar: cal))
        profile.toggleCompleted(week: 1, day: 3, now: date(10, 7, 2026, calendar: cal))
        // 2-я неделя: болел пн и ср, вышел только в пятницу.
        profile.toggleCompleted(week: 2, day: 3, now: date(17, 7, 2026, calendar: cal))
        // 3-я неделя полностью.
        profile.toggleCompleted(week: 3, day: 1, now: date(20, 7, 2026, calendar: cal))
        profile.toggleCompleted(week: 3, day: 2, now: date(22, 7, 2026, calendar: cal))
        profile.toggleCompleted(week: 3, day: 3, now: date(24, 7, 2026, calendar: cal))
        // 4-я неделя: понедельник сделан.
        profile.toggleCompleted(week: 4, day: 1, now: date(27, 7, 2026, calendar: cal))

        let wednesday = date(29, 7, 2026, calendar: cal)
        XCTAssertEqual(profile.currentWeek, 4)

        let weekdaySchedule = WorkoutScheduler.build(profile: profile, plan: profile.workoutPlan, now: wednesday, calendar: cal)
        XCTAssertEqual(weekdaySchedule.focus?.week, 4)
        XCTAssertEqual(weekdaySchedule.focus?.day.number, 2)

        profile.scheduleMode = .queue
        let queueSchedule = WorkoutScheduler.build(profile: profile, plan: profile.workoutPlan, now: wednesday, calendar: cal)
        XCTAssertEqual(queueSchedule.focus?.week, 4)
        XCTAssertEqual(queueSchedule.focus?.day.number, 2)
    }

    /// Болел пн и ср во 2-й неделе, сделал только пятницу на прошлой календарной неделе:
    /// в понедельник следующей календарной недели открывается 3-я неделя, а не старый долг.
    func testSickWeekOnlyFridayDoneLastWeekAdvancesToNextWeekOnMonday() {
        let cal = WorkoutScheduler.trainingCalendar()
        let profile = texas()
        profile.scheduleMode = .weekday

        profile.toggleCompleted(week: 1, day: 1, now: date(6, 7, 2026, calendar: cal))
        profile.toggleCompleted(week: 1, day: 2, now: date(8, 7, 2026, calendar: cal))
        profile.toggleCompleted(week: 1, day: 3, now: date(10, 7, 2026, calendar: cal))
        profile.toggleCompleted(week: 2, day: 3, now: date(17, 7, 2026, calendar: cal))

        let nextMonday = date(20, 7, 2026, calendar: cal)
        XCTAssertEqual(profile.schedulingFloorWeek(now: nextMonday, calendar: cal), 3)

        let weekdaySchedule = WorkoutScheduler.build(profile: profile, plan: profile.workoutPlan, now: nextMonday, calendar: cal)
        XCTAssertEqual(weekdaySchedule.focus?.week, 3)
        XCTAssertEqual(weekdaySchedule.focus?.day.number, 1)

        profile.scheduleMode = .queue
        let queueSchedule = WorkoutScheduler.build(profile: profile, plan: profile.workoutPlan, now: nextMonday, calendar: cal)
        XCTAssertEqual(queueSchedule.focus?.week, 3)
        XCTAssertEqual(queueSchedule.focus?.day.number, 1)
    }

    /// Пропущенные без отметки дни в ранней неделе не мешают завершить программу.
    func testProgramFinishesEvenWithUnmarkedSickDaysInEarlierWeek() {
        let cal = WorkoutScheduler.trainingCalendar()
        let profile = texas()
        closeWeek(1, in: profile)
        profile.toggleCompleted(week: 2, day: 3)
        for week in profile.workoutPlan.weeks where week.number >= 3 {
            closeWeek(week.number, in: profile)
        }

        XCTAssertTrue(profile.isProgramFinished)
        let schedule = WorkoutScheduler.build(profile: profile, plan: profile.workoutPlan, now: Date(), calendar: cal)
        XCTAssertTrue(schedule.allPending.isEmpty)
    }

    func testSetCurrentWorkoutClearsStaleSkippedEntry() {
        let profile = texas()
        profile.markSkipped(week: 3, day: 2, holdsProgression: false)
        XCTAssertTrue(profile.isSkipped(week: 3, day: 2))

        profile.setCurrentWorkout(week: 3, day: 2)
        XCTAssertFalse(profile.isSkipped(week: 3, day: 2))
    }
}
