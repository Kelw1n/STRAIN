import SwiftUI
import UIKit

// MARK: - Настраиваемые 3 верхних виджета главного экрана

enum HomeTelemetrySlot: String, CaseIterable, Identifiable, Sendable {
    case steps
    case plan
    case volume
    case protein
    case readiness
    case streak

    static let storageKey = "home_telemetry_slots_v1"
    private static let fallbackOrder: [HomeTelemetrySlot] = [.plan, .volume, .steps, .protein, .readiness, .streak]

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .steps: return "ШАГИ"
        case .plan: return "ПЛАН"
        case .volume: return "ТОННАЖ"
        case .protein: return "БЕЛОК"
        case .readiness: return "ГОТОВ"
        case .streak: return "СЕРИЯ"
        }
    }

    var fullTitle: String {
        switch self {
        case .steps: return "Шаги"
        case .plan: return "Недельный план"
        case .volume: return "Тоннаж недели"
        case .protein: return "Белок за день"
        case .readiness: return "Готовность дня"
        case .streak: return "Серия недель"
        }
    }

    var icon: String {
        switch self {
        case .steps: return "figure.walk"
        case .plan: return "target"
        case .volume: return "scalemass.fill"
        case .protein: return "fork.knife"
        case .readiness: return "figure.stand"
        case .streak: return "flame.fill"
        }
    }

    static func resolve(raw: String, hasProteinToday: Bool) -> [HomeTelemetrySlot] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return [.plan, .volume, hasProteinToday ? .protein : .readiness]
        }
        var result: [HomeTelemetrySlot] = []
        for token in trimmed.split(separator: ",") {
            guard let slot = HomeTelemetrySlot(rawValue: String(token).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()),
                  !result.contains(slot) else { continue }
            result.append(slot)
            if result.count == 3 { return result }
        }
        for candidate in fallbackOrder {
            if !result.contains(candidate) { result.append(candidate) }
            if result.count == 3 { break }
        }
        return result
    }

    static func assign(_ current: [HomeTelemetrySlot], position: Int, choice: HomeTelemetrySlot) -> [HomeTelemetrySlot] {
        var next = resolve(raw: current.map(\.rawValue).joined(separator: ","), hasProteinToday: false)
        guard (0..<3).contains(position) else { return next }
        if let existingIdx = next.firstIndex(of: choice) {
            if existingIdx == position { return next }
            next.swapAt(position, existingIdx)
        } else {
            next[position] = choice
        }
        return next
    }

    static func encode(_ slots: [HomeTelemetrySlot]) -> String {
        resolve(raw: slots.map(\.rawValue).joined(separator: ","), hasProteinToday: false)
            .map(\.rawValue)
            .joined(separator: ",")
    }

    static func summary(raw: String, hasProteinToday: Bool) -> String {
        resolve(raw: raw, hasProteinToday: hasProteinToday)
            .map { L($0.fullTitle) }
            .joined(separator: " · ")
    }
}

fileprivate struct TelemetryMetricData {
    let value: String
    let label: String
    let progress: Double
    let color: Color
}

@MainActor
fileprivate func telemetryMetric(
    for slot: HomeTelemetrySlot,
    profile: ProgramProfile,
    snapshot: BodyRecoverySnapshot,
    stepsService: StepsService
) -> TelemetryMetricData {
    switch slot {
    case .plan:
        let goal = profile.weekGoal()
        let ratio = min(1.0, Double(goal.done) / Double(max(goal.target, 1)))
        return TelemetryMetricData(
            value: "\(goal.done)/\(goal.target)",
            label: L(slot.shortLabel),
            progress: ratio,
            color: Theme.accent
        )
    case .volume:
        let vol = WeeklyStatsBuilder.stats(for: profile).volumeKg
        let cal = WeeklyStatsBuilder.calendar
        let lastWeek = cal.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        let prev = max(8_000, WeeklyStatsBuilder.stats(for: profile, now: lastWeek).volumeKg)
        let text = vol >= 1000 ? String(format: "%.1fт", vol / 1000.0) : "\(Int(vol.rounded()))"
        return TelemetryMetricData(
            value: text,
            label: L(slot.shortLabel),
            progress: min(1.0, vol / max(prev, 1)),
            color: Theme.accentDeep
        )
    case .protein:
        let eaten = NutritionStore.shared.entries(on: Date()).reduce(0.0) { $0 + $1.nutrients.protein }
        let target: Double
        if let planTarget = NutritionStore.shared.data.plan?.target?.protein, planTarget > 10 {
            target = planTarget
        } else {
            target = 120.0
        }
        return TelemetryMetricData(
            value: "\(Int(eaten.rounded()))г",
            label: L(slot.shortLabel),
            progress: min(1.0, eaten / max(target, 1)),
            color: Theme.success
        )
    case .readiness:
        let readyColor: Color = snapshot.readinessScore >= 82 ? Theme.success : (snapshot.readinessScore >= 60 ? Theme.warning : Theme.accent)
        return TelemetryMetricData(
            value: "\(snapshot.readinessScore)%",
            label: L(slot.shortLabel),
            progress: Double(snapshot.readinessScore) / 100.0,
            color: readyColor
        )
    case .steps:
        let steps = stepsService.todaySteps
        let goal = max(1, stepsService.dailyGoal)
        let text: String
        if steps >= 1000 {
            let k = Double(steps) / 1000.0
            let formatted = String(format: "%.1f", k)
            text = (L10n.isEnglish ? formatted : formatted.replacingOccurrences(of: ".", with: ",")) + (L10n.isEnglish ? "k" : "к")
        } else {
            text = "\(steps)"
        }
        let color = steps >= goal ? Theme.success : Theme.accent
        return TelemetryMetricData(
            value: text,
            label: L(slot.shortLabel),
            progress: min(1.0, Double(steps) / Double(goal)),
            color: color
        )
    case .streak:
        let weeks = profile.calendarStreak().weeks
        return TelemetryMetricData(
            value: "\(weeks) " + L("нед"),
            label: L(slot.shortLabel),
            progress: weeks > 0 ? min(1.0, Double(weeks) / 4.0) : 0.05,
            color: Theme.accent
        )
    }
}

