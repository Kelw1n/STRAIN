import Foundation
import WidgetKit

/// Складывает состояние профиля в общий контейнер и просит виджеты обновиться.
enum WidgetBridge {
    static func clear() {
        WidgetStore.clear()
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func publish(_ profile: ProgramProfile, now: Date = Date()) {
        if profile.isPaused {
            WidgetStore.save(WidgetSnapshot(
                relative: L("На паузе"),
                dateText: RuDate.dayMonth(now, calendar: WorkoutScheduler.trainingCalendar()),
                weekText: profile.pauseReason.map { L($0.title) } ?? L("Восстановление"),
                title: L(profile.programKind.rawValue),
                benchSession: nil,
                benchTopWeight: nil,
                doneDays: profile.completedDayCount,
                totalDays: profile.totalDays,
                isRestToday: true,
                updatedAt: now
            ))
            WidgetCenter.shared.reloadAllTimelines()
            return
        }

        let schedule = profile.schedule
        let calendar = WorkoutScheduler.trainingCalendar()

        guard let focus = schedule.focus else {
            WidgetStore.save(WidgetSnapshot(
                relative: L("Цикл завершён"),
                dateText: RuDate.dayMonth(now, calendar: calendar),
                weekText: "",
                title: L(profile.programKind.rawValue),
                benchSession: nil,
                benchTopWeight: nil,
                doneDays: profile.completedDayCount,
                totalDays: profile.totalDays,
                isRestToday: false,
                updatedAt: now
            ))
            WidgetCenter.shared.reloadAllTimelines()
            return
        }

        let bench = focus.benchSession.flatMap { session in
            profile.benchWave.first { $0.id == session }
        }
        let safeTop = bench.map { Int(min(max($0.topWeight.isFinite ? $0.topWeight.rounded() : 0, 0), 10000)) }

        WidgetStore.save(WidgetSnapshot(
            relative: L(schedule.relativeTitle(for: focus)),
            dateText: RuDate.dayMonth(focus.date, calendar: calendar),
            weekText: L("Неделя \(focus.week)"),
            title: L(focus.fullTitle),
            benchSession: focus.benchSession,
            benchTopWeight: safeTop,
            doneDays: profile.completedDayCount,
            totalDays: profile.totalDays,
            isRestToday: schedule.isRestDay,
            updatedAt: now,
            focusDate: focus.date
        ))
        WidgetCenter.shared.reloadAllTimelines()
    }
}
