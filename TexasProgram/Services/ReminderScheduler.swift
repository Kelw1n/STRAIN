import Foundation
import UserNotifications

/// Напоминания о тренировке в дни расписания.
///
/// Уведомления повторяющиеся, по одному на день недели: система сама будит их
/// каждую неделю, приложению для этого просыпаться не нужно. Поэтому в тексте
/// нет весов — они меняются от недели к неделе, а само уведомление нет.
enum ReminderScheduler {

    private static let prefix = "strain-workout-"
    private static let genLock = NSLock()
    private static var generation: Int = 0

    /// Пересобирает расписание напоминаний под текущие настройки профиля.
    ///
    /// Всегда сначала снимает старые: поменялся день недели или время —
    /// прошлое уведомление осталось бы висеть.
    static func reschedule(for profile: ProgramProfile) {
        genLock.lock()
        generation += 1
        let expected = generation
        genLock.unlock()

        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)

        guard profile.reminderEnabled, !profile.isPaused else { return }

        let requests = plan(for: profile)
        guard !requests.isEmpty else { return }

        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            genLock.lock()
            let current = generation
            genLock.unlock()
            guard current == expected else { return }
            for request in requests { center.add(request) }
        }
    }

    static func cancel() {
        genLock.lock()
        generation += 1
        genLock.unlock()
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    /// Идентификаторы на все дни недели и все варианты напоминаний: снимаем
    /// с запасом, чтобы не зависеть от того, каким расписание было в прошлый раз.
    private static var identifiers: [String] {
        (1...7).flatMap { weekday in
            TrainingGoal.offsetOptions.flatMap { offset -> [String] in
                let base = prefix + "\(weekday)" + suffix(offset)
                return [base] + (1...skipWeeks).map { base + "-\($0)" }
            }
        }
    }

    /// Напоминание в начале тренировки — без приставки, как было до нескольких напоминаний.
    private static func suffix(_ offset: Int) -> String { offset == 0 ? "" : "-m\(offset)" }

    /// На сколько недель вперёд ставим разовые напоминания вместо повторяющегося,
    /// когда сегодняшняя тренировка уже сделана.
    private static let skipWeeks = 4

    /// Что именно поставим. Вынесено отдельно, чтобы это можно было проверить
    /// тестом, не трогая систему уведомлений.
    ///
    /// У каждого дня своё время тренировки, у каждой тренировки — до трёх
    /// напоминаний: в начале и за 15 минут — 2 часа до неё. Напоминание,
    /// которое выпало бы на вчера, не ставим.
    static func plan(for profile: ProgramProfile, now: Date = Date(), calendar: Calendar = .current) -> [UNNotificationRequest] {
        guard profile.reminderEnabled, !profile.isPaused else { return [] }
        let trainedToday = profile.completionLog.contains { calendar.isDate($0.date, inSameDayAs: now) }
            || profile.skippedOn(now, calendar: calendar)
            || profile.isDeferredToday(now, calendar: calendar)
        let today = calendar.component(.weekday, from: now)

        return profile.weekdays.enumerated().flatMap { index, weekday -> [UNNotificationRequest] in
            let training = profile.trainingMinutes(weekday: weekday)
            return profile.activeReminderOffsets.flatMap { offset -> [UNNotificationRequest] in
                let minutes = training - offset
                guard minutes >= 0 else { return [] }
                let content = UNMutableNotificationContent()
                content.title = L(offset == 0 ? "Сегодня тренировка" : "Тренировка \(TrainingGoal.inText(offset))")
                content.body = L(body(for: index + 1, profile: profile))
                content.sound = .default
                let identifier = prefix + "\(weekday)" + suffix(offset)

                // Утром уже потренировался — повторяющееся напоминание всё равно
                // пришло бы вечером. Вместо него разовые на следующие недели;
                // при следующем запуске приложения вернётся обычное.
                if trainedToday, weekday == today,
                   let tonight = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: now) {
                    return (1...skipWeeks).compactMap { week -> UNNotificationRequest? in
                        guard let date = calendar.date(byAdding: .day, value: 7 * week, to: tonight) else { return nil }
                        return UNNotificationRequest(
                            identifier: identifier + "-\(week)",
                            content: content,
                            trigger: UNCalendarNotificationTrigger(
                                dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date),
                                repeats: false
                            )
                        )
                    }
                }

                var components = DateComponents()
                components.weekday = weekday
                components.hour = minutes / 60
                components.minute = minutes % 60
                return [UNNotificationRequest(
                    identifier: identifier,
                    content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
                )]
            }
        }
    }

    /// В режиме очереди тип дня заранее неизвестен — он зависит от того,
    /// что осталось невыполненным, поэтому обещать «день 2» нельзя.
    private static func body(for day: Int, profile: ProgramProfile) -> String {
        guard profile.scheduleMode == .weekday else { return "Загляни в приложение — план ждёт." }
        return "По расписанию день \(day). Открой приложение и посмотри веса."
    }
}
