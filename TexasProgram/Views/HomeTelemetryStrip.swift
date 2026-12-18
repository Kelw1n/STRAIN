import SwiftUI

/// Компактная плоская полоса из трёх недельных показателей над главным экраном:
/// План · Тоннаж · Белок (или Готовность, если еда сегодня ещё не записана).
struct HomeTelemetryStrip: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var profile: ProgramProfile
    let snapshot: BodyRecoverySnapshot
    var onTapPlan: () -> Void = {}
    var onTapVolume: () -> Void = {}
    var onTapProtein: (() -> Void)? = nil
    var onTapBody: () -> Void = {}

    private var weekGoal: (done: Int, target: Int) {
        profile.weekGoal()
    }

    private var weekVolumeKg: Double {
        WeeklyStatsBuilder.stats(for: profile).volumeKg
    }

    private var prevWeekVolumeTarget: Double {
        let cal = WeeklyStatsBuilder.calendar
        let lastWeek = cal.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        let prev = WeeklyStatsBuilder.stats(for: profile, now: lastWeek).volumeKg
        return max(8_000, prev)
    }

    private var proteinStats: (current: Double, target: Double)? {
        let eaten = NutritionStore.shared.entries(on: Date()).reduce(0.0) { $0 + $1.nutrients.protein }
        if let target = NutritionStore.shared.data.plan?.target?.protein, target > 10 {
            return (eaten, target)
        }
        if eaten > 0 {
            return (eaten, 120.0)
        }
        return nil
    }

    var body: some View {
        let goal = weekGoal
        let planRatio = min(1.0, Double(goal.done) / Double(max(goal.target, 1)))
        let vol = weekVolumeKg
        let volRatio = min(1.0, vol / max(prevWeekVolumeTarget, 1))
        let readyColor: Color = snapshot.readinessScore >= 82 ? Theme.success : (snapshot.readinessScore >= 60 ? Theme.warning : Theme.accent)

        HStack(spacing: 8) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                onTapPlan()
            } label: {
                telemetryPill(
                    label: L("ПЛАН"),
                    value: "\(goal.done)/\(goal.target)",
                    progress: planRatio,
                    color: Theme.accent
                )
            }
            .buttonStyle(.pressable)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                onTapVolume()
            } label: {
                telemetryPill(
                    label: L("ТОННАЖ"),
                    value: vol >= 1000 ? String(format: "%.1fт", vol / 1000.0) : "\(Int(vol.rounded()))",
                    progress: volRatio,
                    color: Theme.accentDeep
                )
            }
            .buttonStyle(.pressable)

            if let protein = proteinStats {
                let pill = telemetryPill(
                    label: L("БЕЛОК"),
                    value: "\(Int(protein.current.rounded()))г",
                    progress: min(1.0, protein.current / max(protein.target, 1)),
                    color: Theme.success
                )
                if let onTapProtein {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onTapProtein()
                    } label: {
                        pill
                    }
                    .buttonStyle(.pressable)
                } else {
                    pill
                }
            } else {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onTapBody()
                } label: {
                    telemetryPill(
                        label: L("ГОТОВ"),
                        value: "\(snapshot.readinessScore)%",
                        progress: Double(snapshot.readinessScore) / 100.0,
                        color: readyColor
                    )
                }
                .buttonStyle(.pressable)
            }
        }
    }

    private func telemetryPill(label: String, value: String, progress: Double, color: Color) -> some View {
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
                    .font(.system(size: 13.5, weight: .black, design: Theme.fontDesign))
                    .monospacedDigit()
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(label)
                    .font(.system(size: 8.5, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(Color.ink.opacity(0.48))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
