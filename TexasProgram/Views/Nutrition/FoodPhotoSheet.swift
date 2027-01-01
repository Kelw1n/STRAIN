import SwiftUI
import UIKit

/// Фото еды → продукты с граммами и Б/Ж/У. До добавления в дневник всё можно
/// поправить руками или словами: «там 200 г, а не 150».
struct FoodPhotoSheet: View {
    @Environment(\.dismiss) private var dismiss

    let image: UIImage
    let onAdd: ([RecognizedFood]) -> Bool

    @State private var title = ""
    @State private var items: [RecognizedFood] = []
    @State private var confidence = ""
    @State private var comment = ""
    @State private var working = false
    @State private var added = false
    @State private var failure: String?
    @State private var needsKey = false
    @State private var note = ""
    @State private var showingKey = false
    @State private var activeTask: Task<Void, Never>?
    @State private var requestID = UUID()

    private var total: Nutrients { items.reduce(.zero) { $0 + $1.nutrients } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 220)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(alignment: .bottomLeading) {
                            if working { workingBadge.padding(12) }
                        }

                    if let failure { failureCard(failure) }
                    if !items.isEmpty {
                        summaryCard
                        ForEach($items) { $item in
                            RecognizedFoodEditor(item: $item) {
                                withAnimation(Motion.snappy) { items.removeAll { $0.id == item.id } }
                            }
                        }
                        correctionCard
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
                .animation(Motion.card, value: items.count)
                .animation(Motion.card, value: failure)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(title.isEmpty ? L("Фото еды") : title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarLeading) {
                    Button(L("Отмена")) { dismiss() }
                        .foregroundStyle(Color.ink.opacity(0.7))
                }
                StrainToolbarItem(placement: .topBarTrailing) {
                    Button(L("Добавить")) {
                        guard !added else { return }
                        guard onAdd(items) else { failure = "Не удалось сохранить дневник питания"; return }
                        added = true
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        dismiss()
                    }
                    .font(.strain(.body, weight: .bold))
                    .foregroundStyle(canAdd ? Theme.accent : Color.ink.opacity(0.3))
                    .disabled(!canAdd || added)
                }
            }
        }
        .task { if items.isEmpty && !working { await recognize() } }
        .onDisappear { activeTask?.cancel(); activeTask = nil }
        .sheet(isPresented: $showingKey, onDismiss: {
            if needsKey, GeminiKeychain.load() != nil {
                activeTask?.cancel()
                activeTask = Task { await recognize() }
            }
        }) {
            GeminiKeySheet()
        }
    }

    private var canAdd: Bool { !working && !items.isEmpty && total.kcal > 0 }

    private var workingBadge: some View {
        HStack(spacing: 8) {
            ProgressView().tint(.ink)
            Text(L("ИИ разбирает фото…"))
                .font(.strain(size: 13, weight: .semibold))
                .foregroundStyle(.ink)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        // Плашка лежит поверх снятого фото — то же стекло, что у кнопок поверх экрана.
        .chatGlass(Capsule())
    }

    private func failureCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(message)
                .font(.strain(size: 15, weight: .semibold))
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
            if needsKey {
                NutritionButton(title: "Настроить ИИ", systemImage: "key.fill") { showingKey = true }
            } else {
                NutritionButton(title: "Попробовать ещё раз", systemImage: "arrow.clockwise") {
                    activeTask?.cancel()
                    activeTask = Task { await recognize() }
                }
            }
        }
        .nutritionCard()
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                NutritionCaption(text: "Всего на фото")
                Spacer()
                Text(L("точность: \(confidence)"))
                    .font(.strain(size: 12, weight: .semibold))
                    .foregroundStyle(confidence == "низкая" ? Theme.warning : Color.ink.opacity(0.45))
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(NutritionFormat.kcal(total.kcal))
                    .font(.strain(size: 40, weight: .heavy, design: Theme.fontDesign))
                    .monospacedDigit()
                    .foregroundStyle(.ink)
                    .contentTransition(.numericText())
                Text(L("ккал"))
                    .font(.strain(size: 17, weight: .bold))
                    .foregroundStyle(Color.ink.opacity(0.5))
            }
            Text(NutritionFormat.macros(total))
                .font(.strain(size: 14, weight: .semibold))
                .foregroundStyle(Color.ink.opacity(0.75))
            if !comment.isEmpty {
                Text(comment)
                    .font(.strain(size: 12))
                    .foregroundStyle(Color.ink.opacity(0.45))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .nutritionCard()
    }

    private var correctionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            NutritionCaption(text: "Поправить словами")
            HStack(spacing: 10) {
                TextField(L("Например: там 200 г риса, курица без кожи"), text: $note, axis: .vertical)
                    .lineLimit(1...4)
                    .font(.strain(size: 15))
                    .foregroundStyle(.ink)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)
                    .background(Color.tone(0.13), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Button {
                    activeTask?.cancel()
                    activeTask = Task { await correct() }
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(sendable ? Color.canvas : Color.ink.opacity(0.4))
                        .frame(width: 48, height: 48)
                        .background(sendable ? Theme.accent : Color.tone(0.16), in: Circle())
                }
                .buttonStyle(.pressable)
                .disabled(!sendable)
                .accessibilityLabel(L("Пересчитать"))
            }
            Text(L("ИИ оценивает порцию на глаз и может ошибиться на 20–30%. Для метода это не страшно: главное — считать одинаково каждый день."))
                .font(.strain(size: 12))
                .foregroundStyle(Color.ink.opacity(0.4))
                .fixedSize(horizontal: false, vertical: true)
        }
        .nutritionCard()
    }

    private var sendable: Bool { !working && !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    // MARK: Запросы

    @MainActor
    private func recognize() async {
        let id = UUID()
        requestID = id
        guard let key = GeminiKeychain.load() else {
            needsKey = true
            failure = FoodRecognizer.Failure.noKey.errorDescription
            return
        }
        needsKey = false
        failure = nil
        working = true
        defer { if requestID == id { working = false } }
        do {
            let meal = try await FoodRecognizer.recognize(image, key: key)
            guard requestID == id, !Task.isCancelled else { return }
            apply(meal)
        } catch {
            guard requestID == id, !isCancellation(error) else { return }
            show(error)
        }
    }

    @MainActor
    private func correct() async {
        let id = UUID()
        requestID = id
        guard let key = GeminiKeychain.load() else {
            needsKey = true
            failure = FoodRecognizer.Failure.noKey.errorDescription
            return
        }
        let current = RecognizedMeal(title: title, items: items, confidence: confidence, comment: comment)
        let text = note
        failure = nil
        working = true
        defer { if requestID == id { working = false } }
        do {
            let meal = try await FoodRecognizer.correct(current, note: text, key: key)
            guard requestID == id, !Task.isCancelled else { return }
            apply(meal)
            if note == text { note = "" }
        } catch {
            guard requestID == id, !isCancellation(error) else { return }
            show(error)
        }
    }

    private func isCancellation(_ error: Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    private func apply(_ meal: RecognizedMeal) {
        withAnimation(Motion.card) {
            title = meal.title
            items = meal.items
            confidence = meal.confidence
            comment = meal.comment
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func show(_ error: Error) {
        let failure = error as? FoodRecognizer.Failure
        needsKey = failure == .badKey || failure == .noKey
        self.failure = failure?.errorDescription ?? error.localizedDescription
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}

/// Один продукт с фото: название, порция и Б/Ж/У. Меняешь порцию —
/// калории и Б/Ж/У пересчитываются в той же пропорции.
private struct RecognizedFoodEditor: View {
    @Binding var item: RecognizedFood
    let onRemove: () -> Void

    /// От чего считать пропорцию: последняя порция, которую правили руками.
    @State private var baseGrams = 0.0
    @State private var base = Nutrients.zero

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TextField(L("Продукт"), text: $item.name)
                    .font(.strain(size: 16, weight: .bold))
                    .foregroundStyle(.ink)
                Button(action: onRemove) {
                    Image(systemName: "trash")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.ink.opacity(0.4))
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(L("Убрать продукт"))
            }
            HStack(spacing: 8) {
                AmountField(title: "Порция", value: gramsBinding)
                AmountField(title: "Калории", value: macro(\.kcal), unit: "ккал")
            }
            HStack(spacing: 8) {
                AmountField(title: "Белки", value: macro(\.protein))
                AmountField(title: "Жиры", value: macro(\.fat))
                AmountField(title: "Углеводы", value: macro(\.carbs))
            }
        }
        .nutritionCard(padding: 16)
        .onAppear {
            baseGrams = item.grams ?? 0
            base = item.nutrients
        }
    }

    private var gramsBinding: Binding<Double> {
        Binding(
            get: { item.grams ?? 0 },
            set: { grams in
                item.grams = grams > 0 ? grams : nil
                guard grams > 0 else { return }
                if baseGrams <= 0 {
                    baseGrams = grams
                    base = item.nutrients
                    return
                }
                item.nutrients = base.scaled(by: grams / baseGrams)
            }
        )
    }

    /// Правка калорий или Б/Ж/У руками — новая точка отсчёта для пропорции.
    private func macro(_ path: WritableKeyPath<Nutrients, Double>) -> Binding<Double> {
        Binding(
            get: { item.nutrients[keyPath: path] },
            set: { value in
                guard item.nutrients[keyPath: path] != value else { return }
                item.nutrients[keyPath: path] = value
                base = item.nutrients
                baseGrams = item.grams ?? 0
            }
        )
    }
}
