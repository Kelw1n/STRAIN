import CoreMotion
import Foundation
import Observation

// MARK: - Модели шагов за день (CoreMotion / iLoader-safe, без HealthKit)

struct StepsDayRecord: Codable, Equatable, Identifiable, Sendable {
    let dayKey: String
    var steps: Int
    var distanceMeters: Double

    var id: String { dayKey }
}

struct StepsDayPoint: Identifiable, Equatable, Sendable {
    let dayKey: String
    let date: Date
    let steps: Int
    let distanceMeters: Double
    let isToday: Bool

    var id: String { dayKey }
}

enum StepsAuthorization: Equatable, Sendable {
    case unavailable
    case notDetermined
    case authorized
    case denied
}

// MARK: - Чистая аналитика и форматирование

enum StepsAnalytics {
    static let defaultGoal = 10_000
    static let minGoal = 1_000
    static let maxGoal = 50_000
    static let presetGoals = [6_000, 8_000, 10_000, 12_000, 15_000]

    static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 1970, comps.month ?? 1, comps.day ?? 1)
    }

    static func formatSteps(_ steps: Int) -> String {
        let value = max(0, steps)
        let digits = String(value)
        var result = ""
        for (idx, ch) in digits.enumerated() {
            if idx > 0 && (digits.count - idx) % 3 == 0 {
                result.append(" ")
            }
            result.append(ch)
        }
        return result
    }

    static func formatGoalShort(_ goal: Int) -> String {
        if goal % 1_000 == 0 {
            return L("\(goal / 1_000)к")
        }
        return formatSteps(goal)
    }

    static func distanceKm(steps: Int, distanceMeters: Double) -> Double {
        if distanceMeters > 0 {
            return distanceMeters / 1000.0
        }
        return Double(max(0, steps)) * 0.00074
    }

    static func formatKm(_ km: Double) -> String {
        let formatted = String(format: "%.1f", max(0, km))
        return L10n.isEnglish ? formatted : formatted.replacingOccurrences(of: ".", with: ",")
    }

    static func estimatedKcal(steps: Int) -> Int {
        Int((Double(max(0, steps)) * 0.04).rounded())
    }

    static func streakDays(
        history: [String: StepsDayRecord],
        goal: Int,
        today: Date = Date(),
        calendar: Calendar = .current
    ) -> Int {
        let safeGoal = max(1, goal)
        let todayStart = calendar.startOfDay(for: today)
        let todayKey = dayKey(for: todayStart, calendar: calendar)
        let startOffset = (history[todayKey]?.steps ?? 0) >= safeGoal ? 0 : 1
        var streak = 0
        for offset in startOffset..<(startOffset + 365) {
            guard let date = calendar.date(byAdding: .day, value: -offset, to: todayStart) else { break }
            let key = dayKey(for: date, calendar: calendar)
            if (history[key]?.steps ?? 0) >= safeGoal {
                streak += 1
            } else {
                break
            }
        }
        return streak
    }

    static func series(
        history: [String: StepsDayRecord],
        days: Int,
        today: Date = Date(),
        calendar: Calendar = .current
    ) -> [StepsDayPoint] {
        let safeDays = max(1, days)
        let todayStart = calendar.startOfDay(for: today)
        let todayKey = dayKey(for: todayStart, calendar: calendar)
        return (0..<safeDays).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: todayStart) else { return nil }
            let key = dayKey(for: date, calendar: calendar)
            let record = history[key]
            return StepsDayPoint(
                dayKey: key,
                date: date,
                steps: record?.steps ?? 0,
                distanceMeters: record?.distanceMeters ?? 0,
                isToday: key == todayKey
            )
        }
    }

    static func pruned(
        _ history: [String: StepsDayRecord],
        today: Date = Date(),
        keepDays: Int = 180,
        calendar: Calendar = .current
    ) -> [String: StepsDayRecord] {
        let todayStart = calendar.startOfDay(for: today)
        guard let cutoff = calendar.date(byAdding: .day, value: -keepDays, to: todayStart) else { return history }
        let cutoffKey = dayKey(for: cutoff, calendar: calendar)
        return history.filter { $0.key >= cutoffKey }
    }
}

