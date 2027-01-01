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
        BetaCanvas {
            crest(points, tier)
            podium(ranking)
            sharing(me)
            collection
        }
        .onAppear {
            var saved = awards
            let last = saved[key] ?? 0
            if points > 0 { saved[key] = max(tier, last) }
            awardsData = (try? JSONEncoder().encode(saved)) ?? awardsData
            if tier > last && !reduce {
                withAnimation(.spring(duration: 0.75, bounce: 0.38)) { promoted = true }
            }
        }
    }

    @State private var promoted = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    private let names = ["Бронза","Серебро","Золото","Алмаз","Элита","Легенда"]
    private func badge(_ index: Int, size: CGFloat) -> some View {
        let color = colors[index]
        let symbols = ["bolt.fill","flame.fill","star.fill","diamond.fill","crown.fill","trophy.fill"]
        return ZStack {
            Circle().fill(color.opacity(0.25)).blur(radius: size * 0.16)
            Image(systemName: "shield.fill").resizable().scaledToFit()
                .foregroundStyle(LinearGradient(colors: [.white, color, .black, color], startPoint: .topLeading, endPoint: .bottomTrailing))
            Image(systemName: "shield.fill").resizable().scaledToFit()
                .foregroundStyle(LinearGradient(colors: [color, .black], startPoint: .top, endPoint: .bottom)).padding(size * 0.065)
            Image(systemName: symbols[index]).font(.system(size: size * 0.38, weight: .black))
                .foregroundStyle(LinearGradient(colors: [.white, color], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.5), radius: 2, y: 3)
        }.frame(width: size, height: size)
    }
    private func crest(_ points: Int, _ tier: Int) -> some View {
        VStack(spacing: 12) {
            Text(verbatim: L("СЕЗОН   /   ") + BetaFormat.date(season.start) + " — " + BetaFormat.date(season.end.addingTimeInterval(-1)))
                .font(.strain(.caption, weight: .bold)).tracking(1).foregroundStyle(.secondary)
            badge(tier, size: 108).scaleEffect(promoted ? 1.1 : 1)
                .rotation3DEffect(.degrees(promoted ? 360 : 0), axis: (x: 0, y: 1, z: 0))
            Text(verbatim: names[tier]).font(.strain(.largeTitle, weight: .bold))
            Text(L("\(points) очков")).monospacedDigit().foregroundStyle(.secondary)
            HStack(spacing: 5) {
                ForEach(0..<5, id: \.self) { i in
                    Capsule().fill(points >= (i+1)*25 ? colors[tier] : Color.secondary.opacity(0.22))
                        .overlay(alignment: .leading) {
                            if i == tier {
                                GeometryReader { geo in
                                    Capsule().fill(colors[tier]).frame(width: geo.size.width * CGFloat(points % 25) / 25)
                                }
                            }
                        }.frame(height: 8)
                }
            }
            if tier < 5 {
                Text(L("До уровня «\(names[tier+1])» ещё \((tier+1)*25-points) очк.")).font(.strain(.subheadline, weight: .bold))
            } else { Text(L("Высшая лига")).bold() }
            DisclosureGroup("Как заработать очки") {
                Text(L("10 очков за день с тренировкой, до трёх дней за каждые 7 дней сезона. По 10 бонусных очков за выполнение цели недели и рост рабочего веса в базовом упражнении один раз за сезон.")).padding(.top, 8)
            }.font(.strain(.footnote)).foregroundStyle(.secondary)
        }.betaPanel(colors[tier])
    }
    private func podium(_ ranking: [BetaFriend]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L("Пьедестал")).font(.strain(.title2, weight: .bold))
            HStack(alignment: .bottom, spacing: 8) {
                ForEach([1,0,2], id: \.self) { i in
                    let row = ranking.indices.contains(i) ? ranking[i] : nil
                    let color = row == nil ? Color.secondary : colors[2-i]
                    VStack(spacing: 8) {
                        Image(systemName: row == nil ? "person.badge.plus" : "person.fill")
                            .font(.title3).foregroundStyle(color).frame(width: 42, height: 42)
                            .background(color.opacity(0.14), in: Circle()).overlay(Circle().stroke(color, lineWidth: 2))
                        Text(verbatim: row?.name ?? L("Свободно")).lineLimit(1).minimumScaleFactor(0.65).font(.strain(.subheadline, weight: .bold))
                        Text(verbatim: row.map { L("\($0.score) очк.") } ?? "—").font(.strain(.caption)).foregroundStyle(.secondary)
                        Text("\(i+1)").font(.strain(.title, weight: .bold)).foregroundStyle(color)
                            .frame(maxWidth: .infinity).frame(height: CGFloat(80-i*18))
                            .background(LinearGradient(colors: [color.opacity(0.32), color.opacity(0.05)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 14))
                    }.frame(maxWidth: .infinity)
                }
            }
            ForEach(ranking.indices.dropFirst(3), id: \.self) { i in
                HStack {
                    Text(verbatim: "\(i+1).  \(ranking[i].name)")
                    Spacer()
                    Text("\(ranking[i].score)").bold()
                }
            }
        }.betaPanel(.secondary)
    }
    private func sharing(_ me: BetaFriend) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("С друзьями")).font(.strain(.title2, weight: .bold))
            TextField(L("Имя в лиге"), text: $nickname).betaField()
                .onChange(of: nickname) { _, value in nickname = String(value.prefix(40)) }
            ShareLink(item: me.code) { Label(L("Поделиться результатом"), systemImage: "square.and.arrow.up").betaAction() }
            DisclosureGroup("Добавить результат друга") {
                TextField(L("Вставь код друга"), text: $input).textInputAutocapitalization(.never).autocorrectionDisabled().betaField().padding(.vertical, 10)
                Button {
                    guard let friend = BetaFriend(code: input, season: key), friend.name != "Вы", friend.name != me.name else {
                        error = "Нужен код друга из текущего сезона."
                        return
                    }
                    friendsData = (try? JSONEncoder().encode(opponents.filter { $0.name != friend.name } + [friend])) ?? friendsData
                    input = ""
                    error = ""
                } label: { Text(L("Обновить таблицу")).betaAction() }
                if !error.isEmpty { Text(verbatim: error) }
                Text(L("Результаты обновляются по имени без проверки сервером.")).font(.strain(.caption))
            }.padding(.vertical, 6)
        }.betaPanel()
    }
    private var collection: some View {
        let unlocked = awards.values.max() ?? -1
        return VStack(alignment: .leading, spacing: 14) {
            Text(L("Мои награды")).font(.strain(.title2, weight: .bold))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 18) {
                ForEach(names.indices, id: \.self) { index in
                    VStack {
                        badge(index, size: 62).saturation(index <= unlocked ? 1 : 0).opacity(index <= unlocked ? 1 : 0.35)
                            .overlay { if index > unlocked { Image(systemName: "lock.fill") } }
                        Text(verbatim: names[index]).font(.strain(.caption, weight: .bold))
                    }
                }
            }
            ForEach(awards.keys.sorted().reversed(), id: \.self) { k in
                let tierIndex = min(names.count - 1, max(0, awards[k] ?? 0))
                Text(verbatim: k + " · " + names[tierIndex]).font(.strain(.caption)).foregroundStyle(.secondary)
            }
        }.betaPanel(.secondary)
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
        var rows = ["STRAIN · \(BetaFormat.date(week.start)) — \(BetaFormat.date(end))",
                    "Тренировок — \(logs.count) · \(minutes) мин"]
        let last = cal.date(byAdding: .day, value: -7, to: week.start) ?? week.start
        let earlier = profile.completionLog.filter { $0.date >= last && $0.date < week.start }
        let lifts: [(String, KeyPath<CompletionRecord, Double?>)] = [("Жим", \.actualBench), ("Присед", \.actualSquat), ("Тяга", \.actualDeadlift)]
        for (name, field) in lifts {
            if let value = logs.compactMap({ $0[keyPath: field] }).max() {
                let old = earlier.compactMap { $0[keyPath: field] }.max()
                let prefix = old.map { BetaFormat.number($0) + " → " } ?? ""
                rows.append(name + " · " + prefix + BetaFormat.number(value) + " кг")
            }
        }
        let records = PersonalRecords.records(for: profile).filter {
            let date = Date(timeIntervalSince1970: $0.date / 1000)
            return date >= week.start && date <= end
        }
        for r in records.prefix(4) { rows.append("🏆 \(r.name) · \(r.setText)") }
        let weights = profile.bodyWeightSeries.filter { $0.date >= week.start && $0.date <= end }
        if let first = weights.first, let final = weights.last {
            rows.append("Вес · \(BetaFormat.number(first.weight)) → \(BetaFormat.number(final.weight)) кг")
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
        if goal.done >= goal.target {
            rows.append("Цель недели выполнена. Сохрани этот ритм и оставь время на восстановление.")
        } else if previous {
            rows.append("Активных дней за неделю — \(goal.done) из \(goal.target).")
        } else {
            rows.append("До цели недели осталось тренировочных дней — \(goal.target - goal.done).")
        }
        return rows
    }

    private func days(_ offset: Int) -> [Int] {
        let cal = calendar
        let date = cal.date(byAdding: .day, value: -7 * offset, to: .now) ?? .now
        guard let start = cal.dateInterval(of: .weekOfYear, for: date)?.start else { return Array(repeating: 0, count: 7) }
        var counts = Array(repeating: 0, count: 7)
        for log in profile.completionLog where log.date >= start && log.date <= Date.now {
            let index = cal.dateComponents([.day], from: start, to: cal.startOfDay(for: log.date)).day ?? -1
            if counts.indices.contains(index) { counts[index] += 1 }
        }
        return counts
    }
    private var card: BetaWeekPoster {
        let active = days(previous ? 1 : 0)
        let prior = days(previous ? 2 : 1)
        return BetaWeekPoster(rows: lines(), active: active, prior: prior)
    }
    @State private var shareURL: URL?
    private func export(_ poster: BetaWeekPoster) {
        let renderer = ImageRenderer(content: poster.frame(width: 380).padding(18).background(Color.black).environment(\.colorScheme, .dark).environment(\.locale, Locale(identifier: "ru_RU")))
        renderer.scale = 3
        do {
            guard let data = renderer.uiImage?.pngData() else { throw CocoaError(.fileWriteUnknown) }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("STRAIN-\(UUID().uuidString).png")
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            shareURL = url
        } catch { issue = "Не удалось подготовить карточку." }
    }
    var body: some View {
        let poster = card
        BetaCanvas {
            Picker(L("Период"), selection: $previous) {
                Text(L("Эта неделя")).tag(false)
                Text(L("Прошлая")).tag(true)
            }.pickerStyle(.segmented)
            poster
            Button { export(poster) } label: { Label(L("Поделиться карточкой"), systemImage: "square.and.arrow.up").betaAction() }
            ShareLink(item: poster.rows.joined(separator: "\n")) {
                Label(L("Отправить текстом"), systemImage: "text.alignleft").font(.strain(.subheadline, weight: .bold)).frame(maxWidth: .infinity, minHeight: 44).betaGlass()
            }
            Toggle(L("В воскресенье в 20:00"), isOn: $notify)
                .onChange(of: notify) { _, enabled in Task { await schedule(enabled) } }
                .tint(Theme.accent).betaPanel(.secondary)
            if !issue.isEmpty { Text(verbatim: issue) }
        }
        .sheet(isPresented: Binding(get: { shareURL != nil }, set: { if !$0 { shareURL = nil } })) {
            if let url = shareURL { BetaShareImage(url: url) }
        }
    }
    private func schedule(_ enabled: Bool) async {
        let center = UNUserNotificationCenter.current()
        let id = "strain.weekly.review"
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

private struct BetaShareImage: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _,_,_,_ in try? FileManager.default.removeItem(at: url) }
        return controller
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

