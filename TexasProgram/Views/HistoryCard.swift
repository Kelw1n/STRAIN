import SwiftUI
import UIKit

/// Имена разрешаем один раз для всего журнала, включая прошлые циклы.
struct JournalEntry: Identifiable {
    let record: CompletionRecord
    let title: String
    let exercises: [String]
    let note: String
    var id: String { record.id }

    @MainActor static func entries(for profile: ProgramProfile) -> [JournalEntry] {
        let titles = Dictionary(profile.freeWorkouts.map { ($0.number, $0.title) }, uniquingKeysWith: { first, _ in first })
        let names = PersonalRecords.names(for: profile)
        var byDay: [String: Set<String>] = [:]
        for key in profile.setLog.keys {
            guard let a = key.firstIndex(of: "|"), let b = key.lastIndex(of: "|"), a < b else { continue }
            let exercise = String(key[key.index(after: a)..<b])
            byDay[String(key[..<a]), default: []].insert(L(names[exercise] ?? exercise))
        }
        for (key, count) in profile.setProgress where count > 0 {
            guard let split = key.firstIndex(of: "|") else { continue }
            let exercise = String(key[key.index(after: split)...])
            byDay[String(key[..<split]), default: []].insert(L(names[exercise] ?? exercise))
        }
        return profile.completionLog.sorted { $0.date > $1.date }.map { record in
            let title = record.week == ProgramProfile.freeWeek
                ? titles[record.day] ?? L("Своя тренировка")
                : L("Неделя \(record.week) · день \(record.day)")
            return JournalEntry(record: record, title: title, exercises: byDay[record.key]?.sorted() ?? [],
                                note: profile.workoutNotes[record.key] ?? "")
        }
    }

    func matches(_ text: String) -> Bool {
        text.isEmpty || title.localizedStandardContains(text) || note.localizedStandardContains(text)
            || exercises.contains { $0.localizedStandardContains(text) }
    }
}

struct HistoryCard: View {
    private let entries: [JournalEntry]
    private let onEditDate: (CompletionRecord) -> Void
    private let actions: () -> Void
    @State private var query = ""
    @State private var limit = 8