@MainActor
fileprivate func hasProteinLoggedToday() -> Bool {
    let eaten = NutritionStore.shared.entries(on: Date()).reduce(0.0) { $0 + $1.nutrients.protein }
    if let target = NutritionStore.shared.data.plan?.target?.protein, target > 10 {
        return true
    }
    return eaten > 0
}

// MARK: - Полоса из трёх показателей над главным экраном

struct HomeTelemetryStrip: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(HomeTelemetrySlot.storageKey) private var rawSlots = ""
    @Bindable var profile: ProgramProfile
    let snapshot: BodyRecoverySnapshot
    var stepsService = StepsService.shared
    var onTapPlan: () -> Void = {}
    var onTapVolume: () -> Void = {}
    var onTapProtein: (() -> Void)? = nil
    var onTapBody: () -> Void = {}
    var onTapSteps: () -> Void = {}
    var onTapStreak: () -> Void = {}
    var onCustomize: ((Int) -> Void)? = nil

    private var activeSlots: [HomeTelemetrySlot] {
        HomeTelemetrySlot.resolve(raw: rawSlots, hasProteinToday: hasProteinLoggedToday())
    }

    var body: some View {
        let slots = activeSlots
        HStack(spacing: 8) {
            ForEach(Array(slots.enumerated()), id: \.offset) { idx, slot in
                let data = telemetryMetric(for: slot, profile: profile, snapshot: snapshot, stepsService: stepsService)
                let pill = TelemetryPillView(
                    label: data.label,
                    value: data.value,
                    progress: data.progress,
                    color: data.color,
                    scheme: scheme,
                    reduceMotion: reduceMotion
                )

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    triggerTap(for: slot)
                } label: {
                    pill.frame(minHeight: 46).contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .contextMenu {
                    if let onCustomize {
                        Button {
                            onCustomize(idx)
                        } label: {
                            Label(L("Настроить верхние виджеты"), systemImage: "slider.horizontal.3")
                        }
                        Divider()
                    }
                    ForEach(HomeTelemetrySlot.allCases) { candidate in
                        if candidate != slot {
                            Button {
                                let updated = HomeTelemetrySlot.assign(slots, position: idx, choice: candidate)
                                rawSlots = HomeTelemetrySlot.encode(updated)
                                UISelectionFeedbackGenerator().selectionChanged()
                            } label: {
                                Label(L(candidate.fullTitle), systemImage: candidate.icon)
                            }
                        }
                    }
                }
            }
        }
        .onAppear {
            if activeSlots.contains(.steps) {
                stepsService.refreshIfAuthorized()
            }
        }
    }

    private func triggerTap(for slot: HomeTelemetrySlot) {
        switch slot {
        case .plan: onTapPlan()
        case .volume: onTapVolume()
        case .protein: onTapProtein?()
        case .readiness: onTapBody()
        case .steps: onTapSteps()
        case .streak: onTapStreak()
        }
    }
}

private struct TelemetryPillView: View {
    let label: String
    let value: String
    let progress: Double
    let color: Color
    let scheme: ColorScheme
    let reduceMotion: Bool
    var isSelected: Bool = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .stroke(Color.ink.opacity(0.10), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: max(0.05, progress))
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(Motion.maybe(Motion.smooth, reduce: reduceMotion), value: progress)
            }
            .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 0.5) {
                Text(value)
                    .font(.strain(size: 13.5, weight: .black, design: Theme.fontDesign))
                    .monospacedDigit()
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(label)
                    .font(.strain(size: 8.5, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(Color.ink.opacity(0.48))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity)
        .background(Theme.surface(scheme), in: shape)
        .overlay(
            shape.strokeBorder(Theme.accent, lineWidth: isSelected ? 1.8 : 0)
        )
    }
}

