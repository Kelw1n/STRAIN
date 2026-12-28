import ActivityKit
import AudioToolbox
import Foundation
import Observation
import UIKit
import UserNotifications

/// Таймер отдыха между подходами.
///
/// Считает не «сколько тиков прошло», а разницу до сохранённой даты окончания:
/// иначе свёрнутое приложение теряло бы секунды. Плюс локальное уведомление,
/// чтобы сигнал пришёл, даже если экран погашен.
@Observable
final class RestTimer {
    static let presets: [TimeInterval] = [180, 300, 600]

    private(set) var endsAt: Date?
    private(set) var startedAt: Date?
    private(set) var total: TimeInterval = 0
    private(set) var remaining: TimeInterval = 0

    // Контекст упражнения, после которого запущен отдых (стиль REBRN)
    private(set) var exerciseName: String?
    private(set) var setDetails: String?
    private(set) var completedSets: Int = 0
    private(set) var totalSets: Int = 0
    private var sourceSetID: UUID?

    /// Включён ли звуковой сигнал и отсчёт таймера.
    var isSoundEnabled: Bool {
        get {
            access(keyPath: \.isSoundEnabled)
            return UserDefaults.standard.object(forKey: "rest_timer_sound_enabled") as? Bool ?? true
        }
        set {
            withMutation(keyPath: \.isSoundEnabled) {
                UserDefaults.standard.set(newValue, forKey: "rest_timer_sound_enabled")
            }
            if let endsAt, endsAt > Date() {
                cancelNotification()
                scheduleNotification(after: endsAt.timeIntervalSinceNow)
                persist()
            }
        }
    }

    /// Почему не завелась Live Activity. Пусто — активность создана.
    private(set) var activityIssue: String?

    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private var notificationID: String?
    @ObservationIgnored private var activity: Activity<RestActivityAttributes>?
    @ObservationIgnored private var lastTickSecond: Int?

    var isRunning: Bool { endsAt != nil }

    init() {
        restore()
    }

    deinit {
        ticker?.invalidate()
    }

    var progress: Double {
        guard total > 0 else { return 0 }
        return min(max(1 - remaining / total, 0), 1)
    }

    var remainingText: String {
        let value = max(0, Int(remaining.rounded(.up)))
        return String(format: "%d:%02d", value / 60, value % 60)
    }

    var elapsedSeconds: Int {
        guard let startedAt else { return 0 }
        return max(0, Int(Date().timeIntervalSince(startedAt)))
    }

    var elapsedText: String {
        let val = elapsedSeconds
        return String(format: "%d:%02d", val / 60, val % 60)
    }