    init(profile: ProgramProfile, onEditDate: @escaping (CompletionRecord) -> Void, actions: @escaping () -> Void) {
        entries = JournalEntry.entries(for: profile)
        self.onEditDate = onEditDate
        self.actions = actions
    }

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let results = entries.filter { $0.matches(term) }
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(L("Упражнение или заметка"), text: $query)
                        .font(.strain(size: 15)).submitLabel(.search)
                        .onChange(of: query) { _, _ in limit = 8 }
                    if !query.isEmpty {
                        Button {
                            Haptics.soft(0.45)
                            query = ""
                        } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.pressableQuiet)
                            .accessibilityLabel(L("Очистить"))
                    }
                }
                .padding(.horizontal, 12).frame(minHeight: 46)
                .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 15))
                Button(action: actions) {
                    Image(systemName: "ellipsis").foregroundStyle(Color.ink)
                        .frame(width: 46, height: 46).background(Theme.surface(.dark), in: Circle())
                }
                .buttonStyle(.pressableQuiet)
                .strainMenuSource()
                .accessibilityLabel(L("Действия журнала"))
            }
            if results.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: entries.isEmpty ? "book.closed" : "magnifyingglass").font(.title2)
                    Text(L(entries.isEmpty ? "Пока нет тренировок" : "Ничего не найдено")).font(.strain(.headline))
                    if entries.isEmpty {
                        Text(L("Заверши первую тренировку, и она появится в журнале.")).multilineTextAlignment(.center)
                    } else {
                        Button(L("Очистить поиск")) { query = "" }.frame(minHeight: 44)
                    }
                }
                    .foregroundStyle(.secondary).padding(.vertical, 24)
            } else {
                LazyVStack(spacing: 0) {
                    HStack {
                        Text(L(term.isEmpty ? L("Тренировки") : L("Результаты"))).font(.strain(size: 17, weight: .bold))
                        Spacer()
                        Text(String(results.count)).foregroundStyle(.secondary)
                    }
                    .padding(.top, 14)
                    ForEach(results.prefix(limit)) { entry in
                        Button { onEditDate(entry.record) } label: {
                            row(entry, term: term)
                        }
                        .buttonStyle(.pressable)
                        .accessibilityHint(L("Редактировать тренировку"))
                        Divider()
                    }
                    if results.count > 8 {
                        Button(L(results.count > limit ? L("Показать ещё") : L("Свернуть"))) {
                            Haptics.tick()
                            withAnimation(Motion.card) {
                                limit = results.count > limit ? limit + 20 : 8
                            }
                        }
                        .buttonStyle(.pressableQuiet)
                        .frame(minHeight: 44).foregroundStyle(Theme.accent)
                    }
                }
                .padding(.horizontal, 15).padding(.bottom, 6)
                .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 20))
            }
        }
    }

    private func row(_ entry: JournalEntry, term: String) -> some View {
        let match = entry.exercises.first { !term.isEmpty && $0.localizedStandardContains(term) }
        let details = [entry.record.durationSeconds.map { L(ActivityProgressView.duration($0)) },
                       match ?? entry.exercises.first].compactMap { $0 }.joined(separator: " · ")
        return HStack(spacing: 10) {
            Text(RuDate.shortDayMonth(entry.record.date))
                .font(.strain(size: 12, weight: .bold)).foregroundStyle(Theme.accent)
                .frame(width: 48, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title).font(.strain(size: 14, weight: .semibold)).lineLimit(2)
                if !details.isEmpty {
                    Text(details).font(.strain(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                }
                if !entry.note.isEmpty {
                    Text(entry.note).font(.strain(size: 12)).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "pencil").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
        }
        .padding(.vertical, 13)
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
            self.repsText = String(reps)
        }

        static func formatWeight(_ value: Double) -> String {
            let text = String(value)
            return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
        }

        func toEntry() -> SetEntry? {
            let normalizedWeight = weightText.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: ",", with: ".")
            let normalizedReps = repsText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let reps = Int(normalizedReps), (0...999).contains(reps) else { return nil }
            let weight = normalizedWeight.isEmpty ? 0 : (Double(normalizedWeight) ?? -1)
            guard weight.isFinite, (0...1000).contains(weight) else { return nil }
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

    private var originalDuration: Int? {
        record.durationSeconds.map { max(1, Int((Double($0) / 60).rounded())) }
    }

    private var validDraft: Bool {
        let duration = durationText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !duration.isEmpty {
            guard let minutes = Int(duration), (0...1440).contains(minutes) || minutes == originalDuration else { return false }
        }
        return exercises.allSatisfy { $0.sets.allSatisfy { $0.toEntry() != nil } }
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

                        if !validDraft {
                            Text(L10n.isEnglish ? "Check minutes (0–1440), weight (0–1000 kg) and reps (0–999)." : L("Проверьте минуты (0–1440), вес (0–1000 кг) и повторы (0–999)."))
                                .font(.strain(.caption)).foregroundStyle(Theme.warning)
                        }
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

                            ForEach($exercise.sets) { $row in
                                let rowID = row.id
                                let index = exercise.sets.firstIndex { $0.id == rowID } ?? 0
                                HStack(spacing: 8) {
                                    Text("\(index + 1)")
                                        .font(.strain(.caption, weight: .bold))
                                        .foregroundStyle(Color.ink.opacity(0.45))
                                        .frame(width: 18, alignment: .leading)
                                    TextField("0", text: $row.weightText)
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
                                    TextField("8", text: $row.repsText)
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
                                        exercise.sets.removeAll { $0.id == rowID }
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
                                    let set = DraftSet(weight: 0, reps: 8)
                                    if let existing = exercises.firstIndex(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame || $0.id == trimmed }) {
                                        exercises[existing].sets.append(set)
                                    } else {
                                        exercises.append(DraftExercise(id: trimmed, name: trimmed, sets: [set]))
                                    }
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
                StrainToolbarItem(placement: .cancellationAction) {
                    Button(L("Отмена")) { dismiss() }
                }
                StrainToolbarItem(placement: .confirmationAction) {
                    Button(L("Сохранить")) { save() }
                        .disabled(!validDraft)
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
        guard validDraft else { return }
        let original = originalDuration
        let minutes = Int(durationText.trimmingCharacters(in: .whitespacesAndNewlines))
        let parsedDuration: Int? = minutes == original ? nil : (minutes ?? 0)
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
                StrainToolbarItem(placement: .cancellationAction) { Button(L("Отмена")) { dismiss() } }
                StrainToolbarItem(placement: .confirmationAction) {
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