// MARK: - Сервис подсчёта шагов через CMPedometer

@MainActor
@Observable
final class StepsService {
    static let shared = StepsService()

    private static let historyKey = "strain_steps_history_v1"
    private static let goalKey = "strain_steps_goal_v1"

    private(set) var authorization: StepsAuthorization = .notDetermined
    private(set) var history: [String: StepsDayRecord] = [:]
    private(set) var isLoading = false
    private(set) var activeDayKey: String

    private(set) var reminderEnabled: Bool
    private(set) var reminderHour: Int
    private(set) var reminderMinute: Int
    private(set) var reminderPermissionDenied = false

    var dailyGoal: Int {
        didSet {
            let clamped = min(StepsAnalytics.maxGoal, max(StepsAnalytics.minGoal, dailyGoal))
            if dailyGoal != clamped {
                dailyGoal = clamped
                return
            }
            UserDefaults.standard.set(clamped, forKey: Self.goalKey)
            syncReminderIfNeeded(force: true)
        }
    }

    @ObservationIgnored private let pedometer = CMPedometer()
    @ObservationIgnored private var liveActive = false
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var lastSyncedReminderSteps: Int = -1
    @ObservationIgnored private var lastSyncedReminderGoalMet: Bool? = nil

    var todayRecord: StepsDayRecord? {
        history[activeDayKey]
    }

    var todaySteps: Int {
        history[StepsAnalytics.dayKey(for: Date())]?.steps ?? 0
    }

    var todayDistanceKm: Double {
        let key = StepsAnalytics.dayKey(for: Date())
        let rec = history[key]
        return StepsAnalytics.distanceKm(steps: rec?.steps ?? 0, distanceMeters: rec?.distanceMeters ?? 0)
    }

    var todayKcal: Int {
        StepsAnalytics.estimatedKcal(steps: todaySteps)
    }

    var progress: Double {
        min(1.0, Double(todaySteps) / Double(max(dailyGoal, 1)))
    }

    var streakDays: Int {
        StepsAnalytics.streakDays(history: history, goal: dailyGoal)
    }

    func series(days: Int) -> [StepsDayPoint] {
        StepsAnalytics.series(history: history, days: days)
    }

    private init() {
        let savedGoal = UserDefaults.standard.integer(forKey: Self.goalKey)
        if savedGoal >= StepsAnalytics.minGoal && savedGoal <= StepsAnalytics.maxGoal {
            dailyGoal = savedGoal
        } else {
            dailyGoal = StepsAnalytics.defaultGoal
        }
        reminderEnabled = UserDefaults.standard.bool(forKey: StepsReminders.enabledKey)
        if UserDefaults.standard.object(forKey: StepsReminders.hourKey) != nil {
            reminderHour = min(23, max(0, UserDefaults.standard.integer(forKey: StepsReminders.hourKey)))
        } else {
            reminderHour = StepsReminders.defaultHour
        }
        if UserDefaults.standard.object(forKey: StepsReminders.minuteKey) != nil {
            reminderMinute = min(59, max(0, UserDefaults.standard.integer(forKey: StepsReminders.minuteKey)))
        } else {
            reminderMinute = StepsReminders.defaultMinute
        }
        activeDayKey = StepsAnalytics.dayKey(for: Date())
        if let data = UserDefaults.standard.data(forKey: Self.historyKey),
           let decoded = try? JSONDecoder().decode([String: StepsDayRecord].self, from: data) {
            history = StepsAnalytics.pruned(decoded)
        }
        syncAuthorizationStatus()
    }

