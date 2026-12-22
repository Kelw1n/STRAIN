import XCTest
@testable import TexasProgram

/// ИИ-тренер: разбор ответа, проверка и применение действий, данные для тренера.
final class CoachTests: XCTestCase {
    private func profile() -> ProgramProfile {
        let profile = ProgramProfile(input: .demo)
        let squat = profile.workoutPlan.weeks[0].days[0].exercises[0]
        profile.recordSet(week: 1, day: 1, exercise: squat, index: 0, reps: 5, weight: 100)
        profile.completionLog = [CompletionRecord(key: profile.dayKey(week: 1, day: 1), date: Date().addingTimeInterval(-86_400), week: 1, day: 1, effort: "Тяжело")]
        return profile
    }

    func testParsesJsonAndPlainText() {
        let reply = Coach.parse(#"```json {"reply": "Сбрось жим.", "actions": [{"type": "stall_reset", "lift": "bench"}, {"type": "weight_step", "exercise": "Приседания", "step": "1,25"}]} ```"#)
        XCTAssertEqual(reply.text, "Сбрось жим.")
        XCTAssertEqual(reply.actions.count, 2)
        XCTAssertEqual(reply.actions[1].step, 1.25)
        XCTAssertEqual(Coach.parse("Просто текст").text, "Просто текст")
        XCTAssertTrue(Coach.parse("Просто текст").actions.isEmpty)
    }

    func testOnlySupportedActionsResolveAndApply() throws {
        let profile = profile()
        let bench = profile.bench5RM
        let reset = CoachAction(type: "stall_reset", lift: "bench")
        XCTAssertNotNil(Coach.resolve(reset, profile: profile))
        Coach.apply(reset, to: profile)
        XCTAssertLessThan(profile.bench5RM, bench)
        XCTAssertGreaterThanOrEqual(profile.bench5RM, bench * 0.85)

        let name = try XCTUnwrap(profile.loggedExerciseNames.first)
        let step = CoachAction(type: "weight_step", exercise: name.uppercased(), step: 1.25)
        XCTAssertNotNil(Coach.resolve(step, profile: profile), "название сверяется без учёта регистра")
        Coach.apply(step, to: profile)
        XCTAssertEqual(profile.weightStep(for: name), 1.25)
        XCTAssertNil(Coach.resolve(step, profile: profile), "тот же шаг второй раз не предлагается")

        XCTAssertNil(Coach.resolve(CoachAction(type: "weight_step", exercise: name, step: 3), profile: profile), "шаг не из списка")
        XCTAssertNil(Coach.resolve(CoachAction(type: "weight_step", exercise: "Выдуманное", step: 5), profile: profile))
        XCTAssertNil(Coach.resolve(CoachAction(type: "delete_program"), profile: profile))
        XCTAssertNil(Coach.resolve(CoachAction(type: "stall_reset", lift: "curl"), profile: profile))
    }

    func testContextHasProgramAndSets() {
        let text = Coach.context(for: profile(), nutrition: nil)
        XCTAssertTrue(text.contains("Программа: Техасский метод"))
        XCTAssertTrue(text.contains("100×5"))
        XCTAssertTrue(text.contains("тяжесть: Тяжело"))
        XCTAssertTrue(text.contains("Вес тела не записан"))
    }

    func testContextIncludesPauseDeloadSkipsUpcomingAndNotes() throws {
        let profile = profile()
        profile.startPause(reason: .vacation)
        profile.toggleDeloadWeek(true)
        let pending = try XCTUnwrap(profile.schedule.allPending.dropFirst().first)
        profile.markSkipped(week: pending.week, day: pending.day.number, holdsProgression: false, reason: .illness)
        profile.setExerciseNote("Локти ближе к корпусу", for: "Приседания")
        profile.workoutNotes[profile.dayKey(week: 1, day: 1)] = "Самочувствие бодрое"

        let text = Coach.context(for: profile, nutrition: nil)
        XCTAssertTrue(text.contains("Статус: тренировочная пауза (отпуск / поездка)."))
        XCTAssertTrue(text.contains("Разгрузочная неделя активна"))
        XCTAssertTrue(text.contains("Ближайшая тренировка:"))
        XCTAssertTrue(text.contains("Пропуски за 6 недель:"))
        XCTAssertTrue(text.contains("болезнь / травма"))
        XCTAssertTrue(text.contains("Заметки к упражнениям: приседания: Локти ближе к корпусу"))
        XCTAssertTrue(text.contains("[заметка: Самочувствие бодрое]"))
    }

    func testNewActionsParseResolveAndApply() throws {
        let reply = Coach.parse("""
        {
          "reply": "План на неделю готов.",
          "actions": [
            {"type": "deload_week"},
            {"type": "swap_exercise", "exercise": "Приседания", "to": "Фронтальные приседания", "scope": "rest"},
            {"type": "create_template", "title": "Лёгкий верх", "exercises": [{"name": "Жим гантелей лёжа", "sets": 3, "reps": "10", "weight": "24,5"}]}
          ]
        }
        """)
        XCTAssertEqual(reply.actions.count, 3)
        XCTAssertEqual(reply.actions[2].exercises?.first?.weight, 24.5)

        let profile = profile()
        let deload = reply.actions[0]
        XCTAssertNotNil(Coach.resolve(deload, profile: profile))
        Coach.apply(deload, to: profile)
        XCTAssertTrue(profile.isDeloadActive)
        XCTAssertNil(Coach.resolve(deload, profile: profile))

        let focus = try XCTUnwrap(profile.schedule.focus)
        let firstEx = try XCTUnwrap(profile.exercises(for: focus).first)
        let swap = CoachAction(type: "swap_exercise", exercise: firstEx.name, to: "Фронтальные приседания", scope: "rest")
        let resolvedSwap = try XCTUnwrap(Coach.resolve(swap, profile: profile))
        XCTAssertTrue(resolvedSwap.detail.contains("Только на ближайшую тренировку"), "базовое движение меняется только на сегодня")
        Coach.apply(swap, to: profile)
        // ScheduledWorkout stores a copy of the day before the edit.
        let updated = try XCTUnwrap(profile.schedule.focus)
        XCTAssertEqual(updated.id, focus.id)
        XCTAssertTrue(profile.exercises(for: updated).contains { $0.name == "Фронтальные приседания" })

        let create = reply.actions[2]
        XCTAssertNotNil(Coach.resolve(create, profile: profile))
        Coach.apply(create, to: profile)
        XCTAssertTrue(profile.workoutTemplates.contains { $0.name == "Лёгкий верх" && $0.exercises.first?.sets.first?.weight == 24.5 })
        XCTAssertNil(Coach.resolve(create, profile: profile), "повторный шаблон с тем же именем не предлагается")
    }

    func testWeeklyReviewOnMondayOnce() {
        let calendar = WeeklyStatsBuilder.calendar
        let monday = calendar.date(from: DateComponents(year: 2026, month: 10, day: 26, hour: 10))!
        let profile = ProgramProfile(input: .demo)
        profile.completionLog = [CompletionRecord(key: "1-1", date: monday.addingTimeInterval(-3 * 86_400), week: 1, day: 1)]
        XCTAssertTrue(Coach.needsReview([], profile: profile, now: monday, calendar: calendar))
        let done = CoachMessage(role: .coach, text: "Разбор", reviewWeek: Coach.reviewWeek(now: monday))
        XCTAssertFalse(Coach.needsReview([done], profile: profile, now: monday, calendar: calendar))
        XCTAssertFalse(Coach.needsReview([], profile: profile, now: monday.addingTimeInterval(3 * 86_400), calendar: calendar), "в четверг не предлагаем")
    }
}
