import SwiftUI

/// Сборка своей программы: схема разбивки, число недель и упражнения по дням.
struct CustomProgramBuilderView: View {
    var onBack: () -> Void = {}
    let onSave: (CustomProgram) -> Void
    var title = "Своя программа"
    var saveTitle = "Запустить программу"

    let carryRules: [PersonalRule]
    @State private var program: CustomProgram
    @State private var catalog = ProgramProfile()
    @State private var choosingDay: CustomDay?
    @State private var pendingExercise: CustomExerciseDraft?
    @State private var editing: CustomExerciseDraft?
    @State private var editingLift: CustomExercise?

    private var lifts: [CustomExercise] {
        var seen = Set<String>()
        return program.days.flatMap(\.exercises).filter { row in
            guard let lift = PersonalRule.liftID(row.name) else { return false }
            return seen.insert(lift).inserted
        }
    }

    private func scheme(_ row: CustomExercise) -> String? {
        guard let lift = PersonalRule.liftID(row.name),
              let rule = program.liftRules?.first(where: { $0.lift == lift }) else { return nil }
        return L(PersonalRule.title(rule.source))
    }

    @ViewBuilder private var loadSection: some View {
        if !lifts.isEmpty {
            Section(L("Программа нагрузки")) {
                ForEach(lifts) { row in
                    Button { editingLift = row } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: row.name).foregroundStyle(.primary)
                            Text(verbatim: scheme(row) ?? L("Своя нагрузка")).foregroundStyle(Theme.accent).font(.caption)
                        }
                    }
                    if let id = PersonalRule.liftID(row.name), scheme(row) == nil,
                       let saved = carryRules.first(where: { $0.lift == id }) {
                        Button {
                            program.liftRules = (program.liftRules ?? []) + [saved]
                        } label: {
                            Text(verbatim: L("Продолжить схему") + " · " + L(PersonalRule.title(saved.source)) +
                                 " · " + WeightFormat.kilograms(saved.maximum))
                        }
                    }
                }
            }
        }
    }

    @State private var pendingTemplate: SplitTemplate?

    /// `initial` — готовая программа, например скопированная у друга из ленты.
    init(
        carryRules: [PersonalRule] = [],
        initial: CustomProgram? = nil,
        title: String = "Своя программа",
        saveTitle: String = "Запустить программу",
        onBack: @escaping () -> Void = {},
        onSave: @escaping (CustomProgram) -> Void
    ) {
        self.carryRules = carryRules
        self.onBack = onBack
        self.onSave = onSave
        self.title = title
        self.saveTitle = saveTitle
        var base = initial ?? CustomProgram.skeleton(template: .fullBody, name: "Своя программа", weeks: 8)
        base.weeks = min(52, max(1, base.weeks))
        _program = State(initialValue: base)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(L("Название")) {
                    TextField(L("Как назвать"), text: $program.name)
                }

                Section {
                    Picker(L("Схема"), selection: Binding(
                        get: { program.template },
                        set: { next in
                            guard next != program.template else { return }
                            if program.days.map(\.title) == next.dayTitles {
                                program.template = next
                            } else if program.days.contains(where: { !$0.exercises.isEmpty }) {
                                pendingTemplate = next
                            } else {
                                program = CustomProgram.skeleton(template: next, name: program.name, weeks: program.weeks)
                            }
                        }
                    )) {
                        ForEach(SplitTemplate.allCases) { Text($0.rawValue).tag($0) }
                    }
                    CycleWeekPicker(weeks: $program.weeks)
                } header: {
                    Text(L("Разбивка"))
                } footer: {
                    Text(program.template.explanation)
                }

                ForEach($program.days) { $day in
                    Section {
                        TextField(L("Название дня"), text: $day.title)
                        ForEach(day.exercises) { exercise in
                            Button {
                                editing = CustomExerciseDraft(dayID: day.id, exercise: exercise)
                            } label: {
                                HStack(spacing: 12) {
                                    ExerciseThumb(name: exercise.name, size: 44)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(exercise.name).foregroundStyle(.primary)
                                        Text(verbatim: scheme(exercise) ?? exercise.detail).font(.strain(.caption)).foregroundStyle(.secondary)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                        }
                        .onDelete { offsets in
                            day.exercises.remove(atOffsets: offsets)
                        }
                        .onMove { source, destination in
                            day.exercises.move(fromOffsets: source, toOffset: destination)
                        }
                        Button {
                            choosingDay = day
                        } label: {
                            Label(L("Добавить упражнение"), systemImage: "plus.circle.fill")
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                    } header: {
                        HStack {
                            Text(L("День \(day.number)"))
                            Spacer()
                            if !day.exercises.isEmpty { EditButton().font(.strain(.footnote)) }
                        }
                    }
                }

                if let target = program.suggestedCycle {
                    Section { CycleExtensionOffer(count: target) { program.weeks = target } }
                }
                loadSection
                Section {
                    Button {
                        var result = program
                        let active = Set(lifts.compactMap { PersonalRule.liftID($0.name) })
                        result.liftRules = program.liftRules?.filter { active.contains($0.lift) }
                        onSave(result)
                    } label: {
                        Label(saveTitle, systemImage: "play.circle.fill")
                    }
                    .disabled(!program.isRunnable)
                } footer: {
                    Text(program.isRunnable
                         ? L("Дни лягут на календарь по настройкам расписания. Программу можно будет править из «Своих упражнений».")
                         : L("Чтобы запустить, добавь хотя бы одно упражнение в каждый день."))
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarLeading) {
                    Button(L("Назад"), action: onBack)
                }
            }
            .confirmationDialog(
                L("Сменить схему?"),
                isPresented: Binding(get: { pendingTemplate != nil }, set: { if !$0 { pendingTemplate = nil } }),
                titleVisibility: .visible
            ) {
                Button(L("Сменить и очистить"), role: .destructive) {
                    if let next = pendingTemplate {
                        program = CustomProgram.skeleton(template: next, name: program.name, weeks: program.weeks)
                    }
                    pendingTemplate = nil
                }
                Button(L("Отмена"), role: .cancel) { pendingTemplate = nil }
            } message: {
                Text(L("Добавленные упражнения будут удалены, так как у новой схемы другой набор дней."))
            }
            .sheet(item: $choosingDay, onDismiss: {
                editing = pendingExercise
                pendingExercise = nil
            }) { day in
                ExerciseLibraryView(profile: catalog, onChoose: { name in
                    pendingExercise = CustomExerciseDraft(dayID: day.id, exercise: nil, initialName: name)
                })
            }
            .sheet(item: $editingLift) { row in
                if let lift = PersonalRule.liftID(row.name) {
                    PersonalRuleEditor(name: row.name, lift: lift,
                                       existing: program.liftRules?.first { $0.lift == lift }, editable: true) { rule in
                        var rules = (program.liftRules ?? []).filter { $0.lift != lift }
                        if let rule { rules.append(rule) }
                        program.liftRules = rules.isEmpty ? nil : rules
                        return true
                    }
                }
            }
            .sheet(item: $editing) { draft in
                CustomExerciseForm(draft: draft) { dayID, exercise in
                    guard let index = program.days.firstIndex(where: { $0.id == dayID }) else { return }
                    if let position = program.days[index].exercises.firstIndex(where: { $0.id == exercise.id }) {
                        program.days[index].exercises[position] = exercise
                    } else {
                        program.days[index].exercises.append(exercise)
                    }
                } onDelete: { dayID, exerciseID in
                    guard let index = program.days.firstIndex(where: { $0.id == dayID }) else { return }
                    program.days[index].exercises.removeAll { $0.id == exerciseID }
                }
            }
        }
    }
}