    func syncAuthorizationStatus() {
        guard CMPedometer.isStepCountingAvailable() else {
            authorization = .unavailable
            return
        }
        switch CMPedometer.authorizationStatus() {
        case .authorized:
            authorization = .authorized
        case .notDetermined:
            authorization = .notDetermined
        case .denied, .restricted:
            authorization = .denied
        @unknown default:
            authorization = .denied
        }
    }

    /// Безопасное обновление: никогда не вызывает системный запрос, пока статус `.notDetermined`.
    func refreshIfAuthorized() {
        syncAuthorizationStatus()
        guard authorization == .authorized else { return }
        loadRecentDaysAndStartLive()
    }

    /// Запрос разрешения «Движение и фитнес» по явному нажатию пользователя.
    func requestAccessAndStart() {
        syncAuthorizationStatus()
        guard authorization != .unavailable, authorization != .denied else { return }

        let cal = Calendar.current
        let now = Date()
        let start = cal.startOfDay(for: now)
        let key = StepsAnalytics.dayKey(for: start, calendar: cal)
        isLoading = true

        Task { @MainActor in
            let result = await self.queryRange(from: start, to: now)
            self.isLoading = false
            self.syncAuthorizationStatus()
            if result.denied {
                self.authorization = .denied
                return
            }
            if self.authorization == .authorized {
                self.history[key] = StepsDayRecord(dayKey: key, steps: result.steps, distanceMeters: result.meters)
                self.activeDayKey = key
                self.persistHistory()
                self.loadRecentDaysAndStartLive()
            }
        }
    }

    func loadRecentDaysAndStartLive() {
        refreshTask?.cancel()
        refreshTask = Task { @MainActor in
            let cal = Calendar.current
            let now = Date()
            let todayStart = cal.startOfDay(for: now)
            let todayKey = StepsAnalytics.dayKey(for: todayStart, calendar: cal)
            self.activeDayKey = todayKey
            self.isLoading = true

            for offset in 0...6 {
                if Task.isCancelled { return }
                guard let dayStart = cal.date(byAdding: .day, value: -offset, to: todayStart),
                      let nextStart = cal.date(byAdding: .day, value: 1, to: dayStart) else { continue }
                let rangeEnd = offset == 0 ? now : nextStart
                let key = StepsAnalytics.dayKey(for: dayStart, calendar: cal)
                let result = await self.queryRange(from: dayStart, to: rangeEnd)
                if Task.isCancelled { return }
                if result.denied {
                    self.authorization = .denied
                    self.isLoading = false
                    self.stopLiveUpdates()
                    return
                }
                if offset == 0 {
                    self.history[key] = StepsDayRecord(dayKey: key, steps: result.steps, distanceMeters: result.meters)
                } else if result.steps > 0 || self.history[key] == nil {
                    self.history[key] = StepsDayRecord(dayKey: key, steps: result.steps, distanceMeters: result.meters)
                }
            }

            self.history = StepsAnalytics.pruned(self.history, today: now, calendar: cal)
            self.persistHistory()
            self.syncReminderIfNeeded(force: true)
            self.isLoading = false
            self.startLiveUpdates()
        }
    }

    func startLiveUpdates() {
        pedometer.stopUpdates()
        liveActive = false
        guard authorization == .authorized, CMPedometer.isStepCountingAvailable() else { return }

        let cal = Calendar.current
        let startOfToday = cal.startOfDay(for: Date())
        activeDayKey = StepsAnalytics.dayKey(for: startOfToday, calendar: cal)
        liveActive = true

        pedometer.startUpdates(from: startOfToday) { [weak self] data, error in
            let steps = data?.numberOfSteps.intValue
            let meters = data?.distance?.doubleValue
            let code = (error as NSError?)?.code
            let isDenied = code == Int(CMErrorMotionActivityNotAuthorized.rawValue)

            Task { @MainActor [weak self] in
                guard let self, self.liveActive else { return }
                if isDenied {
                    self.authorization = .denied
                    self.stopLiveUpdates()
                    return
                }
                guard let steps else { return }
                let currentKey = StepsAnalytics.dayKey(for: Date())
                if currentKey != self.activeDayKey {
                    self.loadRecentDaysAndStartLive()
                    return
                }
                let existingMeters = self.history[currentKey]?.distanceMeters ?? 0
                self.history[currentKey] = StepsDayRecord(
                    dayKey: currentKey,
                    steps: max(0, steps),
                    distanceMeters: max(0, meters ?? existingMeters)
                )
                self.persistHistory()
                self.syncReminderIfNeeded(force: false)
            }
        }
    }

