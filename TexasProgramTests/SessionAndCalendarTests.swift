import XCTest
@testable import TexasProgram

/// Активная тренировка, подходы сверх плана, отмена сессии, склонения и календарь серии.
final class SessionAndCalendarTests: XCTestCase {

    func testSessionDeloadsAccessoriesWithProgressionEnabled() throws {
        try checkAccessoryDeload(progression: true)
    }

    func testSessionDeloadsAccessoriesWithProgressionDisabled() throws {
        try checkAccessoryDeload(progression: false)
    }

    private func checkAccessoryDeload(progression: Bool) throws {
        let profile = texas()
        profile.accessoryProgressionEnabled = progression
        let day = try XCTUnwrap(profile.workoutPlan.weeks.first?.days.first { $0.exercises.contains { $0.needsOwnWeight } })
        let accessory = try XCTUnwrap(day.exercises.first { $0.needsOwnWeight })
        let top = try XCTUnwrap(accessory.topReps)
        for index in 0..<accessory.sets {
            profile.recordSet(week: 1, day: day.number, exercise: accessory, index: index, reps: top, weight: 50)
        }
        profile.toggleDeloadWeek(true, week: 2)
        let workout = try XCTUnwrap(profile.schedule.allPending.first { $0.week == 2 && $0.day.number == day.number })
        let manager = WorkoutSessionManager.shared
        manager.startWorkout(workout: workout, profile: profile)
        defer { manager.discardWorkout(profile: profile) }
        let state = try XCTUnwrap(manager.exercises.first { $0.prescription.name == accessory.name })
        XCTAssertTrue(state.sets.allSatisfy { $0.weight == 40 })
        // Уже сниженные в плане килограммы не снижаются повторно при старте.
        for exercise in manager.exercises {
            if case .kilograms(let planned) = exercise.prescription.load, exercise.prescription.benchSession == nil {
                XCTAssertTrue(exercise.sets.allSatisfy { $0.weight == planned })
            }
        }
    }

    private func texas() -> ProgramProfile { ProgramProfile(input: .demo) }

    private func squat(_ profile: ProgramProfile, week: Int = 1, day: Int = 1) throws -> ExercisePrescription {
        try XCTUnwrap(profile.workoutPlan.weeks.first { $0.number == week }?
            .days.first { $0.number == day }?.exercises.first { $0.name == "Приседания" })
    }

    override func tearDown() {
        // Менеджер — синглтон: следующая проверка должна начинать с пустой сессии.
        WorkoutSessionManager.shared.resetForTesting()
        super.tearDown()
    }

    // MARK: - Подходы сверх плана

    func testExtraSetBeyondPlanReachesHistory() throws {
        let profile = texas()
        let exercise = try squat(profile)
        let extra = exercise.sets // номер первого подхода сверх плана
        profile.recordSet(week: 1, day: 1, exercise: exercise, index: extra, reps: 3, weight: 90)

        let entries = profile.entries(week: 1, day: 1, exercise: exercise)
        XCTAssertEqual(entries.map(\.index), [extra])
        XCTAssertEqual(profile.history(forExerciseNamed: "Приседания").first?.best, 90)
    }

    // MARK: - Отмена сессии

    func testRestoreKeepsDayCompletedBeforeSession() throws {
        let profile = texas()
        let exercise = try squat(profile)
        profile.recordSet(week: 1, day: 1, exercise: exercise, index: 0, reps: 5, weight: 80)
        profile.toggleCompleted(week: 1, day: 1)
        let before = profile.snapshotDay(week: 1, day: 1)

        // Сессия по закрытому дню: записали ещё подход, потом отменили.
        profile.recordSet(week: 1, day: 1, exercise: exercise, index: 1, reps: 5, weight: 100)
        profile.restoreDay(before, week: 1, day: 1)

        XCTAssertTrue(profile.isCompleted(week: 1, day: 1), "отмена не должна снимать отметку дня")
        XCTAssertEqual(profile.completionLog.filter { $0.week == 1 && $0.day == 1 }.count, 1)
        XCTAssertNil(profile.setEntry(week: 1, day: 1, exercise: exercise, index: 1))
        XCTAssertEqual(profile.setEntry(week: 1, day: 1, exercise: exercise, index: 0)?.weight, 80)
    }

    func testRestoreDoesNotTouchOtherDays() throws {
        let profile = texas()
        let monday = try squat(profile, week: 1, day: 1)
        let nextWeek = try squat(profile, week: 2, day: 1)
        let snapshot = profile.snapshotDay(week: 1, day: 1)

        profile.recordSet(week: 1, day: 1, exercise: monday, index: 0, reps: 5, weight: 80)
        profile.recordSet(week: 2, day: 1, exercise: nextWeek, index: 0, reps: 5, weight: 85)
        profile.restoreDay(snapshot, week: 1, day: 1)

        XCTAssertNil(profile.setEntry(week: 1, day: 1, exercise: monday, index: 0))
        XCTAssertEqual(profile.setEntry(week: 2, day: 1, exercise: nextWeek, index: 0)?.weight, 85)
    }

    // MARK: - Активная тренировка

