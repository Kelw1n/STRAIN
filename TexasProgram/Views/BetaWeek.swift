import SwiftUI
import UserNotifications

struct BetaLeague: View {
    @Bindable var profile: ProgramProfile
    @State private var input = ""
    @State private var error = ""
    @AppStorage private var friendsData: Data
    @AppStorage private var awardsData: Data
    @AppStorage private var nickname: String
    init(profile: ProgramProfile) {
        self.profile = profile
        let suffix = profile.profileID.uuidString
        _friendsData = AppStorage(wrappedValue: Data(), "betaFriends-" + suffix)
        _awardsData = AppStorage(wrappedValue: Data(), "betaAwards-" + suffix)
        _nickname = AppStorage(wrappedValue: profile.name, "betaNick-" + suffix)
    }
    private let colors: [Color] = [.brown, .gray, .yellow, .cyan, .indigo, .orange]
    private var calendar: Calendar { WorkoutScheduler.trainingCalendar() }
    private var season: DateInterval { BetaSeason.interval(.now, calendar: calendar) }
    private var key: String { StepsAnalytics.dayKey(for: season.start) }
    private var awards: [String:Int] { (try? JSONDecoder().decode([String:Int].self, from: awardsData)) ?? [:] }
    private var opponents: [BetaFriend] {
        let list = (try? JSONDecoder().decode([BetaFriend].self, from: friendsData)) ?? []
        return list.filter { $0.season == key }
    }
    private var score: Int {
        let logs = profile.completionLog.filter { $0.date >= season.start && $0.date <= .now }.sorted { $0.date < $1.date }
        let days = Set(logs.map { calendar.dateComponents([.day], from: season.start, to: $0.date).day ?? 0 })
        let met = logs.contains { record in
            let goal = profile.weekGoal(now: record.date)
            return goal.done >= goal.target
        }
        let improved = [logs.compactMap(\.actualBench),logs.compactMap(\.actualSquat),logs.compactMap(\.actualDeadlift)].contains { values in
            guard let first = values.first else { return false }
            return values.contains { $0 > first }
        }
        return BetaSeason.points(days: days, improved: improved, metGoal: met)
    }
    var body: some View {
        let points = score
        let tier = BetaSeason.tier(points)
        let me = BetaFriend(name: nickname.isEmpty ? profile.name : nickname, score: points, season: key)
        let ranking = ([BetaFriend(name: "Вы", score: points, season: key)] + opponents).sorted { $0.score > $1.score }
        List {
            Section {
                HStack {
                    Text(String(me.name.prefix(1)).uppercased()).font(.title.bold())
                        .frame(width: 60, height: 60)
                        .background(colors[tier].opacity(0.15), in: Circle())
                        .overlay(Circle().stroke(colors[tier].gradient, lineWidth: 4))
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "trophy.fill").foregroundStyle(colors[tier]).background(.background, in: Circle())
                        }
                    VStack(alignment: .leading) {
                        Text(BetaSeason.names[tier]).font(.title.bold())
                        Text("\(points) очков · 30 дней")
                        Text("До " + season.end.formatted(date: .abbreviated, time: .omitted)).font(.caption)
                    }
                }
                if tier < 5 {
                    ProgressView(value: Double(points % 25), total: 25)
                    Text("До \(BetaSeason.names[tier + 1]) осталось \((tier+1)*25-points) очк.")
                }
                Text("10 очков за день с тренировкой, до трёх дней за каждые 7 дней сезона. По 10 бонусных очков за выполнение цели недели и рост рабочего веса в базовом упражнении один раз за сезон.").font(.footnote)
            }
            Section("Таблица друзей") {
                ForEach(ranking.indices, id: \.self) { i in
                    HStack {
                        Text("\(i+1). \(ranking[i].name)")
                        Spacer()
                        Text("\(ranking[i].score)").bold()
                    }
                }
                TextField("Имя в лиге", text: $nickname)
                    .onChange(of: nickname) { _, value in nickname = String(value.prefix(40)) }
                ShareLink(item: me.code) { Label("Поделиться результатом", systemImage: "square.and.arrow.up") }
                TextField("Вставь код друга", text: $input).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Обновить таблицу") {
                    guard let friend = BetaFriend(code: input, season: key), friend.name != "Вы", friend.name != me.name else {
                        error = "Нужен код текущего сезона."
                        return
                    }
                    friendsData = (try? JSONEncoder().encode(opponents.filter { $0.name != friend.name } + [friend])) ?? friendsData
                    input = ""
                    error = ""
                }
                if !error.isEmpty { Text(error) }
                Text("Результаты обновляются вручную по имени, без проверки сервером.").font(.footnote)
            }
            Section("Коллекция наград") {
                ForEach(awards.keys.sorted().reversed(), id: \.self) { seasonKey in
                    let level = awards[seasonKey] ?? 0
                    Label(seasonKey + " · " + BetaSeason.names[level], systemImage: "medal.fill").foregroundStyle(colors[level])
                }
            }
        }
        .onAppear {
            guard points > 0 else { return }
            var saved = awards
            let id = key
            saved[id] = max(tier, saved[id] ?? 0)
            awardsData = (try? JSONEncoder().encode(saved)) ?? awardsData
        }
    }
}

