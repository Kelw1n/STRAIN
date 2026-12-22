import SwiftUI
import PhotosUI
import UserNotifications

private enum BetaPage: String, Identifiable {
    case goal = "Моя цель", bodyMap = "Моё тело", league = "Лига", week = "Итоги недели", intro = "STRAIN 3.2"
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
                        Text("STRAIN   /   3.2   BETA 2").font(.caption2.bold()).tracking(1).foregroundStyle(.white.opacity(0.8))
                        if let goal {
                            Text(verbatim: goal.kind.rawValue).font(.headline)
                            Text("\(BetaFormat.number(value)) / \(BetaFormat.number(goal.target)) \(goal.kind.unit)").font(.subheadline.monospacedDigit())
                        } else { Text("Выбрать цель").font(.title3.bold()) }
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                }.foregroundStyle(.white)
            }
            HStack(spacing: 9) {
                shortcut(.bodyMap, "figure.arms.open", "Тело")
                shortcut(.league, "trophy", "Лига")
                shortcut(.week, "chart.bar", "Неделя")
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
                .navigationTitle(Text(verbatim: item.rawValue))
                .navigationBarTitleDisplayMode(.inline)
                .environment(\.locale, Locale(identifier: "ru_RU"))
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button { seen = true; page = nil } label: { Image(systemName: "xmark").accessibilityLabel("Закрыть") } } }
            }.tint(Theme.accent)
        }
    }
    private func shortcut(_ item: BetaPage, _ icon: String, _ text: String) -> some View {
        Button { page = item } label: {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.headline)
                Text(text).font(.caption)
            }.foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 58).betaGlass()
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
    private func trend(_ g: BetaGoal, _ current: Double) -> [Double] {
        var series = g.updates ?? [:]
        if let date = g.manualDate, let value = g.manual { series[date] = value }
        if g.kind == .mass {
            for entry in profile.bodyWeightSeries where entry.date >= g.start { series[entry.date] = entry.weight }
        } else if g.kind == .bench {
            for record in profile.completionLog where record.date >= g.start {
                if let value = record.actualBench { series[record.date] = value }
            }
        } else if g.kind == .meet {
            let days = profile.completionLog.filter { $0.date >= g.start && $0.date <= (g.deadline ?? .distantFuture) }.sorted { $0.date < $1.date }
            for (i,day) in days.enumerated() { series[day.date] = Double(i+1) }
        }
        var values = [g.initial] + series.sorted { $0.key < $1.key }.map(\.value)
        if values.last != current { values.append(current) }
        return values
    }
    @ViewBuilder private func hero(_ g: BetaGoal, _ value: Double, _ progress: Double) -> some View {
    VStack(spacing: 20) {
        Text(verbatim: g.kind.rawValue).font(.title2.bold())
        ZStack {
            Circle().trim(from: 0, to: 0.76).stroke(Color.secondary.opacity(0.18), style: StrokeStyle(lineWidth: 17, lineCap: .round)).rotationEffect(.degrees(133))
            Circle().trim(from: 0, to: progress * 0.76)
                .stroke(Theme.accentGradient, style: StrokeStyle(lineWidth: 17, lineCap: .round))
                .rotationEffect(.degrees(133)).shadow(color: Theme.accent.opacity(0.3), radius: 8)
            VStack(spacing: 4) {
                Text(verbatim: BetaFormat.number(value)).font(.system(size: 52, weight: .heavy, design: .rounded)).minimumScaleFactor(0.5).lineLimit(1)
                Text(verbatim: "из \(BetaFormat.number(g.target)) \(g.kind.unit)").foregroundStyle(.secondary)
                Text("\(Int(progress * 100))% пути").font(.caption.bold()).foregroundStyle(Theme.accent)
            }.padding(.horizontal, 28)
        }.frame(maxWidth: 240).aspectRatio(1, contentMode: .fit)
        HStack {
            Text(verbatim: "Старт  " + BetaFormat.number(g.initial))
            Spacer()
            Text(verbatim: "Цель  " + BetaFormat.number(g.target))
        }.font(.caption.bold()).foregroundStyle(.secondary)
        HStack(spacing: 5) {
            ForEach(0..<8, id: \.self) { i in
                Capsule().fill(progress * 8 >= Double(i+1) ? Theme.accent : Color.secondary.opacity(0.22)).frame(height: 7)
            }
        }
        if progress >= 1 { Label("Цель достигнута", systemImage: "medal.fill").foregroundStyle(Theme.accent) }
        else {
            HStack {
                Text("Следующий рубеж")
                Spacer()
                Text(verbatim: "\(BetaFormat.number(g.milestone(value))) \(g.kind.unit)").bold().foregroundStyle(Theme.accent)
            }
        }
    }.betaPanel()
    }
    private func store(_ g: BetaGoal) {
        if let data = try? JSONEncoder().encode(g) { saved = data; editing = false; update = "" }
    }
    var body: some View {
        BetaCanvas {
            if let g = try? JSONDecoder().decode(BetaGoal.self, from: saved), !editing {
                let value = g.current(profile)
                let progress = g.progress(value)
                hero(g, value, progress)
                BetaTrend(values: trend(g, value), unit: g.kind.unit)
                if let day = g.deadline { Text(verbatim: "Соревнования · " + BetaFormat.date(day)) }
                if progress < 1 {
                    if let eta = g.forecast(value, at: .now) {
                        Text(verbatim: "При текущем темпе · " + BetaFormat.date(eta))
                    } else { Text("Для прогноза нужна хотя бы неделя с прогрессом.").font(.footnote).foregroundStyle(.secondary) }
                }
                if g.kind != .meet {
                    HStack {
                        TextField("Новый результат", text: $update).keyboardType(.decimalPad).betaField()
                        Button {
                            guard let n = number(update) else { return }
                            var next = g
                            var history = g.updates ?? [:]
                            if let date = g.manualDate, let old = g.manual { history[date] = old }
                            let now = Date.now
                            history[now] = n
                            next.updates = history
                            next.manual = n
                            next.manualDate = now
                            store(next)
                        } label: {
                            Image(systemName: "checkmark").bold().frame(width: 50, height: 50).background(Theme.accent, in: Circle()).foregroundStyle(.black)
                        }.disabled(number(update) == nil).opacity(number(update) == nil ? 0.45 : 1).accessibilityLabel("Записать")
                    }
                }
                Button("Выбрать другую цель") { editing = true }.foregroundStyle(Theme.accent).frame(maxWidth: .infinity, minHeight: 46)
            } else {
                Text("К чему идём?").font(.largeTitle.bold())
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(BetaGoal.Kind.allCases, id: \.self) { option in
                        Button {
                            kind = option
                            from = ""
                            to = ""
                        } label: {
                            VStack(alignment: .leading, spacing: 12) {
                                Image(systemName: option == .bench ? "dumbbell.fill" : option == .mass ? "scalemass.fill" : option == .pull ? "figure.strengthtraining.traditional" : "flag.checkered")
                                Text(verbatim: option.rawValue).font(.subheadline.bold()).lineLimit(2).minimumScaleFactor(0.75)
                            }.frame(maxWidth: .infinity, minHeight: 78, alignment: .leading).padding(14)
                                .background(kind == option ? Theme.accent : Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 20))
                                .foregroundStyle(kind == option ? Color.black : Color.primary)
                        }
                    }
                }
                if kind == .meet {
                    DatePicker("Соревнования", selection: $date, in: Date.now..., displayedComponents: .date)
                } else {
                    TextField("Сейчас, \(kind.unit)", text: $from).keyboardType(.decimalPad).betaField()
                }
                TextField(kind == .meet ? "Сколько тренировок до старта" : "Цель, \(kind.unit)", text: $to).keyboardType(.decimalPad).betaField()
                let initial = kind == .meet ? 0.0 : number(from) ?? -1
                let target = number(to) ?? 0
                Button {
                    store(BetaGoal(kind: kind, initial: initial, target: target, start: .now, deadline: kind == .meet ? Calendar.current.startOfDay(for: date) : nil))
                } label: { Text("Сохранить цель").betaAction() }.disabled(initial < 0 || target <= 0 || target == initial || (kind != .mass && initial > target) || (kind == .mass && initial == 0) || ((kind == .pull || kind == .meet) && (target.rounded() != target || initial.rounded() != initial)))
                if editing { Button("Отмена") { editing = false } }
                Text("Результаты обновляются по записям после начала цели. Для веса тела можно задать набор или снижение.").font(.footnote)
            }
        }
    }
}