    func testSessionHasAsManySetsAsPlanned() throws {
        let profile = texas()
        let workout = try XCTUnwrap(profile.schedule.focus)
        let manager = WorkoutSessionManager.shared
        manager.startWorkout(workout: workout, profile: profile)

        let planned = profile.exercises(for: workout).map { max($0.sets, 1) }
        XCTAssertEqual(manager.exercises.map(\.sets.count), planned)
    }

    /// Подходы, отмеченные до старта, приходят в тренировку отмеченными, а не пустыми.
    func testSessionPicksUpSetsLoggedBeforeStart() throws {
        let profile = texas()
        let manager = WorkoutSessionManager.shared
        let workout = try XCTUnwrap(profile.schedule.focus)
        let first = try XCTUnwrap(profile.exercises(for: workout).first { $0.sets > 0 })
        profile.recordSet(week: workout.week, day: workout.day.number, exercise: first, index: 0, reps: 4, weight: 77.5)

        manager.startWorkout(workout: workout, profile: profile)
        let state = try XCTUnwrap(manager.exercises.first { $0.prescription.id == first.id })
        XCTAssertTrue(state.sets[0].isDone)
        XCTAssertEqual(state.sets[0].weight, 77.5)
        XCTAssertEqual(state.sets[0].reps, 4)
        XCTAssertFalse(state.sets.dropFirst().contains(where: \.isDone))
    }

    /// Сменили профиль посреди тренировки — в новый ничего не пишется,
    /// а вернулись — тренировка снова на месте.
    /// Тренировку по расписанию на другой день начали сегодня — в заголовке сегодняшний
    /// день недели («СРЕДА · ДЕНЬ 3»), а не плановый («ПЯТНИЦА · ДЕНЬ 3»).
    func testEarlyWorkoutShowsTodaysWeekday() throws {
        let profile = texas()
        let manager = WorkoutSessionManager.shared
        let calendar = WorkoutScheduler.trainingCalendar()
        let today = calendar.startOfDay(for: Date())
        guard let future = profile.schedule.allPending.first(where: { $0.date > today }) else { return }
        manager.startWorkout(workout: future, profile: profile)
        defer { manager.discardWorkout(profile: profile) }
        let active = try XCTUnwrap(manager.activeWorkout)
        XCTAssertEqual(active.id, future.id)
        XCTAssertEqual(active.weekday, calendar.component(.weekday, from: Date()))
        XCTAssertTrue(active.fullTitle.hasPrefix(RuDate.full(weekday: active.weekday).uppercased()))
    }

    func testSwitchingProfileDetachesSession() throws {
        let owner = texas()
        let other = texas()
        let manager = WorkoutSessionManager.shared
        let workout = try XCTUnwrap(owner.schedule.focus)
        manager.startWorkout(workout: workout, profile: owner)

        manager.detachIfOtherProfile(other)
        XCTAssertFalse(manager.isRunning)

        manager.restoreIfNeeded(for: owner)
        XCTAssertEqual(manager.activeWorkout?.id, workout.id)
    }

    func testElapsedTimeCountsFromStartNotTicks() throws {
        let profile = texas()
        let manager = WorkoutSessionManager.shared
        manager.startWorkout(workout: try XCTUnwrap(profile.schedule.focus), profile: profile)

        // Телефон пролежал заблокированным 40 минут — таймер за это время не тикал.
        XCTAssertEqual(manager.elapsed(at: manager.startDate.addingTimeInterval(40 * 60)), 40 * 60)
    }

    func testStartingAnotherWorkoutAsksInsteadOfReplacing() throws {
        let profile = texas()
        let pending = profile.schedule.allPending
        XCTAssertGreaterThan(pending.count, 1)
        let manager = WorkoutSessionManager.shared

        manager.requestStart(workout: pending[0], profile: profile)
        manager.requestStart(workout: pending[1], profile: profile)

        XCTAssertEqual(manager.activeWorkout?.id, pending[0].id, "текущая тренировка не должна пропасть")
        XCTAssertEqual(manager.pendingWorkout?.id, pending[1].id)
        XCTAssertTrue(manager.showingReplaceConfirm)

        manager.confirmReplace(profile: profile)
        XCTAssertEqual(manager.activeWorkout?.id, pending[1].id)
        XCTAssertNil(manager.pendingWorkout)
    }

    /// Шаблон, начатый поверх идущей тренировки, и «Закрыть» в вопросе: заготовка
    /// свободной тренировки не должна остаться висеть в профиле.
    func testDismissingTemplateReplaceDropsFreeWorkout() throws {
        let profile = texas()
        let manager = WorkoutSessionManager.shared
        let current = try XCTUnwrap(profile.schedule.allPending.first)
        manager.requestStart(workout: current, profile: profile)
        manager.startTemplate(TemplateCatalog.all[0], profile: profile)
        XCTAssertEqual(manager.pendingWorkout?.week, ProgramProfile.freeWeek)
        XCTAssertEqual(profile.freeWorkouts.count, 1)

        manager.dismissReplace()
        XCTAssertNil(manager.pendingWorkout)
        XCTAssertTrue(profile.freeWorkouts.isEmpty)
        XCTAssertEqual(manager.activeWorkout?.id, current.id, "текущая тренировка не должна пропасть")
    }

