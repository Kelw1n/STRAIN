import Charts
import SwiftUI
import UIKit

/// Экран «Замеры веса» — на весь лист, в оформлении приложения: крупный
/// текущий вес, запись замера, график, сила к своему весу и все замеры списком.
/// Раньше в лист просто клали карточку, и она висела посередине серого поля.
struct BodyWeightScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var profile: ProgramProfile

    @State private var input = ""
    @State private var isSyncingHealth = false
    @State private var showingMeasurements = false
    @State private var waistInput = ""
    @State private var chestInput = ""
    @State private var bicepsInput = ""
    @State private var thighInput = ""
    @State private var shouldersInput = ""
    @State private var selectedDate: Date?
    @FocusState private var typing: Bool

    private var series: [BodyWeightEntry] { profile.bodyWeightSeries }

    private var scrubbedEntry: BodyWeightEntry? {
        guard let selectedDate, !series.isEmpty else { return nil }
        return series.min(by: { abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate)) })
    }

    var body: some View {
        ScreenNavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    hero
                    entryCard
                    if series.count > 1 { chartCard }
                    if profile.latestBodyWeight != nil { ratioCard }
                    measurementsCard
                    if !series.isEmpty { historyCard }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(L("Замеры веса"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarTrailing) {
                    Button(L("Готово")) { dismiss() }
                        .font(.strain(.body, weight: .bold))
                        .foregroundStyle(Theme.accent)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(L("Готово")) { typing = false }
                }
            }
        .sheet(isPresented: $showingMeasurements) { measurementSheet }
        }
    }

    // MARK: Крупный вес

    private var hero: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("ТЕКУЩИЙ ВЕС"))
                .font(.strain(size: 12, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(Color.ink.opacity(0.45))
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(profile.latestBodyWeight.map { WeightFormat.decimal($0) } ?? "—")
                    .font(.strain(size: 54, weight: .heavy, design: Theme.fontDesign))
                    .monospacedDigit()
                    .foregroundStyle(.ink)
                    .contentTransition(.numericText())
                Text(L("кг"))
                    .font(.strain(size: 20, weight: .bold))
                    .foregroundStyle(Color.ink.opacity(0.5))
                Spacer()
                if let change = change(days: 30) {
                    deltaChip(change, caption: "за 30 дней")
                }
            }
            Text(lastLine)
                .font(.strain(size: 13))
                .foregroundStyle(Color.ink.opacity(0.5))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var lastLine: String {
        guard let last = series.last else { return "Запиши первый замер — от него пойдёт график." }
        let calendar = Calendar.current
        if calendar.isDateInToday(last.date) { return "Замер сегодня" }
        if calendar.isDateInYesterday(last.date) { return "Последний замер вчера" }
        return "Последний замер \(RuDate.dayMonth(last.date))"
    }

    private func deltaChip(_ value: Double, caption: String) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text((value > 0 ? "+" : value < 0 ? "−" : "") + WeightFormat.decimal(abs(value)) + L(" кг"))
                .font(.strain(size: 15, weight: .bold, design: Theme.fontDesign))
                .foregroundStyle(value == 0 ? Color.ink.opacity(0.7) : Theme.accent)
            Text(caption)
                .font(.strain(size: 11))
                .foregroundStyle(Color.ink.opacity(0.4))
        }
    }

    /// Изменение за последние дни: от замера на начало окна (или самого раннего в нём) до последнего.
    private func change(days: Int) -> Double? {
        guard let last = series.last, series.count > 1,
              let from = Calendar.current.date(byAdding: .day, value: -days, to: last.date) else { return nil }
        let base = series.last { $0.date <= from } ?? series.first { $0.date >= from }
        guard let base, base.date != last.date else { return nil }
        return last.weight - base.weight
    }

    // MARK: Запись

    private var entryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Новый замер"))
                .font(.strain(size: 16, weight: .bold))
                .foregroundStyle(.ink)
            HStack(spacing: 10) {
                TextField(L("Сегодня, кг"), text: $input)
                    .keyboardType(.decimalPad)
                    .focused($typing)
                    .font(.strain(size: 18, weight: .bold, design: Theme.fontDesign))
                    .foregroundStyle(.ink)
                    .padding(.horizontal, 14)
                    .frame(height: 50)
                    .background(Color.tone(typing ? 0.17 : 0.13), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.accent.opacity(typing ? 1 : 0), lineWidth: 1.5))
                    .animation(.easeOut(duration: 0.15), value: typing)

                if HealthKitService.shared.isAvailable {
                    Button(action: syncHealth) {
                        Image(systemName: isSyncingHealth ? "arrow.triangle.2.circlepath" : "heart.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color(red: 0.95, green: 0.35, blue: 0.45))
                            .frame(width: 50, height: 50)
                            .background(Color.tone(0.13), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.pressable)
                    .disabled(isSyncingHealth)
                    .accessibilityLabel(L("Взять вес из «Здоровья»"))
                }

                Button(action: record) {
                    Text(L("Записать"))
                        .font(.strain(size: 15, weight: .bold))
                        .foregroundStyle(parsed == nil ? Color.ink.opacity(0.4) : .canvas)
                        .padding(.horizontal, 18)
                        .frame(height: 50)
                        .background(parsed == nil ? Color.tone(0.16) : Theme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.pressable)
                .disabled(parsed == nil)
            }
            Text(L("Второй замер за день заменяет первый. Лучше взвешиваться утром, натощак."))
                .font(.strain(size: 12))
                .foregroundStyle(Color.ink.opacity(0.4))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    // MARK: График

    private var chartCard: some View {
        let picked = scrubbedEntry
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                if let picked {
                    HStack(spacing: 8) {
                        Text(WeightFormat.kilogramsPrecise(picked.weight))
                            .font(.strain(size: 18, weight: .heavy, design: Theme.fontDesign))
                            .foregroundStyle(Theme.accent)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .animation(Motion.snappy, value: picked.weight)
                        Text(RuDate.shortDayMonth(picked.date))
                            .font(.strain(size: 12, weight: .semibold))
                            .foregroundStyle(Color.ink.opacity(0.65))
                    }
                } else {
                    Text(L("Динамика"))
                        .font(.strain(size: 16, weight: .bold))
                        .foregroundStyle(.ink)
                }
                Spacer()
                if picked == nil, let first = series.first, let last = series.last {
                    let total = last.weight - first.weight
                    Text((total > 0 ? "+" : total < 0 ? "−" : "") + WeightFormat.decimal(abs(total)) + L(" кг с первого замера"))
                        .font(.strain(size: 12, weight: .semibold))
                        .foregroundStyle(Color.ink.opacity(0.5))
                }
            }
            Chart(series) { item in
                AreaMark(x: .value("Дата", item.date), y: .value("Вес", item.weight))
                    .foregroundStyle(LinearGradient(colors: [Theme.accent.opacity(0.3), .clear], startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.catmullRom)
                LineMark(x: .value("Дата", item.date), y: .value("Вес", item.weight))
                    .foregroundStyle(Theme.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .interpolationMethod(.catmullRom)
                if item.date == series.last?.date {
                    PointMark(x: .value("Дата", item.date), y: .value("Вес", item.weight))
                        .foregroundStyle(Theme.accent)
                        .symbolSize(60)
                }
                if let picked, item.id == picked.id {
                    RuleMark(x: .value("Дата", picked.date))
                        .foregroundStyle(Theme.accent.opacity(0.55))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    PointMark(x: .value("Дата", picked.date), y: .value("Вес", picked.weight))
                        .foregroundStyle(Theme.accent.opacity(0.25))
                        .symbolSize(200)
                    PointMark(x: .value("Дата", picked.date), y: .value("Вес", picked.weight))
                        .foregroundStyle(Theme.accent)
                        .symbolSize(75)
                }
            }
            .chartXSelection(value: $selectedDate)
            .sensoryFeedback(.selection, trigger: picked?.date)
            .chartYScale(domain: .automatic(includesZero: false))
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine().foregroundStyle(Color.ink.opacity(0.08))
                    AxisValueLabel {
                        if let weight = value.as(Double.self) {
                            Text(WeightFormat.plain(weight)).font(.strain(.caption2)).foregroundStyle(Color.ink.opacity(0.45))
                        }
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { value in
                    AxisValueLabel {
                        if let date = value.as(Date.self) {
                            Text(RuDate.shortDayMonth(date)).font(.strain(.caption2)).foregroundStyle(Color.ink.opacity(0.45))
                        }
                    }
                }
            }
            .frame(height: 170)
        }
        .padding(18)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    // MARK: Сила к весу

    private var ratioCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Сила к своему весу"))
                .font(.strain(size: 16, weight: .bold))
                .foregroundStyle(.ink)
            HStack(spacing: 10) {
                ratio("Присед", profile.squat5RM)
                ratio("Жим", profile.bench5RM)
                ratio("Тяга", profile.deadlift5RM)
            }
            Text(L("Отношение \(profile.maximumLabel) к весу тела. Держится при похудении — значит, сила осталась, а лишнее ушло."))
                .font(.strain(size: 12))
                .foregroundStyle(Color.ink.opacity(0.4))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func ratio(_ title: String, _ maximum: Double) -> some View {
        VStack(spacing: 4) {
            Text(profile.relativeStrength(maximum).map { L10n.decimal(String(format: "%.2f", $0)) } ?? "—")
                .font(.strain(size: 22, weight: .heavy, design: Theme.fontDesign))
                .monospacedDigit()
                .foregroundStyle(.ink)
            Text(title)
                .font(.strain(size: 12, weight: .medium))
                .foregroundStyle(Color.ink.opacity(0.5))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Color.tone(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: Список замеров

    private var historyCard: some View {
        let items = Array(series.reversed())
        return VStack(alignment: .leading, spacing: 4) {
            Text(L("Все замеры"))
                .font(.strain(size: 16, weight: .bold))
                .foregroundStyle(.ink)
                .padding(.bottom, 6)
            ForEach(Array(items.enumerated()), id: \.element.date) { index, entry in
                let previous = index + 1 < items.count ? items[index + 1] : nil
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(RuDate.dayMonth(entry.date))
                            .font(.strain(size: 15, weight: .semibold))
                            .foregroundStyle(.ink)
                        if let previous {
                            let diff = entry.weight - previous.weight
                            Text(diff == 0 ? L("без изменений") : (diff > 0 ? "+" : "−") + WeightFormat.decimal(abs(diff)) + L(" кг"))
                                .font(.strain(size: 12))
                                .foregroundStyle(Color.ink.opacity(0.45))
                        }
                    }
                    Spacer()
                    Text(WeightFormat.kilogramsPrecise(entry.weight))
                        .font(.strain(size: 16, weight: .bold, design: Theme.fontDesign))
                        .monospacedDigit()
                        .foregroundStyle(.ink)
                    Menu {
                        Button(role: .destructive) {
                            withAnimation(Motion.snappy) { profile.removeBodyWeight(entry) }
                        } label: {
                            Label(L("Удалить замер"), systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.ink.opacity(0.4))
                            .frame(width: 34, height: 34)
                            .contentShape(Rectangle())
                    }
                }
                .padding(.vertical, 8)
                if index < items.count - 1 {
                    Divider().overlay(Color.ink.opacity(0.06))
                }
            }
        }
        .padding(18)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    // MARK: Обхваты тела

    private var measurementsCard: some View {
        let items = profile.bodyMeasurementSeries
        let latest = items.last
        let prev = items.dropLast().last
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L("Обхваты тела"))
                    .font(.strain(size: 16, weight: .bold))
                    .foregroundStyle(.ink)
                Spacer()
                Button {
                    waistInput = latest?.waist.map { WeightFormat.plain($0) } ?? ""
                    chestInput = latest?.chest.map { WeightFormat.plain($0) } ?? ""
                    bicepsInput = latest?.biceps.map { WeightFormat.plain($0) } ?? ""
                    thighInput = latest?.thigh.map { WeightFormat.plain($0) } ?? ""
                    shouldersInput = latest?.shoulders.map { WeightFormat.plain($0) } ?? ""
                    showingMeasurements = true
                } label: {
                    Text(latest == nil ? L("Записать") : L("Обновить"))
                        .font(.strain(size: 13, weight: .bold))
                        .foregroundStyle(.canvas)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Theme.accent, in: Capsule())
                }
                .buttonStyle(.pressable)
            }

            if let latest {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    measurementTile("Талия", latest.waist, prev?.waist)
                    measurementTile("Грудь", latest.chest, prev?.chest)
                    measurementTile("Бицепс", latest.biceps, prev?.biceps)
                    measurementTile("Бедро", latest.thigh, prev?.thigh)
                    measurementTile("Плечи", latest.shoulders, prev?.shoulders)
                }
                Text(L("Последний замер: \(RuDate.dayMonth(latest.date))"))
                    .font(.strain(size: 11))
                    .foregroundStyle(Color.ink.opacity(0.45))
            } else {
                Text(L("Отслеживай талию, грудь, бицепс и бедро — на сушке и наборе обхваты виднее весов."))
                    .font(.strain(size: 13))
                    .foregroundStyle(Color.ink.opacity(0.5))
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func measurementTile(_ title: String, _ value: Double?, _ previous: Double?) -> some View {
        let delta = (value != nil && previous != nil) ? (value! - previous!) : nil
        return VStack(alignment: .leading, spacing: 3) {
            Text(L(title))
                .font(.strain(size: 11, weight: .semibold))
                .foregroundStyle(Color.ink.opacity(0.5))
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value.map { L("\(WeightFormat.decimal($0)) см") } ?? "—")
                    .font(.strain(size: 17, weight: .bold, design: Theme.fontDesign))
                    .foregroundStyle(.ink)
                if let delta, abs(delta) >= 0.1 {
                    Text((delta > 0 ? "+" : "−") + WeightFormat.decimal(abs(delta)))
                        .font(.strain(size: 11, weight: .bold, design: Theme.fontDesign))
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.tone(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var measurementSheet: some View {
        NavigationStack {
            Form {
                Section(L("Обхваты в сантиметрах")) {
                    measurementField("Талия, см", text: $waistInput)
                    measurementField("Грудь, см", text: $chestInput)
                    measurementField("Бицепс, см", text: $bicepsInput)
                    measurementField("Бедро, см", text: $thighInput)
                    measurementField("Плечи, см", text: $shouldersInput)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(L("Обхваты тела"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .cancellationAction) {
                    Button(L("Отмена")) { showingMeasurements = false }
                }
                StrainToolbarItem(placement: .confirmationAction) {
                    Button(L("Сохранить")) {
                        profile.recordBodyMeasurement(
                            waist: parseCm(waistInput),
                            chest: parseCm(chestInput),
                            biceps: parseCm(bicepsInput),
                            thigh: parseCm(thighInput), shoulders: parseCm(shouldersInput)
                        )
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        showingMeasurements = false
                    }
                    .font(.strain(.body, weight: .bold))
                    .disabled(!canSaveMeasurements)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(L("Готово")) { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var canSaveMeasurements: Bool {
        let filled = [waistInput, chestInput, bicepsInput, thighInput, shouldersInput]
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return !filled.isEmpty && filled.allSatisfy { parseCm($0) != nil }
    }

    private func measurementField(_ title: String, text: Binding<String>) -> some View {
        HStack {
            Text(L(title))
            Spacer()
            TextField("—", text: text)
                .foregroundStyle(!text.wrappedValue.isEmpty && parseCm(text.wrappedValue) == nil ? Color.red : Color.ink)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 90)
        }
    }

    private func parseCm(_ raw: String) -> Double? {
        let cleaned = raw.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let v = Double(cleaned), v > 10, v < 300 else { return nil }
        return v
    }

    // MARK: Действия

    /// Запятая и точка в поле веса значат одно и то же — на клавиатуре они разные.
    private var parsed: Double? {
        let text = input.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let value = Double(text), value > 20, value < 400 else { return nil }
        return value
    }

    private func record() {
        guard let parsed else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(Motion.card) {
            profile.recordBodyWeight(parsed)
            input = ""
            typing = false
        }
    }

    private func syncHealth() {
        guard !isSyncingHealth else { return }
        let original = input
        isSyncingHealth = true
        Task {
            defer { isSyncingHealth = false }
            _ = await HealthKitService.shared.requestAuthorization()
            if let weight = await HealthKitService.shared.fetchLatestBodyWeight(), input == original {
                withAnimation(Motion.snappy) { input = WeightFormat.plain((weight * 10).rounded() / 10) }
            }
        }
    }
}
