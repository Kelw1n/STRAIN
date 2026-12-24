import SwiftUI
import UIKit

/// Список последних тренировок с датами и быстрым переходом к редактированию.
struct HistoryCard: View {
    let records: [CompletionRecord]
    /// Названия своих тренировок по номеру — у них нет недели и дня программы.
    var freeTitles: [Int: String] = [:]
    let onEditDate: (CompletionRecord) -> Void

    @State private var expanded = false

    private var sorted: [CompletionRecord] {
        records.sorted { $0.date > $1.date }
    }

    private var shown: [CompletionRecord] {
        expanded ? sorted : Array(sorted.prefix(8))
    }

    var body: some View {
        if !shown.isEmpty {
            CardView {
                HStack {
                    Text(L("Последние тренировки")).font(.title3.weight(.bold))
                    Spacer()
                    if sorted.count > 8 {
                        Button(expanded ? L("Свернуть") : L("Все (\(sorted.count))")) {
                            withAnimation(Motion.snappy) { expanded.toggle() }
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.accent)
                    }
                }
                ForEach(shown) { record in
                    Button { onEditDate(record) } label: {
                        row(record)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(L("Редактировать тренировку"))
                }
            }
        }
    }

    private func row(_ record: CompletionRecord) -> some View {
        let isProgram = record.week != ProgramProfile.freeWeek
        return HStack(spacing: 10) {
            Text(RuDate.short(weekday: Calendar.current.component(.weekday, from: record.date)).uppercased())
                .font(.caption2.weight(.black))
                .foregroundStyle(Theme.accent)
                .frame(width: 24, alignment: .leading)
            Text(isProgram
                 ? L("Неделя \(record.week) · день \(record.day)")
                 : (freeTitles[record.day] ?? L("Своя тренировка")))
                .font(.caption)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(RuDate.dayMonth(record.date))
                .font(.caption2).foregroundStyle(.secondary)
            Image(systemName: "pencil")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
    }
}

/// Полноценное редактирование завершённой тренировки: дата, длительность, заметка,
/// веса/повторы по подходам, добавление/удаление подходов и удаление самой записи.
struct WorkoutEditSheet: View {
    @Bindable var profile: ProgramProfile
    let record: CompletionRecord
    var onChanged: () -> Void = {}

    private struct DraftSet: Identifiable, Equatable {
        let id = UUID()
        var weightText: String
        var repsText: String

        init(weight: Double, reps: Int) {
            self.weightText = weight > 0 ? Self.formatWeight(weight) : ""
            self.repsText = reps > 0 ? "\(reps)" : ""
        }

        static func formatWeight(_ value: Double) -> String {
            value.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(value))" : String(format: "%.1f", value)
        }

        func toEntry() -> SetEntry? {
            let normalizedWeight = weightText.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: ",", with: ".")
            let normalizedReps = repsText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let reps = Int(normalizedReps), reps > 0 else { return nil }
            let weight = normalizedWeight.isEmpty ? 0 : (Double(normalizedWeight) ?? -1)
            guard weight.isFinite, weight >= 0 else { return nil }
            return SetEntry(reps: reps, weight: weight)
        }
    }

    private struct DraftExercise: Identifiable, Equatable {
        var id: String
        var name: String
        var sets: [DraftSet]
    }

    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var durationText: String
    @State private var note: String
    @State private var exercises: [DraftExercise]
    @State private var addingExercise = false
    @State private var newExerciseName = ""
    @State private var confirmDelete = false

    init(profile: ProgramProfile, record: CompletionRecord, onChanged: @escaping () -> Void = {}) {
        self.profile = profile
        self.record = record
        self.onChanged = onChanged
        _date = State(initialValue: min(record.date, Date()))
        let mins = record.durationSeconds.map { max(1, Int((Double($0) / 60).rounded())) }
        _durationText = State(initialValue: mins.map { "\($0)" } ?? "")
        _note = State(initialValue: profile.workoutNotes[record.key] ?? "")
        _exercises = State(initialValue: profile.editableExercises(for: record).map { ex in
            DraftExercise(
                id: ex.id,
                name: ex.name,
                sets: ex.sets.map { DraftSet(weight: $0.weight, reps: $0.reps) }
            )
        })
    }

    private var workoutTitle: String {
        if record.week == ProgramProfile.freeWeek {
            return profile.freeDay(record.day)?.title ?? L("Своя тренировка")
        }
        return L("Неделя \(record.week) · день \(record.day)")
    }

