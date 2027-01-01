import SwiftUI

struct RunningDay: View {
    @Environment(\.colorScheme) private var scheme
    private var manager: WorkoutSessionManager { .shared }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L("В ЗАЛЕ"))
                    .font(.strain(size: 11, weight: .bold))
                    .tracking(1.1)
                    .foregroundStyle(Theme.accent)
                Spacer()
                SessionClock(size: 20)
            }
            Text(verbatim: manager.activeWorkout?.fullTitle ?? L("Тренировка"))
                .font(.strain(size: 18, weight: .heavy, design: Theme.fontDesign))
                .foregroundStyle(.ink)
            let finished = manager.exercises.filter { !$0.sets.isEmpty && $0.sets.allSatisfy(\.isDone) }.count
            HStack {
                Text(L("Упражнения \(finished)/\(manager.exercises.count)"))
                Spacer()
                Text(L("Подходы \(manager.totalCompletedSets)/\(manager.totalSetsCount)"))
            }
            .font(.strain(size: 13, weight: .semibold, design: Theme.fontDesign))
            .monospacedDigit()
            .foregroundStyle(Color.ink.opacity(0.65))
            ProgressView(value: Double(manager.totalCompletedSets), total: Double(max(1, manager.totalSetsCount)))
                .tint(Theme.accent)
            if manager.totalTonnage > 0 {
                Text(verbatim: L("Тоннаж") + " · " + WeightFormat.kilograms(manager.totalTonnage))
                    .font(.strain(size: 14, weight: .bold, design: Theme.fontDesign))
                    .foregroundStyle(.ink)
            }
            if let next = manager.exercises.first(where: { $0.sets.contains { !$0.isDone } }) {
                Text(verbatim: L("Дальше") + " · " + L(next.prescription.name))
                    .font(.strain(size: 13))
                    .foregroundStyle(Color.ink.opacity(0.55))
            }
            Button { manager.expand(from: .card) } label: {
                Text(L("ПРОДОЛЖИТЬ ТРЕНИРОВКУ"))
                    .font(.strain(size: 15, weight: .black, design: Theme.fontDesign))
                    .tracking(1.1)
                    .foregroundStyle(.canvas)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(Color.ink, in: Capsule())
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle(scale: 0.99))
            .padding(.top, 4)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct FinishedDay: View {
    let profile: ProgramProfile
    let today: [CompletionRecord]
    let openBody: () -> Void
    let start: () -> Void

    var body: some View {
        let keys = Set(today.map(\.key))
        let logs = TrainingRecap.setsByDay(profile.setLog)
        let names = PersonalRecords.names(for: profile)
        let entries = keys.flatMap { Array((logs[$0] ?? [:]).keys) }.map { names[$0] ?? $0 }
        let groups = MuscleRecoveryEngine.workedRegions(for: entries, custom: profile.customExercises)
        let tonnage = keys.reduce(0.0) { $0 + profile.tonnage(forDayKey: $1) }
        let seconds = today.reduce(0) { $0 + ($1.durationSeconds ?? 0) }
        let records = newRecords(logs, names, keys)
        return VStack(alignment: .leading, spacing: 13) {
            Label(L("Сегодня выполнено · \(today.count)"), systemImage: "checkmark.circle.fill")
                .font(.strain(.headline)).foregroundStyle(Theme.success)
            Text(L("\(BetaFormat.number(tonnage)) кг  ·  \(seconds / 60) мин"))
                .font(.strain(.title, weight: .bold)).minimumScaleFactor(0.7).lineLimit(1)
            if let latest = today.last, let prior = profile.completionLog.filter({ $0.date < latest.date && $0.key != latest.key }).max(by: { $0.date < $1.date }) {
                let previous = profile.tonnage(forDayKey: prior.key)
                let current = profile.tonnage(forDayKey: latest.key)
                if previous > 0 && current > 0 {
                    let change = current - previous
                    Text(L("Последняя тренировка к предыдущей  ") + (change > 0 ? "+" : "") + BetaFormat.number(change) + " " + L("кг"))
                        .font(.strain(.footnote)).foregroundStyle(.secondary)
                }
            }
            if !records.isEmpty {
                Label(records.joined(separator: " · "), systemImage: "trophy.fill").font(.strain(.subheadline, weight: .bold)).foregroundStyle(Theme.accent)
            }
            if !groups.primary.isEmpty || !groups.secondary.isEmpty {
                Button(action: openBody) {
                    HStack {
                        AnatomicalBodyView(side: .front, mode: .worked(primary: groups.primary, secondary: groups.secondary)).frame(width: 56, height: 108)
                        AnatomicalBodyView(side: .back, mode: .worked(primary: groups.primary, secondary: groups.secondary)).frame(width: 56, height: 108)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(L("Нагрузка")).font(.strain(.headline))
                            Text(verbatim: groups.primary.map { L($0.title) }.sorted().joined(separator: ", ")).font(.strain(.caption)).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.pressable)
            }
            Button(action: start) { Text(L("Начать ещё одну тренировку")).betaAction() }.buttonStyle(.pressable)
        }.betaPanel(Theme.success)
    }

    private func newRecords(_ logs: [String:[String:[SetEntry]]], _ names: [String:String], _ keys: Set<String>) -> [String] {
        var before: [String:Double] = [:]
        var result: [String:Double] = [:]
        guard let first = today.first else { return [] }
        for day in profile.completionLog where keys.contains(day.key) || day.date < first.date {
            for (id, sets) in logs[day.key] ?? [:] {
                let name = names[id] ?? id
                guard let peak = sets.filter({ $0.reps > 0 }).map(\.weight).max(), peak > 0 else { continue }
                if keys.contains(day.key) { result[name] = max(result[name] ?? 0, peak) }
                else { before[name] = max(before[name] ?? 0, peak) }
            }
        }
        return result.keys.sorted().compactMap { name in
            guard let old = before[name], let best = result[name], best > old else { return nil }
            return "Рекорд · \(name) \(BetaFormat.number(best)) кг"
        }
    }
}