    func testEditingDoneSetRewritesEntry() throws {
        let profile = texas()
        let workout = try XCTUnwrap(profile.schedule.focus)
        let manager = WorkoutSessionManager.shared
        manager.startWorkout(workout: workout, profile: profile)
        let timer = RestTimer()

        manager.toggleSetDone(exIdx: 0, sIdx: 0, profile: profile, restTimer: timer)
        manager.setWeight(77.5, exIdx: 0, sIdx: 0, profile: profile)
        timer.stop()

        let exercise = manager.exercises[0].prescription
        XCTAssertEqual(profile.setEntry(week: workout.week, day: workout.day.number, exercise: exercise, index: 0)?.weight, 77.5)
    }

    /// Тренировка, где у первого упражнения несколько подходов: ближайшая по дате
    /// зависит от дня недели, и в силовой день там один подход — удалять нечего.
    private func workoutWithSeveralSets(_ profile: ProgramProfile) throws -> ScheduledWorkout {
        try XCTUnwrap(profile.schedule.allPending.first { (profile.exercises(for: $0).first?.sets ?? 0) > 1 })
    }

    func testAddSetAfterDeleteGetsFreshIndex() throws {
        let profile = texas()
        let manager = WorkoutSessionManager.shared
        manager.startWorkout(workout: try workoutWithSeveralSets(profile), profile: profile)
        let before = manager.exercises[0].sets.map(\.index)
        XCTAssertGreaterThan(before.count, 1)

        manager.deleteSet(exIdx: 0, sIdx: 0, profile: profile)
        manager.addSet(to: 0, profile: profile)

        let indexes = manager.exercises[0].sets.map(\.index)
        XCTAssertEqual(Set(indexes).count, indexes.count, "номера подходов не должны повторяться")
        XCTAssertEqual(indexes.last, (before.max() ?? 0) + 1)
    }

    func testDeletingDoneSetClearsItsEntry() throws {
        let profile = texas()
        let workout = try workoutWithSeveralSets(profile)
        let manager = WorkoutSessionManager.shared
        manager.startWorkout(workout: workout, profile: profile)
        let timer = RestTimer()
        manager.toggleSetDone(exIdx: 0, sIdx: 0, profile: profile, restTimer: timer)
        timer.stop()
        let exercise = manager.exercises[0].prescription
        XCTAssertNotNil(profile.setEntry(week: workout.week, day: workout.day.number, exercise: exercise, index: 0))

        manager.deleteSet(exIdx: 0, sIdx: 0, profile: profile)
        XCTAssertNil(profile.setEntry(week: workout.week, day: workout.day.number, exercise: exercise, index: 0))
    }

    func testLastSetCannotBeDeleted() throws {
        let profile = texas()
        let manager = WorkoutSessionManager.shared
        manager.startWorkout(workout: try XCTUnwrap(profile.schedule.focus), profile: profile)
        while manager.exercises[0].sets.count > 1 { manager.deleteSet(exIdx: 0, sIdx: 0, profile: profile) }
        manager.deleteSet(exIdx: 0, sIdx: 0, profile: profile)
        XCTAssertEqual(manager.exercises[0].sets.count, 1)
    }

    func testMoveExerciseKeepsEveryExercise() throws {
        let profile = texas()
        let manager = WorkoutSessionManager.shared
        // Тренировка, где упражнений хватает для перестановки: ближайшая по дате
        // зависит от дня недели, и по вторникам в ней их меньше трёх.
        let workout = try XCTUnwrap(profile.schedule.allPending.first { profile.exercises(for: $0).count > 2 })
        manager.startWorkout(workout: workout, profile: profile)
        let ids = manager.exercises.map(\.id)
        XCTAssertGreaterThan(ids.count, 2)

        manager.moveExercise(from: 0, to: 2)
        XCTAssertEqual(manager.exercises[2].id, ids[0])
        XCTAssertEqual(Set(manager.exercises.map(\.id)), Set(ids))
    }

    func testApplyPreviousCopiesLastTime() throws {
        let profile = texas()
        let pending = profile.schedule.allPending
        let first = try XCTUnwrap(pending.first)
        let manager = WorkoutSessionManager.shared
        // Прошлая тренировка этого движения.
        let squat = try XCTUnwrap(profile.exercises(for: first).first { $0.name == "Приседания" })
        let other = try XCTUnwrap(pending.dropFirst().first { profile.exercises(for: $0).contains { $0.name == "Приседания" } })
        profile.recordSet(week: first.week, day: first.day.number, exercise: squat, index: 0, reps: 4, weight: 92.5)
        profile.toggleCompleted(week: first.week, day: first.day.number)

        manager.startWorkout(workout: other, profile: profile)
        let exIdx = try XCTUnwrap(manager.exercises.firstIndex { $0.prescription.name == "Приседания" })
        XCTAssertEqual(manager.exercises[exIdx].sets[0].previous?.weight, 92.5)

        manager.applyPrevious(exIdx: exIdx, sIdx: 0, profile: profile)
        XCTAssertEqual(manager.exercises[exIdx].sets[0].weight, 92.5)
        XCTAssertEqual(manager.exercises[exIdx].sets[0].reps, 4)
    }

