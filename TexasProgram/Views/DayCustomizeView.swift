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
    @State private var ordering: [ExercisePrescription] = []

    private var generated: [ExercisePrescription] {
        profile.generatedExercises(week: week, day: day.number)
    }

    private var dayEdits: [PlanEdit] { profile.edits(week: week, day: day.number) }

    private var addedEdits: [PlanEdit] { dayEdits.filter { $0.kind == .add } }

    private func edit(for target: ExercisePrescription) -> PlanEdit? {
        dayEdits.first { $0.targetID == target.id }
    }

    /// Итоговый состав дня — то, что реально увидишь на тренировке.
    private var current: [ExercisePrescription] {
        profile.workoutPlan.weeks.first { $0.number == week }?
            .days.first { $0.number == day.number }?.exercises ?? []
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(L("Неделя \(week) · \(day.title)"))
                    Text(L("Изменения пока в черновике. Перед сохранением покажем результат для следующих тренировок."))
                        .font(.strain(.footnote)).foregroundStyle(.secondary)
                    if original.isCompleted(week: week, day: day.number) {
                        Text(L("Тренировка завершена. Для изменения программы открой следующий незавершённый день."))
                            .foregroundStyle(Theme.warning)
                    }
                    if !undoHistory.isEmpty {
                        Button(L("Отменить последнюю правку"), systemImage: "arrow.uturn.backward") {
                            undoHistory.popLast()?.apply(to: profile)
                        }
                    }
                    if savedUndo != nil && !changed {
                        Button(L("Отменить сохранение"), systemImage: "arrow.uturn.backward") { undoSave() }
                    }
                }
                if changed, !WorkoutSessionManager.shared.isRunning, let target = profile.suggestedCycle() {
                    Section {
                        CycleExtensionOffer(count: target) {
                            let old = DayChanges(profile)
                            if profile.resizeCycle(to: target) { undoHistory.append(old) }
                        }
                    }
                }
                scopeSection
                programSection
                addedSection
                orderSection
                if !dayEdits.isEmpty { resetSection }
            }
            .disabled(original.isCompleted(week: week, day: day.number))
            .navigationTitle(L("Настройка упражнений"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .cancellationAction) {
                    Button(L("Закрыть")) {
                        if changed { confirmingExit = true } else { dismiss() }
                    }
                }
                StrainToolbarItem(placement: .confirmationAction) {
                    Button(L("Просмотр")) { reviewing = true }
                        .font(.strain(.body, weight: .semibold)).disabled(!changed || comparisons.isEmpty)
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

    private var scopeSection: some View {
        Section {
            Picker(L("Куда применить"), selection: $scope) {
                ForEach(PlanEditScope.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
        } header: {
            Text(L("Применить изменения"))
        } footer: {
            Text(scope.explanation)
        }
    }

    private var programSection: some View {
        Section {
            ForEach(generated) { exercise in
                let currentEdit = edit(for: exercise)
                Button {
                    // НАЖАТИЕ НА ЛЮБОЕ УПРАЖНЕНИЕ ОТКРЫВАЕТ ЕГО РЕДАКТИРОВАНИЕ
                    draft = ExerciseDraft(
                        target: exercise,
                        existingEdit: currentEdit,
                        name: currentEdit.flatMap { $0.name.isEmpty ? nil : $0.name } ?? exercise.name,
                        sets: currentEdit?.sets ?? max(exercise.sets, 1),
                        reps: currentEdit?.reps ?? exercise.reps,
                        weightText: currentEdit?.kilograms.map(WeightFormat.plain) ?? weightText(of: exercise),
                        loadText: currentEdit?.loadText ?? ""
                    )
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L(currentEdit.flatMap { $0.name.isEmpty ? nil : $0.name } ?? exercise.name))
                                .font(.strain(.body, weight: .medium))
                                .foregroundStyle(currentEdit?.kind == .hide ? .secondary : .primary)
                                .strikethrough(currentEdit?.kind == .hide)

                            if let currentEdit {
                                Text(currentEdit.summary + " · " + currentEdit.scope.rawValue.lowercased())
                                    .font(.strain(.caption))
                                    .foregroundStyle(Theme.warning)
                            } else {
                                Text(subtitle(of: exercise)).font(.strain(.caption)).foregroundStyle(.secondary)
                            }
                        }

                        Spacer(minLength: 6)

                        Image(systemName: "slider.horizontal.2.square")
                            .font(.title3)
                            .foregroundStyle(Theme.accent)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle(scale: 0.985))
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        change { profile.hideExercise(exercise, week: week, day: day.number, scope: scope) }
                    } label: {
                        Label(L("Убрать"), systemImage: "eye.slash")
                    }

                    if currentEdit != nil {
                        Button {
                            if let currentEdit { change { profile.removeEdit(currentEdit) } }
                        } label: {
                            Label(L("Сброс"), systemImage: "arrow.uturn.backward")
                        }
                        .tint(.blue)
                    }
                }
            }
        } header: {
            Text(L("Упражнения программы"))
        } footer: {
            Text(L("Нажмите на любое упражнение, чтобы изменить его название, подходы, повторения, вес или убрать из дня."))
        }
    }

    private var addedSection: some View {
        Section {
            ForEach(addedEdits) { item in
                Button {
                    // ТЕПЕРЬ НАЖАТИЕ НА ДОБАВЛЕННОЕ УПРАЖНЕНИЕ ТОЖЕ ОТКРЫВАЕТ ЕГО РЕДАКТИРОВАНИЕ
                    draft = ExerciseDraft(
                        target: nil,
                        existingEdit: item,
                        name: item.name,
                        sets: max(item.sets, 1),
                        reps: item.reps,
                        weightText: item.kilograms.map(WeightFormat.plain) ?? "",
                        loadText: item.loadText ?? ""
                    )
                } label: {
                    HStack(spacing: 12) {
                        ExerciseThumb(name: item.name, size: 44)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L(item.name))
                                .font(.strain(.body, weight: .medium))
                                .foregroundStyle(.primary)
                            Text(detail(of: item) + " · " + item.scope.rawValue.lowercased())
                                .font(.strain(.caption)).foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 6)

                        Image(systemName: "pencil.circle.fill")
                            .font(.title3)
                            .foregroundStyle(Theme.accent)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle(scale: 0.985))
                .swipeActions {
                    Button(role: .destructive) { change { removeFromDraft(item) } } label: {
                        Label(L("Удалить"), systemImage: "trash")
                    }
                }
            }

            Button {
                choosingExercise = true
            } label: {
                Label(L("Добавить новое упражнение"), systemImage: "plus.circle.fill")
                    .font(.strain(.body, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
        } header: {
            Text(L("Свои добавленные упражнения"))
        } footer: {
            Text(L("Нажмите на созданное упражнение, чтобы отредактировать его или удалить."))
        }
    }

    private var orderSection: some View {
        Section {
            ForEach(ordering) { exercise in
                HStack(spacing: 10) {
                    Image(systemName: "line.3.horizontal")
                        .font(.footnote).foregroundStyle(.tertiary)
                    Text(L(exercise.name)).fixedSize(horizontal: false, vertical: true)
                }
            }
            .onMove { source, destination in
                ordering.move(fromOffsets: source, toOffset: destination)
                change { profile.setOrder(ordering.map(\.id), week: week, day: day.number, scope: scope) }
            }
        } header: {
            HStack {
                Text(L("Порядок выполнения"))
                Spacer()
                EditButton().font(.strain(.footnote))
            }
        } footer: {
            Text(L("Нажмите «Изменить» и перетащите за полоски, чтобы поменять порядок."))
        }
    }

    private var resetSection: some View {
        Section {
            Button(L("Вернуть стандартную программу дня"), role: .destructive) {
                change { profile.removeEdits(week: week, day: day.number) }
            }
        } footer: {
            Text(L("Снимет все замены, убранные упражнения и добавленные движения этого дня."))
        }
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
                if !draft.trimmedName.isEmpty { ExerciseThumb(name: draft.trimmedName, size: 64) }
                TextField(L("Название упражнения"), text: $draft.name)
                    .textInputAutocapitalization(.sentences)
                    .font(.strain(.body, weight: .semibold))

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
                Text(scope.explanation)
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
        .navigationTitle(draft.name.isEmpty ? L("Новое упражнение") : draft.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
