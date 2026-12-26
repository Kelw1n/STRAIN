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
                    Text(L("Последние тренировки")).font(.strain(.title3, weight: .bold))
                    Spacer()
                    if sorted.count > 8 {
                        Button(expanded ? L("Свернуть") : L("Все (\(sorted.count))")) {
                            withAnimation(Motion.snappy) { expanded.toggle() }
                        }
                        .font(.strain(.caption, weight: .bold))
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
                .font(.strain(.caption2, weight: .black))
                .foregroundStyle(Theme.accent)
                .frame(width: 24, alignment: .leading)
            Text(isProgram
                 ? L("Неделя \(record.week) · день \(record.day)")
                 : (freeTitles[record.day] ?? L("Своя тренировка")))
                .font(.strain(.caption))
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(RuDate.dayMonth(record.date))
                .font(.strain(.caption2)).foregroundStyle(.secondary)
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
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(workoutTitle.uppercased())
                            .font(.strain(size: 11, weight: .bold))
                            .tracking(1.1)
                            .foregroundStyle(Theme.accent)

                        DatePicker(L("Дата"), selection: $date, in: ...Date(), displayedComponents: .date)
                            .tint(Theme.accent)

                        Divider().overlay(Color.ink.opacity(0.08))

                        HStack {
                            Text(L("Длительность (мин)"))
                                .font(.strain(size: 15, weight: .medium))
                                .foregroundStyle(.ink)
                            Spacer()
                            TextField("60", text: $durationText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .font(.strain(size: 15, weight: .bold))
                                .foregroundStyle(.ink)
                                .padding(.vertical, 6)
                                .padding(.horizontal, 10)
                                .background(Color.tone(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .frame(width: 78)
                        }

                        Divider().overlay(Color.ink.opacity(0.08))

                        TextField(L("Заметка о тренировке"), text: $note, axis: .vertical)
                            .lineLimit(2...5)
                            .font(.strain(size: 15))
                            .foregroundStyle(.ink)
                            .padding(10)
                            .background(Color.tone(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .padding(16)
                    .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                    ForEach($exercises) { $exercise in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 8) {
                                Text(exercise.name)
                                    .font(.strain(size: 16, weight: .bold))
                                    .foregroundStyle(.ink)
                                    .lineLimit(2)
                                Spacer()
                                let tonnage = exercise.sets.compactMap { $0.toEntry()?.tonnage }.reduce(0, +)
                                if tonnage > 0 {
                                    Text("\(Int(tonnage.rounded())) \(L("кг"))")
                                        .font(.strain(size: 12, weight: .bold))
                                        .foregroundStyle(Color.ink.opacity(0.5))
                                }
                            }

                            if exercise.sets.isEmpty {
                                Text(L("Подходы не записаны"))
                                    .font(.strain(.caption))
                                    .foregroundStyle(Color.ink.opacity(0.45))
                            }

                            ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { index, _ in
                                HStack(spacing: 8) {
                                    Text("\(index + 1)")
                                        .font(.strain(.caption, weight: .bold))
                                        .foregroundStyle(Color.ink.opacity(0.45))
                                        .frame(width: 18, alignment: .leading)
                                    TextField("0", text: $exercise.sets[index].weightText)
                                        .keyboardType(.decimalPad)
                                        .multilineTextAlignment(.center)
                                        .font(.strain(size: 15, weight: .bold))
                                        .foregroundStyle(.ink)
                                        .padding(.vertical, 8)
                                        .padding(.horizontal, 8)
                                        .background(Color.tone(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .frame(maxWidth: 84)
                                    Text(L("кг"))
                                        .font(.strain(.caption))
                                        .foregroundStyle(Color.ink.opacity(0.5))
                                    Text("×")
                                        .font(.strain(.caption, weight: .bold))
                                        .foregroundStyle(Color.ink.opacity(0.5))
                                    TextField("8", text: $exercise.sets[index].repsText)
                                        .keyboardType(.numberPad)
                                        .multilineTextAlignment(.center)
                                        .font(.strain(size: 15, weight: .bold))
                                        .foregroundStyle(.ink)
                                        .padding(.vertical, 8)
                                        .padding(.horizontal, 8)
                                        .background(Color.tone(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .frame(maxWidth: 62)
                                    Text(L("повт."))
                                        .font(.strain(.caption))
                                        .foregroundStyle(Color.ink.opacity(0.5))
                                    Spacer(minLength: 0)
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        exercise.sets.remove(at: index)
                                    } label: {
                                        Image(systemName: "minus.circle.fill")
                                            .font(.system(size: 19))
                                            .foregroundStyle(Theme.warning.opacity(0.9))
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
                                    .font(.strain(size: 14, weight: .bold))
                                    .foregroundStyle(Theme.accent)
                                    .padding(.top, 2)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(16)
                        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        if addingExercise {
                            HStack(spacing: 10) {
                                TextField(L("Название упражнения"), text: $newExerciseName)
                                    .font(.strain(size: 15))
                                    .foregroundStyle(.ink)
                                    .padding(10)
                                    .background(Color.tone(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                Button(L("Добавить")) {
                                    let trimmed = newExerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
                                    guard !trimmed.isEmpty else { return }
                                    exercises.append(DraftExercise(id: trimmed, name: trimmed, sets: [DraftSet(weight: 0, reps: 8)]))
                                    newExerciseName = ""
                                    addingExercise = false
                                }
                                .font(.strain(size: 14, weight: .bold))
                                .foregroundStyle(Theme.accent)
                                .disabled(newExerciseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }
                        } else {
                            Button {
                                addingExercise = true
                            } label: {
                                HStack {
                                    Image(systemName: "plus")
                                    Text(L("Добавить упражнение"))
                                }
                                .font(.strain(size: 15, weight: .bold))
                                .foregroundStyle(Theme.accent)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                    .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "trash")
                            Text(L("Удалить тренировку"))
                        }
                        .font(.strain(size: 15, weight: .bold))
                        .foregroundStyle(Theme.record)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Theme.record.opacity(0.14), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(.pressable)
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(L("Редактировать тренировку"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Отмена")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Сохранить")) { save() }
                        .fontWeight(.bold)
                        .foregroundStyle(Theme.accent)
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
