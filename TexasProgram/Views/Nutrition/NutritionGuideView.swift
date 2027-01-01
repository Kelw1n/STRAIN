import SwiftUI
import UIKit

/// Метод Лимара простыми словами: почему формулы не работают и как найти
/// свою норму по записям. Отдельно — что приложение добавило от себя.
struct NutritionGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScreenNavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    section("Почему формулы не работают", lines: [
                        "«Белок — вес × 2, жиры — вес × 0,8, калории — вес × 35, остальное — углеводы». Такие формулы гуляют по интернету, но у каждого своя активность и свой обмен веществ.",
                        "У двух людей с одинаковым весом расход за день может отличаться на сотни калорий: работа, шаги, обмен веществ. Формула этого не видит — а твои записи видят."
                    ])
                    steps
                    section("Как приложение это проверяет", lines: [
                        "Вес сравнивается средним за неделю, а не по дням: за день он может прыгать на килограмм — вода, соль, еда в желудке.",
                        "Неделя считается, если записаны еда и вес хотя бы 5 дней из 7. Иначе средние врут.",
                        "Вес «стоит», если средний сдвинулся меньше чем на 0,2 кг за неделю.",
                        "Если за неделю наблюдения вес заметно уехал, приложение скажет об этом и предложит понаблюдать ещё неделю.",
                        "На сушке предупредит, если жиры опустятся ниже 0,6 г на кило веса.",
                        "Норма меняется только по твоему нажатию — приложение лишь подсказывает."
                    ])
                    section("Фото еды", lines: [
                        "ИИ раскладывает тарелку на продукты и оценивает граммы на глаз — ошибка бывает 20–30%. Этикетку он читает точнее.",
                        "Для метода точность не главное: если каждый день считать одинаково, среднее за неделю всё равно найдёт поддержку."
                    ])
                    Text(L("Метод — Лимар, @freedom_limar. Приложение просто ведёт записи и считает за тебя."))
                        .font(.strain(size: 12))
                        .foregroundStyle(Color.ink.opacity(0.4))
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(L("Как это работает"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarTrailing) {
                    Button(L("Готово")) { dismiss() }
                        .font(.strain(.body, weight: .bold))
                        .foregroundStyle(Theme.accent)
                }
            }
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 14) {
            NutritionCaption(text: "Метод Лимара", color: Theme.accent)
            step(1, "Неделю ничего не меняй", "Ешь как обычно — ел пиццу по вторникам, ешь и дальше. Каждый день записывай, что съел, и вес утром натощак.")
            step(2, "Смотри среднее", "Средние калории за неделю при весе, который стоит на месте, — это твоя поддержка.")
            step(3, "Набор: +30 г углеводов", "Каждую неделю добавляй к норме 30 г углеводов и смотри, как меняется вес. Пошёл вверх — держи норму.")
            step(4, "Сушка: минус жиры", "Каждую неделю убирай 13 г жиров — это те же 120 ккал — и смотри на вес. Пошёл вниз — держи норму.")
        }
        .nutritionCard()
    }

    private func step(_ number: Int, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.strain(size: 15, weight: .heavy, design: Theme.fontDesign))
                .foregroundStyle(.canvas)
                .frame(width: 28, height: 28)
                .background(Theme.accent, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.strain(size: 16, weight: .bold))
                    .foregroundStyle(.ink)
                Text(text)
                    .font(.strain(size: 14))
                    .foregroundStyle(Color.ink.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func section(_ title: String, lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            NutritionCaption(text: title)
            ForEach(lines, id: \.self) { line in
                HStack(alignment: .top, spacing: 10) {
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 5, height: 5)
                        .padding(.top, 8)
                    Text(line)
                        .font(.strain(size: 14))
                        .foregroundStyle(Color.ink.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .nutritionCard()
    }
}

/// Свой ключ Google AI: где взять, проверить и сохранить. Хранится в связке
/// ключей телефона и уходит только в Google.
struct GeminiKeySheet: View {
    @Environment(\.dismiss) private var dismiss
    var title = "ИИ-тренер"
    var intro = ""
    @State private var mode = GeminiKeychain.mode
    @State private var key = ""
    @State private var saved = GeminiKeychain.savedKey() != nil
    @State private var checking = false
    @State private var message: String?
    @State private var success = false
    private let choices = ["strain", "rusapix", "google", "off"]
    private func name(_ value: String) -> String {
        switch value {
        case "strain": return "ИИ STRAIN — по умолчанию"
        case "rusapix": return "Свой ключ RusAPIX"
        case "google": return "Свой ключ Google"
        default: return "Выключен"
        }
    }
    var body: some View {
        NavigationStack {
            Form {
                if !intro.isEmpty {
                    Section {
                        Text(L(intro))
                            .font(.strain(.subheadline))
                            .foregroundStyle(.secondary)
                    }
                }
                Section {
                    Picker(L("Источник ИИ"), selection: $mode) {
                        ForEach(choices, id: \.self) { Text(L(name($0))).tag($0) }
                    }
                    .disabled(checking)
                } footer: {
                    Text(L("Одна настройка для ИИ-тренера, фото еды и сканера тренажёров. Личные ключи сохраняются на этом телефоне и используются только в выбранном режиме."))
                }
                if mode == "strain" {
                Section {
                        Text(L("Gemini 3.8 Flash через RusAPIX. Войди в профиль STRAIN, чтобы пользоваться общим доступом. Свой ключ не требуется."))
                        Button(L(checking ? L("Проверяю…") : L("Проверить доступность"))) { Task { await check() } }.disabled(checking)
                    } footer: { Text(L("Общий ключ хранится на сервере. До 60 запросов в сутки на аккаунт; доступ зависит от баланса и лимитов провайдера.")) }
                } else if mode == "google" || mode == "rusapix" {
                Section {
                        SecureField(saved ? L("Вставь новый ключ для замены") : L("API-ключ"), text: $key)
                            .textInputAutocapitalization(.never).autocorrectionDisabled().disabled(checking)
                        Button(L(checking ? L("Проверяю…") : L("Проверить и сохранить"))) { Task { await check() } }
                            .disabled(checking || key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        if saved {
                            Button(L("Удалить личный ключ"), role: .destructive) {
                                GeminiKeychain.save(nil); saved = false; message = "Личный ключ удалён. Для общего доступа выбери ИИ STRAIN."
                            }.disabled(checking)
                        }
                    } footer: {
                        Text(L(mode == "rusapix" ? L("Ключ из кабинета RusAPIX. Используется Gemini 3.8 Flash; запросы расходуют баланс твоего аккаунта RusAPIX.") : L("Ключ из Google AI Studio. Запросы идут напрямую в Google и расходуют квоту твоего аккаунта.")))
                    }
                    Link(L(mode == "rusapix" ? L("Открыть RusAPIX") : L("Открыть Google AI Studio")), destination: URL(string: mode == "rusapix" ? "https://rusapix.ru/chat" : "https://aistudio.google.com/apikey")!)
                } else {
                    Text(L("ИИ выключен. Для включения выбери ИИ STRAIN или свой ключ."))
                }
                if let message { Text(L(message)).foregroundStyle(success ? Theme.success : Theme.warning) }
            }
            .navigationTitle(L(title.isEmpty ? L("ИИ-тренер") : title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { StrainToolbarItem(placement: .topBarTrailing) { Button(L("Готово")) { dismiss() }.disabled(checking) } }
        }
        .onChange(of: mode) { _, value in
            GeminiKeychain.mode = value; key = ""; saved = GeminiKeychain.savedKey() != nil; message = nil
        }
    }
    @MainActor private func check() async {
        guard !checking else { return }
        let selected = mode
        let candidate = key.trimmingCharacters(in: .whitespacesAndNewlines)
        checking = true
        defer { checking = false }
        do {
            try await FoodRecognizer.checkKey(selected == "strain" ? "strain-default" : selected == "rusapix" ? "rusapix:" + candidate : candidate)
            guard mode == selected else { return }
            if selected != "strain" { GeminiKeychain.save(candidate); saved = true; key = "" }
            success = true; message = "Подключение доступно."
        } catch { success = false; message = error.localizedDescription }
    }
}
