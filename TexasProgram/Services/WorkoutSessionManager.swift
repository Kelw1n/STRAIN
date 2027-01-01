import SwiftUI
import UserNotifications

// MARK: - Модели состояния сессии тренировки

struct ActiveSetState: Identifiable, Equatable, Codable {
    var id = UUID()
    /// Номер подхода в записях. После удаления подхода номера не сдвигаются:
    /// по ним лежат уже записанные факты.
    let index: Int
    /// Что было в прошлый раз в этом подходе — его можно подставить одним нажатием.
    var previous: SetEntry?
    var weight: Double
    var reps: Int
    var isDone: Bool
    var countOnly: Bool? = nil
    /// Подход побил лучший вес упражнения до этой тренировки.
    var isRecord: Bool = false

    var previousText: String {
        guard let previous else { return "—" }
        return "\(WeightFormat.plain(previous.weight))×\(previous.reps)"
    }
}

struct ActiveExerciseState: Identifiable, Equatable, Codable {
    var id: String { prescription.id }
    var prescription: ExercisePrescription
    var restSeconds: Int
    var sets: [ActiveSetState]
    /// Лучший вес до этой тренировки — от него считается рекорд.
    var advice: LoadAdvice? = nil
    var bestBefore: Double = 0

    var visibleAdvice: LoadAdvice? {
        guard let advice, sets.count == prescription.sets,
              sets.allSatisfy({ !$0.isDone && $0.reps == prescription.plannedReps &&
                  $0.weight == (advice.accepted ? advice.proposed : advice.base) }) else { return nil }
        return advice
    }
    /// Лучший расчётный 1ПМ до этой тренировки.
    var bestEstimateBefore: Double = 0
    /// В сессиях, сохранённых до появления галочек разминки, поля нет.
    var completedWarmUp: Set<WarmUp.Step>? = nil

    var warmUpSteps: [WarmUp.Step] {
        WarmUp.steps(for: prescription.name, working: sets.map(\.weight).max() ?? 0)
    }

    func beatsRecord(_ set: ActiveSetState) -> Bool {
        guard set.weight > 0 && set.reps > 0 else { return false }
        if bestBefore > 0 && set.weight > bestBefore { return true }
        let estimate = PersonalRecords.estimate(weight: set.weight, reps: set.reps)
        return bestEstimateBefore > 0 && estimate > bestEstimateBefore
    }
}

/// Всё, что нужно, чтобы поднять тренировку после выгрузки приложения.
private struct SavedSession: Codable {
    var profileID: UUID
    var workout: ScheduledWorkout
    var startDate: Date
    var exercises: [ActiveExerciseState]
    var noteText: String
    var snapshot: ProgramProfile.DaySnapshot?
    /// Замены упражнений в этой тренировке. Необязательное: в сохранённых раньше его нет.
    var swapUndo: ProgramProfile.SwapUndo?
    /// Для совместимости с прежними сессиями. Новые хранят только изменённые правки в swapUndo.
    var startPlanEdits: [PlanEdit]? = nil
    /// Время последнего выполненного или отредактированного подхода — чтобы найти забытую тренировку.
    var lastActivityDate: Date? = nil
    var stopwatchStart: Date?
    var stopwatchBank: TimeInterval?
    var publishToFeed: Bool?
}

// MARK: - Менеджер активной тренировки

@Observable
final class WorkoutSessionManager {
    static let shared = WorkoutSessionManager()

    var activeWorkout: ScheduledWorkout? = nil
    var isPresented: Bool = false
    var zoomOrigin: WorkoutZoomOrigin = .bar
    var isRunning: Bool { activeWorkout != nil }

    var startDate: Date = Date()
    // Separate from the workout clock. Survives minimizing the session.
    var stopwatchStart: Date?
    var stopwatchBank: TimeInterval = 0
    var lastActivityDate: Date? = nil
    var exercises: [ActiveExerciseState] = []

    static let staleThresholdSeconds = 2 * 60 * 60
    static let staleTailSeconds = 3 * 60
    private static let forgottenNotificationID = "strain.forgotten.workout"

    var noteText: String = "" {
        didSet { if noteText != oldValue { save() } }
    }
    var publishToFeed = true {
        didSet { if publishToFeed != oldValue { save() } }
    }

    func owns(_ workout: ScheduledWorkout, profile: ProgramProfile) -> Bool {
        profileID == profile.profileID && activeWorkout?.id == workout.id
    }

    var showingZeroSetsAlert: Bool = false
    var showingSummary: Bool = false
    var showingNoteSheet: Bool = false
    var customRestTargetExerciseIndex: Int? = nil

    /// Тренировка, которую попросили начать, пока идёт другая.
    var pendingWorkout: ScheduledWorkout? = nil
    @ObservationIgnored private var pendingOrigin: WorkoutZoomOrigin = .bar
    var showingReplaceConfirm: Bool = false

    /// Упражнение, чью картинку сейчас меняют.
    var artTarget: ExerciseArtTarget? = nil

    /// Упражнение, которое сейчас меняют на другое: тренажёр занят.
    var swapTarget: SwapTarget? = nil

    struct SwapTarget: Identifiable, Equatable {
        let id: String
        let index: Int
    }

    /// Последний побитый рекорд — экран показывает плашку и гасит её сам.
    var lastRecord: RecordNotice? = nil

    struct RecordNotice: Equatable, Identifiable {
        let id = UUID()
        let exercise: String
        let weight: Double
        var reps: Int = 0
        var estimate: Double = 0
    }

    var replaceTitle: String {
        guard let current = activeWorkout else { return "Уже идёт тренировка" }
        return "Уже идёт: \(current.day.title)"
    }

    /// Отметки дня на момент старта. Отмена возвращает к ним, а не стирает день:
    /// раньше отмена сессии по уже закрытому дню выбрасывала его из истории.
    @ObservationIgnored private var startSnapshot: ProgramProfile.DaySnapshot?
    @ObservationIgnored private var profileID: UUID?
    @ObservationIgnored private var saveScheduled = false
    /// Правки дня, которые сделали замены: отмена тренировки их откатывает.
    @ObservationIgnored private var swapUndo = ProgramProfile.SwapUndo()
    @ObservationIgnored private var startPlanEdits: [PlanEdit]? = nil
    /// Подходы шаблона, по которому сейчас начинается тренировка: вес, повторы и отдых.
    @ObservationIgnored private var templateRows: [String: TemplateExercise] = [:]

    // MARK: - Время

