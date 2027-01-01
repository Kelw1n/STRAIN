import SwiftUI

/// Визуальный калькулятор блинов на одну сторону грифа и разминочных шагов.
struct PlateCalculatorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    let initialWeight: Double
    var exerciseName: String? = nil
    var onApplyWeight: ((Double) -> Void)? = nil

    @State private var targetWeight: Double
    @State private var weightText: String
    @State private var barWeight: Double
    @State private var enabledPlates: Set<Double>
    @FocusState private var editingWeight: Bool

    init(initialWeight: Double, exerciseName: String? = nil, onApplyWeight: ((Double) -> Void)? = nil) {
        let safe = max(0, initialWeight)
        self.initialWeight = safe
        self.exerciseName = exerciseName
        self.onApplyWeight = onApplyWeight
        _targetWeight = State(initialValue: safe)
        _weightText = State(initialValue: WeightFormat.plain(safe))
        _barWeight = State(initialValue: PlateCalculator.savedBarWeight)
        _enabledPlates = State(initialValue: PlateCalculator.savedEnabledPlates)
    }

    private var availableList: [Double] {
        PlateCalculator.standardPlates.filter { enabledPlates.contains($0) }
    }

    private var breakdown: PlateCalculator.Breakdown {
        PlateCalculator.calculate(target: targetWeight, bar: barWeight, available: availableList)
    }

    private var warmups: [PlateCalculator.WarmupStep] {
        PlateCalculator.warmupSteps(target: targetWeight, bar: barWeight, available: availableList)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    weightInputCard
                    barbellVisualCard
                    barAndPlatesConfigCard
                    if !warmups.isEmpty {
                        warmupCard
                    }
                    if let onApplyWeight {
                        let invalid = weightText.trimmingCharacters(in: .whitespaces).isEmpty || breakdown.actual <= 0
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            onApplyWeight(breakdown.actual)
                            dismiss()
                        } label: {
                            Text(L("Поставить вес") + " · \(WeightFormat.kilogramsPrecise(breakdown.actual))")
                                .font(.strain(size: 16, weight: .black, design: Theme.fontDesign))
                                .foregroundStyle(.canvas)
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .background(invalid ? Color.tone(0.25) : Theme.accent, in: Capsule())
                        }
                        .buttonStyle(.pressable)
                        .disabled(invalid)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(L("Калькулятор блинов"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarTrailing) {
                    Button(L("Готово")) { dismiss() }
                        .font(.strain(.body, weight: .bold))
                        .foregroundStyle(Theme.accent)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(L("Готово")) { editingWeight = false }
                }
            }
        }
        .presentationDetents([.large])
    }

    private var weightInputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let exerciseName, !exerciseName.isEmpty {
                Text(exerciseName)
                    .font(.strain(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
            HStack(spacing: 10) {
                stepButton(delta: -2.5, label: "−2,5")
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    TextField("60", text: $weightText)
                        .keyboardType(.decimalPad)
                        .focused($editingWeight)
                        .multilineTextAlignment(.center)
                        .font(.strain(size: 32, weight: .black, design: Theme.fontDesign))
                        .foregroundStyle(.ink)
                        .onChange(of: weightText) { _, value in
                            let cleaned = value.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
                            if let parsed = Double(cleaned), parsed >= 0, parsed <= 1000 {
                                targetWeight = parsed
                            }
                        }
                    Text(L("кг"))
                        .font(.strain(size: 15, weight: .bold))
                        .foregroundStyle(Color.ink.opacity(0.5))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(Color.tone(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                stepButton(delta: 2.5, label: "+2,5")
            }
        }
        .padding(16)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func stepButton(delta: Double, label: String) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            let next = max(barWeight, min(1000, ((targetWeight + delta) * 4).rounded() / 4))
            targetWeight = next
            weightText = WeightFormat.plain(next)
            editingWeight = false
        } label: {
            Text(label)
                .font(.strain(size: 14, weight: .bold, design: Theme.fontDesign))
                .foregroundStyle(delta > 0 ? Theme.accent : .ink)
                .frame(width: 66, height: 54)
                .background(Color.tone(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.pressable)
    }

    private var barbellVisualCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L("На каждую сторону:"))
                    .font(.strain(size: 13, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.6))
                Spacer()
                Text(PlateCalculator.formatPerSide(breakdown.perSide))
                    .font(.strain(size: 15, weight: .heavy, design: Theme.fontDesign))
                    .foregroundStyle(Theme.accent)
            }

            BarbellVisualView(perSide: breakdown.perSide, barWeight: barWeight)
                .frame(maxWidth: .infinity)
                .frame(height: 112)
                .background(Color.tone(0.11), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            if abs(breakdown.remainder) > 0.05 {
                Text(L("Ближайший возможный вес:") + " \(WeightFormat.kilogramsPrecise(breakdown.actual))")
                    .font(.strain(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.warning)
            } else {
                Text(L("Итого на штанге:") + " \(WeightFormat.kilogramsPrecise(breakdown.actual))")
                    .font(.strain(size: 12, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.55))
            }
        }
        .padding(16)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var barAndPlatesConfigCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Гриф"))
                .font(.strain(size: 13, weight: .bold))
                .foregroundStyle(Color.ink.opacity(0.6))
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(PlateCalculator.barOptions, id: \.weight) { option in
                        let selected = abs(barWeight - option.weight) < 0.01
                        Button {
                            UISelectionFeedbackGenerator().selectionChanged()
                            barWeight = option.weight
                            PlateCalculator.savedBarWeight = option.weight
                        } label: {
                            Text(L(option.title))
                                .font(.strain(size: 12, weight: .bold))
                                .foregroundStyle(selected ? .canvas : .ink)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(selected ? Theme.accent : Color.tone(0.14), in: Capsule())
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
            .scrollIndicators(.hidden)

            Text(L("Доступные блины в зале"))
                .font(.strain(size: 13, weight: .bold))
                .foregroundStyle(Color.ink.opacity(0.6))
                .padding(.top, 4)

            HStack(spacing: 6) {
                ForEach(PlateCalculator.standardPlates, id: \.self) { plate in
                    let active = enabledPlates.contains(plate)
                    Button {
                        UISelectionFeedbackGenerator().selectionChanged()
                        var next = enabledPlates
                        if active && next.count > 1 {
                            next.remove(plate)
                        } else {
                            next.insert(plate)
                        }
                        enabledPlates = next
                        PlateCalculator.savedEnabledPlates = next
                    } label: {
                        Text(WeightFormat.plain(plate))
                            .font(.strain(size: 12, weight: .bold, design: Theme.fontDesign))
                            .foregroundStyle(active ? .canvas : Color.ink.opacity(0.55))
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(active ? plateColor(plate) : Color.tone(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.pressable)
                }
            }
        }
        .padding(16)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var warmupCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Разминка по блинам"))
                .font(.strain(size: 14, weight: .bold))
                .foregroundStyle(.ink)
            ForEach(warmups) { step in
                HStack(spacing: 8) {
                    Text(L(step.label))
                        .font(.strain(size: 12, weight: .semibold))
                        .foregroundStyle(Color.ink.opacity(0.55))
                        .frame(width: 84, alignment: .leading)
                    Text(WeightFormat.kilogramsPrecise(step.weight))
                        .font(.strain(size: 13, weight: .bold, design: Theme.fontDesign))
                        .foregroundStyle(.ink)
                    Spacer()
                    Text(PlateCalculator.formatPerSide(step.perSide))
                        .font(.strain(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                .padding(.vertical, 4)
            }
        }
        .padding(16)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

private func plateColor(_ weight: Double) -> Color {
    switch weight {
    case 25: return Color(red: 0.86, green: 0.24, blue: 0.24)
    case 20: return Color(red: 0.22, green: 0.48, blue: 0.90)
    case 15: return Color(red: 0.92, green: 0.68, blue: 0.16)
    case 10: return Color(red: 0.22, green: 0.68, blue: 0.40)
    case 5: return Color(red: 0.82, green: 0.84, blue: 0.88)
    case 2.5: return Color(red: 0.56, green: 0.58, blue: 0.64)
    default: return Color(red: 0.45, green: 0.47, blue: 0.54)
    }
}

private struct BarbellVisualView: View {
    let perSide: [Double]
    let barWeight: Double

    private func plateHeight(_ w: Double) -> CGFloat {
        switch w {
        case 25: return 84
        case 20: return 78
        case 15: return 68
        case 10: return 58
        case 5: return 46
        case 2.5: return 38
        default: return 32
        }
    }

    private func plateWidth(_ w: Double) -> CGFloat {
        w >= 15 ? 24 : 20
    }

    var body: some View {
        ZStack(alignment: .leading) {
            if barWeight > 0 {
                // Гриф и посадочный рукав слева направо
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(Color.ink.opacity(0.32))
                        .frame(width: 44, height: 10)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.ink.opacity(0.55))
                        .frame(width: 10, height: 28)
                    Rectangle()
                        .fill(Color.ink.opacity(0.35))
                        .frame(height: 14)
                }
            }

            HStack(spacing: 4) {
                if barWeight > 0 {
                    Spacer().frame(width: 58)
                }
                if perSide.isEmpty {
                    Text(L("Только гриф"))
                        .font(.strain(size: 13, weight: .bold))
                        .foregroundStyle(Color.ink.opacity(0.5))
                        .padding(.leading, 8)
                } else {
                    ForEach(Array(perSide.enumerated()), id: \.offset) { _, plate in
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(plateColor(plate))
                            .frame(width: plateWidth(plate), height: plateHeight(plate))
                            .overlay {
                                Text(WeightFormat.plain(plate))
                                    .font(.strain(size: 9, weight: .black, design: Theme.fontDesign))
                                    .foregroundStyle(plate >= 5 && plate < 10 ? .black : .white)
                                    .rotationEffect(.degrees(-90))
                                    .fixedSize()
                            }
                    }
                }
                Spacer(minLength: 8)
            }
        }
        .padding(.horizontal, 14)
    }
}
