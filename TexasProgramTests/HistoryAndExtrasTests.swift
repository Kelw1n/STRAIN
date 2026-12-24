import UserNotifications
import XCTest
@testable import TexasProgram

/// История движения, вес тела, «всё по плану», выгрузка и напоминания.
final class HistoryAndExtrasTests: XCTestCase {

    private func texas() -> ProgramProfile { ProgramProfile(input: .demo) }

    private func squat(_ profile: ProgramProfile, week: Int = 1, day: Int = 1) throws -> ExercisePrescription {
        try XCTUnwrap(profile.workoutPlan.weeks.first { $0.number == week }?
            .days.first { $0.number == day }?.exercises.first { $0.name == "Приседания" })
    }

    // MARK: - История упражнения

    func testHistoryCollectsOnlyLoggedWorkouts() throws {
        let profile = texas()
        let first = try squat(profile, week: 1, day: 1)
        let second = try squat(profile, week: 2, day: 1)

        profile.recordSet(week: 1, day: 1, exercise: first, index: 0, reps: 5, weight: 80)
        profile.recordSet(week: 2, day: 1, exercise: second, index: 0, reps: 5, weight: 85)

        let history = profile.history(forExerciseNamed: "Приседания")
        XCTAssertEqual(history.count, 2)
        XCTAssertEqual(history.first?.week, 1)
        XCTAssertEqual(history.last?.best, 85)
    }

    func testHistoryPointKnowsBestSetAndTonnage() throws {
        let profile = texas()
        let exercise = try squat(profile)
        profile.recordSet(week: 1, day: 1, exercise: exercise, index: 0, reps: 5, weight: 80)
        profile.recordSet(week: 1, day: 1, exercise: exercise, index: 1, reps: 3, weight: 90)

        let point = try XCTUnwrap(profile.history(forExerciseNamed: "Приседания").first)
        XCTAssertEqual(point.best, 90)
        XCTAssertEqual(point.totalReps, 8)
        XCTAssertEqual(point.tonnage, 5 * 80 + 3 * 90)
    }

    /// План рядом с фактом: по нему на графике видно, добрал человек назначенное или нет.
    func testHistoryCarriesThePlannedWeight() throws {
        let profile = texas()
        let exercise = try squat(profile)
        guard case .kilograms(let planned) = exercise.load else { return XCTFail("присед должен идти в килограммах") }
        profile.recordSet(week: 1, day: 1, exercise: exercise, index: 0, reps: 5, weight: planned - 10)

        let point = try XCTUnwrap(profile.history(forExerciseNamed: "Приседания").first)
        XCTAssertEqual(point.planned, planned)
        XCTAssertEqual(point.best, planned - 10)
    }

    func testLoggedNamesListOnlyExercisesWithEntries() throws {
        let profile = texas()
        XCTAssertTrue(profile.loggedExerciseNames.isEmpty)

        profile.recordSet(week: 1, day: 1, exercise: try squat(profile), index: 0, reps: 5, weight: 80)
        XCTAssertEqual(profile.loggedExerciseNames, ["Приседания"])
    }

    // MARK: - Вес тела

    func testBodyWeightKeepsOneEntryPerDay() {
        let profile = texas()
        let day = Date()

        profile.recordBodyWeight(80, on: day)
        profile.recordBodyWeight(80.5, on: day)

        XCTAssertEqual(profile.bodyWeightLog.count, 1)
        XCTAssertEqual(profile.latestBodyWeight, 80.5)
    }

