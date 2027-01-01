import SwiftUI

struct CycleWeekPicker: View {
    @Binding var weeks: Int
    var minimum = 1
    var upper = false
    var initial: Int? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Stepper(value: $weeks, in: minimum...52) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Длительность цикла")).font(.strain(.subheadline, weight: .semibold))
                    Text(verbatim: "\(weeks) " + RuPlural.word(weeks, "неделя", "недели", "недель"))
                        .font(.strain(.title2, weight: .bold)).foregroundStyle(Theme.accent)
                }
            }
            HStack(spacing: 8) {
                ForEach(initial == nil ? [4, upper ? 7 : 6, 8, 12] : [2, 4, 8], id: \.self) { n in
                    let target = initial.map { $0 + n } ?? n
                    let selected = weeks == target
                    Button { weeks = target } label: {
                        Text(verbatim: (initial == nil ? "" : "+") + String(n))
                            .font(.strain(.subheadline, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(selected ? Theme.accent : Color.primary)
                            .background((selected ? Theme.accent : Color.primary).opacity(selected ? 0.16 : 0.07),
                                        in: RoundedRectangle(cornerRadius: 12))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(target < minimum || target > 52)
                    .opacity(target < minimum || target > 52 ? 0.28 : 1)
                }
            }
            if upper {
                Text(L("После 14 жимовых тренировок волна повторяется с тем же 1ПМ."))
                    .font(.strain(.caption)).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

private extension LiftProgress {
    var positionText: String {
        if paused { return L("На паузе") }
        if finished { return L("Цикл завершён") }
        guard let next else { return L("Настроить") }
        return L("Неделя") + " \(next.week)/\(stages.last?.week ?? next.week)"
    }
}

struct CyclePlanControl: View {
    @Bindable var profile: ProgramProfile
    var finishing = false
    var didResize: () -> Void = {}
    @State private var showing = false
    @State private var closeAfterResize = false

    var body: some View {
        if profile.flexibleCycle {
            let count = profile.workoutPlan.weeks.count
            let progress = profile.liftProgress()
            let running = WorkoutSessionManager.shared.isRunning
            CardView(spacing: 12) {
                Button { showing = true } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "calendar").foregroundStyle(Theme.accent)
                            Text(L(finishing && count < 52 ? L("Продлить цикл") : L("Длительность цикла")))
                                .font(.strain(.subheadline, weight: .bold))
                            Spacer(minLength: 4)
                            Text(verbatim: L("Неделя") + " \(profile.currentWeek)/\(count)")
                                .font(.strain(.caption, weight: .semibold)).foregroundStyle(Theme.accent)
                            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                        }
                        ProgressView(value: Double(profile.completedDayCount), total: Double(max(profile.totalDays, 1)))
                            .tint(Theme.accent)
                        if !progress.isEmpty {
                            Divider()
                            ForEach(progress) { row in
                                HStack {
                                    Text(verbatim: L(row.name) + " · " + L(PersonalRule.title(row.rule.source)))
                                    Spacer()
                                    Text(row.positionText).foregroundStyle(Theme.accent)
                                }.font(.strain(.caption, weight: .semibold))
                            }
                            if progress.contains(where: { !$0.paused && !$0.finished && ($0.finishWeek ?? 53) > count }) {
                                Text(L("Есть схемы, которые не успеют завершиться за этот цикл."))
                                    .font(.strain(.caption)).foregroundStyle(Theme.warning)
                            }
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressable).disabled(running)
                if running {
                    Text(L("Заверши тренировку, чтобы изменить цикл.")).font(.strain(.caption)).foregroundStyle(.secondary)
                }
            }
            .sheet(isPresented: $showing, onDismiss: {
                if closeAfterResize { closeAfterResize = false; didResize() }
            }) {
                CycleLengthSheet(profile: profile) { closeAfterResize = true }
            }
        }
    }
}

private struct CycleLengthSheet: View {
    @Bindable var profile: ProgramProfile
    let saved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var weeks: Int
    @State private var editing: LiftProgress?
    @State private var confirm = false
    @State private var failed = false
    private let original: Int
    private let cycle: Int

    init(profile: ProgramProfile, saved: @escaping () -> Void) {
        self.profile = profile
        self.saved = saved
        original = profile.workoutPlan.weeks.count
        cycle = profile.cycleNumber
        _weeks = State(initialValue: profile.workoutPlan.weeks.count)
    }

    private func persist(_ action: () -> Void) -> Bool {
        guard !WorkoutSessionManager.shared.isRunning, profile.cycleNumber == cycle,
              profile.workoutPlan.weeks.count == original else { failed = true; return false }
        let custom = profile.customProgram
        let paused = profile.pausedRules
        let edits = profile.planEdits
        let length = profile.cycleWeeks
        action()
        do {
            try context.save()
            ReminderScheduler.reschedule(for: profile)
            WidgetBridge.publish(profile)
            SocialService.shared.scheduleSync(from: profile)
            return true
        } catch {
            profile.customProgram = custom
            profile.pausedRules = paused
            profile.planEdits = edits
            profile.cycleWeeks = length
            failed = true
            return false
        }
    }

    private func commit() {
        guard weeks != original, weeks >= profile.minimumCycleWeeks else { failed = true; return }
        if persist({ _ = profile.resizeCycle(to: weeks) }) {
            saved()
            dismiss()
        }
    }

    var body: some View {
        let minimum = profile.minimumCycleWeeks
        let rows = profile.liftProgress()
        let unfinished = rows.filter { !$0.finished && !$0.paused }
        let suggested = unfinished.compactMap(\.finishWeek).max()
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    CardView {
                        CycleWeekPicker(weeks: $weeks, minimum: minimum,
                                        upper: profile.programKind == .upperLower, initial: original)
                        if minimum > 1 {
                            Text(verbatim: L("Минимум с учётом записей и текущей недели") + " · \(minimum)")
                                .font(.strain(.caption)).foregroundStyle(.secondary)
                        }
                        if let suggested, suggested > weeks, unfinished.allSatisfy({ $0.finishWeek != nil }) {
                            Button { weeks = suggested } label: {
                                Text(verbatim: L("До завершения всех схем") + " · \(suggested)")
                                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                            }.buttonStyle(.bordered).tint(Theme.accent)
                        }
                    }
                    if !rows.isEmpty {
                        Text(L("Индивидуальные программы")).font(.strain(.headline))
                        ForEach(rows) { row in liftCard(row) }
                        Text(L("Считаем по дням с этим движением. Пропуски не расходуют этапы. Незавершённые схемы продолжатся в следующем цикле своей программы."))
                            .font(.strain(.footnote)).foregroundStyle(.secondary)
                    }
                }.padding(16)
            }
            .screenBackground()
            .navigationTitle(L("Длительность цикла")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } }
                StrainToolbarItem(placement: .confirmationAction) {
                    Button(L("Сохранить")) {
                        if weeks < original { confirm = true } else { commit() }
                    }.disabled(weeks == original || weeks < minimum || WorkoutSessionManager.shared.isRunning)
                }
            }
            .confirmationDialog(L("Сократить цикл?"), isPresented: $confirm, titleVisibility: .visible) {
                Button(L("Сократить цикл"), role: .destructive) { commit() }
            } message: { Text(L("Дни за новой границей исчезнут из плана. Записи и прогресс схем сохранятся.")) }
            .alert(L("Не удалось сохранить изменение"), isPresented: $failed) {
                Button(L("Понятно"), role: .cancel) {}
            }
            .sheet(item: $editing) { row in
                PersonalRuleEditor(name: row.name, lift: row.id, existing: row.rule, editable: true) { rule in
                    guard profile.personalRule(for: row.id) == row.rule else { return false }
                    return persist { profile.setPlanRule(rule, lift: row.id) }
                }
            }
        }
    }

    private func liftCard(_ row: LiftProgress) -> some View {
        CardView(spacing: 10) {
            Text(L(row.name)).font(.strain(.headline))
            Text(verbatim: L(PersonalRule.title(row.rule.source)) + " · " + row.positionText)
                .font(.strain(.subheadline)).foregroundStyle(.secondary)
            ProgressView(value: Double(row.done), total: Double(max(row.stages.count, 1))).tint(Theme.accent)
            Text(verbatim: L("Выполнено тренировок") + " · \(row.done)/\(row.stages.count)")
                .font(.strain(.caption))
            if let next = row.next {
                Text(verbatim: next.position + " · " + next.detail).font(.strain(.subheadline, weight: .semibold))
                if row.available == 0 {
                    Text(L("Нет подходящих дней. Добавь это упражнение в программу.")).foregroundStyle(.secondary)
                } else if let end = row.finishWeek {
                    Text(verbatim: L("Прогноз завершения") + " · " + L("Неделя") + " \(end)")
                        .foregroundStyle(end > weeks ? Theme.warning : Theme.success)
                    if end > weeks && !row.paused {
                        Button(L("Продлить до этой недели")) { weeks = end }.buttonStyle(.bordered)
                    }
                } else {
                    Text(L("Потребуется ещё один цикл или больше дней с этим упражнением.")).foregroundStyle(Theme.warning)
                }
            }
            if row.paused {
                Button(L("Продолжить схему")) {
                    _ = persist { profile.setPlanRule(row.rule, lift: row.id) }
                }.disabled(row.available == 0)
            } else {
                Button(L(row.finished ? L("Новый цикл или смена схемы") : L("Настроить"))) { editing = row }
            }
        }
        .font(.strain(.footnote)).tint(Theme.accent)
    }
}

struct CycleExtensionOffer: View {
    let count: Int
    let apply: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("Есть схемы, которые не успеют завершиться за этот цикл."))
                .font(.strain(.footnote)).foregroundStyle(Theme.warning)
            if count <= 52 {
                Button(action: apply) {
                    Text(verbatim: L("Продлить цикл до недели") + " \(count)")
                        .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.bordered).tint(Theme.accent)
            } else {
                Text(L("Потребуется ещё один цикл или больше дней с этим упражнением."))
                    .font(.strain(.caption)).foregroundStyle(.secondary)
            }
        }
    }
}
