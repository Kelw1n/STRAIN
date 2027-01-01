import SwiftUI
import UIKit

/// Запись еды вручную или правка уже записанной. Калории считаются по Б/Ж/У
/// сами; знаешь калории с упаковки — впиши их, тогда они главнее.
struct FoodEntrySheet: View {
    @Environment(\.dismiss) private var dismiss

    let original: FoodEntry?
    let day: Date
    var recent: [FoodEntry] = []
    let onSave: (FoodEntry) -> Bool
    var onDelete: (() -> Bool)?

    @State private var saveFailed = false
    @State private var saved = false
    @State private var filled = false
    @State private var name = ""
    @State private var grams = 0.0
    @State private var kcal = 0.0
    @State private var protein = 0.0
    @State private var fat = 0.0
    @State private var carbs = 0.0

    private var byMacros: Double { Nutrients.kcal(protein: protein, fat: fat, carbs: carbs) }
    private var effectiveKcal: Double { kcal > 0 ? kcal : byMacros }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    nameCard
                    numbersCard
                    if original == nil && !recent.isEmpty { recentCard }
                    if let onDelete {
                        Button(role: .destructive) {
                            if onDelete() { dismiss() } else { saveFailed = true }
                        } label: {
                            Text(L("Удалить запись"))
                                .font(.strain(size: 15, weight: .semibold))
                                .foregroundStyle(Theme.record)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(original == nil ? L("Добавить еду") : L("Запись"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarLeading) {
                    Button(L("Отмена")) { dismiss() }
                        .foregroundStyle(Color.ink.opacity(0.7))
                }
                StrainToolbarItem(placement: .topBarTrailing) {
                    Button(L("Сохранить"), action: save)
                        .font(.strain(.body, weight: .bold))
                        .foregroundStyle(effectiveKcal > 0 ? Theme.accent : Color.ink.opacity(0.3))
                        .disabled(effectiveKcal <= 0 || saved)
                }
            }
        }
        .onAppear(perform: fill)
        .alert(L("Не удалось сохранить дневник питания"), isPresented: $saveFailed) { Button(L("OK")) {} }
    }

    private var nameCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            NutritionCaption(text: "Что съел")
            TextField(L("Например, гречка с курицей"), text: $name)
                .font(.strain(size: 17, weight: .semibold))
                .foregroundStyle(.ink)
                .padding(.horizontal, 14)
                .frame(height: 50)
                .background(Color.tone(0.13), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .nutritionCard()
    }

    private var numbersCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                AmountField(title: "Порция", value: $grams)
                AmountField(title: "Калории", value: $kcal, unit: "ккал", placeholder: byMacros > 0 ? NutritionFormat.kcal(byMacros) : "0")
            }
            HStack(spacing: 10) {
                AmountField(title: "Белки", value: $protein)
                AmountField(title: "Жиры", value: $fat)
                AmountField(title: "Углеводы", value: $carbs)
            }
            Text(L("Не вписал калории — они посчитаются по Б/Ж/У: 4 ккал в грамме белка и углеводов, 9 — в грамме жира. Порцию можно не писать."))
                .font(.strain(size: 12))
                .foregroundStyle(Color.ink.opacity(0.4))
                .fixedSize(horizontal: false, vertical: true)
        }
        .nutritionCard()
    }

    private var recentCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            NutritionCaption(text: "Недавние")
                .padding(.bottom, 4)
            ForEach(recent) { entry in
                Button { use(entry) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.name)
                                .font(.strain(size: 15, weight: .semibold))
                                .foregroundStyle(.ink)
                                .lineLimit(1)
                            Text(NutritionFormat.macros(entry.nutrients))
                                .font(.strain(size: 12))
                                .foregroundStyle(Color.ink.opacity(0.45))
                        }
                        Spacer()
                        Text(L("\(NutritionFormat.kcal(entry.nutrients.kcal)) ккал"))
                            .font(.strain(size: 14, weight: .bold, design: Theme.fontDesign))
                            .foregroundStyle(Color.ink.opacity(0.8))
                    }
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
            }
        }
        .nutritionCard()
    }

    private func fill() {
        guard !filled else { return }
        filled = true
        guard let original else { return }
        name = original.name
        grams = original.grams ?? 0
        // Калории заполняем, только если они заметно отличаются от формулы по Б/Ж/У,
        // иначе правка белка/жира/углеводов заблокировалась бы старыми калориями.
        let estimated = Nutrients.kcal(protein: original.nutrients.protein, fat: original.nutrients.fat, carbs: original.nutrients.carbs)
        kcal = abs(original.nutrients.kcal - estimated) > 15 ? original.nutrients.kcal : 0
        protein = original.nutrients.protein
        fat = original.nutrients.fat
        carbs = original.nutrients.carbs
    }

    private func use(_ entry: FoodEntry) {
        name = entry.name
        grams = entry.grams ?? 0
        let estimated = Nutrients.kcal(protein: entry.nutrients.protein, fat: entry.nutrients.fat, carbs: entry.nutrients.carbs)
        kcal = abs(entry.nutrients.kcal - estimated) > 15 ? entry.nutrients.kcal : 0
        protein = entry.nutrients.protein
        fat = entry.nutrients.fat
        carbs = entry.nutrients.carbs
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func save() {
        guard effectiveKcal > 0, !saved else { return }
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let entry = FoodEntry(
            id: original?.id ?? UUID(),
            date: original?.date ?? NutritionFormat.moment(on: day),
            name: title.isEmpty ? "Без названия" : title,
            grams: grams > 0 ? grams : nil,
            nutrients: Nutrients(kcal: effectiveKcal.rounded(), protein: protein, fat: fat, carbs: carbs),
            fromPhoto: original?.fromPhoto ?? false
        )
        guard onSave(entry) else { saveFailed = true; return }
        saved = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}
