import SwiftUI
import SwiftData

/// Черновик своего упражнения: то, что пользователь набирает в форме.
struct ExerciseDraft: Identifiable, Hashable {
    var id = UUID()
    /// Что заменяем из программы. `nil` — добавляем своё или редактируем добавленное.
    var target: ExercisePrescription?
    /// Существующая модификация плана, если редактируем уже созданное упражнение.
    var existingEdit: PlanEdit?
    var name: String = ""
    var sets: Int = 3
    var reps: String = "8–12"
    var weightText: String = ""
    var loadText: String = ""

    var changedLift: String?
    var rule: PersonalRule?

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Запятая как разделитель: на русской раскладке цифровой клавиатуры она под рукой.
    var kilograms: Double? {
        let cleaned = weightText.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let value = WeightFormat.input(cleaned), value > 0 else { return nil }
        return value
    }

    var load: String? {
        let cleaned = loadText.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }
}

private struct DayChanges: Equatable {
    let edits: [PlanEdit]
    let cycleWeeks: Int?
    let customWeeks: Int?
    let rules: [PersonalRule]?

    init(_ profile: ProgramProfile) {
        edits = profile.planEdits
        cycleWeeks = profile.cycleWeeks
        customWeeks = profile.customProgram?.weeks
        rules = profile.customProgram?.liftRules
    }

    func apply(to profile: ProgramProfile) {
        profile.cycleWeeks = cycleWeeks
        if let customWeeks { profile.customProgram?.weeks = customWeeks }
        profile.planEdits = edits
        if profile.customProgram?.liftRules != rules {
            profile.customProgram?.liftRules = rules
        }
    }
}

