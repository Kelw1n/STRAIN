import SwiftUI
import PhotosUI
import UserNotifications

private enum BetaPage: String, Identifiable {
    case goal = "Моя цель", bodyMap = "Моё тело", league = "Лига", week = "Итоги недели", look = "Оформление", intro = "STRAIN 3.2"
    var id: String { rawValue }
}

extension BetaGoal {
    @MainActor func current(_ profile: ProgramProfile) -> Double {
        let since = manualDate ?? start
        let baseline = manual ?? initial
        let completed = profile.completionLog.filter { $0.date >= since }
        switch kind {
        case .bench: return max(baseline, completed.compactMap(\.actualBench).max() ?? 0)
        case .mass: return profile.bodyWeightSeries.last(where: { $0.date >= since })?.weight ?? baseline
        case .meet: return Double(completed.filter { $0.date <= (deadline ?? .distantFuture) }.count)
        case .pull:
            let sets = TrainingRecap.setsByDay(profile.setLog)
            let names = PersonalRecords.names(for: profile)
            var best = baseline
            for day in completed {
                for (name, rows) in sets[day.key] ?? [:] where (names[name] ?? name).lowercased().contains("подтяг") {
                    best = max(best, Double(rows.map(\.reps).max() ?? 0))
                }
            }
            return best
        }
    }
}

struct BetaHub: View {
    @Bindable var profile: ProgramProfile
    @State private var page: BetaPage?
    @AppStorage("betaIntro32") private var seen = false
    @AppStorage("betaAccent") private var accent = 0
    @AppStorage private var saved: Data
    init(profile: ProgramProfile) {
        self.profile = profile
        _saved = AppStorage(wrappedValue: Data(), "goal32-" + profile.profileID.uuidString)
    }
    private var goal: BetaGoal? { try? JSONDecoder().decode(BetaGoal.self, from: saved) }
    var body: some View {
        VStack(spacing: 14) {
            Button { page = .goal } label: {
                HStack(spacing: 14) {
                    let value = goal?.current(profile) ?? 0
                    let fraction = goal?.progress(value) ?? 0
                    ZStack {
                        Circle().stroke(.white.opacity(0.13), lineWidth: 5)
                        Circle().trim(from: 0, to: fraction).stroke(Theme.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                        if goal == nil { Image(systemName: "scope").font(.title2) }
                        else { Text("\(Int(fraction*100))%").font(.caption.bold()) }
                    }.frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("STRAIN   /   3.2   BETA").font(.caption2.bold()).tracking(1).foregroundStyle(.white.opacity(0.8))
                        if let goal {
                            Text(goal.kind.rawValue).font(.headline)
                            Text("\(WeightFormat.plain(value)) / \(WeightFormat.plain(goal.target)) \(goal.kind.unit)").font(.subheadline.monospacedDigit())
                        } else { Text("Выбрать цель").font(.title3.bold()) }
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                }.foregroundStyle(.white)
            }
            HStack(spacing: 0) {
                shortcut(.bodyMap, "figure.arms.open", "Тело")
                shortcut(.league, "trophy", "Лига")
                shortcut(.week, "chart.bar", "Неделя")
                shortcut(.look, "paintpalette", "Стиль")
            }
        }
        .padding(16)
        .background(LinearGradient(colors: [Color(white: 0.085), Theme.accent.opacity(0.32)], startPoint: .leading, endPoint: .bottomTrailing).background(Color.black)).clipShape(RoundedRectangle(cornerRadius: 23))
        .buttonStyle(.plain)
        .onAppear { if !seen { page = .intro } }
        .sheet(item: $page) { item in
            NavigationStack {
                Group {
                    switch item {
                    case .goal: BetaGoalEditor(profile: profile, saved: $saved)
                    case .bodyMap: BetaBody(profile: profile)
                    case .league: BetaLeague(profile: profile)
                    case .week: BetaReport(profile: profile)
                    case .look: BetaAppearance(accent: $accent)
                    case .intro:
                        VStack(alignment: .leading, spacing: 24) {
                            Text("Твой следующий рубеж").font(.largeTitle.bold())
                            Label("Выбери цель и следи за прогрессом на главной.", systemImage: "scope")
                            Label("Сравни фотографии и замеры в разделе «Тело».", systemImage: "figure.arms.open")
                            Label("Начни тренировку и нажми STRAIN LIVE для управления голосом.", systemImage: "waveform")
                            Label("Делись итогами недели и соревнуйся с друзьями в лиге.", systemImage: "trophy.fill")
                            Button("Начать") { seen = true; page = nil }.buttonStyle(.borderedProminent)
                        }.padding(24).interactiveDismissDisabled()
                    }
                }
                .navigationTitle(item.rawValue)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { seen = true; page = nil } } }
            }.tint(Theme.accent)
        }
    }
    private func shortcut(_ item: BetaPage, _ icon: String, _ text: String) -> some View {
        Button { page = item } label: {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.headline)
                Text(text).font(.caption)
            }.foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 46)
        }
    }
}