    func testRestFollowsOnlyTheSetThatStartedIt() throws {
        let profile = texas()
        let manager = WorkoutSessionManager.shared
        let timer = RestTimer()
        defer { timer.stop() }
        manager.startWorkout(workout: try workoutWithSeveralSets(profile), profile: profile)
        manager.restTimer = timer
        func toggle(_ index: Int) {
            manager.toggleSetDone(exIdx: 0, sIdx: index, profile: profile, restTimer: timer)
        }
        toggle(0)
        toggle(1)
        toggle(0)
        XCTAssertTrue(timer.isRunning)
        toggle(1)
        XCTAssertFalse(timer.isRunning)
        toggle(0)
        timer.start(90)
        toggle(0)
        XCTAssertTrue(timer.isRunning)
        toggle(0)
        manager.deleteSet(exIdx: 0, sIdx: 0, profile: profile)
        XCTAssertFalse(timer.isRunning)
    }

    func testHealthIntervalUsesSessionStartOrManualEnd() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let start = now.addingTimeInterval(-2000)
        let active = ProgramProfile.healthInterval(now: now, trainingDate: start, durationSeconds: 1800)
        XCTAssertEqual(active.start, start)
        XCTAssertEqual(active.end, start.addingTimeInterval(1800))
        let manual = ProgramProfile.healthInterval(now: now, trainingDate: nil, durationSeconds: 1800)
        XCTAssertEqual(manual.end, now)
        XCTAssertEqual(manual.start, now.addingTimeInterval(-1800))
    }

    func testExpiredFreeWorkoutClearsItsSetLog() throws {
        let profile = texas()
        let manager = WorkoutSessionManager.shared
        let timer = RestTimer()
        defer { timer.stop() }
        manager.startTemplate(TemplateCatalog.all[0], profile: profile)
        manager.toggleSetDone(exIdx: 0, sIdx: 0, profile: profile, restTimer: timer)
        XCTAssertFalse(profile.setLog.isEmpty)
        manager.startDate = Date().addingTimeInterval(-25 * 3600)
        XCTAssertTrue(manager.writeNow())
        manager.forgetForTesting()
        manager.restoreIfNeeded(for: profile)
        XCTAssertTrue(profile.freeWorkouts.isEmpty)
        XCTAssertTrue(profile.setLog.isEmpty)
        XCTAssertTrue(profile.setProgress.isEmpty)
    }

    func testSessionSurvivesRelaunch() throws {
        let profile = texas()
        let workout = try XCTUnwrap(profile.schedule.focus)
        let manager = WorkoutSessionManager.shared
        manager.startWorkout(workout: workout, profile: profile)
        manager.setWeight(81, exIdx: 0, sIdx: 0, profile: profile)
        manager.moveExercise(from: 0, to: 1)
        manager.stopwatchStart = Date(timeIntervalSince1970: 1_800_000_000)
        manager.stopwatchBank = 42
        manager.publishToFeed = false
        manager.writeNow()
        manager.publishToFeed = true
        manager.stopwatchStart = nil
        manager.stopwatchBank = 0
        let saved = manager.exercises

        // Как будто приложение выгрузили: память пустая, файл остался.
        manager.forgetForTesting()
        XCTAssertFalse(manager.isRunning)
        manager.restoreIfNeeded(for: profile)

        XCTAssertEqual(manager.activeWorkout?.id, workout.id)
        XCTAssertEqual(manager.exercises, saved)
        XCTAssertFalse(manager.publishToFeed)
        XCTAssertEqual(manager.stopwatchBank, 42)
        XCTAssertEqual(manager.stopwatchStart, Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertFalse(manager.isPresented, "поднятая тренировка открывается свёрнутой")
    }

    func testPartialWarmUpSurvivesReorderingAndRelaunch() throws {
        let profile = texas()
        let workout = try workoutWithSeveralSets(profile)
        let manager = WorkoutSessionManager.shared
        manager.startWorkout(workout: workout, profile: profile)
        let index = try XCTUnwrap(manager.exercises.firstIndex { !$0.warmUpSteps.isEmpty })
        let exercise = manager.exercises[index]
        let step = try XCTUnwrap(exercise.warmUpSteps.first)
        XCTAssertGreaterThan(exercise.warmUpSteps.count, 1)

        manager.toggleWarmUp(step, exerciseID: exercise.id)
        manager.moveExercise(from: index, to: index == 0 ? 1 : 0)
        XCTAssertEqual(manager.exercises.first { $0.id == exercise.id }?.completedWarmUp, Set([step]))
        manager.minimize()
        manager.forgetForTesting()
        manager.restoreIfNeeded(for: profile)

        XCTAssertEqual(manager.exercises.first { $0.id == exercise.id }?.completedWarmUp, Set([step]))
        XCTAssertEqual(manager.totalCompletedSets, 0)
        XCTAssertEqual(manager.totalTonnage, 0)
        let restoredIndex = try XCTUnwrap(manager.exercises.firstIndex { $0.id == exercise.id })
        let timer = RestTimer()
        defer { timer.stop() }
        manager.toggleSetDone(exIdx: restoredIndex, sIdx: 0, profile: profile, restTimer: timer)
        manager.toggleSetDone(exIdx: restoredIndex, sIdx: 0, profile: profile, restTimer: timer)
        XCTAssertEqual(manager.exercises[restoredIndex].completedWarmUp, Set([step]))
        manager.toggleWarmUp(step, exerciseID: exercise.id)
        XCTAssertEqual(manager.exercises.first { $0.id == exercise.id }?.completedWarmUp, Set<WarmUp.Step>())
        manager.discardWorkout(profile: profile)
        manager.startWorkout(workout: workout, profile: profile)
        XCTAssertNil(manager.exercises.first { $0.id == exercise.id }?.completedWarmUp)
    }

    func testSparseEntryAndQuickMarkSurviveWithoutInventingWeights() throws {
        let profile = texas()
        let workout = try workoutWithSeveralSets(profile)
        let exercise = try XCTUnwrap(profile.exercises(for: workout).first)
        profile.recordSet(week: workout.week, day: workout.day.number, exercise: exercise,
                          index: 1_000_000, reps: 7, weight: 87.5, completedCount: 2)
        let manager = WorkoutSessionManager.shared
        manager.startWorkout(workout: workout, profile: profile)
        let rows = manager.exercises[0].sets
        XCTAssertEqual(rows.count, exercise.sets + 1)
        XCTAssertEqual(rows.first?.countOnly, true)
        XCTAssertEqual(rows.last?.index, 1_000_000)
        XCTAssertEqual(manager.totalTonnage, 87.5 * 7)
        manager.finishWorkout(profile: profile)
        XCTAssertNil(profile.setEntry(week: workout.week, day: workout.day.number, exercise: exercise, index: 0))
        XCTAssertEqual(profile.entries(week: workout.week, day: workout.day.number, exercise: exercise).map(\.entry.weight), [87.5])
    }

    func testFinishingFutureBenchDayUsesAndUndoesItsAssignedWave() throws {
        let profile = ProgramProfile(upperLowerInput: .demo)
        let workouts = profile.schedule.allPending.filter { $0.benchSession != nil }
        let first = try XCTUnwrap(workouts.first)
        let later = try XCTUnwrap(workouts.dropFirst().first)
        let manager = WorkoutSessionManager.shared
        manager.startWorkout(workout: later, profile: profile)
        manager.finishWorkout(profile: profile)
        XCTAssertEqual(profile.completedBenchSessions, [2])
        XCTAssertEqual(Array(profile.schedule.allPending.compactMap(\.benchSession).prefix(2)), [1, 3])
        profile.toggleCompleted(week: first.week, day: first.day.number, scheduledBench: 1)
        profile.toggleCompleted(week: first.week, day: first.day.number)
        XCTAssertEqual(profile.completedBenchSessions, [2])
    }

    func testBenchWaveUsesPlannedWeightAndRepsForEachSet() throws {
        let profile = ProgramProfile(upperLowerInput: .demo)
        let workout = try XCTUnwrap(profile.schedule.allPending.first { $0.benchSession == 1 })
        let wave = try XCTUnwrap(profile.benchWave.first { $0.id == 1 })
        let manager = WorkoutSessionManager.shared
        manager.startWorkout(workout: workout, profile: profile)

        let bench = try XCTUnwrap(manager.exercises.first { $0.prescription.benchSession == 1 })
        XCTAssertEqual(bench.sets.map(\.weight), wave.sets.map(\.weight))
        XCTAssertEqual(bench.sets.map(\.reps), wave.sets.compactMap { Int($0.reps) })
    }

    func testEditingOutOfOrderSetUpdatesRecordAndCount() throws {
        let profile = texas()
        let workout = try workoutWithSeveralSets(profile)
        let manager = WorkoutSessionManager.shared
        manager.startWorkout(workout: workout, profile: profile)
        let exercise = manager.exercises[0].prescription
        manager.exercises[0].bestBefore = 80
        let timer = RestTimer()
        defer { timer.stop() }

        manager.setWeight(90, exIdx: 0, sIdx: 1, profile: profile)
        manager.toggleSetDone(exIdx: 0, sIdx: 1, profile: profile, restTimer: timer)
        XCTAssertTrue(manager.exercises[0].sets[1].isRecord)
        XCTAssertEqual(profile.completedSets(week: workout.week, day: workout.day.number, exercise: exercise), 1)
        manager.setWeight(75, exIdx: 0, sIdx: 1, profile: profile)
        XCTAssertFalse(manager.exercises[0].sets[1].isRecord)
        XCTAssertEqual(profile.completedSets(week: workout.week, day: workout.day.number, exercise: exercise), 1)
    }

    func testWorkoutNoteDraftSurvivesRelaunchAndClearsOldNoteOnFinish() throws {
        let profile = texas()
        let workout = try XCTUnwrap(profile.schedule.focus)
        let manager = WorkoutSessionManager.shared
        profile.setNote("старая заметка", week: workout.week, day: workout.day.number)
        manager.startWorkout(workout: workout, profile: profile)
        manager.noteText = ""
        manager.writeNow()
        manager.forgetForTesting()
        manager.restoreIfNeeded(for: profile)

        XCTAssertEqual(manager.noteText, "")
        XCTAssertEqual(profile.note(week: workout.week, day: workout.day.number), "старая заметка")
        manager.finishWorkout(profile: profile)
        XCTAssertEqual(profile.note(week: workout.week, day: workout.day.number), "")
    }

    func testFinishingAfterMidnightRecordsDayWorkoutStarted() throws {
        let profile = texas()
        let workout = try XCTUnwrap(profile.schedule.focus)
        let calendar = WorkoutScheduler.trainingCalendar()
        let started = calendar.startOfDay(for: Date()).addingTimeInterval(-60)
        let manager = WorkoutSessionManager.shared
        manager.startWorkout(workout: workout, profile: profile, now: started)
        manager.finishWorkout(profile: profile, customDuration: 20 * 60)

        let record = try XCTUnwrap(profile.completionLog.first { $0.week == workout.week && $0.day == workout.day.number })
        XCTAssertEqual(record.date, started)
        XCTAssertEqual(record.durationSeconds, 20 * 60)
    }

    func testSavedSessionOfAnotherProfileIsIgnored() throws {
        let profile = texas()
        let manager = WorkoutSessionManager.shared
        manager.startWorkout(workout: try XCTUnwrap(profile.schedule.focus), profile: profile)
        manager.writeNow()
        manager.forgetForTesting()

        manager.restoreIfNeeded(for: texas())
        XCTAssertFalse(manager.isRunning)
    }


    func testRestTimerStopsWhenLeavingWorkout() throws {
        let profile = texas()
        let second = texas()
        let manager = WorkoutSessionManager.shared
        let timer = RestTimer()
        manager.restTimer = timer
        defer {
            timer.stop()
            manager.restTimer = nil
        }

        manager.startWorkout(workout: try XCTUnwrap(profile.schedule.focus), profile: profile)
        timer.start(180)
        manager.minimize()
        XCTAssertTrue(timer.isRunning)
        manager.detachIfOtherProfile(second)
        XCTAssertFalse(timer.isRunning)

        manager.restoreIfNeeded(for: profile)
        timer.start(180)
        manager.discardWorkout(profile: profile)
        XCTAssertFalse(timer.isRunning)
    }

    func testOtherProfileCannotModifyOrCloseActiveSession() throws {
        let owner = texas()
        let other = texas()
        let manager = WorkoutSessionManager.shared
        let workout = try workoutWithSeveralSets(owner)
        manager.startWorkout(workout: workout, profile: owner)
        let timer = RestTimer()
        defer { timer.stop() }
        manager.toggleSetDone(exIdx: 0, sIdx: 0, profile: other, restTimer: timer)
        XCTAssertEqual(manager.totalCompletedSets, 0)
        XCTAssertTrue(other.setLog.isEmpty)
        manager.discardWorkout(profile: other)
        XCTAssertTrue(manager.owns(workout, profile: owner))
        manager.finishWorkout(profile: other)
        XCTAssertTrue(manager.owns(workout, profile: owner))
        manager.discardWorkout(profile: owner)
        XCTAssertFalse(manager.isRunning)
    }

    func testEachProfileKeepsItsOwnActiveSession() throws {
        let first = texas()
        let second = texas()
        let manager = WorkoutSessionManager.shared
        manager.startWorkout(workout: try XCTUnwrap(first.schedule.focus), profile: first)
        manager.setWeight(81, exIdx: 0, sIdx: 0, profile: first)

        manager.detachIfOtherProfile(second)
        manager.startWorkout(workout: try XCTUnwrap(second.schedule.focus), profile: second)
        manager.setWeight(93, exIdx: 0, sIdx: 0, profile: second)

        manager.detachIfOtherProfile(first)
        manager.restoreIfNeeded(for: first)
        XCTAssertEqual(manager.exercises.first?.sets.first?.weight, 81.0)
        manager.discardWorkout(profile: first)

        manager.restoreIfNeeded(for: second)
        XCTAssertEqual(manager.exercises.first?.sets.first?.weight, 93.0)
    }

    // MARK: - Перестановка

    func testReorderShiftsNeighboursTowardsTheGap() {
        let reorder = ExerciseReorder()
        let step = ExerciseReorder.rowHeight + ExerciseReorder.spacing
        reorder.begin(id: "b", index: 1)
        // Потянули вниз на две строки с хвостиком — место третье по счёту (индекс 3).
        reorder.update(translation: step * 2.2, count: 5)

        XCTAssertEqual(reorder.offset(for: "b", index: 1), step * 2.2, accuracy: 0.001, "схваченная едет за пальцем")
        XCTAssertEqual(reorder.offset(for: "a", index: 0), 0)
        XCTAssertEqual(reorder.offset(for: "c", index: 2), -step, "соседи между старым и новым местом поднимаются")
        XCTAssertEqual(reorder.offset(for: "d", index: 3), -step)
        XCTAssertEqual(reorder.offset(for: "e", index: 4), 0)
    }

    func testReorderTargetIsClampedToList() {
        let reorder = ExerciseReorder()
        let step = ExerciseReorder.rowHeight + ExerciseReorder.spacing
        reorder.begin(id: "a", index: 0)
        reorder.update(translation: -step * 3, count: 3)
        XCTAssertEqual(reorder.offset(for: "b", index: 1), 0, "выше первого места не уехать")
        reorder.update(translation: step * 10, count: 3)
        XCTAssertEqual(reorder.offset(for: "c", index: 2), -step, "ниже последнего тоже")
    }

    // MARK: - Картинки

    func testExerciseArtMatchesNames() {
        let cases: [(String, String)] = [
            ("Тяга", "deadlift"),
            ("Французский жим лёжа", "skull_crusher"),
            ("Разгибания ног в тренажёре", "leg_extension"),
            ("Разгибания на верхнем блоке", "pushdown"),
            ("Сгибания на скамье Скотта", "preacher_curl"),
            ("Разгибание голени сидя", "leg_extension"),
            ("Жим гантелей стоя", "ohp"),
            ("Приседания", "squat"), ("Фронтальный присед", "front_squat"), ("Присед с гирей", "goblet"),
            ("Становая тяга", "deadlift"), ("Румынская тяга", "rdl"), ("Тяга трэп-грифа", "deadlift"),
            ("Жим лёжа", "bench"), ("Жим на наклонной", "incline"), ("Жим штанги стоя", "ohp"),
            ("Жим гантелей лёжа", "db_bench_press"), ("Жим гантелей на наклонной", "db_incline_press"),
            ("Жим лёжа узким хватом", "close_grip_bench"), ("Жим штанги на скамье с обратным наклоном", "decline_bench_press"),
            ("Жим гантелей сидя", "seated_press"), ("Жим в тренажере", "bench"),
            ("Тяга штанги в наклоне", "row"), ("Тяга верхнего блока", "pulldown"), ("Тяга сидя в блоке", "cable_row"),
            ("Подтягивания", "pullup"), ("Отжимания на брусьях", "dips"), ("Махи в стороны", "lateral_raise"),
            ("Разведение гантелей в наклоне", "rear_delt_fly"), ("Разведение гантелей на наклонной", "db_incline_fly"),
            ("Разведение ног в тренажёре", "hip_abduction"), ("Сведение ног в тренажёре", "hip_adduction"),
            ("бицепс", "curl"), ("Трицепс", "pushdown"), ("Сгибание ног лёжа", "leg_curl"),
            ("Нордические сгибания", "nordic_curl"), ("Махи гирей", "kettlebell_swing"),
            ("Ролик для пресса", "ab_wheel"), ("Бёрпи", "burpee"), ("Скалолаз", "mountain_climber"),
            ("Подъём ног в висе", "hanging_raise"), ("Копенгагенская планка", "side_plank"), ("Икры", "calf"),
            ("Обратная гиперэкстензия", "hyperext"), ("Сгибания запястий со штангой", "wrist_curl"),
            ("Что-то своё", "generic"),
        ]
        for (name, key) in cases {
            XCTAssertEqual(ExerciseArt.key(for: name), key, name)
        }
    }

    // MARK: - Склонения

    func testRussianPlurals() {
        XCTAssertEqual(RuPlural.sets(1), "1 подход")
        XCTAssertEqual(RuPlural.sets(3), "3 подхода")
        XCTAssertEqual(RuPlural.sets(5), "5 подходов")
        XCTAssertEqual(RuPlural.sets(11), "11 подходов")
        XCTAssertEqual(RuPlural.sets(21), "21 подход")
        XCTAssertEqual(RuPlural.exercises(2), "2 упражнения")
        XCTAssertEqual(RuPlural.exercises(7), "7 упражнений")
    }

    // MARK: - Календарь серии

    func testMonthRowsStartOnMondayAndCoverTheMonth() throws {
        let calendar = WorkoutScheduler.trainingCalendar(Calendar(identifier: .gregorian))
        let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 10, day: 12)))
        let first = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 10, day: 1)))
        let monday = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 9, day: 28)))
        let rows = StreakCalendarSheet.weeks(of: date, calendar: calendar)

        XCTAssertTrue(rows.allSatisfy { $0.count == 7 })
        XCTAssertEqual(rows.first?.first, monday)
        XCTAssertEqual(rows.first?[3], first)
        XCTAssertEqual(rows.joined().filter { calendar.isDate($0, equalTo: date, toGranularity: .month) }.count, 31)
    }

    func testConfirmReplacePreservesTemplateRows() throws {
        let profile = texas()
        let manager = WorkoutSessionManager.shared
        let first = try XCTUnwrap(profile.schedule.allPending.first)
        manager.requestStart(workout: first, profile: profile)

        let template = WorkoutTemplate(
            name: "Свой шаблон",
            exercises: [
                TemplateExercise(name: "Приседания", restSeconds: 180, sets: [TemplateSet(weight: 112.5, reps: 6)])
            ]
        )
        manager.startTemplate(template, profile: profile)
        XCTAssertTrue(manager.showingReplaceConfirm)

        manager.confirmReplace(profile: profile)
        defer { manager.discardWorkout(profile: profile) }
        XCTAssertEqual(manager.exercises.count, 1)
        let row = try XCTUnwrap(manager.exercises.first)
        XCTAssertEqual(row.restSeconds, 180)
        XCTAssertEqual(row.sets.first?.weight, 112.5)
        XCTAssertEqual(row.sets.first?.reps, 6)
    }

    @MainActor
    func testDiscardWorkoutRestoresPlanEdits() throws {
        let profile = texas()
        let manager = WorkoutSessionManager.shared
        let workout = try XCTUnwrap(profile.schedule.allPending.first { profile.exercises(for: $0).count >= 2 })
        let originalEdits = profile.planEdits

        manager.startWorkout(workout: workout, profile: profile)
        let pair = Set(manager.exercises.prefix(2).map(\.id))
        manager.joinSuperset(pair, profile: profile)
        XCTAssertNotEqual(profile.planEdits, originalEdits)

        manager.discardWorkout(profile: profile)
        XCTAssertEqual(profile.planEdits, originalEdits)
    }

    func testStaleDetectionAndSuggestedDurationSurviveRelaunch() throws {
        let profile = texas()
        let workout = try XCTUnwrap(profile.schedule.focus)
        let manager = WorkoutSessionManager.shared
        let timer = RestTimer()
        defer { timer.stop() }

        let start = Date().addingTimeInterval(-3 * 3600)
        manager.startWorkout(workout: workout, profile: profile)
        manager.startDate = start
        XCTAssertFalse(manager.isStale(at: start.addingTimeInterval(3 * 3600)))

        manager.toggleSetDone(exIdx: 0, sIdx: 0, profile: profile, restTimer: timer)
        let activity = start.addingTimeInterval(40 * 60)
        manager.recordActivity(at: activity)
        manager.writeNow()

        XCTAssertFalse(manager.isStale(at: activity.addingTimeInterval(TimeInterval(WorkoutSessionManager.staleThresholdSeconds - 1))))
        let afterTwoHours = activity.addingTimeInterval(TimeInterval(WorkoutSessionManager.staleThresholdSeconds))
        XCTAssertTrue(manager.isStale(at: afterTwoHours))
        XCTAssertEqual(manager.suggestedDurationSeconds(at: afterTwoHours), 40 * 60 + WorkoutSessionManager.staleTailSeconds)

        manager.forgetForTesting()
        manager.restoreIfNeeded(for: profile)
        XCTAssertTrue(manager.isStale(at: afterTwoHours))
        XCTAssertEqual(manager.suggestedDurationSeconds(at: afterTwoHours), 40 * 60 + WorkoutSessionManager.staleTailSeconds)
    }

    func testMuscleRecoveryEffortParsesLeadingScore() throws {
        let now = Date()
        func makeProfile(effort: String) throws -> ProgramProfile {
            let profile = texas()
            let workout = try XCTUnwrap(profile.schedule.allPending.first)
            let squat = try XCTUnwrap(profile.exercises(for: workout).first)
            for idx in 0..<5 {
                profile.recordSet(week: workout.week, day: workout.day.number, exercise: squat, index: idx, reps: 5, weight: 100)
            }
            profile.toggleCompleted(week: workout.week, day: workout.day.number, now: now, effort: effort)
            return profile
        }

        let easy = MuscleRecoveryEngine.snapshot(for: try makeProfile(effort: "3/10"), now: now, checkinOverride: .some(nil))
        let hard = MuscleRecoveryEngine.snapshot(for: try makeProfile(effort: "9/10"), now: now, checkinOverride: .some(nil))

        XCTAssertGreaterThan(easy.state(for: .quads).recoveryPercent, hard.state(for: .quads).recoveryPercent)
    }

    func testRemovingRestoredSameDayCompletionClearsLastCompletionDate() {
        let profile = texas()
        let cal = Calendar.current
        let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        let evening = cal.date(bySettingHour: 19, minute: 0, second: 0, of: Date())!
        profile.toggleCompleted(week: 1, day: 1, now: noon)
        // Имитируем расхождение времени внутри того же дня (как после бэкапа или правки даты).
        profile.lastCompletionDate = evening

        profile.toggleCompleted(week: 1, day: 1, now: evening)
        XCTAssertNil(profile.lastCompletionDate)
    }
}