    /// Время считается от даты старта, а не тиками: в заблокированном телефоне
    /// таймер не тикает. И раз оно не хранится, экран не перерисовывается
    /// целиком каждую секунду — тикает только сам секундомер (`SessionClock`).
    func elapsed(at now: Date = Date()) -> Int {
        guard activeWorkout != nil else { return 0 }
        return max(0, Int(now.timeIntervalSince(startDate)))
    }

    var elapsedSeconds: Int { elapsed() }

    /// Идёт ли тренировка дольше двух часов без отмеченных подходов или правки весов.
    func isStale(at now: Date = Date()) -> Bool {
        guard activeWorkout != nil, let lastActivityDate, totalCompletedSets > 0 else { return false }
        return now.timeIntervalSince(lastActivityDate) >= TimeInterval(Self.staleThresholdSeconds)
    }

    /// Длительность для сводки: у забытой тренировки обрезаем по последнему подходу (+3 мин),
    /// чтобы таймер не записал в статистику ночь ожидания.
    func suggestedDurationSeconds(at now: Date = Date()) -> Int {
        let elapsedSeconds = elapsed(at: now)
        guard isStale(at: now), let lastActivityDate else { return max(elapsedSeconds, 60) }
        let suggested = max(Int(lastActivityDate.timeIntervalSince(startDate)) + Self.staleTailSeconds, 60)
        return min(suggested, max(elapsedSeconds, 60))
    }

    func recordActivity(at now: Date = Date()) {
        guard activeWorkout != nil else { return }
        lastActivityDate = now
        scheduleForgottenNotification(after: TimeInterval(Self.staleThresholdSeconds))
    }

    @ObservationIgnored private var reminderTask: Task<Void, Never>?

