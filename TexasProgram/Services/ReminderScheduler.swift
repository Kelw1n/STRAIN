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

        let start = calendar.startOfDay(for: now)
        let excluded = Set(profile.activeSkips.map { calendar.startOfDay(for: $0.date) }.filter { $0 >= start })
        let affected = Set(excluded.map { calendar.component(.weekday, from: $0) })
        // Leave room for non-training notifications within the iOS limit.
        let perDay = min(skipWeeks, max(1, 48 / max(1, profile.weekdays.count * profile.activeReminderOffsets.count)))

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

                // Weekly triggers cannot exclude one date. Schedule only the affected
                // weekdays as individual occurrences until the next refresh.
                if (trainedToday && weekday == today) || affected.contains(weekday) {
                    var requests: [UNNotificationRequest] = []
                    let first = (weekday - today + 7) % 7
                    for index in 0..<(perDay + excluded.count + 2) {
                        guard let day = calendar.date(byAdding: .day, value: first + index * 7, to: start),
                              !excluded.contains(day), !(trainedToday && day == start),
                              let date = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day),
                              date > now else { continue }
                        requests.append(UNNotificationRequest(
                            identifier: identifier + "-\(requests.count + 1)",
                            content: content,
                            trigger: UNCalendarNotificationTrigger(
                                dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date),
                                repeats: false
                            )
                        ))
                        if requests.count == perDay { break }
                    }
                    return requests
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