    var body: some View {
        ScreenNavigationStack {
            Form {
                Section(workoutTitle) {
                    DatePicker(L("Дата"), selection: $date, in: ...Date(), displayedComponents: .date)
                    HStack {
                        Text(L("Длительность (мин)"))
                        Spacer()
                        TextField("60", text: $durationText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 72)
                    }
                    TextField(L("Заметка о тренировке"), text: $note, axis: .vertical)
                        .lineLimit(2...5)
                }

                ForEach($exercises) { $exercise in
                    Section {
                        if exercise.sets.isEmpty {
                            Text(L("Подходы не записаны"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { index, _ in
                            HStack(spacing: 8) {
                                Text("\(index + 1)")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 20, alignment: .leading)
                                TextField("0", text: $exercise.sets[index].weightText)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.center)
                                    .padding(.vertical, 6)
                                    .padding(.horizontal, 8)
                                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .frame(maxWidth: 88)
                                Text(L("кг"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text("×")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.secondary)
                                TextField("8", text: $exercise.sets[index].repsText)
                                    .keyboardType(.numberPad)
                                    .multilineTextAlignment(.center)
                                    .padding(.vertical, 6)
                                    .padding(.horizontal, 8)
                                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .frame(maxWidth: 64)
                                Text(L("повт."))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer(minLength: 0)
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    exercise.sets.remove(at: index)
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .foregroundStyle(Theme.warning.opacity(0.85))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(L("Удалить подход"))
                            }
                        }
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            let last = exercise.sets.last
                            let weight = last.flatMap { Double($0.weightText.replacingOccurrences(of: ",", with: ".")) } ?? 0
                            let reps = last.flatMap { Int($0.repsText) } ?? 8
                            exercise.sets.append(DraftSet(weight: weight, reps: reps))
                        } label: {
                            Label(L("Добавить подход"), systemImage: "plus.circle.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.accent)
                        }
                    } header: {
                        HStack {
                            Text(exercise.name)
                            Spacer()
                            let tonnage = exercise.sets.compactMap { $0.toEntry()?.tonnage }.reduce(0, +)
                            if tonnage > 0 {
                                Text("\(Int(tonnage.rounded())) \(L("кг"))")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section {
                    if addingExercise {
                        HStack(spacing: 10) {
                            TextField(L("Название упражнения"), text: $newExerciseName)
                            Button(L("Добавить")) {
                                let trimmed = newExerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !trimmed.isEmpty else { return }
                                exercises.append(DraftExercise(id: trimmed, name: trimmed, sets: [DraftSet(weight: 0, reps: 8)]))
                                newExerciseName = ""
                                addingExercise = false
                            }
                            .fontWeight(.bold)
                            .foregroundStyle(Theme.accent)
                            .disabled(newExerciseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    } else {
                        Button {
                            addingExercise = true
                        } label: {
                            Label(L("Добавить упражнение"), systemImage: "plus")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.accent)
                        }
                    }
                }

                Section {
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        HStack {
                            Spacer()
                            Label(L("Удалить тренировку"), systemImage: "trash")
                                .font(.subheadline.weight(.bold))
                            Spacer()
                        }
                    }
                }
            }
            .navigationTitle(L("Редактировать тренировку"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Отмена")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Сохранить")) { save() }
                        .fontWeight(.bold)
                }
            }
            .confirmationDialog(L("Удалить тренировку из истории?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(L("Удалить"), role: .destructive) {
                    profile.deleteCompletedWorkout(record)
                    SocialService.shared.scheduleSync(from: profile)
                    WidgetBridge.publish(profile)
                    onChanged()
                    dismiss()
                }
                Button(L("Отмена"), role: .cancel) {}
            } message: {
                Text(L("Все записанные подходы и заметка этой тренировки будут удалены."))
            }
        }
    }

    private func save() {
        let parsedDuration = Int(durationText.trimmingCharacters(in: .whitespacesAndNewlines))
        let mapped = exercises.map { ex in
            ProgramProfile.EditableWorkoutExercise(
                id: ex.id,
                name: ex.name,
                sets: ex.sets.compactMap { $0.toEntry() }
            )
        }
        profile.updateCompletedWorkout(
            record,
            date: date,
            durationMinutes: parsedDuration,
            note: note,
            exercises: mapped
        )
        SocialService.shared.scheduleSync(from: profile)
        WidgetBridge.publish(profile)
        onChanged()
        dismiss()
    }
}

struct WorkoutDateEditSheet: View {
    let record: CompletionRecord
    let onSave: (Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var date: Date

    init(record: CompletionRecord, onSave: @escaping (Date) -> Void) {
        self.record = record
        self.onSave = onSave
        _date = State(initialValue: min(record.date, Date()))
    }

    var body: some View {
        ScreenNavigationStack {
            Form {
                Section(L("Неделя \(record.week) · день \(record.day)")) {
                    DatePicker(L("Дата"), selection: $date, in: ...Date(), displayedComponents: .date)
                }
            }
            .navigationTitle(L("Изменить дату тренировки"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Отмена")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Сохранить")) {
                        onSave(date)
                        dismiss()
                    }
                    .disabled(Calendar.current.isDate(date, inSameDayAs: record.date))
                }
            }
        }
    }
}