final class ProgressScreenTests: XCTestCase {
    func testProgressIncludesEveryWorkoutAndStartsWeekOnMonday() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 30, hour: 12)))
        let log = try (-10...1).map { offset in
            CompletionRecord(key: String(offset), date: try XCTUnwrap(calendar.date(byAdding: .day, value: offset, to: now)), week: 1, day: 1)
        }
        let weights = Dictionary(uniqueKeysWithValues: log.map { ($0.key, 100.0) })
        let week = ProgressVolumeSeries(records: log, tonnage: weights, period: "Эта неделя", now: now, calendar: calendar)
        XCTAssertEqual(week.records.map(\.key), ["0"])
        XCTAssertEqual(week.bars.map(\.1), [100])
        let quarter = ProgressVolumeSeries(records: log, tonnage: weights, period: "3 месяца", now: now, calendar: calendar)
        XCTAssertEqual(quarter.records.count, 11)
        XCTAssertEqual(quarter.bars.reduce(0) { $0 + $1.1 }, 1100)
        XCTAssertTrue(quarter.bars.contains { $0.1 == 0 })
    }

    @MainActor func testJournalNamesAndNotes() throws {
        let p = ProgramProfile(input: .demo)
        p.completionLog = [CompletionRecord(key: "1-1", date: Date(), week: 1, day: 1)]
        p.workoutNotes["1-1"] = "Стало проще"
        p.setLog["1-1|Zercher squat|0"] = SetEntry(reps: 5, weight: 60)
        let entry = try XCTUnwrap(JournalEntry.entries(for: p).first)
        XCTAssertTrue(entry.matches("SQUAT"))
        XCTAssertTrue(entry.matches("проще"))
        XCTAssertFalse(entry.matches("Жим"))
    }
}