    func stopLiveUpdates() {
        syncReminderIfNeeded(force: true)
        refreshTask?.cancel()
        refreshTask = nil
        pedometer.stopUpdates()
        liveActive = false
    }

    // MARK: - Вечернее напоминание

    func setReminderEnabled(_ enabled: Bool) {
        reminderEnabled = enabled
        reminderPermissionDenied = false
        UserDefaults.standard.set(enabled, forKey: StepsReminders.enabledKey)
        if enabled {
            StepsReminders.reschedule(
                enabled: true,
                hour: reminderHour,
                minute: reminderMinute,
                todaySteps: todaySteps,
                goal: dailyGoal,
                requestAuthIfNeeded: true
            ) { [weak self] in
                guard let self else { return }
                self.reminderPermissionDenied = true
                self.reminderEnabled = false
                UserDefaults.standard.set(false, forKey: StepsReminders.enabledKey)
            }
            lastSyncedReminderSteps = todaySteps
            lastSyncedReminderGoalMet = todaySteps >= dailyGoal
        } else {
            StepsReminders.cancel()
            lastSyncedReminderSteps = -1
            lastSyncedReminderGoalMet = nil
        }
    }

    func setReminderTime(hour: Int, minute: Int) {
        let h = min(23, max(0, hour))
        let m = min(59, max(0, minute))
        reminderHour = h
        reminderMinute = m
        UserDefaults.standard.set(h, forKey: StepsReminders.hourKey)
        UserDefaults.standard.set(m, forKey: StepsReminders.minuteKey)
        if reminderEnabled {
            StepsReminders.reschedule(
                enabled: true,
                hour: h,
                minute: m,
                todaySteps: todaySteps,
                goal: dailyGoal,
                requestAuthIfNeeded: false
            )
            lastSyncedReminderSteps = todaySteps
            lastSyncedReminderGoalMet = todaySteps >= dailyGoal
        }
    }

    private func syncReminderIfNeeded(force: Bool) {
        guard reminderEnabled else { return }
        let steps = todaySteps
        let goalMet = steps >= dailyGoal
        let shouldUpdate = force
            || lastSyncedReminderGoalMet != goalMet
            || lastSyncedReminderSteps < 0
            || abs(steps - lastSyncedReminderSteps) >= 150
        guard shouldUpdate else { return }
        lastSyncedReminderSteps = steps
        lastSyncedReminderGoalMet = goalMet
        StepsReminders.reschedule(
            enabled: true,
            hour: reminderHour,
            minute: reminderMinute,
            todaySteps: steps,
            goal: dailyGoal,
            requestAuthIfNeeded: false
        )
    }

    private func queryRange(from start: Date, to end: Date) async -> (steps: Int, meters: Double, denied: Bool) {
        await withCheckedContinuation { continuation in
            pedometer.queryPedometerData(from: start, to: end) { data, error in
                let code = (error as NSError?)?.code
                let isDenied = code == Int(CMErrorMotionActivityNotAuthorized.rawValue)
                let steps = max(0, data?.numberOfSteps.intValue ?? 0)
                let meters = max(0, data?.distance?.doubleValue ?? 0)
                continuation.resume(returning: (steps, meters, isDenied))
            }
        }
    }

    private func persistHistory() {
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: Self.historyKey)
        }
    }
}