    func testBodyWeightSeriesIsSortedByDate() throws {
        let profile = texas()
        let today = Date()
        let yesterday = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -1, to: today))

        profile.recordBodyWeight(81, on: today)
        profile.recordBodyWeight(80, on: yesterday)

        XCTAssertEqual(profile.bodyWeightSeries.map(\.weight), [80, 81])
    }

    func testRelativeStrengthNeedsABodyWeight() {
        let profile = texas()
        XCTAssertNil(profile.relativeStrength(profile.squat5RM))

        profile.recordBodyWeight(80)
        XCTAssertEqual(try XCTUnwrap(profile.relativeStrength(100)), 1.25, accuracy: 0.001)
    }

    // MARK: - Всё по плану

    func testAsPlannedFillsEverySetWithPlannedWeights() throws {
        let profile = texas()
        let exercise = try squat(profile)

        guard case .kilograms(let planned) = exercise.load else { return XCTFail("присед должен идти в килограммах") }

        profile.completeAsPlanned(week: 1, day: 1)

        XCTAssertEqual(profile.completedSets(week: 1, day: 1, exercise: exercise), exercise.sets)
        let entry = try XCTUnwrap(profile.setEntry(week: 1, day: 1, exercise: exercise, index: 0))
        XCTAssertEqual(entry.weight, planned)
        XCTAssertEqual(entry.reps, exercise.plannedReps)
        XCTAssertTrue(profile.isCompleted(week: 1, day: 1))
    }

    /// Уже записанное не перетирается вслепую — вернее, перетирается плановым,
    /// поэтому кнопка и прячется, когда день уже закрыт.
    func testAsPlannedDoesNotToggleAnAlreadyCompletedDay() {
        let profile = texas()
        profile.toggleCompleted(week: 1, day: 1)
        XCTAssertTrue(profile.isCompleted(week: 1, day: 1))

        profile.completeAsPlanned(week: 1, day: 1)
        XCTAssertTrue(profile.isCompleted(week: 1, day: 1))
    }

    /// Диапазон «8-10» — берём нижнюю границу: приписывать верхнюю нечестно.
    func testPlannedRepsTakeTheLowerBoundOfARange() {
        XCTAssertEqual(ExercisePrescription(name: "x", sets: 3, reps: "8-10", load: .kilograms(50)).plannedReps, 8)
        XCTAssertEqual(ExercisePrescription(name: "x", sets: 3, reps: "5", load: .kilograms(50)).plannedReps, 5)
        XCTAssertNil(ExercisePrescription(name: "x", sets: 3, reps: "до отказа", load: .kilograms(50)).plannedReps)
    }

    // MARK: - Прогрессия подсобки

    /// Подсобка из демо-профиля: упражнение с диапазоном повторов и без веса.
    private func accessory(_ profile: ProgramProfile) throws -> (ExercisePrescription, week: Int, day: Int) {
        for week in profile.workoutPlan.weeks {
            for day in week.days {
                if let found = day.exercises.first(where: { $0.needsOwnWeight && $0.topReps != nil }) {
                    return (found, week.number, day.number)
                }
            }
        }
        throw XCTSkip("в демо-программе нет подсобки без веса")
    }

    func testFirstTimeAccessoryAsksForAWeight() throws {
        let profile = texas()
        let (exercise, week, day) = try accessory(profile)

        let hint = try XCTUnwrap(profile.accessoryHint(for: exercise, week: week, day: day))
        XCTAssertNil(hint.weight)
        XCTAssertFalse(hint.isStepUp)
    }

    /// Верх диапазона во всех подходах — вес растёт на шаг.
    func testAccessoryStepsUpWhenTopOfRangeIsHit() throws {
        let profile = texas()
        let (exercise, week, day) = try accessory(profile)
        let top = try XCTUnwrap(exercise.topReps)

        for index in 0..<exercise.sets {
            profile.recordSet(week: week, day: day, exercise: exercise, index: index, reps: top, weight: 20)
        }

        let next = try XCTUnwrap(profile.accessoryHint(for: exercise, week: week + 1, day: day))
        XCTAssertEqual(next.weight, 20 + AccessoryHint.step)
        XCTAssertTrue(next.isStepUp)
    }

    /// Недобрал хоть в одном подходе — вес тот же, растут повторы.
    func testAccessoryHoldsWeightUntilEverySetHitsTheTop() throws {
        let profile = texas()
        let (exercise, week, day) = try accessory(profile)
        let top = try XCTUnwrap(exercise.topReps)

        for index in 0..<exercise.sets {
            profile.recordSet(week: week, day: day, exercise: exercise,
                              index: index, reps: index == 0 ? top : top - 2, weight: 20)
        }

        let next = try XCTUnwrap(profile.accessoryHint(for: exercise, week: week + 1, day: day))
        XCTAssertEqual(next.weight, 20)
        XCTAssertFalse(next.isStepUp)
    }

    func testDeloadOverridesAccessoryStepUpWithoutChangingHistory() throws {
        let profile = texas()
        let (exercise, week, day) = try accessory(profile)
        let top = try XCTUnwrap(exercise.topReps)
        for index in 0..<exercise.sets {
            profile.recordSet(week: week, day: day, exercise: exercise, index: index, reps: top, weight: 50)
        }
        let history = profile.setLog
        profile.toggleDeloadWeek(true, week: week + 1)
        let hint = try XCTUnwrap(profile.accessoryHint(for: exercise, week: week + 1, day: day))
        XCTAssertEqual(hint.weight, 40)
        XCTAssertTrue(hint.isDeload)
        XCTAssertFalse(hint.canDismissStall)
        XCTAssertFalse(hint.isStepUp)
        XCTAssertEqual(profile.setLog, history)
        profile.recordSet(week: week + 1, day: day, exercise: exercise, index: 0, reps: top, weight: 40)
        XCTAssertEqual(profile.accessoryHint(for: exercise, week: week + 1, day: day + 1)?.weight, 40)
        XCTAssertEqual(profile.accessoryStartingWeight(for: exercise.name, week: week + 1, day: day + 1, fallback: 40), 40)
        // Разгрузка не подавляет обычную прогрессию на других неделях.
        XCTAssertEqual(profile.accessoryHint(for: exercise, week: week + 2, day: day)?.weight, 52.5)
        profile.toggleDeloadWeek(false)
        XCTAssertEqual(profile.accessoryHint(for: exercise, week: week + 1, day: day)?.weight, 52.5)
    }

    func testDeloadStartedMidweekKeepsItsOriginalAccessoryBaselineInBackup() throws {
        let profile = texas()
        let (exercise, week, day) = try accessory(profile)
        let top = try XCTUnwrap(exercise.topReps)
        profile.recordSet(week: week, day: day, exercise: exercise, index: 0, reps: top, weight: 50)
        profile.toggleDeloadWeek(true, week: week)
        XCTAssertEqual(profile.accessoryHint(for: exercise, week: week, day: day + 1)?.weight, 40)
        // Перезаписали тот же подход уже на разгрузке — исходная база не теряется.
        profile.recordSet(week: week, day: day, exercise: exercise, index: 0, reps: top, weight: 40)
        XCTAssertEqual(profile.accessoryStartingWeight(for: exercise.name, week: week, day: day + 1, fallback: 40), 40)
        XCTAssertEqual(profile.accessoryHint(for: exercise, week: week + 1, day: day)?.weight, 50)
        let archive = try BackupService.archive(from: BackupService.export([profile], socialToken: nil))
        XCTAssertEqual(archive.profiles.first?.deloadAccessoryWeights?[ProgramProfile.weightStepKey(exercise.name)], 50)
    }

    /// Незакрытые подходы — не повод прибавлять, даже если в сделанных верх диапазона.
    func testAccessoryNeedsEverySetLogged() throws {
        let profile = texas()
        let (exercise, week, day) = try accessory(profile)
        let top = try XCTUnwrap(exercise.topReps)
        try XCTSkipIf(exercise.sets < 2)

        profile.recordSet(week: week, day: day, exercise: exercise, index: 0, reps: top, weight: 20)

        let next = try XCTUnwrap(profile.accessoryHint(for: exercise, week: week + 1, day: day))
        XCTAssertEqual(next.weight, 20)
        XCTAssertFalse(next.isStepUp)
    }

    func testAccessoryHintIsOffWhenSwitchedOff() throws {
        let profile = texas()
        let (exercise, week, day) = try accessory(profile)
        profile.accessoryProgressionEnabled = false

        XCTAssertNil(profile.accessoryHint(for: exercise, week: week, day: day))
    }

    /// Основные движения ведёт программа — подсказка им не нужна.
    func testMainLiftsHaveNoAccessoryHint() throws {
        let profile = texas()
        XCTAssertNil(profile.accessoryHint(for: try squat(profile), week: 1, day: 1))
    }

    /// «Всё по плану» на подсобке берёт вес прогрессии, а не пропускает её.
    func testAsPlannedUsesTheAccessoryWeight() throws {
        let profile = texas()
        let (exercise, week, day) = try accessory(profile)
        let top = try XCTUnwrap(exercise.topReps)
        for index in 0..<exercise.sets {
            profile.recordSet(week: week, day: day, exercise: exercise, index: index, reps: top, weight: 20)
        }

        profile.completeAsPlanned(week: week + 1, day: day)

        let entry = try XCTUnwrap(profile.setEntry(week: week + 1, day: day, exercise: exercise, index: 0))
        XCTAssertEqual(entry.weight, 20 + AccessoryHint.step)
    }


    func testMovingStartKeepsDatedWorkoutsAndXP() throws {
        let profile = texas()
        let date = Date(timeIntervalSince1970: 1_760_000_000)
        profile.recordSet(week: 1, day: 1, exercise: try squat(profile), index: 0, reps: 3, weight: 82)
        profile.toggleCompleted(week: 1, day: 1, now: date, durationSeconds: 2_400, effort: "7")
        let log = profile.completionLog
        let xp = Progression.xp(for: profile)

        profile.setCurrentWorkout(week: 2, day: 1)

        XCTAssertEqual(profile.completionLog, log)
        XCTAssertEqual(profile.lastCompletionDate, date)
        XCTAssertEqual(Progression.xp(for: profile), xp)
    }

    func testRestoringMissingDatesPreservesActualSetsAndExistingRecords() throws {
        let profile = texas()
        let day = Date(timeIntervalSince1970: 1_760_000_000)
        profile.toggleCompleted(week: 1, day: 1, now: day)
        let known = try XCTUnwrap(profile.completionLog.first)
        profile.setCurrentWorkout(week: 2, day: 1)
        let missing = try XCTUnwrap(profile.undatedWorkouts.first)
        let exercise = try XCTUnwrap(profile.plannedExercises(week: missing.week, day: missing.day).first)
        profile.recordSet(week: missing.week, day: missing.day, exercise: exercise, index: 0, reps: 4, weight: 87)
        let sets = profile.setLog
        XCTAssertEqual(profile.completionLog, [known], "Редактирование подхода не должно подставлять сегодняшнюю дату")

        let recoveredDate = day.addingTimeInterval(86_400)
        let dates = [known.key: recoveredDate, missing.id: recoveredDate]
        XCTAssertEqual(profile.restoreWorkoutDates(dates, now: recoveredDate), 1)
        XCTAssertEqual(profile.restoreWorkoutDates(dates, now: recoveredDate), 0)
        XCTAssertEqual(profile.completionLog.first, known)
        XCTAssertEqual(profile.completionLog.last?.date, recoveredDate)
        XCTAssertNil(profile.completionLog.last?.squat)
        XCTAssertEqual(profile.setLog, sets)
        XCTAssertGreaterThan(Progression.xp(for: profile), 0)
    }

    // MARK: - История по старым отметкам

    func testBackfillFillsCompletedDaysWithPlannedWeights() throws {
        let profile = texas()
        let exercise = try squat(profile)
        guard case .kilograms(let planned) = exercise.load else { return XCTFail("присед должен идти в килограммах") }

        profile.toggleCompleted(week: 1, day: 1)
        XCTAssertEqual(profile.backfillableWorkouts, 1)

        XCTAssertEqual(profile.backfillHistoryFromMarks(), 1)

        let entry = try XCTUnwrap(profile.setEntry(week: 1, day: 1, exercise: exercise, index: 0))
        XCTAssertEqual(entry.weight, planned)
        XCTAssertEqual(profile.entries(week: 1, day: 1, exercise: exercise).count, exercise.sets)
        // Заполнять больше нечего — предложение уходит.
        XCTAssertEqual(profile.backfillableWorkouts, 0)
    }

    /// Настоящие числа человека дороже плановых — их не трогаем.
    func testBackfillNeverOverwritesRealEntries() throws {
        let profile = texas()
        let exercise = try squat(profile)
        profile.recordSet(week: 1, day: 1, exercise: exercise, index: 0, reps: 3, weight: 60)
        profile.toggleCompleted(week: 1, day: 1)

        profile.backfillHistoryFromMarks()

        let entry = try XCTUnwrap(profile.setEntry(week: 1, day: 1, exercise: exercise, index: 0))
        XCTAssertEqual(entry.weight, 60)
        XCTAssertEqual(entry.reps, 3)
    }

    /// Неотмеченный день выдумывать нечего.
    func testBackfillIgnoresUntouchedDays() {
        let profile = texas()
        XCTAssertEqual(profile.backfillableWorkouts, 0)
        XCTAssertEqual(profile.backfillHistoryFromMarks(), 0)
        XCTAssertTrue(profile.setLog.isEmpty)
    }

    /// Половина точек — половина записей: приписывать недоделанное нельзя.
    func testBackfillFollowsPartialDots() throws {
        let profile = texas()
        let exercise = try squat(profile)
        _ = profile.toggleSet(week: 1, day: 1, exercise: exercise, index: 1)
        XCTAssertEqual(profile.completedSets(week: 1, day: 1, exercise: exercise), 2)

        profile.backfillHistoryFromMarks()

        XCTAssertEqual(profile.entries(week: 1, day: 1, exercise: exercise).count, 2)
    }

    // MARK: - Выгрузка

    func testCSVHasHeaderAndOneRowPerSet() throws {
        let profile = texas()
        let exercise = try squat(profile)
        profile.recordSet(week: 1, day: 1, exercise: exercise, index: 0, reps: 5, weight: 80)
        profile.recordSet(week: 1, day: 1, exercise: exercise, index: 1, reps: 5, weight: 82.5)

        let rows = CSVExport.text(for: [profile]).split(separator: "\r\n")
        XCTAssertEqual(rows.count, 3)
        XCTAssertTrue(rows[0].hasPrefix("Профиль;"))
        // Русская локаль Excel ждёт запятую в дробях, иначе вес станет текстом.
        XCTAssertTrue(rows[2].contains(";82,5;"), String(rows[2]))
    }

    func testCSVKeepsExtraSetsQuarterPlatesAndClosedCycles() throws {
        let profile = texas()
        let exercise = try squat(profile)
        profile.name = "A\rB"
        profile.recordSet(week: 1, day: 1, exercise: exercise, index: 109, reps: 3, weight: 56.25)
        let expected = ";110;3;56,25;168,75"
        XCTAssertTrue(CSVExport.text(for: [profile]).contains(expected))
        profile.startNewCycle(squat: 100, bench: 80, deadlift: 120)
        let text = CSVExport.text(for: [profile])
        XCTAssertTrue(text.contains("\"A\rB\";;1;1;1;"))
        XCTAssertTrue(text.contains(expected))
    }

    func testCSVQuotesNamesWithTheSeparator() throws {
        let profile = texas()
        profile.name = "Профиль; основной"
        profile.recordSet(week: 1, day: 1, exercise: try squat(profile), index: 0, reps: 5, weight: 80)

        let text = CSVExport.text(for: [profile])
        XCTAssertTrue(text.contains("\"Профиль; основной\""), text)
    }

    // MARK: - Напоминания

    func testRemindersAreScheduledForEveryTrainingDay() {
        let profile = texas()
        XCTAssertTrue(ReminderScheduler.plan(for: profile).isEmpty)

        profile.reminderEnabled = true
        profile.reminderHour = 19
        profile.reminderMinute = 30

        let requests = ReminderScheduler.plan(for: profile)
        XCTAssertEqual(requests.count, profile.weekdays.count)

        let trigger = requests.first?.trigger as? UNCalendarNotificationTrigger
        XCTAssertEqual(trigger?.dateComponents.hour, 19)
        XCTAssertEqual(trigger?.dateComponents.minute, 30)
        XCTAssertTrue(trigger?.repeats ?? false)
    }

    /// Утром потренировался — вечером «Сегодня тренировка» уже не приходит,
    /// а в следующие недели этот день напоминает как обычно.
    func testNoReminderTonightAfterMorningWorkout() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Moscow"))
        let monday = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 10, day: 19, hour: 9)))
        let profile = texas()
        profile.reminderEnabled = true
        profile.reminderHour = 19
        profile.reminderMinute = 0
        profile.scheduleWeekdays = [2, 4, 6]
        profile.completionLog = [CompletionRecord(key: "1-1", date: monday, week: 1, day: 1)]

        let requests = ReminderScheduler.plan(for: profile, now: monday, calendar: calendar)
        let mondays = requests.filter { $0.identifier.hasPrefix("strain-workout-2-") }
        XCTAssertEqual(mondays.count, 4)
        for request in mondays {
            let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
            XCTAssertFalse(trigger.repeats)
            let date = try XCTUnwrap(calendar.date(from: trigger.dateComponents))
            XCTAssertEqual(calendar.component(.weekday, from: date), 2)
            XCTAssertEqual(calendar.component(.hour, from: date), 19)
            XCTAssertGreaterThan(date, monday.addingTimeInterval(86_400))
        }
        // Среда и пятница — как обычно.
        XCTAssertEqual(requests.filter { ($0.trigger as? UNCalendarNotificationTrigger)?.repeats == true }.count, 2)

        // На следующий день понедельник снова повторяющийся.
        let tuesday = monday.addingTimeInterval(86_400)
        XCTAssertEqual(ReminderScheduler.plan(for: profile, now: tuesday, calendar: calendar).count, 3)
    }

    /// «Здоровье» доступно, только если профиль подписи выдаёт право на HealthKit.
    /// Сайдлоад с бесплатным Apple ID такого права не даёт.
    func testHealthEntitlementReadFromProvisioningProfile() {
        func provision(_ entitlements: String) -> Data {
            var data = Data([0x30, 0x82, 0x10, 0x00, 0x06, 0x09])
            data.append(Data("""
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0"><dict>
            <key>Name</key><string>Команда</string>
            <key>Entitlements</key><dict>\(entitlements)</dict>
            </dict></plist>
            """.utf8))
            data.append(Data([0xA0, 0x82, 0x0B]))
            return data
        }
        XCTAssertTrue(HealthKitService.provisionGrantsHealth(provision(
            "<key>application-identifier</key><string>ABC.com.texasprogram.app</string><key>com.apple.developer.healthkit</key><true/>"
        )))
        XCTAssertFalse(HealthKitService.provisionGrantsHealth(provision(
            "<key>application-identifier</key><string>ABC.com.texasprogram.app</string>"
        )))
        XCTAssertFalse(HealthKitService.provisionGrantsHealth(Data("не профиль".utf8)))
    }

    func testEditAndDeleteCompletedWorkoutUpdatesLogSetsAndNotes() throws {
        let profile = texas()
        let exercise = try squat(profile)
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let earlier = now.addingTimeInterval(-2 * 86_400)
        profile.recordSet(week: 1, day: 1, exercise: exercise, index: 0, reps: 5, weight: 100, now: now)
        profile.toggleCompleted(week: 1, day: 1, now: now, durationSeconds: 3600)

        let record = try XCTUnwrap(profile.completionLog.first)
        var editable = profile.editableExercises(for: record)
        let squatIdx = try XCTUnwrap(editable.firstIndex(where: { $0.id == exercise.id }))
        XCTAssertEqual(editable[squatIdx].sets, [SetEntry(reps: 5, weight: 100)])

        editable[squatIdx].sets = [
            SetEntry(reps: 5, weight: 105),
            SetEntry(reps: 5, weight: 107.5)
        ]
        profile.updateCompletedWorkout(
            record,
            date: earlier,
            durationMinutes: 55,
            note: "Хорошо пошло",
            exercises: editable,
            now: now
        )

        let updatedRecord = try XCTUnwrap(profile.completionLog.first)
        XCTAssertEqual(updatedRecord.durationSeconds, 3300)
        XCTAssertTrue(Calendar.current.isDate(updatedRecord.date, inSameDayAs: earlier))
        XCTAssertEqual(profile.workoutNotes[record.key], "Хорошо пошло")
        XCTAssertEqual(profile.entries(week: 1, day: 1, exercise: exercise).map(\.entry), [
            SetEntry(reps: 5, weight: 105),
            SetEntry(reps: 5, weight: 107.5)
        ])

        profile.deleteCompletedWorkout(updatedRecord)
        XCTAssertTrue(profile.completionLog.isEmpty)
        XCTAssertFalse(profile.isCompleted(week: 1, day: 1))
        XCTAssertTrue(profile.entries(week: 1, day: 1, exercise: exercise).isEmpty)
        XCTAssertNil(profile.workoutNotes[record.key])
    }
}
