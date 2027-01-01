import SwiftUI

/// The timer owns its deadline. This bar only animates the displayed seconds.
struct RebrnRestTimerCard: View {
    @Environment(RestTimer.self) private var timer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 4) {
            adjust(-15)
            VStack(spacing: 0) {
                Text(L("Отдых"))
                    .font(.strain(size: 12, weight: .bold))
                    .foregroundStyle(Color.ink.opacity(0.6))
                Text(timer.remainingText)
                    .font(.strain(size: 23, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(Theme.accent)
                    .contentTransition(.numericText(value: timer.remaining.rounded(.up)))
                    .animation(Motion.maybe(.easeOut(duration: 0.26), reduce: reduceMotion), value: timer.remainingText)
            }
            .frame(minWidth: 58)
            .accessibilityElement(children: .combine)
            adjust(15)
            Spacer(minLength: 0)
            Button {
                Haptics.medium(0.85)
                timer.stop()
            } label: {
                Text(L("Пропустить"))
                    .font(.strain(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 40)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 12))
                    .frame(minHeight: 44)
            }
            .buttonStyle(.pressableQuiet)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.72)
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(Color.tone(0.07).ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .topLeading) {
            GeometryReader { geo in
                Rectangle().fill(Theme.accent)
                    .frame(width: geo.size.width * CGFloat(1 - timer.progress), height: 2)
                    .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: timer.progress)
            }
            .allowsHitTesting(false)
        }
    }

    private func adjust(_ delta: Int) -> some View {
        Button {
            Haptics.tick()
            withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) {
                timer.add(TimeInterval(delta))
            }
        } label: {
            Text(delta < 0 ? "−15" : "+15")
                .font(.strain(size: 15, weight: .bold))
                .foregroundStyle(.ink)
                .frame(width: 46, height: 46)
                .background(Color.tone(0.14), in: Circle())
        }
        .buttonStyle(.pressableQuiet)
        .accessibilityLabel(L10n.isEnglish
            ? (delta < 0 ? "Minus 15 seconds" : "Plus 15 seconds")
            : (delta < 0 ? L("Минус 15 секунд") : L("Плюс 15 секунд")))
    }
}