private struct BetaGoalEditor: View {
    @Bindable var profile: ProgramProfile
    @Binding var saved: Data
    @State private var kind = BetaGoal.Kind.bench
    @State private var from = ""
    @State private var to = ""
    @State private var update = ""
    @State private var date = Date.now.addingTimeInterval(90 * 86400)
    @State private var editing = false
    private func number(_ string: String) -> Double? {
        guard let n = Double(string.replacingOccurrences(of: ",", with: ".")), (0...1000).contains(n) else { return nil }
        return n
    }
    private func store(_ g: BetaGoal) {
        if let data = try? JSONEncoder().encode(g) { saved = data; editing = false; update = "" }
    }
    var body: some View {
        Form {
            if let g = try? JSONDecoder().decode(BetaGoal.self, from: saved), !editing {
                let value = g.current(profile)
                Section(g.kind.rawValue) {
                    Text("\(WeightFormat.plain(value)) из \(WeightFormat.plain(g.target)) \(g.kind.unit)").font(.title.bold())
                    ProgressView(value: g.progress(value))
                    if g.progress(value) >= 1 { Label("Цель достигнута", systemImage: "medal.fill") }
                    else {
                        Text("Следующий рубеж — \(WeightFormat.plain(g.milestone(value))) \(g.kind.unit)")
                        if let eta = g.forecast(value, at: .now) {
                            Text("При текущем темпе — " + eta.formatted(date: .abbreviated, time: .omitted))
                        } else { Text("Прогноз появится после недели с прогрессом.").foregroundStyle(.secondary) }
                    }
                    if let day = g.deadline { Text("Старт — " + day.formatted(date: .abbreviated, time: .omitted)) }
                }
                if g.kind != .meet {
                    Section("Уточнить результат") {
                        TextField("Текущее значение", text: $update).keyboardType(.decimalPad)
                        Button("Записать") {
                            guard let n = number(update) else { return }
                            var next = g
                            next.manual = n
                            next.manualDate = .now
                            store(next)
                        }.disabled(number(update) == nil)
                    }
                }
                Button("Выбрать другую цель") { editing = true }
            } else {
                Picker("Цель", selection: $kind) {
                    ForEach(BetaGoal.Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.onChange(of: kind) { _, _ in from = ""; to = "" }
                if kind == .meet {
                    DatePicker("Соревнования", selection: $date, in: Date.now..., displayedComponents: .date)
                } else {
                    TextField("Сейчас, \(kind.unit)", text: $from).keyboardType(.decimalPad)
                }
                TextField(kind == .meet ? "Сколько тренировок до старта" : "Цель, \(kind.unit)", text: $to).keyboardType(.decimalPad)
                let initial = kind == .meet ? 0.0 : number(from) ?? -1
                let target = number(to) ?? 0
                Button("Сохранить цель") {
                    store(BetaGoal(kind: kind, initial: initial, target: target, start: .now, deadline: kind == .meet ? Calendar.current.startOfDay(for: date) : nil))
                }.disabled(initial < 0 || target <= 0 || target == initial || (kind != .mass && initial > target) || (kind == .mass && initial == 0) || ((kind == .pull || kind == .meet) && (target.rounded() != target || initial.rounded() != initial)))
                if editing { Button("Отмена") { editing = false } }
                Text("Результаты обновляются по записям после начала цели. Для веса тела можно задать набор или снижение.").font(.footnote)
            }
        }
    }
}

private struct BetaAppearance: View {
    @Binding var accent: Int
    @State private var error = ""
    var body: some View {
        Form {
            Picker("Цвет акцента", selection: $accent) {
                Text("Огонь").tag(0)
                Text("Индиго").tag(1)
                Text("Лагуна").tag(2)
            }.pickerStyle(.inline)
            Section("Иконка приложения") {
                ForEach(["Огонь", "Индиго", "Лагуна"], id: \.self) { name in
                    Button(name) {
                        let icon = name == "Огонь" ? nil : name == "Индиго" ? "BetaIndigo" : "BetaMint"
                        UIApplication.shared.setAlternateIconName(icon) { problem in
                            DispatchQueue.main.async { error = problem?.localizedDescription ?? "" }
                        }
                    }
                }
                if !error.isEmpty { Text(error) }
            }
            Text("Если цвет изменился не везде, открой экран заново.")
        }
    }
}
