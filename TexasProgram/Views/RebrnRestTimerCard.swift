import SwiftUI

/// Карточка активного отдыха в стиле REBRN с контекстом упражнения, весом, подходами и кнопками управления.
struct RebrnRestTimerCard: View {
    @Environment(RestTimer.self) private var timer
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ringPulse = false
    @State private var minusPulse = 0
    @State private var plusPulse = 0

    var body: some View {
        if timer.isRunning {
            VStack(spacing: 12) {
                // Верхняя строка: «отдых» слева, прошедшее время справа
                HStack {
                    HStack(spacing: 6) {
                        Circle()
                            .stroke(Theme.accent.opacity(0.35), lineWidth: 2)
                            .overlay {
                                Circle()
                                    .trim(from: 0, to: CGFloat(timer.progress))
                                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                                    .animation(Motion.maybe(.linear(duration: 0.2), reduce: reduceMotion), value: timer.progress)
                            }
                            .frame(width: 14, height: 14)
                            .scaleEffect(ringPulse && !reduceMotion ? 1.14 : 1.0)
                            .onAppear {
                                guard !reduceMotion else { return }
                                withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                                    ringPulse = true
                                }
                            }

                        Text(L("отдых"))
                            .font(.strain(size: 13, weight: .bold))
                            .foregroundStyle(Theme.accent)
                    }

                    Spacer()

                    Text(timer.elapsedText)
                        .font(.strain(size: 13, weight: .bold, design: Theme.fontDesign))
                        .foregroundStyle(.ink.opacity(0.85))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: false))
                        .animation(Motion.maybe(.snappy(duration: 0.25), reduce: reduceMotion), value: timer.elapsedText)
                }

                // Средняя строка: иконка упражнения + название + точки подходов и вес
                HStack(spacing: 12) {
                    ExerciseThumb(name: timer.exerciseName ?? "", size: 44)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(timer.exerciseName ?? L("Отдых между подходами"))
                            .font(.strain(size: 16, weight: .bold))
                            .foregroundStyle(.ink)
                            .lineLimit(1)

                        HStack(spacing: 5) {
                            // Как на острове: сделанные залиты, следующий — кольцом.
                            if timer.totalSets > 0 {
                                ForEach(0..<min(timer.totalSets, 8), id: \.self) { idx in
                                    if idx == timer.completedSets {
                                        Circle()
                                            .strokeBorder(Theme.accent, lineWidth: 1.5)
                                            .frame(width: 7, height: 7)
                                    } else {
                                        Circle()
                                            .fill(idx < timer.completedSets ? Theme.accent : Color.ink.opacity(0.25))
                                            .frame(width: 7, height: 7)
                                    }
                                }
                            }

                            if let details = timer.setDetails, !details.isEmpty {
                                Text(details)
                                    .font(.strain(size: 13, weight: .medium))
                                    .foregroundStyle(.ink.opacity(0.70))
                            }
                        }
                    }

                    Spacer()
                }

                // Нижняя строка: кнопки «−», большой таймер, «+», и оранжевая кнопка «Пропустить»
                HStack(spacing: 12) {
                    Button {
                        minusPulse += 1
                        withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { timer.add(-30) }
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.ink)
                            .symbolEffect(.bounce, value: minusPulse)
                            .frame(width: 44, height: 44)
                            .background(Color.tone(0.18), in: Circle())
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(L("Минус 30 секунд"))

                    Spacer()

                    Text(timer.remainingText)
                        .font(.strain(size: 30, weight: .black, design: Theme.fontDesign))
                        .monospacedDigit()
                        .foregroundStyle(Theme.accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        // Цифры перекатываются, а не прыгают.
                        .contentTransition(.numericText(countsDown: true))
                        .animation(Motion.maybe(.snappy(duration: 0.3), reduce: reduceMotion), value: timer.remainingText)

                    Spacer()

                    Button {
                        plusPulse += 1
                        withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { timer.add(30) }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.ink)
                            .symbolEffect(.bounce, value: plusPulse)
                            .frame(width: 44, height: 44)
                            .background(Color.tone(0.18), in: Circle())
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(L("Плюс 30 секунд"))

                    Button {
                        timer.stop()
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    } label: {
                        Text(L("Пропустить"))
                            .font(.strain(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 12)
                            .background(Theme.accent, in: Capsule())
                    }
                    .buttonStyle(.pressable)
                }
            }
            .padding(16)
            .background(Color.tone(0.07))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Color.ink.opacity(scheme == .dark ? 0.14 : 0.08), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.55 : 0.14), radius: 20, y: 10)
            .padding(.horizontal, 16)
        }
    }
}