struct BetaReport: View {
    @Bindable var profile: ProgramProfile
    @State private var previous = false
    @AppStorage("betaDigest") private var notify = false
    @State private var issue = ""
    private var calendar: Calendar { WorkoutScheduler.trainingCalendar() }

    private func lines() -> [String] {
        let cal = calendar
        let now = Date.now
        let day = cal.date(byAdding: .weekOfYear, value: previous ? -1 : 0, to: now) ?? now
        guard let week = cal.dateInterval(of: .weekOfYear, for: day) else { return [] }
        let end = min(now, week.end.addingTimeInterval(-1))
        let logs = profile.completionLog.filter { $0.date >= week.start && $0.date <= end }
        let minutes = logs.reduce(0) { $0 + ($1.durationSeconds ?? 0) } / 60
        var rows = ["STRAIN · \(RuDate.dayMonth(week.start)) — \(RuDate.dayMonth(end))",
                    "Тренировок — \(logs.count) · \(minutes) мин"]
        let last = cal.date(byAdding: .day, value: -7, to: week.start) ?? week.start
        let earlier = profile.completionLog.filter { $0.date >= last && $0.date < week.start }
        let lifts: [(String, KeyPath<CompletionRecord, Double?>)] = [("Жим", \.actualBench), ("Присед", \.actualSquat), ("Тяга", \.actualDeadlift)]
        for (name, field) in lifts {
            if let value = logs.compactMap({ $0[keyPath: field] }).max() {
                let old = earlier.compactMap { $0[keyPath: field] }.max()
                let prefix = old.map { WeightFormat.plain($0) + " → " } ?? ""
                rows.append(name + " · " + prefix + WeightFormat.plain(value) + " кг")
            }
        }
        let records = PersonalRecords.records(for: profile).filter {
            let date = Date(timeIntervalSince1970: $0.date / 1000)
            return date >= week.start && date <= end
        }
        for r in records.prefix(4) { rows.append("🏆 \(r.name) · \(r.setText)") }
        let weights = profile.bodyWeightSeries.filter { $0.date >= week.start && $0.date <= end }
        if let first = weights.first, let final = weights.last {
            rows.append("Вес · \(WeightFormat.plain(first.weight)) → \(WeightFormat.plain(final.weight)) кг")
        }
        let nutrition = NutritionStore.shared
        if nutrition.profileID == profile.profileID {
            let entries = nutrition.data.entries.filter { $0.date >= week.start && $0.date <= end }
            let days = Set(entries.map { cal.startOfDay(for: $0.date) }).count
            if days > 0 {
                let totals = LimarMethod.total(entries)
                rows.append("Среднее за дни с записями · \(Int(totals.kcal / Double(days))) ккал, белок \(Int(totals.protein / Double(days))) г")
            }
        }
        let sets = TrainingRecap.setsByDay(profile.setLog)
        let names = PersonalRecords.names(for: profile)
        var groups: [String:Int] = [:]
        for log in logs {
            for (id, entries) in sets[log.key] ?? [:] {
                for region in MuscleRecoveryEngine.regions(for: names[id] ?? id, custom: profile.customExercises).primary {
                    groups[region.title, default: 0] += entries.count
                }
            }
        }
        for item in groups.sorted(by: { $0.value > $1.value }).prefix(3) { rows.append("\(item.key) · \(item.value) подх.") }
        let goal = profile.weekGoal(now: end)
        rows.append(goal.done >= goal.target ? "Цель недели выполнена. Сохрани этот ритм и оставь время на восстановление." : "На следующую неделю запланируй \(goal.target) тренировочных дн. Добавь их в календарь заранее.")
        return rows
    }
    var body: some View {
        let summary = lines()
        List {
            Picker("Период", selection: $previous) {
                Text("Эта неделя").tag(false)
                Text("Прошлая").tag(true)
            }.pickerStyle(.segmented)
            Section {
                ForEach(summary.indices, id: \.self) { index in
                    Text(summary[index]).font(index < 2 ? .headline : .body)
                }
                ShareLink(item: summary.joined(separator: "\n")) { Label("Поделиться", systemImage: "square.and.arrow.up") }
            }
            Toggle("Напомнить в воскресенье в 20:00", isOn: $notify)
                .onChange(of: notify) { _, enabled in Task { await schedule(enabled) } }
            if !issue.isEmpty { Text(issue) }
        }
    }
    private func schedule(_ enabled: Bool) async {
        let center = UNUserNotificationCenter.current()
        let id = "strain.beta.week"
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard enabled else { return }
        do {
            guard try await center.requestAuthorization(options: [.alert, .sound]) else { throw CocoaError(.userCancelled) }
            guard notify else { return }
            let content = UNMutableNotificationContent()
            content.title = "Итоги недели"
            content.body = "Открой «Неделя» на главной STRAIN и посмотри, что изменилось."
            var parts = DateComponents()
            parts.weekday = 1
            parts.hour = 20
            parts.minute = 0
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: true)
            try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            issue = ""
        } catch { notify = false; issue = "Проверь разрешение на уведомления." }
    }
}
