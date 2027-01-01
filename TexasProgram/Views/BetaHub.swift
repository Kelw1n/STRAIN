import SwiftUI
import PhotosUI
import UserNotifications

enum BetaPage: String, Identifiable {
    case goal = "Моя цель", bodyMap = "Фото и замеры", league = "Лига", week = "Итоги недели"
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

struct BetaLink: View {
    let page: BetaPage
    let namespace: Namespace.ID
    @Binding var opened: Bool
    var iconOnly = false

    private var symbol: String {
        switch page {
        case .bodyMap: return "figure.arms.open"
        case .goal: return "scope"
        case .league: return "trophy.fill"
        case .week: return "chart.bar.fill"
        }
    }

    var body: some View {
        Button { opened = true } label: {
            if iconOnly {
                Image(systemName: symbol).foregroundStyle(Theme.accent)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            } else {
                HStack(spacing: 8) {
                    Image(systemName: symbol)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.accent)
                    Text(verbatim: page.rawValue)
                        .font(.strain(size: 14, weight: .semibold))
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.ink.opacity(0.32))
                }
                .padding(.horizontal, 13)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(Text(verbatim: page.rawValue))
        .zoomSource(page, in: namespace, cornerRadius: iconOnly ? 22 : 16)
    }
}

struct BetaDestination: View {
    let page: BetaPage
    @Bindable var profile: ProgramProfile
    @Environment(\.dismiss) private var dismiss
    @AppStorage private var saved: Data

    init(page: BetaPage, profile: ProgramProfile) {
        self.page = page
        self.profile = profile
        _saved = AppStorage(wrappedValue: Data(), "goal32-" + profile.profileID.uuidString)
    }

    var body: some View {
        NavigationStack {
            Group {
                switch page {
                case .goal: BetaGoalEditor(profile: profile, saved: $saved)
                case .bodyMap: BetaBody(profile: profile)
                case .league: BetaLeague(profile: profile)
                case .week: BetaReport(profile: profile)
                }
            }
            .navigationTitle(L(page.rawValue))
            .navigationBarTitleDisplayMode(.inline)
            .environment(\.locale, Locale(identifier: "ru_RU"))
            .toolbar {
                StrainToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left").frame(width: 44, height: 44).contentShape(Rectangle())
                    }.accessibilityLabel(L("Назад"))
                }
            }
        }.tint(Theme.accent)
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
        Text(verbatim: g.kind.rawValue).font(.strain(.title2, weight: .bold))
        ZStack {
            Circle().trim(from: 0, to: 0.76).stroke(Color.secondary.opacity(0.18), style: StrokeStyle(lineWidth: 17, lineCap: .round)).rotationEffect(.degrees(133))
            Circle().trim(from: 0, to: progress * 0.76)
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(133))
            VStack(spacing: 4) {
                Text(verbatim: BetaFormat.number(value)).font(.strain(size: 52, weight: .heavy)).minimumScaleFactor(0.5).lineLimit(1)
                Text(L("из \(BetaFormat.number(g.target)) \(g.kind.unit)")).foregroundStyle(.secondary)
                Text(L("\(Int(progress * 100))% пути")).font(.strain(.caption, weight: .bold)).foregroundStyle(Theme.accent)
            }.padding(.horizontal, 28)
        }.frame(maxWidth: 240).aspectRatio(1, contentMode: .fit)
        HStack {
            Text(verbatim: L("Старт") + "  " + BetaFormat.number(g.initial))
            Spacer()
            Text(verbatim: L("Цель") + "  " + BetaFormat.number(g.target))
        }.font(.strain(.caption, weight: .bold)).foregroundStyle(.secondary)
        HStack(spacing: 5) {
            ForEach(0..<8, id: \.self) { i in
                Capsule().fill(progress * 8 >= Double(i+1) ? Theme.accent : Color.secondary.opacity(0.22)).frame(height: 7)
            }
        }
        if progress >= 1 { Label(L("Цель достигнута"), systemImage: "medal.fill").foregroundStyle(Theme.accent) }
        else {
            HStack {
                Text(L("Следующий рубеж"))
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
                if let day = g.deadline { Text(verbatim: L("Соревнования · ") + BetaFormat.date(day)) }
                if progress < 1 {
                    if let eta = g.forecast(value, at: .now) {
                        Text(verbatim: L("При текущем темпе · ") + BetaFormat.date(eta))
                    } else { Text(L("Для прогноза нужна хотя бы неделя с прогрессом.")).font(.strain(.footnote)).foregroundStyle(.secondary) }
                }
                if g.kind != .meet {
                    HStack {
                        TextField(L("Новый результат"), text: $update).keyboardType(.decimalPad).betaField()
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
                        }.disabled(number(update) == nil).opacity(number(update) == nil ? 0.45 : 1).accessibilityLabel(L("Записать"))
                    }
                }
                Button(L("Выбрать другую цель")) { editing = true }.foregroundStyle(Theme.accent).frame(maxWidth: .infinity, minHeight: 46)
            } else {
                Text(L("К чему идём?")).font(.strain(.largeTitle, weight: .bold))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(BetaGoal.Kind.allCases, id: \.self) { option in
                        Button {
                            kind = option
                            from = ""
                            to = ""
                        } label: {
                            VStack(alignment: .leading, spacing: 12) {
                                Image(systemName: option == .bench ? "dumbbell.fill" : option == .mass ? "scalemass.fill" : option == .pull ? "figure.strengthtraining.traditional" : "flag.checkered")
                                Text(verbatim: option.rawValue).font(.strain(.subheadline, weight: .bold)).lineLimit(2).minimumScaleFactor(0.75)
                            }.frame(maxWidth: .infinity, minHeight: 78, alignment: .leading).padding(14)
                                .background(kind == option ? Theme.accent : Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 20))
                                .foregroundStyle(kind == option ? Color.black : Color.primary)
                        }
                    }
                }
                if kind == .meet {
                    DatePicker(L("Соревнования"), selection: $date, in: Date.now..., displayedComponents: .date)
                } else {
                    TextField(L("Сейчас, \(kind.unit)"), text: $from).keyboardType(.decimalPad).betaField()
                }
                TextField(kind == .meet ? L("Сколько тренировок до старта") : L("Цель, \(kind.unit)"), text: $to).keyboardType(.decimalPad).betaField()
                let initial = kind == .meet ? 0.0 : number(from) ?? -1
                let target = number(to) ?? 0
                Button {
                    store(BetaGoal(kind: kind, initial: initial, target: target, start: .now, deadline: kind == .meet ? Calendar.current.startOfDay(for: date) : nil))
                } label: { Text(L("Сохранить цель")).betaAction() }.disabled(initial < 0 || target <= 0 || target == initial || (kind != .mass && initial > target) || (kind == .mass && initial == 0) || ((kind == .pull || kind == .meet) && (target.rounded() != target || initial.rounded() != initial)))
                if editing { Button(L("Отмена")) { editing = false } }
                Text(L("Результаты обновляются по записям после начала цели. Для веса тела можно задать набор или снижение.")).font(.strain(.footnote))
            }
        }
    }
}