    private func scheduleForgottenNotification(after seconds: TimeInterval) {
        guard seconds > 0, activeWorkout != nil, let title = activeWorkout?.day.title else { return }
        let id = Self.forgottenNotificationID
        let content = UNMutableNotificationContent()
        content.title = L("Тренировка закончена?")
        content.body = L("Прошло два часа с последнего подхода (\(title)). Не забудьте завершить запись.")
        content.sound = nil

        let center = UNUserNotificationCenter.current()
        cancelForgottenNotification()
        let deadline = Date().addingTimeInterval(seconds)
        reminderTask = Task { @MainActor in
            let settings = await center.notificationSettings()
            guard !Task.isCancelled, deadline > Date() else { return }
            let status = settings.authorizationStatus
            guard status == .authorized || status == .provisional else { return }
            center.add(UNNotificationRequest(
                identifier: id,
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, deadline.timeIntervalSinceNow), repeats: false)
            ), withCompletionHandler: nil)
        }
    }

    private func cancelForgottenNotification() {
        reminderTask?.cancel()
        reminderTask = nil
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.forgottenNotificationID])
        center.removeDeliveredNotifications(withIdentifiers: [Self.forgottenNotificationID])
    }

    // MARK: - Сводка

    var totalCompletedSets: Int {
        exercises.reduce(0) { $0 + $1.sets.filter(\.isDone).count }
    }

    var totalSetsCount: Int {
        exercises.reduce(0) { $0 + $1.sets.count }
    }

    /// Что видят друзья: день, текущее упражнение и его подходы — «Присед · 3/5».
    var liveStatus: SocialLive? {
        guard let workout = activeWorkout else { return nil }
        let current = exercises.first { $0.sets.contains { !$0.isDone } } ?? exercises.last
        return SocialLive(
            title: workout.day.title,
            exercise: current?.prescription.name ?? "",
            done: current?.sets.filter(\.isDone).count ?? 0,
            total: current?.sets.count ?? 0,
            setsDone: totalCompletedSets,
            setsTotal: totalSetsCount,
            startedAt: (startDate.timeIntervalSince1970 * 1000).rounded()
        )
    }

    var totalTonnage: Double {
        exercises.flatMap(\.sets)
            .filter { $0.isDone && $0.countOnly != true }
            .reduce(0.0) { $0 + ($1.weight * Double($1.reps)) }
    }

    var density: Double {
        let mins = max(1.0, Double(elapsedSeconds) / 60.0)
        return totalTonnage / mins
    }

    // MARK: - Старт и замена

    /// Вход для кнопок «Начать». Если идёт другая тренировка, молча её не
    /// подменяем — спрашиваем, что делать.
    func requestStart(workout: ScheduledWorkout, profile: ProgramProfile, origin: WorkoutZoomOrigin = .bar) {
        if let current = activeWorkout, current.id != workout.id {
            pendingOrigin = origin
            pendingWorkout = workout
            showingReplaceConfirm = true
            return
        }
        startWorkout(workout: workout, profile: profile, origin: origin)
    }

    func cancelReplace() {
        dismissReplace()
        expand()
    }

    /// Новую тренировку не начали — «Закрыть» или «Вернуться к текущей».
    func dismissReplace(fallback: ProgramProfile? = nil) {
        // Свободная тренировка уже заведена в профиле — раз её не начали, убираем.
        if let pending = pendingWorkout, pending.week == ProgramProfile.freeWeek,
           let profile = pendingProfile ?? fallback {
            profile.discardFreeWorkout(pending.day.number)
        }
        pendingWorkout = nil
        pendingProfile = nil
        templateRows = [:]
    }

    @ObservationIgnored private weak var pendingProfile: ProgramProfile?

    /// Тренировка по шаблону — своему, из каталога или сообщества. Программа не двигается.
    func startTemplate(_ template: WorkoutTemplate, profile: ProgramProfile, origin: WorkoutZoomOrigin = .bar) {
        if let stale = pendingWorkout, stale.week == ProgramProfile.freeWeek {
            let staleProfile = pendingProfile ?? profile
            staleProfile.discardFreeWorkout(stale.day.number)
        }
        let workout = profile.startWorkout(from: template)
        templateRows = Dictionary(template.exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        pendingProfile = profile
        requestStart(workout: workout, profile: profile, origin: origin)
    }

    /// Пустая тренировка: упражнения добавляются по ходу из библиотеки.
    func startEmpty(profile: ProgramProfile, origin: WorkoutZoomOrigin = .bar) {
        startTemplate(WorkoutTemplate(name: "Тренировка"), profile: profile, origin: origin)
    }

    /// Упражнения из библиотеки — в идущую свободную тренировку.
    func addExercises(_ items: [LibraryExercise], profile: ProgramProfile) {
        guard profileID == profile.profileID else { return }
        guard let workout = activeWorkout, workout.week == ProgramProfile.freeWeek, !items.isEmpty else { return }
        let added = items.map { item in
            TemplateExercise(name: item.name, restSeconds: profile.defaultRestSeconds)
        }
        profile.appendFreeExercises(day: workout.day.number, added.map(\.prescription))
        for item in added {
            var state = activeState(for: item.prescription, profile: profile, workout: workout)
            apply(item, to: &state)
            exercises.append(state)
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        save()
    }

    /// Строки шаблона поверх расчёта: свой вес и повторы в каждом подходе, свой отдых.
    /// Пустой вес — из прошлого раза, а если упражнение делается впервые — ноль, впишешь сам.
    private func apply(_ row: TemplateExercise, to state: inout ActiveExerciseState) {
        state.restSeconds = row.restSeconds
        let fresh = state.sets.allSatisfy { $0.previous == nil }
        for index in state.sets.indices where !state.sets[index].isDone {
            guard index < row.sets.count else { continue }
            let planned = row.sets[index]
            if planned.weight > 0 {
                state.sets[index].weight = planned.weight
            } else if fresh {
                state.sets[index].weight = 0
            }
            state.sets[index].reps = planned.reps
        }
    }

    func confirmReplace(profile: ProgramProfile) {
        guard profileID == profile.profileID else { return }
        guard let next = pendingWorkout else { return }
        let savedTemplateRows = templateRows
        pendingWorkout = nil
        discardWorkout(profile: profile)
        templateRows = savedTemplateRows
        // Отмена могла изменить и будущий день, например при замене до конца программы.
        let day = profile.dayPlan(week: next.week, day: next.day.number) ?? next.day
        let updated = ScheduledWorkout(week: next.week, day: day, date: next.date, weekday: next.weekday,
                                       isCompleted: next.isCompleted, benchSession: next.benchSession)
        startWorkout(workout: updated, profile: profile, origin: pendingOrigin)
    }

    func startWorkout(workout: ScheduledWorkout, profile: ProgramProfile, now: Date = Date(), origin: WorkoutZoomOrigin = .bar) {
        if let current = activeWorkout, current.id == workout.id {
            expand(from: origin)
            return
        }

        // Тренируешься сегодня — в заголовке сегодняшний день недели, даже если по
        // расписанию тренировка стояла на другой: «ПЯТНИЦА» в среду выглядела ошибкой.
        activeWorkout = ScheduledWorkout(
            week: workout.week, day: workout.day, date: now,
            weekday: WorkoutScheduler.trainingCalendar().component(.weekday, from: now),
            isCompleted: workout.isCompleted, benchSession: workout.benchSession
        )
        profileID = profile.profileID
        publishToFeed = true
        stopwatchStart = nil
        stopwatchBank = 0
        startDate = now
        startSnapshot = profile.snapshotDay(week: workout.week, day: workout.day.number)
        startPlanEdits = nil
        noteText = profile.note(week: workout.week, day: workout.day.number)
        showingZeroSetsAlert = false
        showingSummary = false
        showingNoteSheet = false
        lastRecord = nil
        swapTarget = nil
        swapUndo = ProgramProfile.SwapUndo()

        let histories = profile.allCyclesHistoryByName().points
        let rows = profile.exercises(for: workout)
        exercises = profile.currentPersonal(rows, week: workout.week, day: workout.day.number).map { presc in
            var state = activeState(for: presc, profile: profile, workout: workout, historyPoints: histories[presc.name] ?? [])
            if presc.personal == nil, let row = templateRows[presc.id] { apply(row, to: &state) }
            return state
        }
        templateRows = [:]
        pendingProfile = nil
        lastActivityDate = nil
        cancelForgottenNotification()

        zoomOrigin = origin
        save()
        isPresented = true
    }

    /// Строки подходов упражнения: прошлый раз, плановый вес и уже записанное за день.
    private func activeState(for presc: ExercisePrescription, profile: ProgramProfile, workout: ScheduledWorkout,
                             weight override: Double? = nil, reps overrideReps: Int? = nil,
                             count overrideCount: Int? = nil, rest: Int? = nil,
                             historyPoints: [ExerciseHistoryPoint]? = nil) -> ActiveExerciseState {
        // Архив участвует в рекордах, но не подменяет плановый вес нового цикла.
        let history = (historyPoints ?? profile.fullHistory(forExerciseNamed: presc.name))
            .filter { $0.archiveKey != nil || $0.week != workout.week || $0.day != workout.day.number }
        let last = history.last { $0.archiveKey == nil && !$0.entries.isEmpty }?.entries ?? []
        let valid = history.flatMap(\.entries).filter { $0.reps > 0 }
        let best = valid.map(\.weight).max() ?? 0
        let bestEst = valid.map { PersonalRecords.estimate(weight: $0.weight, reps: $0.reps) }.max() ?? 0
        let plannedWeight = override ?? plannedWeight(for: presc, profile: profile, workout: workout, last: last)
        let plannedReps = overrideReps ?? presc.plannedReps ?? 10
        let waveSets = profile.benchSets(for: presc, week: workout.week)
        // Подходы этого дня, уже записанные до старта (точками на «Главном»
        // или в прошлой сессии), приходят отмеченными. Раньше они показывались
        // пустыми, и казалось, что сделанное пропало.
        let logged = Dictionary(
            profile.entries(week: workout.week, day: workout.day.number, exercise: presc).map { ($0.index, $0.entry) },
            uniquingKeysWith: { first, _ in first }
        )
        let plannedIndices = 0..<max(overrideCount ?? presc.sets, 1)
        let indices = Set(plannedIndices).union(logged.keys).sorted()
        let progress = profile.completedSets(week: workout.week, day: workout.day.number, exercise: presc)
        let dots = Set(plannedIndices.filter { logged[$0] == nil }.prefix(max(0, progress - logged.count)))
        let sets = indices.map { index in
            let waveSet = waveSets.indices.contains(index) ? waveSets[index] : nil
            // В тесте на максимум число повторов заранее неизвестно.
            let waveReps = waveSet.map { Int($0.reps) ?? 0 }
            let weight = override ?? waveSet?.weight ?? plannedWeight
            let reps = overrideReps ?? waveReps ?? plannedReps
            return ActiveSetState(
                index: index,
                previous: last.indices.contains(index) ? last[index] : last.first,
                weight: logged[index]?.weight ?? weight,
                reps: logged[index]?.reps ?? reps,
                isDone: logged[index] != nil || dots.contains(index),
                countOnly: dots.contains(index)
            )
        }
        var state = ActiveExerciseState(
            prescription: presc,
            restSeconds: rest ?? (presc.benchSession != nil ? 180 : profile.defaultRestSeconds),
            sets: sets,
            bestBefore: best,
            bestEstimateBefore: bestEst
        )
        if override == nil, overrideReps == nil, overrideCount == nil {
            prepareAdvice(&state, profile: profile, workout: workout, history: history)
        }
        return state
    }

    private func prepareAdvice(_ state: inout ActiveExerciseState, profile: ProgramProfile,
                               workout: ScheduledWorkout, history: [ExerciseHistoryPoint]) {
        let ex = state.prescription
        let free = workout.week == ProgramProfile.freeWeek
        guard profile.accessoryProgressionEnabled, ex.personal == nil, ex.benchSession == nil,
              !profile.isPeaking, profile.deloadWeek != workout.week,
              !profile.isCompleted(week: workout.week, day: workout.day.number),
              ex.splitNames.isEmpty, let target = ex.topReps,
              state.sets.allSatisfy({ !$0.isDone }) else { return }
        if case .testOneRepMax = ex.load { return }
        // Loads calculated by the program stay authoritative.
        guard free || ex.needsOwnWeight || profile.programKind == .custom else { return }
        let completed = Dictionary(profile.completionLog.map { ($0.key, $0) }, uniquingKeysWith: { a,b in a.date > b.date ? a : b })
        let samples: [LoadAdvice.Sample] = history.compactMap { point in
            guard point.archiveKey == nil, free || point.week != ProgramProfile.freeWeek,
                  let record = completed[profile.dayKey(week: point.week, day: point.day)] else { return nil }
            let effort = record.effort?.split(separator: "/").first.flatMap { Int($0) }
            return LoadAdvice.Sample(date: record.date, loads: point.entries.map(\.weight),
                                     reps: point.entries.map(\.reps), effort: effort)
        }
        let step = profile.weightStep(for: ex.name)
        let suggestion = LoadAdvice.recommend(history: samples, count: ex.sets, target: target,
                                              step: step, now: startDate)
        guard var suggestion else { return }
        if ex.needsOwnWeight {
            // Прибавка из плана уже включена. Можно отменить её, но не прибавлять дважды.
            guard state.sets.allSatisfy({ $0.weight == suggestion.proposed }) else { return }
            suggestion.accepted = true
        } else {
            guard state.sets.allSatisfy({ $0.weight == suggestion.base }) else { return }
        }
        state.advice = suggestion
    }

    @discardableResult
    func toggleAdvice(id: String, expected: LoadAdvice, profile: ProgramProfile) -> Bool {
        guard profileID == profile.profileID, let workout = activeWorkout,
              !profile.isCompleted(week: workout.week, day: workout.day.number),
              let index = exercises.firstIndex(where: { $0.id == id }),
              exercises[index].visibleAdvice == expected else { return false }
        let previous = exercises[index]
        var updated = previous
        for i in updated.sets.indices {
            updated.sets[i].weight = expected.accepted ? expected.base : expected.proposed
        }
        updated.advice?.accepted.toggle()
        exercises[index] = updated
        guard writeNow() else { exercises[index] = previous; return false }
        return true
    }

    /// Тренажёр занят — меняем упражнение на похожее прямо в тренировке.
    /// Отмеченные подходы старого упражнения снимаются: их место займёт новое.
    func swapExercise(exIdx: Int, to suggestion: ExerciseSwap.Suggestion, scope: SwapScope, profile: ProgramProfile) {
        guard profileID == profile.profileID else { return }
        guard let workout = activeWorkout, exercises.indices.contains(exIdx) else { return }
        let name = suggestion.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let old = exercises[exIdx]
        guard !name.isEmpty, ProgramProfile.weightStepKey(name) != ProgramProfile.weightStepKey(old.prescription.name) else { return }
        for set in old.sets where set.isDone {
            restTimer?.stopIfStarted(by: set.id)
            profile.clearSetEntry(week: workout.week, day: workout.day.number, exercise: old.prescription, index: set.index)
        }
        profile.updateCompletedSets(week: workout.week, day: workout.day.number, exercise: old.prescription, count: 0)
        // В свободной тренировке меняем прямо в её дне: правок программы нет.
        let presc = workout.week == ProgramProfile.freeWeek
            ? profile.replaceFreeExercise(day: workout.day.number, old: old.prescription, with: name)
            : profile.swapExercise(
                old.prescription,
                to: name,
                week: workout.week,
                day: workout.day.number,
                scope: profile.isProgramLift(old.prescription) ? .today : scope,
                undo: &swapUndo
            )
        exercises[exIdx] = activeState(
            for: presc,
            profile: profile,
            workout: workout,
            weight: suggestion.weight ?? 0,
            reps: suggestion.reps ?? old.sets.first?.reps,
            count: old.sets.count,
            rest: old.restSeconds
        )
        exercises[exIdx].prescription.supersetID = old.prescription.supersetID
        if totalCompletedSets == 0 {
            lastActivityDate = nil
            cancelForgottenNotification()
        }
        // swapExercise уже добавил новый ID в группу. Старый нужен для остальных недель.
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        save()
    }

    /// Сменили профиль посреди тренировки: она принадлежит прежнему, и подходы
    /// не должны писаться в чужой. Кладём её на диск и убираем из памяти —
    /// вернёшься в тот профиль, и она поднимется.
    func detachIfOtherProfile(_ profile: ProgramProfile) {
        guard activeWorkout != nil, let owner = profileID, owner != profile.profileID else { return }
        writeNow()
        if restTimer?.isRunning == true { restTimer?.stop() }
        cancelForgottenNotification()
        forgetForTesting()
        showingSummary = false
        showingZeroSetsAlert = false
        showingNoteSheet = false
        showingReplaceConfirm = false
        customRestTargetExerciseIndex = nil
        artTarget = nil
        swapTarget = nil
        lastRecord = nil
        dismissReplace()
        noteText = ""
        swapUndo = ProgramProfile.SwapUndo()
    }

    func minimize() {
        isPresented = false
    }

    func expand(from origin: WorkoutZoomOrigin = .bar) {
        guard isRunning else { return }
        zoomOrigin = origin
        isPresented = true
    }

    // MARK: - Завершение и отмена

    func finishWorkout(profile: ProgramProfile, customDuration: Int? = nil, effort: String? = nil) {
        guard profileID == profile.profileID, let workout = activeWorkout else { return }
        // Опыт до и после — разница уйдёт на экран «+N опыта» и новый уровень.
        let xpBefore = Progression.xp(for: profile)
        let awardDate = Date()
        let previousLevels = Dictionary(uniqueKeysWithValues:
            AchievementCalculator.progress(for: profile, now: awardDate).map { ($0.id, $0.level) })
        profile.setNote(noteText, week: workout.week, day: workout.day.number)

        for ex in exercises {
            for set in ex.sets where set.isDone && set.countOnly != true {
                profile.recordSet(
                    week: workout.week,
                    day: workout.day.number,
                    exercise: ex.prescription,
                    index: set.index,
                    reps: set.reps,
                    weight: set.weight,
                    completedCount: ex.sets.filter(\.isDone).count
                )
            }
        }

        let finalDuration = customDuration ?? elapsedSeconds
        if !profile.isCompleted(week: workout.week, day: workout.day.number) {
            profile.toggleCompleted(
                week: workout.week,
                day: workout.day.number,
                now: Date(),
                durationSeconds: finalDuration,
                effort: effort,
                trainingDate: startDate,
                scheduledBench: workout.benchSession,
                preserveSetProgress: true
            )
        } else {
            profile.setWorkoutSummary(
                week: workout.week,
                day: workout.day.number,
                durationSeconds: finalDuration,
                effort: effort
            )
        }

        dismissReplace(fallback: profile)
        reset()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        let earned = AchievementCalculator.progress(for: profile, now: awardDate)
            .filter { $0.level > (previousLevels[$0.id] ?? 0) }
        ProgressionEvents.shared.celebrate(before: xpBefore, after: Progression.xp(for: profile), earned: earned)
    }

    func discardWorkout(profile: ProgramProfile) {
        guard profileID == profile.profileID, let workout = activeWorkout else { return }
        // Замены, суперсеты и разделения упражнений — тоже назад: тренировки не было.
        if let startPlanEdits {
            profile.planEdits = startPlanEdits
        } else {
            profile.undoSwaps(swapUndo)
        }
        if let snapshot = startSnapshot {
            profile.restoreDay(snapshot, week: workout.week, day: workout.day.number)
        }
        // Незаконченная свободная тренировка исчезает целиком.
        if workout.week == ProgramProfile.freeWeek {
            profile.discardFreeWorkout(workout.day.number)
        }
        dismissReplace(fallback: profile)
        reset()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    @ObservationIgnored weak var restTimer: RestTimer?

    private func reset() {
        stopwatchStart = nil
        stopwatchBank = 0
        if restTimer?.isRunning == true { restTimer?.stop() }
        if let profileID { clearSaved(for: profileID) }
        startSnapshot = nil
        startPlanEdits = nil
        lastActivityDate = nil
        profileID = nil
        swapUndo = ProgramProfile.SwapUndo()
        swapTarget = nil
        artTarget = nil
        customRestTargetExerciseIndex = nil
        showingZeroSetsAlert = false
        showingSummary = false
        showingNoteSheet = false
        showingReplaceConfirm = false
        pendingWorkout = nil
        lastRecord = nil
        noteText = ""
        templateRows = [:]
        cancelForgottenNotification()
        activeWorkout = nil
        isPresented = false
        exercises = []
    }

    // MARK: - Подходы

    @discardableResult
    func toggleWarmUp(_ step: WarmUp.Step, exerciseID: String) -> Bool {
        guard activeWorkout != nil, let index = exercises.firstIndex(where: { $0.id == exerciseID }),
              exercises[index].warmUpSteps.contains(step) else { return false }
        let previous = exercises[index].completedWarmUp
        let previousActivity = lastActivityDate
        var completed = exercises[index].completedWarmUp ?? []
        if !completed.insert(step).inserted { completed.remove(step) }
        exercises[index].completedWarmUp = completed
        lastActivityDate = Date()
        if writeNow() {
            scheduleForgottenNotification(after: TimeInterval(Self.staleThresholdSeconds))
            return true
        }
        exercises[index].completedWarmUp = previous
        lastActivityDate = previousActivity
        return false
    }

    func toggleSetDone(exIdx: Int, sIdx: Int, profile: ProgramProfile, restTimer: RestTimer) {
        guard exercises.indices.contains(exIdx), exercises[exIdx].sets.indices.contains(sIdx),
              let workout = activeWorkout else { return }
        guard profileID == profile.profileID else { return }
        exercises[exIdx].sets[sIdx].countOnly = false
        exercises[exIdx].sets[sIdx].isDone.toggle()
        let set = exercises[exIdx].sets[sIdx]
        let ex = exercises[exIdx]

        if set.isDone {
            let completed = ex.sets.filter(\.isDone).count
            profile.recordSet(
                week: workout.week,
                day: workout.day.number,
                exercise: ex.prescription,
                index: set.index,
                reps: set.reps,
                weight: set.weight,
                completedCount: completed
            )
            // Рекорд — только против прошлых тренировок: первый раз в жизни
            // сделанное упражнение рекордом не считается.
            let isRecord = ex.beatsRecord(set)
            exercises[exIdx].sets[sIdx].isRecord = isRecord
            if isRecord {
                let est = PersonalRecords.estimate(weight: set.weight, reps: set.reps)
                lastRecord = RecordNotice(exercise: ex.prescription.name, weight: set.weight, reps: set.reps, estimate: est)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } else {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
            restTimer.start(
                TimeInterval(ex.restSeconds),
                exerciseName: ex.prescription.name,
                setDetails: "\(WeightFormat.kilogramsPrecise(set.weight)) × \(set.reps)",
                completedSets: completed,
                totalSets: exercises[exIdx].sets.count,
                sourceSetID: set.id
            )
        } else {
            restTimer.stopIfStarted(by: set.id)
            exercises[exIdx].sets[sIdx].isRecord = false
            profile.clearSetEntry(
                week: workout.week,
                day: workout.day.number,
                exercise: ex.prescription,
                index: set.index
            )
            profile.updateCompletedSets(
                week: workout.week,
                day: workout.day.number,
                exercise: ex.prescription,
                count: exercises[exIdx].sets.filter(\.isDone).count
            )
        }
        if set.isDone {
            recordActivity()
        } else if totalCompletedSets == 0 {
            lastActivityDate = nil
            cancelForgottenNotification()
        }
        restTimer.syncSets(exercises[exIdx].sets)
        save()
    }

    func addSet(to exIdx: Int, profile: ProgramProfile) {
        guard profileID == profile.profileID else { return }
        guard exercises.indices.contains(exIdx), activeWorkout != nil else { return }
        let existing = exercises[exIdx].sets
        // Следующий номер — после самого большого: после удаления подхода
        // «количество» совпало бы с номером ещё живого подхода.
        let highest = existing.map(\.index).max() ?? -1
        let index = highest < Int.max ? highest + 1 : (0...existing.count).first { candidate in !existing.contains { $0.index == candidate } }!
        exercises[exIdx].sets.append(ActiveSetState(
            index: index,
            previous: existing.last?.previous,
            weight: existing.last?.weight ?? 50,
            reps: existing.last?.reps ?? 10,
            isDone: false
        ))
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        restTimer?.syncSets(exercises[exIdx].sets)
        save()
    }

    /// Удаляет подход. Последний оставшийся не удаляется — у упражнения
    /// должна быть хоть одна строка.
    func deleteSet(exIdx: Int, sIdx: Int, profile: ProgramProfile) {
        guard profileID == profile.profileID else { return }
        guard exercises.indices.contains(exIdx), exercises[exIdx].sets.indices.contains(sIdx),
              exercises[exIdx].sets.count > 1, let workout = activeWorkout else { return }
        let set = exercises[exIdx].sets.remove(at: sIdx)
        if set.isDone {
            restTimer?.stopIfStarted(by: set.id)
            let ex = exercises[exIdx]
            profile.clearSetEntry(week: workout.week, day: workout.day.number, exercise: ex.prescription, index: set.index)
            profile.updateCompletedSets(
                week: workout.week,
                day: workout.day.number,
                exercise: ex.prescription,
                count: ex.sets.filter(\.isDone).count
            )
            if totalCompletedSets == 0 {
                lastActivityDate = nil
                cancelForgottenNotification()
            }
        }
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        restTimer?.syncSets(exercises[exIdx].sets)
        save()
    }

    /// Подставляет в подход то, что было в прошлый раз.
    func applyPrevious(exIdx: Int, sIdx: Int, profile: ProgramProfile) {
        guard profileID == profile.profileID else { return }
        guard exercises.indices.contains(exIdx), exercises[exIdx].sets.indices.contains(sIdx),
              let previous = exercises[exIdx].sets[sIdx].previous else { return }
        exercises[exIdx].sets[sIdx].weight = previous.weight
        exercises[exIdx].sets[sIdx].reps = previous.reps
        rerecordIfDone(exIdx: exIdx, sIdx: sIdx, profile: profile)
        UISelectionFeedbackGenerator().selectionChanged()
        save()
    }

    /// Вес из поля ввода. Если подход уже отмечен, запись правим сразу:
    /// иначе до «Завершить» в истории висел бы старый вес.
    func setWeight(_ weight: Double, exIdx: Int, sIdx: Int, profile: ProgramProfile) {
        guard profileID == profile.profileID else { return }
        guard exercises.indices.contains(exIdx), exercises[exIdx].sets.indices.contains(sIdx) else { return }
        guard weight.isFinite else { return }
        exercises[exIdx].sets[sIdx].weight = min(1000, max(0, weight))
        rerecordIfDone(exIdx: exIdx, sIdx: sIdx, profile: profile)
        save()
    }

    func setReps(_ reps: Int, exIdx: Int, sIdx: Int, profile: ProgramProfile) {
        guard profileID == profile.profileID else { return }
        guard exercises.indices.contains(exIdx), exercises[exIdx].sets.indices.contains(sIdx) else { return }
        exercises[exIdx].sets[sIdx].reps = min(999, max(0, reps))
        rerecordIfDone(exIdx: exIdx, sIdx: sIdx, profile: profile)
        save()
    }

    /// Быстрая корректировка веса следующего невыполненного (или последнего) подхода в одно касание.
    func adjustActiveSetWeight(exIdx: Int, delta: Double, profile: ProgramProfile) {
        guard profileID == profile.profileID else { return }
        guard exercises.indices.contains(exIdx), !exercises[exIdx].sets.isEmpty else { return }
        let sIdx = exercises[exIdx].sets.firstIndex(where: { !$0.isDone }) ?? (exercises[exIdx].sets.count - 1)
        let next = min(1000, max(0, ((exercises[exIdx].sets[sIdx].weight + delta) * 4).rounded() / 4))
        exercises[exIdx].sets[sIdx].weight = next
        rerecordIfDone(exIdx: exIdx, sIdx: sIdx, profile: profile)
        UISelectionFeedbackGenerator().selectionChanged()
        save()
    }

    private func rerecordIfDone(exIdx: Int, sIdx: Int, profile: ProgramProfile) {
        guard let workout = activeWorkout else { return }
        let set = exercises[exIdx].sets[sIdx]
        guard set.isDone else { return }
        recordActivity()
        let ex = exercises[exIdx]
        exercises[exIdx].sets[sIdx].countOnly = false
        exercises[exIdx].sets[sIdx].isRecord = ex.beatsRecord(set)
        profile.recordSet(
            week: workout.week,
            day: workout.day.number,
            exercise: ex.prescription,
            index: set.index,
            reps: set.reps,
            weight: set.weight,
            completedCount: ex.sets.filter(\.isDone).count
        )
        restTimer?.syncSets(exercises[exIdx].sets)
    }

    /// Переносит упражнение на другое место. Порядок меняется только в этой
    /// тренировке, план остаётся прежним.
    func moveExercise(from source: Int, to destination: Int) {
        guard exercises.indices.contains(source), exercises.indices.contains(destination), source != destination else { return }
        let item = exercises.remove(at: source)
        exercises.insert(item, at: destination)
        save()
    }

    /// Суперсет хранит связь, а не общий вес: идентификаторы и журналы движений не меняются.
    @MainActor
    func joinSuperset(_ ids: Set<String>, profile: ProgramProfile) {
        guard profileID == profile.profileID else { return }
        guard let workout = activeWorkout, workout.week != ProgramProfile.freeWeek,
              !profile.isCompleted(week: workout.week, day: workout.day.number) else { return }
        let selected = exercises.filter { ids.contains($0.id) && $0.prescription.supersetID == nil && $0.prescription.splitNames.isEmpty }
        let memberSet = Set(selected.map(\.id))
        guard selected.count >= 2, let first = exercises.firstIndex(where: { memberSet.contains($0.id) }) else { return }
        let before = profile.planEdits
        let groupID = "superset-" + UUID().uuidString
        let memberIDs = selected.map(\.id)
        exercises.removeAll { memberIDs.contains($0.id) }
        var grouped = selected
        for index in grouped.indices { grouped[index].prescription.supersetID = groupID }
        exercises.insert(contentsOf: grouped, at: min(first, exercises.count))
        let weeks = editableWeeks(profile: profile, workout: workout)
        profile.planEdits.append(PlanEdit(id: groupID, kind: .superset, day: workout.day.number,
            week: nil, isPeaking: profile.isPeaking, order: memberIDs, includedWeeks: weeks))
        for week in weeks { persistSupersetOrder(profile: profile, week: week, day: workout.day.number) }
        rememberEdits(before: before, after: profile.planEdits)
        SocialService.shared.scheduleSync(from: profile)
        save()
    }

    @MainActor
    func splitSuperset(at index: Int, profile: ProgramProfile) {
        guard profileID == profile.profileID else { return }
        guard exercises.indices.contains(index), let workout = activeWorkout,
              workout.week != ProgramProfile.freeWeek,
              !profile.isCompleted(week: workout.week, day: workout.day.number) else { return }
        let exercise = exercises[index]
        let before = profile.planEdits
        let weeks = editableWeeks(profile: profile, workout: workout)
        if let group = exercise.prescription.supersetID {
            let members = exercises.filter { $0.prescription.supersetID == group }.map(\.id)
            for i in exercises.indices where exercises[i].prescription.supersetID == group {
                exercises[i].prescription.supersetID = nil
            }
            let allWeeks = profile.workoutPlan.weeks.map(\.number)
            profile.planEdits = profile.planEdits.compactMap { edit in
                guard edit.kind == .superset, edit.day == workout.day.number, edit.isPeaking == profile.isPeaking,
                      !Set(edit.order ?? []).isDisjoint(with: members) else { return edit }
                var retained = edit
                retained.includedWeeks = (edit.includedWeeks ?? allWeeks).filter { !weeks.contains($0) }
                return retained.includedWeeks?.isEmpty == true ? nil : retained
            }
        } else {
            let names = exercise.prescription.splitNames
            // Нельзя приписать общий уже выполненный подход одному из двух движений.
            guard names.count >= 2, !exercise.sets.contains(where: \.isDone) else { return }
            let prescriptions = names.map { name in
                ExercisePrescription(id: "custom-" + UUID().uuidString, name: name, sets: exercise.sets.count,
                    reps: exercise.prescription.reps, load: exercise.prescription.load, isOptional: true)
            }
            for (offset, prescription) in prescriptions.enumerated() {
                let kg: Double?
                if case .kilograms(let value) = prescription.load { kg = value } else { kg = nil }
                profile.planEdits.append(PlanEdit(id: prescription.id, kind: offset == 0 ? .replace : .add,
                    day: workout.day.number, week: nil, isPeaking: profile.isPeaking,
                    targetID: offset == 0 ? exercise.id : nil, name: prescription.name,
                    sets: prescription.sets, reps: prescription.reps, kilograms: kg,
                    loadText: kg == nil ? prescription.load.displayText : nil, includedWeeks: weeks))
            }
            let states = prescriptions.map { activeState(for: $0, profile: profile, workout: workout, rest: exercise.restSeconds) }
            exercises.replaceSubrange(index...index, with: states)
            for week in weeks { persistSupersetOrder(profile: profile, week: week, day: workout.day.number) }
        }
        rememberEdits(before: before, after: profile.planEdits)
        SocialService.shared.scheduleSync(from: profile)
        save()
    }

    // Сохраняем первую версию каждой затронутой правки, включая удалённые порядки дней.
    private func rememberEdits(before: [PlanEdit], after: [PlanEdit]) {
        let oldIDs = Set(before.map(\.id))
        let current = Set(after)
        let tracked = Set(swapUndo.added + swapUndo.originals.map(\.id))
        swapUndo.originals += before.filter { !current.contains($0) && !tracked.contains($0.id) }
        swapUndo.added += after.map(\.id).filter { !oldIDs.contains($0) && !tracked.contains($0) }
    }

    private func persistSupersetOrder(profile: ProgramProfile, week: Int, day: Int) {
        profile.planEdits.removeAll { $0.kind == .order && $0.week == week && $0.day == day && $0.isPeaking == profile.isPeaking }
        profile.planEdits.append(PlanEdit(kind: .order, day: day, week: week, isPeaking: profile.isPeaking, order: exercises.map(\.id)))
    }

    private func editableWeeks(profile: ProgramProfile, workout: ScheduledWorkout) -> [Int] {
        profile.workoutPlan.weeks.map(\.number).filter {
            $0 >= workout.week && !profile.isCompleted(week: $0, day: workout.day.number)
        }
    }

    func setRestDuration(_ seconds: Int) {
        if let idx = customRestTargetExerciseIndex, exercises.indices.contains(idx) {
            exercises[idx].restSeconds = seconds
            save()
        }
    }

    func canChangeRule(_ lift: String, profile: ProgramProfile) -> Bool {
        guard profileID == profile.profileID, let workout = activeWorkout, workout.week != ProgramProfile.freeWeek,
              profile.programKind == .custom, !profile.isCompleted(week: workout.week, day: workout.day.number)
        else { return false }
        let matches = exercises.filter { PersonalRule.liftID($0.prescription.name) == lift }
        return matches.count == 1 && !matches.contains { $0.sets.contains(where: \.isDone) }
    }

    func changeRule(_ rule: PersonalRule?, lift: String, profile: ProgramProfile) -> Bool {
        guard canChangeRule(lift, profile: profile), let workout = activeWorkout, var custom = profile.customProgram,
              let index = exercises.firstIndex(where: { PersonalRule.liftID($0.prescription.name) == lift }) else { return false }
        let old = exercises[index]
        let previous = custom
        var rules = (custom.liftRules ?? []).filter { $0.lift != lift }
        if let rule { rules.append(rule) }
        custom.liftRules = rules.isEmpty ? nil : rules
        profile.customProgram = custom
        let rows = profile.dayPlan(week: workout.week, day: workout.day.number)?.exercises ?? []
        let fresh = profile.currentPersonal(rows, week: workout.week, day: workout.day.number)
        guard var row = fresh.first(where: { $0.id == old.id }), PersonalRule.liftID(row.name) == lift else {
            profile.customProgram = previous
            return false
        }
        row.supersetID = old.prescription.supersetID
        var state = activeState(for: row, profile: profile, workout: workout, rest: old.restSeconds)
        state.completedWarmUp = old.completedWarmUp
        exercises[index] = state
        save()
        return true
    }

    /// Меняет шаг прибавки упражнения прямо в тренировке. Неотмеченные подходы
    /// с плановым весом сразу получают вес под новый шаг; то, что человек
    /// вписал руками или уже сделал, не трогаем.
    func changeWeightStep(_ step: Double, for exIdx: Int, profile: ProgramProfile) {
        guard profileID == profile.profileID else { return }
        guard let workout = activeWorkout, exercises.indices.contains(exIdx) else { return }
        let key = ProgramProfile.weightStepKey(exercises[exIdx].prescription.name)
        // Одно движение может стоять в дне дважды — шаг у него один.
        let affected = exercises.indices.filter { ProgramProfile.weightStepKey(exercises[$0].prescription.name) == key }
        let before = affected.map { plannedWeight(for: exercises[$0].prescription, profile: profile, workout: workout) }

        profile.setWeightStep(step, for: exercises[exIdx].prescription.name)

        let freshDay = profile.dayPlan(week: workout.week, day: workout.day.number) ?? workout.day
        let fresh = profile.exercises(day: freshDay, benchSession: workout.benchSession, week: workout.week)
        for (offset, idx) in affected.enumerated() {
            exercises[idx].advice = nil
            if exercises[idx].prescription.personal == nil, let updated = fresh.first(where: { $0.id == exercises[idx].prescription.id }) {
                exercises[idx].prescription = updated
            }
            let after = plannedWeight(for: exercises[idx].prescription, profile: profile, workout: workout)
            guard after != before[offset] else { continue }
            for s in exercises[idx].sets.indices where !exercises[idx].sets[s].isDone && exercises[idx].sets[s].weight == before[offset] {
                exercises[idx].sets[s].weight = after
            }
        }
        save()
    }

    private func plannedWeight(for presc: ExercisePrescription, profile: ProgramProfile, workout: ScheduledWorkout) -> Double {
        let last = profile.history(forExerciseNamed: presc.name)
            .filter { !($0.week == workout.week && $0.day == workout.day.number) }
            .last { !$0.entries.isEmpty }?.entries ?? []
        return plannedWeight(for: presc, profile: profile, workout: workout, last: last)
    }

    private func plannedWeight(for presc: ExercisePrescription, profile: ProgramProfile, workout: ScheduledWorkout, last: [SetEntry]) -> Double {
        if let target = profile.plannedLoad(for: presc, week: workout.week, day: workout.day.number) {
            return target
        }
        let weight = last.map(\.weight).max() ?? 0
        return presc.needsOwnWeight ? profile.accessoryStartingWeight(for: presc.name, week: workout.week, day: workout.day.number, fallback: weight) : weight
    }

    // MARK: - Сохранение на диск

    /// Тренировка переживает выгрузку приложения: iOS закрывает свёрнутые
    /// приложения, пока человек отдыхает между подходами с другим приложением.
    private static var legacySaveURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("active-workout.json")
    }

    private static var sessionsURL: URL {
        legacySaveURL.deletingLastPathComponent().appendingPathComponent("active-workouts", isDirectory: true)
    }

    private static func saveURL(for id: UUID) -> URL {
        sessionsURL.appendingPathComponent(id.uuidString + ".json")
    }

    private static func readSession(at url: URL) -> SavedSession? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SavedSession.self, from: data)
    }

    /// Запись откладывается до конца текущего прохода: ввод веса меняет
    /// состояние на каждую цифру, писать файл на каждую незачем.
    private func save() {
        guard !saveScheduled else { return }
        saveScheduled = true
        DispatchQueue.main.async { [weak self] in
            self?.saveScheduled = false
            self?.writeNow()
        }
    }

    /// Немедленная запись — при уходе приложения в фон.
    @discardableResult
    func writeNow() -> Bool {
        guard let workout = activeWorkout, let profileID else { return false }
        let session = SavedSession(
            profileID: profileID,
            workout: workout,
            startDate: startDate,
            exercises: exercises,
            noteText: noteText,
            snapshot: startSnapshot,
            swapUndo: swapUndo,
            startPlanEdits: startPlanEdits,
            lastActivityDate: lastActivityDate,
            stopwatchStart: stopwatchStart, stopwatchBank: stopwatchBank, publishToFeed: publishToFeed
        )
        guard let data = try? JSONEncoder().encode(session) else { return false }
        let url = Self.saveURL(for: profileID)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            return true
        } catch { return false }
    }

    private func clearSaved(for id: UUID) {
        try? FileManager.default.removeItem(at: Self.saveURL(for: id))
        if Self.readSession(at: Self.legacySaveURL)?.profileID == id {
            try? FileManager.default.removeItem(at: Self.legacySaveURL)
        }
    }

    /// Очистка хранилища между тестами.
    func resetForTesting() {
        reset()
        restTimer = nil
        pendingProfile = nil
        publishToFeed = true
        try? FileManager.default.removeItem(at: Self.sessionsURL)
        try? FileManager.default.removeItem(at: Self.legacySaveURL)
    }

    /// Профиль удалён: его тренировка — и идущая, и отложенная при смене
    /// профиля — больше никогда не продолжится.
    func forgetProfile(_ id: UUID) {
        if activeWorkout != nil, profileID == id {
            reset()
        } else {
            clearSaved(for: id)
        }
    }

    /// Для тестов: забыть тренировку в памяти, не трогая файл, — как после выгрузки.
    func forgetForTesting() {
        startSnapshot = nil
        startPlanEdits = nil
        lastActivityDate = nil
        profileID = nil
        activeWorkout = nil
        isPresented = false
        exercises = []
    }

    /// Поднимает сохранённую тренировку этого профиля. Экран открывается
    /// свёрнутым: внизу появляется плашка «продолжить».
    func restoreIfNeeded(for profile: ProgramProfile) {
        guard activeWorkout == nil,
              let session = Self.readSession(at: Self.saveURL(for: profile.profileID))
                ?? Self.readSession(at: Self.legacySaveURL),
              session.profileID == profile.profileID
        else { return }
        // Тренировку, начатую больше суток назад, не поднимаем: её забыли.
        guard Date().timeIntervalSince(session.startDate) < 24 * 3600 else {
            if session.workout.week == ProgramProfile.freeWeek {
                profile.discardFreeWorkout(session.workout.day.number)
            }
            cancelForgottenNotification()
            clearSaved(for: profile.profileID)
            return
        }
        activeWorkout = ScheduledWorkout(
            week: session.workout.week, day: session.workout.day, date: session.startDate,
            weekday: WorkoutScheduler.trainingCalendar().component(.weekday, from: session.startDate),
            isCompleted: session.workout.isCompleted, benchSession: session.workout.benchSession
        )
        profileID = session.profileID
        publishToFeed = session.publishToFeed ?? true
        stopwatchStart = session.stopwatchStart
        stopwatchBank = session.stopwatchBank ?? 0
        startDate = session.startDate
        exercises = session.exercises
        startSnapshot = session.snapshot
        startPlanEdits = session.startPlanEdits
        swapUndo = session.swapUndo ?? ProgramProfile.SwapUndo()
        noteText = session.noteText
        lastActivityDate = session.lastActivityDate
        if let lastActivityDate, totalCompletedSets > 0 {
            let remaining = TimeInterval(Self.staleThresholdSeconds) - Date().timeIntervalSince(lastActivityDate)
            if remaining > 5 {
                scheduleForgottenNotification(after: remaining)
            }
        }
        isPresented = false
    }
}