/// Настройка одного дня программы: заменить, переименовать, убрать или дописать своё упражнение.
struct DayCustomizeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let original: ProgramProfile
    @State private var profile: ProgramProfile
    let week: Int
    let day: WorkoutDayPlan

    @State private var baseline: ProgramProfile
    @State private var undoHistory: [DayChanges] = []
    @State private var savedUndo: DayChanges?
    @State private var reviewing = false
    @State private var confirmingExit = false
    @State private var saveError: String?

    init(profile: ProgramProfile, week: Int, day: WorkoutDayPlan) {
        original = profile
        _profile = State(initialValue: profile.planEditingCopy())
        _baseline = State(initialValue: profile.planEditingCopy())
        self.week = week
        self.day = day
    }

    private var changed: Bool { DayChanges(profile) != DayChanges(baseline) }

    private var comparisons: [DayPlanComparison] {
        let before = baseline.workoutPlan
        var result: [DayPlanComparison] = []
        for item in profile.workoutPlan.weeks {
            let previous = before.weeks.first { $0.number == item.number }
            for next in item.days where !profile.isCompleted(week: item.number, day: next.number) {
                let old = previous?.days.first { $0.number == next.number }?.exercises ?? []
                if old != next.exercises {
                    result.append(DayPlanComparison(week: item.number, day: next, before: old, after: next.exercises))
                }
            }
        }
        return result
    }

    @State private var scope: PlanEditScope = .everyWeek
    @State private var choosingExercise = false
    @State private var pendingName: String?
    @State private var draft: ExerciseDraft?
    @State private var arranging = false
    @State private var confirmReset = false
    @State private var ordering: [ExercisePrescription] = []

    private var generated: [ExercisePrescription] {
        profile.generatedExercises(week: week, day: day.number)
    }

    private var dayEdits: [PlanEdit] { profile.edits(week: week, day: day.number) }

    /// Итоговый состав дня — то, что реально увидишь на тренировке.
    private var current: [ExercisePrescription] {
        profile.workoutPlan.weeks.first { $0.number == week }?
            .days.first { $0.number == day.number }?.exercises ?? []
    }

    var body: some View {
        NavigationStack {
            List {
                dayHeader
                if arranging {
                    orderSection
                } else {
                    if changed, !WorkoutSessionManager.shared.isRunning, let target = profile.suggestedCycle() {
                        CycleExtensionOffer(count: target) {
                            let old = DayChanges(profile)
                            if profile.resizeCycle(to: target) { undoHistory.append(old) }
                        }.editorRow()
                    }
                    exerciseRows
                    Button { choosingExercise = true } label: {
                        Label(L("Добавить упражнение"), systemImage: "plus")
                            .font(.strain(size: 16, weight: .bold)).foregroundStyle(.ink)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 16))
                    }.buttonStyle(.pressableQuiet).editorRow()
                    if !dayEdits.isEmpty { resetSection }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.canvas.ignoresSafeArea())
            .environment(\.editMode, .constant(arranging ? .active : .inactive))
            .disabled(original.isCompleted(week: week, day: day.number))
            .navigationTitle(L("План"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .cancellationAction) {
                    Button {
                        if arranging { arranging = false }
                        else if changed { confirmingExit = true }
                        else { dismiss() }
                    } label: {
                        Image(systemName: arranging ? "chevron.left" : "xmark")
                            .foregroundStyle(.ink).frame(width: 44, height: 44).contentShape(Rectangle())
                    }.accessibilityLabel(L("Закрыть"))
                }
                StrainToolbarItem(placement: .confirmationAction) {
                    if arranging {
                        Button(L("Готово")) { arranging = false }.fontWeight(.bold)
                    } else if !undoHistory.isEmpty {
                        Button { undoHistory.popLast()?.apply(to: profile) } label: {
                            Image(systemName: "arrow.uturn.backward").frame(width: 44, height: 44)
                        }.accessibilityLabel(L("Отменить последнюю правку"))
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if changed && !arranging && !original.isCompleted(week: week, day: day.number) {
                    Button { reviewing = true } label: {
                        Text(L("Просмотреть изменения")).font(.strain(.headline)).foregroundStyle(.canvas)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(Color.ink, in: Capsule())
                    }.buttonStyle(.pressable).disabled(comparisons.isEmpty)
                        .padding(.horizontal, 16).padding(.vertical, 8).background(Color.canvas)
                }
            }
            .onAppear { ordering = current }
            .onChange(of: current) { _, value in
                ordering = value
            }
            .navigationDestination(item: $draft) { value in
                ExerciseFormView(
                    draft: value,
                    scope: value.existingEdit?.scope == .single ? .single : scope,
                    profile: profile,
                    dayExercises: current,
                    onSave: { saved, selected in
                        scope = selected
                        if let old = saved.existingEdit, old.kind == .add,
                           ProgramProfile.weightStepKey(old.name) == ProgramProfile.weightStepKey(saved.trimmedName) {
                            updateAddition(old, value: saved, scope: selected)
                            draft = nil
                            return
                        }
                        change(selected) {
                            apply(saved, scope: selected)
                            if let lift = saved.changedLift, PersonalRule.liftID(saved.trimmedName) == lift {
                                var rules = (profile.customProgram?.liftRules ?? []).filter { $0.lift != lift }
                                if let rule = saved.rule { rules.append(rule) }
                                profile.customProgram?.liftRules = rules.isEmpty ? nil : rules
                            }
                        }
                        draft = nil
                    },
                    onDelete: { selected in
                        change(selected) { deleteDraft(value, scope: selected) }
                        draft = nil
                    }
                )
            }
            .sheet(isPresented: $choosingExercise, onDismiss: {
                if let name = pendingName { draft = ExerciseDraft(name: name) }
                pendingName = nil
            }) {
                ExerciseLibraryView(profile: original, onChoose: { pendingName = $0 })
            }
            .sheet(isPresented: $reviewing) { review }
            .confirmationDialog(L("Закрыть без сохранения?"), isPresented: $confirmingExit, titleVisibility: .visible) {
                Button(L("Удалить черновик"), role: .destructive) { dismiss() }
                Button(L("Продолжить редактирование"), role: .cancel) {}
            }
            .alert(L("Не удалось сохранить план"), isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
                Button(L("Понятно"), role: .cancel) {}
            } message: { Text(saveError ?? "") }
        }
        .interactiveDismissDisabled(changed)
        .onChange(of: original.profileID) { _, id in
            if id != profile.profileID { dismiss() }
        }
    }

    // MARK: - Секции

    private var dayHeader: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L("Неделя \(week)")).foregroundStyle(Theme.accent)
                Spacer()
                if changed { Text(L("Черновик")).foregroundStyle(.secondary) }
            }.font(.strain(size: 14, weight: .bold))
            Text(L(day.title)).font(.strain(size: 26, weight: .heavy))
                .fixedSize(horizontal: false, vertical: true)
            if original.isCompleted(week: week, day: day.number) {
                Text(L("Тренировка завершена. Для изменения программы открой следующий незавершённый день."))
                    .font(.strain(.subheadline)).foregroundStyle(.secondary)
            } else if !arranging {
                StrainSegments(options: PlanEditScope.allCases, selection: $scope) {
                    L($0 == .single ? "Эта неделя" : "Каждую неделю")
                }
                Text(L(scope == .single ? "Изменения только для этой тренировки." : "С этой недели. Завершённые тренировки сохранятся."))
                    .font(.strain(size: 13)).foregroundStyle(.secondary)
                if savedUndo != nil && !changed {
                    Button(L("Отменить сохранение"), systemImage: "arrow.uturn.backward") { undoSave() }
                        .buttonStyle(.pressableQuiet)
                }
            }
            HStack {
                Text(arranging ? L("Порядок выполнения") : L("Упражнения"))
                    .font(.strain(size: 18, weight: .bold))
                Text(String(current.count)).foregroundStyle(.secondary)
                Spacer()
                if !arranging && current.count > 1 {
                    Button { arranging = true } label: {
                        Label(L("Порядок"), systemImage: "arrow.up.arrow.down").font(.strain(size: 14, weight: .semibold))
                            .foregroundStyle(.secondary).frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.pressableQuiet)
                }
            }
        }.padding(.top, 8).editorRow()
    }

    private struct EditorRow: Identifiable {
        let target: ExercisePrescription?
        let edit: PlanEdit?
        let display: ExercisePrescription
        var id: String { display.id }
        var hidden: Bool { edit?.kind == .hide }
    }

    // Match replacements by prescription ID so the list follows the saved order and load rules.
    private var rows: [EditorRow] {
        let edits = dayEdits
        let plan = current
        var rows = generated.map { source in
            let change = edits.first { $0.targetID == source.id && $0.kind == .hide }
                ?? edits.first { $0.targetID == source.id && $0.kind == .replace }
            let display = change?.kind == .replace ? (change?.prescription ?? source) : source
            return EditorRow(target: source, edit: change, display: display)
        }
        rows += edits.filter { $0.kind == .add }.map { EditorRow(target: nil, edit: $0, display: $0.prescription) }
        let ordered = plan.compactMap { exercise -> EditorRow? in
            guard let index = rows.firstIndex(where: { !$0.hidden && $0.id == exercise.id }) else { return nil }
            let row = rows.remove(at: index)
            return EditorRow(target: row.target, edit: row.edit, display: exercise)
        }
        return ordered + rows
    }

    private var exerciseRows: some View {
        ForEach(rows) { row in
            Button { openExercise(row) } label: {
                HStack(spacing: 12) {
                    ExerciseThumb(name: row.display.name, size: 52)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(L(row.display.name)).font(.strain(size: 16, weight: .bold))
                            .foregroundStyle(.ink).strikethrough(row.hidden)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(row.hidden ? L("Убрано из тренировки") : subtitle(of: row.display))
                            .font(.strain(size: 13, weight: .medium)).foregroundStyle(.secondary)
                    }.multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .opacity(row.hidden ? 0.6 : 1).contentShape(Rectangle())
            }
            .buttonStyle(.pressableQuiet)
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if let source = row.target, !row.hidden {
                    Button(role: .destructive) {
                        change { profile.hideExercise(source, week: week, day: day.number, scope: scope) }
                    } label: { Label(L("Убрать"), systemImage: "eye.slash") }
                }
                if let edit = row.edit {
                    if row.target == nil {
                        Button(role: .destructive) { change { removeFromDraft(edit) } }
                            label: { Label(L("Удалить"), systemImage: "trash") }
                    } else {
                        Button { change { profile.removeEdit(edit) } }
                            label: { Label(L("Сброс"), systemImage: "arrow.uturn.backward") }
                            .tint(Theme.accent)
                    }
                }
            }.editorRow()
        }
    }

    private func openExercise(_ row: EditorRow) {
        let edit = row.hidden ? nil : row.edit
        let source = row.target ?? row.display
        draft = ExerciseDraft(target: row.target, existingEdit: row.edit,
            name: edit?.name.isEmpty == false ? (edit?.name ?? source.name) : source.name,
            sets: max(edit?.sets ?? source.sets, 1), reps: edit?.reps ?? source.reps,
            weightText: edit?.kilograms.map(WeightFormat.plain) ?? (edit == nil ? weightText(of: source) : ""),
            loadText: edit?.loadText ?? "")
    }

    private var orderSection: some View {
        ForEach(ordering) { exercise in
            HStack(spacing: 12) {
                ExerciseThumb(name: exercise.name, size: 44)
                Text(L(exercise.name)).font(.strain(.body, weight: .semibold))
            }.listRowBackground(Theme.surface(.dark))
        }
        .onMove { source, destination in
            ordering.move(fromOffsets: source, toOffset: destination)
            change { profile.setOrder(ordering.map(\.id), week: week, day: day.number, scope: scope) }
        }
    }

    private var resetSection: some View {
        Button { confirmReset = true } label: {
            Text(L("Вернуть стандартную программу дня")).font(.strain(size: 14))
                .foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 46).contentShape(Rectangle())
        }
        .buttonStyle(.pressableQuiet).editorRow()
        .confirmationDialog(L("Вернуть стандартную программу дня"), isPresented: $confirmReset, titleVisibility: .visible) {
            Button(L("Сбросить"), role: .destructive) { change { profile.removeEdits(week: week, day: day.number) } }
            Button(L("Отмена"), role: .cancel) {}
        } message: { Text(L("Снимет все замены, убранные упражнения и добавленные движения этого дня.")) }
    }

    // MARK: - Логика

    private func updateAddition(_ old: PlanEdit, value: ExerciseDraft, scope: PlanEditScope) {
        guard !original.isCompleted(week: week, day: day.number) else { return }
        let edit = PlanEdit(kind: .add, day: day.number, week: scope == .single ? week : nil,
                            isPeaking: profile.isPeaking, name: value.trimmedName, sets: value.sets,
                            reps: value.reps, kilograms: value.kilograms, loadText: value.load)
        let edits = profile.updatingAddition(old, with: edit, week: week, scope: scope)
        guard edits != profile.planEdits else { return }
        undoHistory.append(DayChanges(profile))
        profile.planEdits = edits
    }

    private func change(_ selected: PlanEditScope? = nil, _ operation: () -> Void) {
        guard !original.isCompleted(week: week, day: day.number) else { return }
        let before = DayChanges(profile)
        operation()
        profile.planEdits = original.restrictedPlanEdits(before: before.edits, after: profile.planEdits,
                                                       week: week, day: day.number, scope: selected ?? scope)
        // Removing the new row must also discard its pending scheme, even with other edits in the draft.
        if profile.customProgram?.liftRules != baseline.customProgram?.liftRules {
            let saved = Set(baseline.planEdits.map { $0.addedRowID ?? $0.id })
            let pending = Set(profile.planEdits.compactMap { item -> String? in
                guard item.kind == .add, !saved.contains(item.addedRowID ?? item.id) else { return nil }
                return PersonalRule.liftID(item.name)
            })
            let keep = (baseline.customProgram?.liftRules ?? []).filter { !pending.contains($0.lift) }
            let added = (profile.customProgram?.liftRules ?? []).filter { pending.contains($0.lift) }
            profile.customProgram?.liftRules = pending.isEmpty ? baseline.customProgram?.liftRules :
                (keep.isEmpty && added.isEmpty ? nil : keep + added)
        }
        if DayChanges(profile) != before { undoHistory.append(before) }
    }

    private var review: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    Text(L("Изменится тренировок: \(comparisons.count). Записанные подходы и завершённые дни сохранятся."))
                        .font(.strain(.body)).foregroundStyle(.secondary)
                    ForEach(comparisons) { item in
                        VStack(alignment: .leading, spacing: 12) {
                            Text(L("Неделя \(item.week) · \(item.day.title)")).font(.strain(.headline))
                            Text(L("Было")).font(.strain(.subheadline, weight: .bold)).foregroundStyle(.secondary)
                            exerciseSummary(item.before)
                            Divider()
                            Text(L("Станет")).font(.strain(.subheadline, weight: .bold)).foregroundStyle(Theme.accent)
                            exerciseSummary(item.after)
                        }
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.tone(0.1), in: RoundedRectangle(cornerRadius: 18))
                    }
                }.padding(16)
            }
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(L("Изменения плана"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .cancellationAction) { Button(L("Назад")) { reviewing = false } }
                StrainToolbarItem(placement: .confirmationAction) { Button(L("Сохранить")) { save() }.disabled(comparisons.isEmpty) }
            }
        }
    }

    private func exerciseSummary(_ exercises: [ExercisePrescription]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if exercises.isEmpty { Text(L("Нет упражнений")).foregroundStyle(.secondary) }
            ForEach(exercises) { exercise in
                VStack(alignment: .leading, spacing: 2) {
                    Text(L(exercise.name)).font(.strain(.body))
                    Text(subtitle(of: exercise)).font(.strain(.caption)).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func save() {
        guard original.profileID == profile.profileID, original.planEdits == baseline.planEdits,
              original.completedDayKeys == profile.completedDayKeys,
              original.hasSamePlanSettings(as: baseline) else {
            reviewing = false
            saveError = L("План изменился на другом экране. Закрой редактор и открой его заново — черновик не перезапишет новые данные.")
            return
        }
        let previous = DayChanges(original)
        DayChanges(profile).apply(to: original)
        do {
            try modelContext.save()
            savedUndo = previous
            baseline = profile.planEditingCopy()
            undoHistory = []
            reviewing = false
            ReminderScheduler.reschedule(for: original)
            WidgetBridge.publish(original)
            SocialService.shared.scheduleSync(from: original)
        } catch {
            previous.apply(to: original)
            reviewing = false
            saveError = error.localizedDescription
        }
    }

    private func undoSave() {
        guard let previous = savedUndo, original.profileID == profile.profileID, original.planEdits == baseline.planEdits,
              original.completedDayKeys == profile.completedDayKeys,
              original.hasSamePlanSettings(as: baseline) else {
            saveError = L("План уже изменился. Открой редактор заново, чтобы не потерять новые правки.")
            return
        }
        let current = DayChanges(original)
        previous.apply(to: original)
        do {
            try modelContext.save()
            previous.apply(to: profile)
            baseline = profile.planEditingCopy()
            savedUndo = nil
            ReminderScheduler.reschedule(for: original)
            WidgetBridge.publish(original)
            SocialService.shared.scheduleSync(from: original)
        } catch {
            current.apply(to: original)
            saveError = error.localizedDescription
        }
    }

    private func apply(_ value: ExerciseDraft, scope: PlanEditScope) {
        if let existing = value.existingEdit {
            // Если редактировали уже существующий edit: убираем старый и ставим новый с новым именем/весом
            removeFromDraft(existing)
            if let target = value.target {
                profile.replaceExercise(
                    target,
                    name: value.trimmedName,
                    sets: value.sets,
                    reps: value.reps,
                    kilograms: value.kilograms,
                    loadText: value.load,
                    week: week,
                    day: day.number,
                    scope: scope
                )
            } else {
                profile.addExercise(
                    name: value.trimmedName,
                    sets: value.sets,
                    reps: value.reps,
                    kilograms: value.kilograms,
                    loadText: value.load,
                    week: week,
                    day: day.number,
                    scope: scope
                )
            }
        } else if let target = value.target {
            profile.replaceExercise(
                target,
                name: value.trimmedName,
                sets: value.sets,
                reps: value.reps,
                kilograms: value.kilograms,
                loadText: value.load,
                week: week,
                day: day.number,
                scope: scope
            )
        } else {
            profile.addExercise(
                name: value.trimmedName,
                sets: value.sets,
                reps: value.reps,
                kilograms: value.kilograms,
                loadText: value.load,
                week: week,
                day: day.number,
                scope: scope
            )
        }
    }

    // Одна строка может иметь разные параметры по неделям. change ограничит
    // удаление выбранными неделями и сохранит завершённые тренировки.
    private func removeFromDraft(_ edit: PlanEdit) {
        guard edit.kind == .add else { profile.removeEdit(edit); return }
        let rowID = edit.addedRowID ?? edit.id
        profile.planEdits.removeAll {
            $0.kind == .add && $0.day == edit.day && $0.isPeaking == edit.isPeaking &&
            ($0.addedRowID ?? $0.id) == rowID
        }
    }

    private func deleteDraft(_ value: ExerciseDraft, scope: PlanEditScope) {
        if let target = value.target {
            if let existing = value.existingEdit {
                removeFromDraft(existing)
            }
            profile.hideExercise(target, week: week, day: day.number, scope: scope)
        } else if let existing = value.existingEdit {
            removeFromDraft(existing)
        }
    }

    private func weightText(of exercise: ExercisePrescription) -> String {
        guard case .kilograms(let value) = exercise.load else { return "" }
        return WeightFormat.plain(value)
    }

    private func subtitle(of exercise: ExercisePrescription) -> String {
        let volume = exercise.sets > 0 ? "\(exercise.sets) × \(exercise.reps)" : exercise.reps
        if let stage = exercise.personal {
            return L(PersonalRule.title(stage.source)) + " · " + (stage.mixed ? L("По подходам") : volume + " · " + exercise.load.displayText)
        }
        return volume + " · " + exercise.load.displayText
    }

    private func detail(of edit: PlanEdit) -> String {
        if let row = current.first(where: { $0.id == edit.prescription.id && $0.personal != nil }) {
            return subtitle(of: row)
        }
        let volume = edit.sets > 0 ? "\(edit.sets) × \(edit.reps)" : edit.reps
        return volume + " · " + edit.load.displayText
    }
}

private struct DayPlanComparison: Identifiable {
    let week: Int
    let day: WorkoutDayPlan
    var id: String { "\(week)-\(day.number)" }
    let before: [ExercisePrescription]
    let after: [ExercisePrescription]
}

// MARK: - Форма упражнения

private struct ExerciseFormView: View {
    @State var draft: ExerciseDraft
    @State var scope: PlanEditScope
    let profile: ProgramProfile
    let dayExercises: [ExercisePrescription]
    let onSave: (ExerciseDraft, PlanEditScope) -> Void
    let onDelete: (PlanEditScope) -> Void

    private var isReplacing: Bool { draft.target != nil }
    @State private var configuringRule = false
    private var newExercise: Bool { !isReplacing && draft.existingEdit == nil }
    private var lift: String? {
        guard newExercise, profile.programKind == .custom, profile.customProgram != nil else { return nil }
        return PersonalRule.liftID(draft.trimmedName)
    }
    private func selectedRule(_ id: String) -> PersonalRule? {
        draft.changedLift == id ? draft.rule : profile.personalRule(for: id)
    }
    @ViewBuilder private var loadProgram: some View {
        if let lift {
            Section(L("Программа нагрузки")) {
                if dayExercises.contains(where: { PersonalRule.liftID($0.name) == lift }) {
                    Text(L("Это движение уже есть в этом дне. Схема применяется только к первому блоку."))
                        .font(.footnote).foregroundStyle(Theme.warning)
                } else {
                    Button { configuringRule = true } label: {
                        HStack {
                            Text(L(PersonalRule.title(selectedRule(lift)?.source ?? "")))
                            Spacer()
                            Image(systemName: "chevron.right")
                        }
                    }
                    .sheet(isPresented: $configuringRule) {
                        PersonalRuleEditor(name: draft.trimmedName, lift: lift, existing: selectedRule(lift), editable: true) { rule in
                            draft.changedLift = lift
                            draft.rule = rule
                            return true
                        }
                    }
                    if selectedRule(lift) != nil {
                        Text(L("Схема задаёт вес, подходы и повторы во все дни с этим движением. Ручные значения останутся на случай отключения схемы."))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }


    var body: some View {
        Form {
            Section(L("Название и повторения")) {
                HStack(spacing: 12) {
                    if !draft.trimmedName.isEmpty { ExerciseThumb(name: draft.trimmedName, size: 56) }
                    TextField(L("Название упражнения"), text: $draft.name, axis: .vertical)
                        .textInputAutocapitalization(.sentences)
                        .font(.strain(.body, weight: .semibold))
                }

                Stepper(L("Подходов: \(draft.sets)"), value: $draft.sets, in: 1...15)
                TextField(L("Повторения (например 8–12 или 5)"), text: $draft.reps)
            }

            Section {
                TextField(L("Вес (например 80 или 102.5)"), text: $draft.weightText)
                    .keyboardType(.decimalPad)
                TextField(L("Или подсказка: RPE 8, до отказа, разминка"), text: $draft.loadText)
            } header: {
                Text(L("Рабочий вес / Нагрузка"))
            } footer: {
                Text(L("Если указать вес числом, STRAIN рассчитает разминочные подходы и блины."))
            }

            loadProgram
            if !isReplacing {
                Section(L("Куда применить")) {
                    Picker(L("Куда применить"), selection: $scope) {
                        ForEach(PlanEditScope.allCases) { Text(L($0.rawValue)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }

            Section {
                Button {
                    onSave(draft, scope)
                } label: {
                    HStack {
                        Spacer()
                        Text(L(newExercise ? L("Добавить в черновик") : L("Сохранить изменения")))
                            .font(.strain(.body, weight: .bold))
                            .foregroundStyle(.white)
                        Spacer()
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .listRowBackground(draft.trimmedName.isEmpty ? Color.gray.opacity(0.3) : Theme.accent)
                .disabled(draft.trimmedName.isEmpty || draft.reps.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (!draft.weightText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft.kilograms == nil))
            } footer: {
                Text(L(scope.explanation))
            }

            if isReplacing || draft.existingEdit != nil {
                Section {
                    Button(role: .destructive) {
                        onDelete(scope)
                    } label: {
                        HStack {
                            Spacer()
                            Label(isReplacing ? L("Убрать это упражнение из дня") : L("Удалить упражнение"), systemImage: "trash.fill")
                                .font(.strain(.body, weight: .semibold))
                                .foregroundStyle(.red)
                            Spacer()
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle(newExercise ? L("Новое упражнение") : L("Упражнение")).strainBackButton()
        .navigationBarTitleDisplayMode(.inline)
    }
}

private extension View {
    func editorRow() -> some View {
        listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
            .listRowSeparator(.hidden).listRowBackground(Color.clear)
    }
}