// MARK: - Экран настройки 3 верхних виджетов

struct HomeTelemetryPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(HomeTelemetrySlot.storageKey) private var rawSlots = ""
    @Bindable var profile: ProgramProfile
    let snapshot: BodyRecoverySnapshot
    var initialPosition: Int = 0
    var stepsService = StepsService.shared

    @State private var selectedPosition: Int = 0

    init(profile: ProgramProfile, snapshot: BodyRecoverySnapshot, initialPosition: Int = 0) {
        self.profile = profile
        self.snapshot = snapshot
        self.initialPosition = initialPosition
        _selectedPosition = State(initialValue: min(2, max(0, initialPosition)))
    }

    private var activeSlots: [HomeTelemetrySlot] {
        HomeTelemetrySlot.resolve(raw: rawSlots, hasProteinToday: hasProteinLoggedToday())
    }

    var body: some View {
        let slots = activeSlots
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L("ПРЕДПРОСМОТР"))
                            .font(.strain(size: 11, weight: .bold))
                            .tracking(1.0)
                            .foregroundStyle(Color.ink.opacity(0.45))
                        HStack(spacing: 8) {
                            ForEach(Array(slots.enumerated()), id: \.offset) { idx, slot in
                                let data = telemetryMetric(for: slot, profile: profile, snapshot: snapshot, stepsService: stepsService)
                                Button {
                                    UISelectionFeedbackGenerator().selectionChanged()
                                    withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) {
                                        selectedPosition = idx
                                    }
                                } label: {
                                    TelemetryPillView(
                                        label: data.label,
                                        value: data.value,
                                        progress: data.progress,
                                        color: data.color,
                                        scheme: scheme,
                                        reduceMotion: reduceMotion,
                                        isSelected: selectedPosition == idx
                                    )
                                }
                                .buttonStyle(.pressable)
                            }
                        }
                        Text(L("Выбрано место №\(selectedPosition + 1) — нажми на показатель ниже, чтобы поставить его сюда."))
                            .font(.strain(size: 12))
                            .foregroundStyle(Color.ink.opacity(0.5))
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text(L("ПОКАЗАТЕЛИ"))
                            .font(.strain(size: 11, weight: .bold))
                            .tracking(1.0)
                            .foregroundStyle(Color.ink.opacity(0.45))

                        VStack(spacing: 0) {
                            ForEach(Array(HomeTelemetrySlot.allCases.enumerated()), id: \.element.id) { idx, option in
                                let assignedPos = slots.firstIndex(of: option)
                                let data = telemetryMetric(for: option, profile: profile, snapshot: snapshot, stepsService: stepsService)
                                Button {
                                    UISelectionFeedbackGenerator().selectionChanged()
                                    let updated = HomeTelemetrySlot.assign(slots, position: selectedPosition, choice: option)
                                    withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) {
                                        rawSlots = HomeTelemetrySlot.encode(updated)
                                    }
                                    if option == .steps {
                                        stepsService.refreshIfAuthorized()
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: option.icon)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundStyle(assignedPos == selectedPosition ? .white : data.color)
                                            .frame(width: 34, height: 34)
                                            .background(
                                                assignedPos == selectedPosition ? Theme.accent : data.color.opacity(0.14),
                                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            )
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(L(option.fullTitle))
                                                .font(.strain(size: 15, weight: .semibold))
                                                .foregroundStyle(.ink)
                                            Text(data.value)
                                                .font(.strain(size: 12, weight: .medium))
                                                .monospacedDigit()
                                                .foregroundStyle(Color.ink.opacity(0.52))
                                        }
                                        Spacer()
                                        if let pos = assignedPos {
                                            Text("\(pos + 1)")
                                                .font(.strain(size: 12, weight: .black))
                                                .foregroundStyle(pos == selectedPosition ? .white : Theme.accent)
                                                .frame(width: 24, height: 24)
                                                .background(pos == selectedPosition ? Theme.accent : Theme.accent.opacity(0.14), in: Circle())
                                        }
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 11)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if idx < HomeTelemetrySlot.allCases.count - 1 {
                                    Divider().overlay(Color.ink.opacity(0.07)).padding(.leading, 60)
                                }
                            }
                        }
                        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }

                    if !rawSlots.isEmpty {
                        Button {
                            UISelectionFeedbackGenerator().selectionChanged()
                            withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) {
                                rawSlots = ""
                            }
                        } label: {
                            Text(L("Сбросить по умолчанию"))
                                .font(.strain(size: 14, weight: .semibold))
                                .foregroundStyle(Color.ink.opacity(0.65))
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(Color.ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.pressable)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .screenBackground()
            .navigationTitle(L("Верхние виджеты"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarTrailing) {
                    Button(L("Готово")) { dismiss() }
                        .font(.strain(.body, weight: .bold))
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .onAppear {
            stepsService.refreshIfAuthorized()
        }
    }
}