    func start(
        _ duration: TimeInterval,
        exerciseName: String? = nil,
        setDetails: String? = nil,
        completedSets: Int = 0,
        totalSets: Int = 0,
        sourceSetID: UUID? = nil
    ) {
        guard duration > 0 else {
            stop()
            return
        }
        cancelNotification()
        let started = Date()
        startedAt = started
        total = duration
        endsAt = started.addingTimeInterval(duration)
        remaining = duration

        self.exerciseName = exerciseName
        self.setDetails = setDetails
        self.completedSets = completedSets
        self.totalSets = totalSets
        self.sourceSetID = sourceSetID

        lastTickSecond = nil
        scheduleTicker()
        scheduleNotification(after: duration)
        startActivity(
            from: started,
            to: started.addingTimeInterval(duration),
            exerciseName: exerciseName ?? "",
            setDetails: setDetails ?? "",
            completedSets: completedSets,
            totalSets: totalSets,
            imageFile: exerciseName.flatMap { ExerciseArt.shared.publishForLiveActivity(name: $0) },
            artKey: exerciseName.map { ExerciseArt.key(for: $0) }
        )
        persist()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func add(_ extra: TimeInterval) {
        guard let endsAt else { return }
        guard endsAt > Date() else {
            refresh()
            return
        }
        cancelNotification()
        let updated = endsAt.addingTimeInterval(extra)
        if updated <= Date() {
            stop()
            return
        }
        self.endsAt = updated
        remaining = max(0, updated.timeIntervalSinceNow)
        total = max(remaining, total + extra)
        lastTickSecond = nil
        scheduleNotification(after: max(0, remaining))
        updateActivity(to: updated)
        persist()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    // Update the alert text without changing the rest deadline.
    func syncSets(_ sets: [ActiveSetState]) {
        guard let end = endsAt, end > Date(), let sourceSetID,
              let source = sets.first(where: { $0.id == sourceSetID && $0.isDone }) else { return }
        let details = "\(WeightFormat.kilogramsPrecise(source.weight)) × \(source.reps)"
        let done = sets.filter(\.isDone).count
        guard details != setDetails || done != completedSets || sets.count != totalSets else { return }
        let detailsChanged = details != setDetails
        setDetails = details
        completedSets = done
        totalSets = sets.count
        if detailsChanged {
            // The local alert has its own copy of the previous weight and reps.
            cancelNotification()
            scheduleNotification(after: end.timeIntervalSinceNow)
        }
        persist()
        updateActivity(to: end)
    }

    func stopIfStarted(by setID: UUID) {
        if isRunning && sourceSetID == setID { stop() }
    }

    func stop() {
        ticker?.invalidate()
        ticker = nil
        endsAt = nil
        startedAt = nil
        remaining = 0
        total = 0
        exerciseName = nil
        setDetails = nil
        completedSets = 0
        totalSets = 0
        lastTickSecond = nil
        cancelNotification()
        endActivity()
        persist()
    }

    /// Пересчёт после возврата из фона.
    func refresh() {
        guard let endsAt else { return }
        remaining = endsAt.timeIntervalSinceNow
        if remaining <= 0 {
            // Если таймер истёк в фоне раньше чем 2 секунды назад, системное
            // уведомление уже отыграло — не звеним с опозданием при открытии.
            finish(silent: remaining < -2)
        }
    }

    private func scheduleTicker() {
        ticker?.invalidate()
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            guard let self, let endsAt = self.endsAt else { return }
            self.remaining = endsAt.timeIntervalSinceNow

            let secondsLeft = Int(ceil(self.remaining))
            if self.isSoundEnabled && secondsLeft <= 3 && secondsLeft >= 1 && self.lastTickSecond != secondsLeft {
                self.lastTickSecond = secondsLeft
                AudioServicesPlaySystemSound(1057) // Короткий мягкий тик
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }

            if self.remaining <= 0 { self.finish(silent: self.remaining < -2) }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func finish(silent: Bool = false) {
        ticker?.invalidate()
        ticker = nil
        endsAt = nil
        startedAt = nil
        remaining = 0
        total = 0
        exerciseName = nil
        setDetails = nil
        completedSets = 0
        totalSets = 0
        lastTickSecond = nil
        // In the background the system alert is the only finish signal. A late
        // ticker must not withdraw it before iOS has delivered it.
        let foreground = UIApplication.shared.applicationState == .active
        if foreground { cancelNotification() } else { notificationID = nil }
        endActivity()
        persist()
        if !silent && foreground {
            if isSoundEnabled {
                AudioServicesPlaySystemSound(1025) // Завершающий приятный аккорд
            }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    // MARK: - Live Activity

    private func startActivity(
        from start: Date,
        to end: Date,
        exerciseName: String,
        setDetails: String,
        completedSets: Int,
        totalSets: Int,
        imageFile: String?,
        artKey: String?
    ) {
        activityIssue = nil

        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            activityIssue = "Живые активности выключены в настройках iOS"
            return
        }

        let state = RestActivityAttributes.ContentState(
            startedAt: start,
            endsAt: end,
            exerciseName: L(exerciseName),
            setDetails: L(setDetails),
            completedSets: completedSets,
            totalSets: totalSets,
            imageFile: imageFile,
            artKey: artKey,
            workoutStart: WorkoutSessionManager.shared.activeWorkout == nil ? nil : WorkoutSessionManager.shared.startDate
        )
        // Consecutive sets restart the countdown without tearing down the island.
        if let current = activity, current.activityState == .active || current.activityState == .stale {
            Task { await current.update(ActivityContent(state: state, staleDate: end)) }
            return
        }
        endActivity()
        do {
            activity = try Activity.request(
                attributes: RestActivityAttributes(),
                content: ActivityContent(state: state, staleDate: end),
                pushType: nil
            )
        } catch {
            activityIssue = "Активность не создана: \(error.localizedDescription)"
        }
    }

    private func updateActivity(to end: Date) {
        guard let activity else { return }
        let state = RestActivityAttributes.ContentState(
            startedAt: startedAt ?? activity.content.state.startedAt,
            endsAt: end,
            exerciseName: exerciseName.map(L) ?? activity.content.state.exerciseName,
            setDetails: setDetails.map(L) ?? activity.content.state.setDetails,
            completedSets: completedSets,
            totalSets: totalSets,
            imageFile: activity.content.state.imageFile,
            artKey: exerciseName.map { ExerciseArt.key(for: $0) } ?? activity.content.state.artKey,
            workoutStart: activity.content.state.workoutStart
        )
        Task {
            await activity.update(ActivityContent(state: state, staleDate: end))
        }
    }

    private func endActivity() {
        let current = self.activity
        self.activity = nil
        let orphans = Activity<RestActivityAttributes>.activities
        guard current != nil || !orphans.isEmpty else { return }
        Task {
            if let current { await current.end(nil, dismissalPolicy: .immediate) }
            for item in orphans where item.id != current?.id {
                await item.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    // MARK: - Сохранение

    /// Отдых переживает выгрузку приложения: iOS закрывает свёрнутое приложение,
    /// а Live Activity на экране остаётся. Без этого после перезапуска таймер
    /// был пуст, а кнопки на острове уже ничего не делали.
    private struct Saved: Codable {
        var startedAt: Date
        var endsAt: Date
        var total: TimeInterval
        var exerciseName: String?
        var setDetails: String?
        var completedSets: Int
        var totalSets: Int
        var sourceSetID: UUID?
        var notificationID: String?
    }

    private static let storageKey = "rest_timer_state"

    private func persist() {
        guard let startedAt, let endsAt else {
            UserDefaults.standard.removeObject(forKey: Self.storageKey)
            return
        }
        let saved = Saved(
            startedAt: startedAt, endsAt: endsAt, total: total,
            exerciseName: exerciseName, setDetails: setDetails,
            completedSets: completedSets, totalSets: totalSets,
            sourceSetID: sourceSetID, notificationID: notificationID
        )
        if let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    private func restore() {
        let live = Activity<RestActivityAttributes>.activities
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let saved = try? JSONDecoder().decode(Saved.self, from: data),
              saved.endsAt > Date()
        else {
            // Отдых кончился, пока приложения не было, — гасим осиротевшие активности.
            UserDefaults.standard.removeObject(forKey: Self.storageKey)
            for activity in live {
                Task { await activity.end(nil, dismissalPolicy: .immediate) }
            }
            return
        }
        startedAt = saved.startedAt
        endsAt = saved.endsAt
        total = saved.total
        remaining = saved.endsAt.timeIntervalSinceNow
        exerciseName = saved.exerciseName
        setDetails = saved.setDetails
        completedSets = saved.completedSets
        totalSets = saved.totalSets
        sourceSetID = saved.sourceSetID
        notificationID = saved.notificationID
        activity = live.first
        for extra in live.dropFirst() {
            Task { await extra.end(nil, dismissalPolicy: .immediate) }
        }
        scheduleTicker()
    }

    // MARK: - Уведомление

    private func scheduleNotification(after duration: TimeInterval) {
        guard duration > 0, let endsAt else { return }
        // Идентификатор заводим сразу, а не в ответе на запрос разрешения:
        // ответ приходит позже, и «Пропустить» в этот промежуток не находил,
        // что отменять, — «Отдых закончен» приходил уже после пропуска.
        let id = UUID().uuidString
        notificationID = id
        persist()

        let content = UNMutableNotificationContent()
        content.title = L(exerciseName.map { "Отдых закончен: \($0)" } ?? "Отдых закончен")
        content.body = L(setDetails.map { "Пора к следующему подходу. Прошлый: \($0)." } ?? "Пора к следующему подходу.")
        content.sound = isSoundEnabled ? .default : nil

        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            DispatchQueue.main.async {
                // Пока спрашивали разрешение, отдых могли пропустить или продлить.
                guard self.notificationID == id else { return }
                let left = endsAt.timeIntervalSinceNow
                guard left > 0 else { return }
                center.add(UNNotificationRequest(
                    identifier: id,
                    content: content,
                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: left, repeats: false)
                )) { error in
                    guard error == nil else { return }
                    DispatchQueue.main.async {
                        if self.notificationID != id {
                            center.removePendingNotificationRequests(withIdentifiers: [id])
                        }
                    }
                }
            }
        }
    }

    private func cancelNotification() {
        guard let notificationID else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [notificationID])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [notificationID])
        self.notificationID = nil
    }
}
