import SwiftUI

/// Новый заход по программе с новыми максимумами.
///
/// Числа вводятся заново, а не пересчитываются из теста 1ПМ: техасская программа
/// считается от пятиповторного максимума, и в самой таблице сказано его протестировать.
/// Прикидка по формуле дала бы расхождение в несколько процентов и разное по движениям.
struct NewCycleView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var profile: ProgramProfile
    /// Подсказанные максимумы — из экрана конца программы.
    var suggested: (squat: Double, bench: Double, deadlift: Double)? = nil
    /// Цикл начат — закрыть и экран, который открыл этот.
    var onStarted: () -> Void = {}

    @State private var squatText = ""
    @State private var benchText = ""
    @State private var deadliftText = ""
    @State private var loaded = false
    @State private var confirming = false

    private func number(_ text: String) -> Double? {
        let cleaned = text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let value = WeightFormat.input(cleaned), value > 0 else { return nil }
        return value
    }

    private var isReady: Bool {
        number(squatText) != nil && number(benchText) != nil && number(deadliftText) != nil
    }

    /// Подсказка от пикирования: тест 1ПМ — это не 5ПМ, но ориентир.
    private var hint: String? {
        guard profile.programKind.usesFiveRepMax else { return nil }
        return "Пятиповторный максимум и результат теста 1ПМ — разные числа. Если пикирование пройдено, ориентировочный 5ПМ около 86–89 % от одноповторного, но это прикидка: проверь на первой тяжёлой тренировке."
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(L("Цикл \(profile.cycleNumber) закрыт. Отметки начнутся заново, а история и графики останутся сквозными — будет видно, как ты рос от цикла к циклу."))
                        .font(.strain(.footnote))
                        .foregroundStyle(.secondary)
                }

                Section {
                    TextField(L("Приседания"), text: $squatText).keyboardType(.decimalPad)
                    TextField(L("Жим лёжа"), text: $benchText).keyboardType(.decimalPad)
                    TextField(L("Становая тяга"), text: $deadliftText).keyboardType(.decimalPad)
                } header: {
                    Text(L("Новый \(profile.maximumLabel)"))
                } footer: {
                    if let hint { Text(hint) }
                }

                Section {
                    Button {
                        confirming = true
                    } label: {
                        Label(L("Начать цикл \(profile.cycleNumber + 1)"), systemImage: "arrow.triangle.2.circlepath")
                    }
                    .disabled(!isReady)
                } footer: {
                    Text(L("Пикирование выключится, отметки жимовой волны обнулятся. Прошлый цикл никуда не денется: его записи остаются в истории."))
                }
            }
            .navigationTitle(L("Новый цикл"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .cancellationAction) { Button(L("Отмена")) { dismiss() } }
            }
            .confirmationDialog(L("Начать новый цикл?"), isPresented: $confirming, titleVisibility: .visible) {
                Button(L("Начать")) {
                    guard let squat = number(squatText),
                          let bench = number(benchText),
                          let deadlift = number(deadliftText) else { return }
                    WorkoutSessionManager.shared.forgetProfile(profile.profileID)
                    profile.startNewCycle(squat: squat, bench: bench, deadlift: deadlift)
                    WidgetBridge.publish(profile)
                    SocialService.shared.scheduleSync(from: profile)
                    dismiss()
                    onStarted()
                }
                Button(L("Отмена"), role: .cancel) {}
            } message: {
                Text(L("Отметки текущего цикла спрячутся, программа начнётся с первой недели."))
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                squatText = WeightFormat.plain(suggested?.squat ?? profile.squat5RM)
                benchText = WeightFormat.plain(suggested?.bench ?? profile.bench5RM)
                deadliftText = WeightFormat.plain(suggested?.deadlift ?? profile.deadlift5RM)
            }
        }
    }
}
