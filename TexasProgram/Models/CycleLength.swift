import Foundation

struct LiftProgress: Identifiable {
    let rule: PersonalRule
    let stages: [PersonalStage]
    let finishWeek: Int?
    let available: Int
    let paused: Bool

    var id: String { rule.lift }
    var name: String { id == "bench" ? "Жим лёжа" : (id == "squat" ? "Приседания" : "Становая тяга") }
    var done: Int { min(rule.completed.count, stages.count) }
    var finished: Bool { !stages.isEmpty && done == stages.count }
    var next: PersonalStage? { stages.indices.contains(done) ? stages[done] : nil }
}

extension ProgramProfile {
    var flexibleCycle: Bool {
        programKind == .fullBody || programKind == .upperLower || (programKind == .custom && customProgram != nil)
    }

    var cycleBenchCount: Int { min(52, max(1, cycleWeeks ?? 7)) * 2 }

    // Не скрываем в укороченной части даже незавершённый подход или заметку.
    var minimumCycleWeeks: Int {
        var recorded = Set(completedDayKeys)
        recorded.formUnion(completionLog.map(\.key))
        recorded.formUnion(workoutNotes.keys)
        for key in setLog.keys { recorded.insert(String(key.prefix { $0 != "|" })) }
        for key in setProgress.keys { recorded.insert(String(key.prefix { $0 != "|" })) }
        var minimum = max(currentWeek, activeSkips.map(\.week).max() ?? 1)
        if programKind == .upperLower { minimum = max(minimum, ((completedBenchSessions.max() ?? 0) + 1) / 2) }
        for week in workoutPlan.weeks where week.number > minimum {
            if liftReports.contains(where: { $0.key == reportKey(week: week.number) }) ||
                week.days.contains(where: { recorded.contains(dayKey(week: week.number, day: $0.number)) }) {
                minimum = week.number
            }
        }
        return min(workoutPlan.weeks.count, minimum)
    }

    // В старых черновиках «каждую неделю» заканчивалось последней
    // неделей плана. Одна конкретная неделя никогда не копируется.
    func extendedEdits(from last: Int) -> [PlanEdit] {
        guard cycleWeeks == nil, last > 0 && last < 52 else { return planEdits }
        return planEdits.map { edit in
            guard edit.week == nil, !edit.isPeaking, let weeks = edit.includedWeeks,
                  let end = weeks.max(), end <= last else { return edit }
            // Последняя неделя могла быть исключением из повторяющейся строки.
            if end < last {
                guard edit.kind == .add else { return edit }
                let row = edit.addedRowID ?? edit.id
                let overrides = planEdits.filter {
                    $0.kind == .add && !$0.isPeaking && $0.day == edit.day && ($0.addedRowID ?? $0.id) == row
                }
                guard ((end + 1)...last).allSatisfy({ week in
                    overrides.contains { $0.week == week && $0.matches(week: week, day: edit.day, isPeaking: false) }
                }) else { return edit }
            }
            var value = edit
            value.includedWeeks = weeks + Array((last + 1)...52)
            return value
        }
    }

    @discardableResult
    func resizeCycle(to count: Int) -> Bool {
        guard flexibleCycle, (1...52).contains(count), count >= minimumCycleWeeks else { return false }
        let old = workoutPlan.weeks.count
        guard count != old else { return false }
        planEdits = extendedEdits(from: old)
        cycleWeeks = count
        if programKind == .custom { customProgram?.weeks = count }
        return true
    }

    func rulesToPause(for program: CustomProgram?) -> [PersonalRule]? {
        var saved = pausedRules ?? []
        for rule in customProgram?.liftRules ?? [] {
            saved.removeAll { $0.lift == rule.lift }
            if rule.completed.count < rule.stages().count { saved.append(rule) }
        }
        saved.removeAll { item in program?.liftRules?.contains { $0.lift == item.lift } == true }
        return saved.isEmpty ? nil : saved
    }

    func setPlanRule(_ value: PersonalRule?, lift: String) {
        guard programKind == .custom, var custom = customProgram else { return }
        var rules = (custom.liftRules ?? []).filter { $0.lift != lift }
        if let value { rules.append(value) }
        custom.liftRules = rules.isEmpty ? nil : rules
        customProgram = custom
        pausedRules?.removeAll { $0.lift == lift }
    }

    // Прогноз по реальным вхождениям движения, без записи в профиль.
    // Два блока одного движения за день расходуют лишь один этап.
    func liftProgress(proposing proposed: PersonalRule? = nil) -> [LiftProgress] {
        guard programKind == .custom, var program = customProgram else { return [] }
        var rules = program.liftRules ?? []
        if let proposed {
            rules.removeAll { $0.lift == proposed.lift }
            rules.append(proposed)
        }
        let active = Set(rules.map(\.lift))
        rules += (pausedRules ?? []).filter { !active.contains($0.lift) }
        guard !rules.isEmpty else { return [] }
        let floor = schedulingFloorWeek()
        let edits = extendedEdits(from: program.weeks)
        program.weeks = 52
        let projection = applyEdits(to: program.plan, using: edits)
        let done = Set(completedDayKeys)
        var slots = [String: [Int]]()
        for week in projection.weeks where week.number >= floor {
            for day in week.days where !done.contains(dayKey(week: week.number, day: day.number))
                && !isSkipped(week: week.number, day: day.number) {
                for lift in Set(day.exercises.compactMap({ PersonalRule.liftID($0.name) })) {
                    slots[lift, default: []].append(week.number)
                }
            }
        }
        return rules.map { rule in
            let stages = rule.stages()
            let left = stages.count - rule.completed.count
            let weeks = slots[rule.lift] ?? []
            let finish = left > 0 && left <= weeks.count ? weeks[left - 1] : nil
            return LiftProgress(rule: rule, stages: stages, finishWeek: finish,
                                available: weeks.count, paused: !active.contains(rule.lift))
        }
    }
}

extension CustomProgram {
    // Конструктор ещё не имеет расписания и записанных тренировок.
    var suggestedCycle: Int? {
        var result = 0
        for rule in liftRules ?? [] {
            let frequency = days.filter { day in
                day.exercises.contains { PersonalRule.liftID($0.name) == rule.lift }
            }.count
            guard frequency > 0 else { continue }
            let left = max(0, rule.stages().count - rule.completed.count)
            result = max(result, (left + frequency - 1) / frequency)
        }
        return result > weeks ? result : nil
    }
}

extension ProgramProfile {
    func suggestedCycle(proposing rule: PersonalRule? = nil) -> Int? {
        let open = liftProgress(proposing: rule).filter { !$0.paused && !$0.finished }
        guard !open.isEmpty else { return nil }
        if open.contains(where: { $0.finishWeek == nil }) { return 53 }
        guard let last = open.compactMap(\.finishWeek).max(), last > workoutPlan.weeks.count else { return nil }
        return last
    }
}