/// Что редактируем: упражнение конкретного дня или новое.
struct CustomExerciseDraft: Identifiable, Hashable {
    let dayID: String
    let exercise: CustomExercise?
    var initialName = ""

    var id: String { dayID + "|" + (exercise?.id ?? "new") }
}

private struct CustomExerciseForm: View {
    @Environment(\.dismiss) private var dismiss
    let draft: CustomExerciseDraft
    let onSave: (String, CustomExercise) -> Void
    let onDelete: (String, String) -> Void

    @State private var name = ""
    @State private var sets = 3
    @State private var reps = "5"
    @State private var weightText = ""
    @State private var loadText = ""
    @State private var incrementText = ""
    @State private var loaded = false

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func number(_ text: String) -> Double? {
        let cleaned = text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let value = WeightFormat.input(cleaned, minimum: 0), value <= 100 else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(L("Упражнение")) {
                    if !trimmedName.isEmpty { ExerciseThumb(name: trimmedName, size: 64) }
                    TextField(L("Название"), text: $name)
                    Stepper(L("Подходов: \(sets)"), value: $sets, in: 1...12)
                    TextField(L("Повторения, например 5 или 8–12"), text: $reps)
                }

                Section {
                    TextField(L("Вес, кг"), text: $weightText).keyboardType(.decimalPad)
                    TextField(L("Или подпись: RPE 8, свой вес"), text: $loadText)
                    TextField(L("Прибавка за неделю, кг"), text: $incrementText).keyboardType(.decimalPad)
                } header: {
                    Text(L("Нагрузка"))
                } footer: {
                    Text(L("Прибавка работает только вместе с весом: каждую следующую неделю к нему добавится указанное и округлится до блина."))
                }

                Section {
                    Button {
                        onSave(draft.dayID, CustomExercise(
                            id: draft.exercise?.id ?? "own-" + UUID().uuidString,
                            name: trimmedName,
                            sets: sets,
                            reps: reps,
                            kilograms: WeightFormat.input(weightText, minimum: 0.5),
                            loadText: loadText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : loadText,
                            weeklyIncrement: number(incrementText) ?? 0
                        ))
                        dismiss()
                    } label: {
                        Label(draft.exercise == nil ? L("Добавить") : L("Сохранить"), systemImage: "checkmark.circle.fill")
                    }
                    .disabled(trimmedName.isEmpty || reps.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                              || (!weightText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && WeightFormat.input(weightText, minimum: 0.5) == nil)
                              || (!incrementText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && number(incrementText) == nil))

                    if let existing = draft.exercise {
                        Button(role: .destructive) {
                            onDelete(draft.dayID, existing.id)
                            dismiss()
                        } label: {
                            Label(L("Убрать из дня"), systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle(draft.exercise == nil ? L("Новое упражнение") : L("Упражнение"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .cancellationAction) { Button(L("Отмена")) { dismiss() } }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                guard let exercise = draft.exercise else { name = draft.initialName; return }
                name = exercise.name
                sets = exercise.sets
                reps = exercise.reps
                weightText = exercise.kilograms.map(WeightFormat.plain) ?? ""
                loadText = exercise.loadText ?? ""
                incrementText = exercise.weeklyIncrement == 0 ? "" : WeightFormat.plain(exercise.weeklyIncrement)
            }
        }
    }
}