private struct BetaWeekPoster: View {
    let rows: [String]
    let active: [Int]
    let prior: [Int]
    private let labels = ["Пн","Вт","Ср","Чт","Пт","Сб","Вс"]
    private var weekBars: some View {
        let maxCount = max(1, (active + prior).max() ?? 1)
        return HStack(alignment: .bottom, spacing: 6) {
            ForEach(labels.indices, id: \.self) { i in
                VStack(spacing: 8) {
                    Text("\(active[i])").font(.strain(.caption, weight: .bold)).foregroundStyle(active[i] > 0 ? Theme.accent : Color.secondary)
                    HStack(alignment: .bottom, spacing: 3) {
                        Capsule().fill(Color.secondary.opacity(0.45)).frame(width: 8, height: bar(prior[i], maxCount))
                        Capsule().fill(Theme.accentGradient).frame(width: 10, height: bar(active[i], maxCount))
                    }.frame(height: 88, alignment: .bottom)
                    Text(verbatim: labels[i]).font(.strain(.caption, weight: .bold)).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity)
            }
        }
    }
    private func bar(_ count: Int, _ total: Int) -> CGFloat { max(3, 88 * CGFloat(count) / CGFloat(total)) }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(verbatim: rows.first ?? "STRAIN").font(.strain(.subheadline, weight: .bold)).foregroundStyle(Theme.accent)
            Text(verbatim: rows.dropFirst().first ?? "").font(.strain(.title2, weight: .bold)).minimumScaleFactor(0.75).lineLimit(2)
            weekBars
            HStack {
                Label(L("Выбрано"), systemImage: "circle.fill").foregroundStyle(Theme.accent)
                Spacer()
                Label(L("Неделей ранее"), systemImage: "circle.fill").foregroundStyle(.secondary)
            }.font(.strain(.caption, weight: .bold))
            if active.reduce(0,+) == 0 {
                Text(L("Записей пока нет. После тренировки здесь появятся результаты.")).font(.strain(.subheadline)).foregroundStyle(.secondary)
            }
            ForEach(Array(rows.indices.dropFirst(2)), id: \.self) { i in
                if i == rows.count - 1 {
                    Text(verbatim: rows[i]).font(.strain(.subheadline)).foregroundStyle(.secondary)
                } else {
                    Text(verbatim: rows[i]).font(.strain(.body, weight: .medium)).monospacedDigit()
                }
            }
        }.betaPanel()
    }
}
