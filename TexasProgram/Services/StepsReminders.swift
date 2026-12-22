import Foundation
import UserNotifications

/// Вечернее напоминание о шагах: тихое уведомление в выбранное время (по умолчанию 19:30),
/// только если дневная цель ещё не закрыта. Если цель закрыта — вечером тишина.
@MainActor
enum StepsReminders {
    static let prefix = "strain-steps-evening-"
    static let enabledKey = "strain_steps_reminder_enabled_v1"
    static let hourKey = "strain_steps_reminder_hour_v1"
    static let minuteKey = "strain_steps_reminder_minute_v1"
    private static let scheduledKey = "strain_steps_reminder_ids_v1"

    static let defaultHour = 19
    static let defaultMinute = 30
    static let presetTimes: [(hour: Int, minute: Int)] = [
        (18, 30), (19, 30), (20, 30), (21, 0)
    ]

    struct Planned: Equatable {
        let identifier: String
        let components: DateComponents
        let body: String
    }

    nonisolated static func formatTime(hour: Int, minute: Int) -> String {
        String(format: "%02d:%02d", max(0, min(23, hour)), max(0, min(59, minute)))
    }

    nonisolated static func remainingBody(remaining: Int) -> String {
        let safe = max(1, remaining)
        let mins = max(1, Int((Double(safe) / 100.0).rounded()))
        return L("До цели осталось \(StepsAnalytics.formatSteps(safe)) \(RuPlural.word(safe, "шаг", "шага", "шагов")) — ~\(mins) мин прогулки")
    }

    nonisolated static func plan(
        enabled: Bool,
        hour: Int,
        minute: Int,
        todaySteps: Int,
        goal: Int,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [Planned] {
        guard enabled else { return [] }
        let safeHour = max(0, min(23, hour))
        let safeMinute = max(0, min(59, minute))
        let safeGoal = max(1, goal)
        let remaining = max(0, safeGoal - max(0, todaySteps))

        var items: [Planned] = []
        guard let todayAt = calendar.date(bySettingHour: safeHour, minute: safeMinute, second: 0, of: now) else {
            return []
        }

        // Сегодня — только если цель ещё не закрыта и вечернее время ещё не прошло.
        if remaining > 0 && todayAt > now {
            items.append(Planned(
                identifier: prefix + "0",
                components: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: todayAt),
                body: remainingBody(remaining: remaining)
            ))
        }

        // На следующие дни — разовые тихие напоминания (обновятся при открытии приложения).
        let futureBody = L("Проверь шаги за сегодня — до цели \(StepsAnalytics.formatSteps(safeGoal)) ещё есть время")
        for offset in 1...7 {
            guard let date = calendar.date(byAdding: .day, value: offset, to: todayAt) else { continue }
            items.append(Planned(
                identifier: prefix + "\(offset)",
                components: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date),
                body: futureBody
            ))
        }
        return items
    }

    private static var generation = 0

    static func reschedule(
        enabled: Bool,
        hour: Int,
        minute: Int,
        todaySteps: Int,
        goal: Int,
        requestAuthIfNeeded: Bool,
        onPermissionDenied: (() -> Void)? = nil
    ) {
        let center = UNUserNotificationCenter.current()
        let defaults = UserDefaults.standard
        let old = defaults.stringArray(forKey: scheduledKey) ?? []
        if !old.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: old)
        }

        let planned = plan(enabled: enabled, hour: hour, minute: minute, todaySteps: todaySteps, goal: goal)
        defaults.set(planned.map(\.identifier), forKey: scheduledKey)
        generation += 1
        let current = generation
        guard !planned.isEmpty else { return }

        if requestAuthIfNeeded {
            center.requestAuthorization(options: [.alert]) { granted, _ in
                Task { @MainActor in
                    guard current == generation else { return }
                    if !granted {
                        onPermissionDenied?()
                        return
                    }
                    enqueue(planned)
                }
            }
        } else {
            center.getNotificationSettings { settings in
                let ok = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
                Task { @MainActor in
                    guard current == generation, ok else { return }
                    enqueue(planned)
                }
            }
        }
    }

    private static func enqueue(_ planned: [Planned]) {
        let center = UNUserNotificationCenter.current()
        for item in planned {
            let content = UNMutableNotificationContent()
            content.title = L("Шаги за день")
            content.body = item.body
            content.sound = nil // Тихое напоминание
            let trigger = UNCalendarNotificationTrigger(dateMatching: item.components, repeats: false)
            center.add(UNNotificationRequest(identifier: item.identifier, content: content, trigger: trigger))
        }
    }

    static func cancel() {
        let defaults = UserDefaults.standard
        let old = defaults.stringArray(forKey: scheduledKey) ?? []
        if !old.isEmpty {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: old)
        }
        defaults.removeObject(forKey: scheduledKey)
        generation += 1
    }
}
