import Foundation

// MARK: - ИИ-тренер
//
// Отвечает Google Gemini по ключу человека — тому же, что и для фото еды.
// Тренер видит программу, максимумы, подходы за последние недели, тяжесть,
// застои, вес тела и питание. Программу сам не меняет: «Применить» есть
// только у проверенных действий — сброс максимума при застое и шаг прибавки.
// Переписка хранится только на телефоне.

/// Упражнение из шаблона, который предлагает создать тренер.
struct CoachTemplateItem: Codable, Hashable, Sendable {
    var name: String
    var sets: Int = 3
    var reps: Int = 10
    var weight: Double? = nil
}

/// Действие, которое предложил тренер. Применяется только по нажатию.
struct CoachAction: Codable, Hashable, Sendable {
    var type: String
    var lift: String?
    var exercise: String?
    var step: Double?
    var to: String? = nil
    var scope: String? = nil
    var title: String? = nil
    var exercises: [CoachTemplateItem]? = nil
}

struct CoachMessage: Codable, Hashable, Identifiable, Sendable {
    enum Role: String, Codable, Sendable { case user, coach }

    var id = UUID()
    var role: Role
    var text: String
    var date = Date()
    var actions: [CoachAction] = []
    /// Номера уже применённых действий — кнопка становится галочкой.
    var applied: [Int] = []
    /// Разбор недели: карточка выглядит иначе, а неделя больше не предлагается.
    var reviewWeek: String?
}

/// Переписка с тренером одного профиля — файл на телефоне.
enum CoachHistory {
    static let limit = 80

    nonisolated static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Coach", isDirectory: true)
    }

    nonisolated static func url(_ profileID: UUID, in directory: URL = directory) -> URL {
        directory.appendingPathComponent("\(profileID.uuidString).json")
    }

    nonisolated static func read(_ profileID: UUID, in directory: URL = directory) -> [CoachMessage] {
        guard let data = try? Data(contentsOf: url(profileID, in: directory)) else { return [] }
        return (try? JSONDecoder().decode([CoachMessage].self, from: data)) ?? []
    }

    nonisolated static func write(_ messages: [CoachMessage], for profileID: UUID, in directory: URL = directory) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(Array(messages.suffix(limit))) else { return }
        try? data.write(to: url(profileID, in: directory), options: .atomic)
    }

    nonisolated static func delete(_ profileID: UUID, in directory: URL = directory) {
        try? FileManager.default.removeItem(at: url(profileID, in: directory))
    }
}

enum Coach {
    /// Быстрые вопросы под полем ввода.
    static let quickQuestions = [
        "Что улучшить на этой неделе?",
        "Почему встал вес?",
        "Оцени мой прогресс за месяц",
        "Сколько мне есть белка?",
        "Как восстановиться после тяжёлой недели?"
    ]

    static let reviewPrompt = "Разбери мою прошлую неделю с понедельника по воскресенье: что получилось, где отстаю от плана и что поменять на этой неделе. Коротко, по пунктам."

    /// В английском интерфейсе тренер отвечает по-английски — данные остаются как есть.
    static var languageNote: String {
        L10n.isEnglish ? "\nВажно: интерфейс на английском — пиши reply по-английски (reply in English)." : ""
    }

    static let system = """
    Ты — тренер по силовым тренировкам в приложении STRAIN. Отвечай по-русски, коротко и по делу: 2–6 предложений или короткий список. \
    Опирайся на данные человека ниже: программу, максимумы, подходы за последние недели, тяжесть, застои, паузу, разгрузку, пропуски, заметки, вес тела и питание. \
    Не выдумывай цифры, которых нет в данных; если данных мало — скажи, что записывать. \
    Ты не меняешь программу сам. Если уместно, предложи действия только из этого списка: \
    stall_reset — сбросить максимум движения на 10% при застое (поле lift: squat, bench или deadlift); \
    weight_step — поменять шаг прибавки упражнения (поле exercise — точное название из данных, поле step — одно из 1, 1.25, 2.5, 5, 10); \
    deload_week — включить разгрузочную неделю (−20% рабочих весов) на текущей неделе при переутомлении, плохом восстановлении или после болезни/паузы (без доп. полей); \
    swap_exercise — заменить упражнение в ближайшей тренировке (поля: exercise — точное название заменяемого упражнения из ближайшей тренировки, to — новое упражнение, scope — "today" только на ближайшую тренировку или "rest" до конца цикла); \
    create_template — сохранить готовый шаблон своей тренировки в профиль, если пользователь просит составить тренировку/шаблон (поля: title — название шаблона, exercises — список из 2–10 объектов {"name": "...", "sets": 3, "reps": 10, "weight": 0}). \
    Не предлагай действие, если для него нет причины в данных. Не советуй лекарства и не ставь диагнозы; при боли советуй врача. \
    Ответ — строго JSON без пояснений вокруг: {"reply": "текст ответа", "actions": [{"type": "stall_reset", "lift": "bench"}]}. \
    Если действий нет, actions — пустой список.
    """

    // MARK: Данные для тренера

    static func context(for profile: ProgramProfile, nutrition: NutritionData?, now: Date = Date(),
                        calendar: Calendar = WeeklyStatsBuilder.calendar) -> String {
        var lines: [String] = []
        let weekday = RuDate.full(weekday: calendar.component(.weekday, from: now)).lowercased()
        lines.append("Сегодня: \(RuDate.shortDayMonth(now, calendar: calendar)) \(calendar.component(.year, from: now)), \(weekday).")
        let weeks = profile.workoutPlan.weeks.count
        lines.append("Программа: \(profile.programKind.rawValue), неделя \(profile.currentWeek) из \(weeks), \(profile.trainingDayCount) тренировки в неделю, цикл \(profile.cycleNumber).")
        if profile.isPaused {
            let reason = profile.pauseReason.map { " (\($0.title.lowercased()))" } ?? ""
            lines.append("Статус: тренировочная пауза\(reason).")
        }
        if profile.isDeloadActive {
            lines.append("Разгрузочная неделя активна (неделя \(profile.currentWeek), −20% рабочих весов).")
        } else if let dw = profile.deloadWeek {
            lines.append("Разгрузка назначена на неделю \(dw).")
        }
        if let maxes = maxesLine(profile) { lines.append(maxes) }
        var steps = "Шаг прибавки по умолчанию: \(WeightFormat.kilogramsPrecise(profile.defaultWeightStep))"
        if !profile.weightSteps.isEmpty {
            steps += "; свои: " + profile.weightSteps.sorted { $0.key < $1.key }
                .map { "\($0.key) — \(WeightFormat.kilogramsPrecise($0.value))" }.joined(separator: ", ")
        }
        lines.append(steps + ".")
        let level = Progression.level(for: profile)
        lines.append("Уровень: \(level.level) (\(level.title)), опыт \(level.xp).")
        let stalled = profile.stalledLifts
        if !stalled.isEmpty {
            lines.append("Застой по оценкам тяжёлых дней: " + stalled.map(\.rawValue).joined(separator: ", ") + ".")
        }
        let schedule = WorkoutScheduler.build(profile: profile, plan: profile.workoutPlan, now: now, calendar: calendar)
        if let focus = schedule.focus {
            let upcoming = profile.exercises(for: focus).map { "\($0.name) \($0.sets)×\($0.reps)" }
            if !upcoming.isEmpty {
                lines.append("Ближайшая тренировка: неделя \(focus.week), день \(focus.day.number) (\(focus.day.title)) — " + upcoming.joined(separator: ", ") + ".")
            }
        }
        if let since = calendar.date(byAdding: .day, value: -42, to: calendar.startOfDay(for: now)) {
            let skips = profile.activeSkips
                .filter { $0.date >= since && $0.date <= now }
                .sorted { $0.date > $1.date }
                .prefix(10)
            if !skips.isEmpty {
                lines.append("Пропуски за 6 недель: " + skips.map { skip in
                    let reason = skip.reason.map { ", \($0.title.lowercased())" } ?? ""
                    return "\(RuDate.shortDayMonth(skip.date, calendar: calendar)) (нед. \(skip.week), д. \(skip.day)\(reason))"
                }.joined(separator: "; ") + ".")
            }
        }
        let exNotes = (profile.exerciseNotes ?? [:]).compactMap { key, value -> (String, String)? in
            let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\n", with: " ")
            return cleaned.isEmpty ? nil : (key, String(cleaned.prefix(120)))
        }.sorted { $0.0 < $1.0 }.prefix(15)
        if !exNotes.isEmpty {
            lines.append("Заметки к упражнениям: " + exNotes.map { "\($0.0): \($0.1)" }.joined(separator: "; ") + ".")
        }
        let weights = profile.bodyWeightSeries.suffix(6).reversed()
        if !weights.isEmpty {
            lines.append("Вес тела (новые первыми): " + weights.map {
                "\(WeightFormat.kilogramsPrecise($0.weight)) (\(RuDate.shortDayMonth($0.date, calendar: calendar)))"
            }.joined(separator: ", ") + ".")
        } else {
            lines.append("Вес тела не записан.")
        }
        if let nutrition = nutritionLine(nutrition, now: now, calendar: calendar) { lines.append(nutrition) }
        lines.append("Тренировки за 6 недель (новые первыми):")
        lines.append(contentsOf: workoutLines(profile, now: now, calendar: calendar))
        var text = lines.joined(separator: "\n")
        if text.count > 9000 { text = String(text.prefix(9000)) + "\n…" }
        return text
    }

    private static func maxesLine(_ profile: ProgramProfile) -> String? {
        guard supportsStallReset(profile.programKind) else { return nil }
        return "Максимумы (\(profile.maximumLabel)): присед \(WeightFormat.kilogramsPrecise(profile.squat5RM)), жим \(WeightFormat.kilogramsPrecise(profile.bench5RM)), тяга \(WeightFormat.kilogramsPrecise(profile.deadlift5RM))."
    }

    private static func nutritionLine(_ data: NutritionData?, now: Date, calendar: Calendar) -> String? {
        guard let data else { return nil }
        var parts: [String] = []
        if let plan = data.plan {
            if let goal = plan.goal { parts.append("цель — \(goal.title.lowercased())") }
            if let target = plan.target { parts.append("норма \(Int(target.kcal)) ккал, белок \(Int(target.protein)) г") }
        }
        let start = calendar.date(byAdding: .day, value: -7, to: calendar.startOfDay(for: now)) ?? now
        let recent = data.entries.filter { $0.date >= start && $0.date < now }
        let days = Dictionary(grouping: recent) { calendar.startOfDay(for: $0.date) }
        if !days.isEmpty {
            let kcal = days.values.map { $0.reduce(0) { $0 + $1.nutrients.kcal } }.reduce(0, +) / Double(days.count)
            let protein = days.values.map { $0.reduce(0) { $0 + $1.nutrients.protein } }.reduce(0, +) / Double(days.count)
            parts.append("в среднем за 7 дней \(Int(kcal.rounded())) ккал, белок \(Int(protein.rounded())) г (записано дней: \(days.count))")
        }
        return parts.isEmpty ? nil : "Питание: " + parts.joined(separator: "; ") + "."
    }

    private static func workoutLines(_ profile: ProgramProfile, now: Date, calendar: Calendar) -> [String] {
        guard let since = calendar.date(byAdding: .day, value: -42, to: calendar.startOfDay(for: now)) else { return [] }
        var latest: [String: CompletionRecord] = [:]
        for record in profile.completionLog where record.date >= since {
            if let current = latest[record.key], current.date >= record.date { continue }
            latest[record.key] = record
        }
        let records = latest.values.sorted { $0.date > $1.date }.prefix(30)
        guard !records.isEmpty else { return ["— за 6 недель тренировок нет."] }

        // Подходы по дню: ключ «день|упражнение|номер».
        let nameMap = PersonalRecords.names(for: profile)
        var byDay: [String: [String: [(Int, SetEntry)]]] = [:]
        for (key, entry) in profile.setLog where entry.reps > 0 {
            let parts = key.split(separator: "|", omittingEmptySubsequences: false)
            guard parts.count >= 3, latest[String(parts[0])] != nil else { continue }
            let rawId = String(parts[1])
            let resolved = nameMap[rawId] ?? rawId
            byDay[String(parts[0]), default: [:]][resolved, default: []].append((Int(parts[2]) ?? 0, entry))
        }
        return records.map { record in
            var line = "- \(RuDate.shortDayMonth(record.date, calendar: calendar)), неделя \(record.week), день \(record.day)"
            if let effort = record.effort, !effort.isEmpty { line += " (тяжесть: \(effort))" }
            let exercises = (byDay[record.key] ?? [:]).sorted { $0.key < $1.key }.map { name, sets in
                "\(name) " + sets.sorted { $0.0 < $1.0 }.map { "\(WeightFormat.short($0.1.weight))×\($0.1.reps)" }.joined(separator: ", ")
            }
            line += exercises.isEmpty ? ": подходы не записаны" : ": " + exercises.joined(separator: "; ")
            if let note = profile.workoutNotes[record.key]?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\n", with: " "),
               !note.isEmpty {
                line += " [заметка: \(String(note.prefix(120)))]"
            }
            return line
        }
    }

    // MARK: Действия

    static func supportsStallReset(_ kind: TrainingProgramKind) -> Bool {
        [.texas, .proTexas, .fullBody, .upperLower].contains(kind)
    }

    /// Проверенное действие: что покажет кнопка и как применить.
    struct Resolved: Equatable {
        let title: String
        let detail: String
    }

    static func lift(_ raw: String?) -> MainLift? {
        switch raw?.lowercased() {
        case "squat": return .squat
        case "bench": return .bench
        case "deadlift": return .deadlift
        default: return nil
        }
    }

    /// Упражнение из данных: тренер иногда пишет название чуть иначе.
    static func exercise(_ raw: String?, in profile: ProgramProfile) -> String? {
        guard let raw else { return nil }
        let key = ProgramProfile.weightStepKey(raw)
        return profile.loggedExerciseNames.first { ProgramProfile.weightStepKey($0) == key }
    }

    static func max(_ lift: MainLift, in profile: ProgramProfile) -> Double {
        switch lift {
        case .squat: return profile.isPeaking ? (profile.peakSquat5RM ?? profile.squat5RM) : profile.squat5RM
        case .bench: return profile.isPeaking ? (profile.peakBench5RM ?? profile.bench5RM) : profile.bench5RM
        case .deadlift: return profile.isPeaking ? (profile.peakDeadlift5RM ?? profile.deadlift5RM) : profile.deadlift5RM
        }
    }

    static func resetWeight(_ lift: MainLift, in profile: ProgramProfile) -> Double {
        let current = max(lift, in: profile)
        let step = profile.weightStep(for: lift.rawValue)
        var next = ProgramProfile.roundWeight(current * 0.9, step: step)
        if next >= current { next = current - step }
        return Swift.max(step, next)
    }

    /// Только то, что приложение умеет и что безопасно: иначе кнопки нет.
    static func resolve(_ action: CoachAction, profile: ProgramProfile) -> Resolved? {
        switch action.type {
        case "stall_reset":
            guard supportsStallReset(profile.programKind), let lift = lift(action.lift) else { return nil }
            let from = max(lift, in: profile)
            guard from > 0 else { return nil }
            return Resolved(
                title: "Сбросить \(lift.rawValue.lowercased()) на 10%",
                detail: "Максимум \(WeightFormat.kilogramsPrecise(from)) → \(WeightFormat.kilogramsPrecise(resetWeight(lift, in: profile))), веса программы пересчитаются"
            )
        case "weight_step":
            guard let name = exercise(action.exercise, in: profile), let step = action.step,
                  ProgramProfile.weightStepOptions.contains(step), step != profile.weightStep(for: name) else { return nil }
            return Resolved(
                title: "Шаг прибавки: \(WeightFormat.kilogramsPrecise(step))",
                detail: "\(name): сейчас \(WeightFormat.kilogramsPrecise(profile.weightStep(for: name)))"
            )
        case "deload_week":
            let targetWeek = profile.schedule.focus?.week ?? profile.currentWeek
            guard !profile.isPeaking, !profile.isDeloadActive, profile.deloadWeek != targetWeek,
                  !profile.workoutPlan.weeks.isEmpty, targetWeek != ProgramProfile.freeWeek else { return nil }
            return Resolved(
                title: "Включить разгрузочную неделю",
                detail: "Неделя \(targetWeek): рабочие веса снизятся на 20%"
            )
        case "swap_exercise":
            guard let focus = profile.schedule.focus, focus.week != ProgramProfile.freeWeek,
                  let old = scheduledExercise(action.exercise, in: focus, profile: profile),
                  let rawTo = action.to?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !rawTo.isEmpty, rawTo.count <= 80,
                  ProgramProfile.weightStepKey(rawTo) != ProgramProfile.weightStepKey(old.name)
            else { return nil }
            let scope: SwapScope = profile.isProgramLift(old)
                ? .today
                : (action.scope?.lowercased() == "rest" ? .rest : .today)
            let detail = scope == .rest
                ? "Неделя \(focus.week), день \(focus.day.number) и до конца программы"
                : "Только на ближайшую тренировку (неделя \(focus.week), день \(focus.day.number))"
            return Resolved(title: "Заменить «\(old.name)» → «\(rawTo)»", detail: detail)
        case "create_template":
            guard let title = action.title?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !title.isEmpty, title.count <= 60,
                  !profile.workoutTemplates.contains(where: { $0.name.caseInsensitiveCompare(title) == .orderedSame })
            else { return nil }
            let items = sanitizedTemplateItems(action.exercises)
            guard !items.isEmpty else { return nil }
            return Resolved(
                title: "Сохранить шаблон «\(title)»",
                detail: "\(items.count) упр. в «Мои шаблоны»"
            )
        default:
            return nil
        }
    }

    private static func scheduledExercise(_ raw: String?, in focus: ScheduledWorkout, profile: ProgramProfile) -> ExercisePrescription? {
        guard let raw else { return nil }
        let key = ProgramProfile.weightStepKey(raw)
        return profile.exercises(for: focus).first { ProgramProfile.weightStepKey($0.name) == key }
    }

    private static func sanitizedTemplateItems(_ raw: [CoachTemplateItem]?) -> [CoachTemplateItem] {
        guard let raw else { return [] }
        return Array(raw.compactMap { item -> CoachTemplateItem? in
            let cleaned = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else { return nil }
            return CoachTemplateItem(
                name: String(cleaned.prefix(80)),
                sets: min(Swift.max(item.sets, 1), 10),
                reps: min(Swift.max(item.reps, 1), 100),
                weight: item.weight.map { min(Swift.max($0, 0), 1000) }
            )
        }.prefix(12))
    }

    static func apply(_ action: CoachAction, to profile: ProgramProfile) {
        guard resolve(action, profile: profile) != nil else { return }
        switch action.type {
        case "stall_reset":
            guard let lift = lift(action.lift) else { return }
            let next = resetWeight(lift, in: profile)
            switch lift {
            case .squat:
                if profile.isPeaking, profile.peakSquat5RM != nil { profile.peakSquat5RM = next }
                else { profile.squat5RM = next }
            case .bench:
                if profile.isPeaking, profile.peakBench5RM != nil { profile.peakBench5RM = next }
                else { profile.bench5RM = next }
            case .deadlift:
                if profile.isPeaking, profile.peakDeadlift5RM != nil { profile.peakDeadlift5RM = next }
                else { profile.deadlift5RM = next }
            }
        case "weight_step":
            guard let name = exercise(action.exercise, in: profile), let step = action.step else { return }
            profile.setWeightStep(step, for: name)
        case "deload_week":
            let targetWeek = profile.schedule.focus?.week ?? profile.currentWeek
            profile.deloadWeek = targetWeek
        case "swap_exercise":
            guard let focus = profile.schedule.focus, focus.week != ProgramProfile.freeWeek,
                  let old = scheduledExercise(action.exercise, in: focus, profile: profile),
                  let to = action.to?.trimmingCharacters(in: .whitespacesAndNewlines), !to.isEmpty else { return }
            let scope: SwapScope = profile.isProgramLift(old)
                ? .today
                : (action.scope?.lowercased() == "rest" ? .rest : .today)
            var undo = ProgramProfile.SwapUndo()
            _ = profile.swapExercise(old, to: String(to.prefix(80)), week: focus.week, day: focus.day.number, scope: scope, undo: &undo)
        case "create_template":
            guard let title = action.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return }
            let items = sanitizedTemplateItems(action.exercises)
            guard !items.isEmpty else { return }
            let rest = min(Swift.max(profile.defaultRestSeconds, 30), 600)
            let templateExercises = items.map { item in
                TemplateExercise(
                    name: item.name,
                    restSeconds: rest,
                    sets: Array(repeating: TemplateSet(weight: item.weight ?? 0, reps: item.reps), count: item.sets)
                )
            }
            profile.workoutTemplates.append(WorkoutTemplate(name: title, exercises: templateExercises))
        default:
            break
        }
    }

    // MARK: Ответ

    struct Reply: Equatable {
        let text: String
        let actions: [CoachAction]
    }

    /// Ответ JSON-ом; если модель всё же написала просто текст — берём его как есть.
    static func parse(_ raw: String) -> Reply {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let unfenced = trimmed
            .replacingOccurrences(of: "^```(?:json)?\\s*", with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "\\s*```$", with: "", options: .regularExpression)
        if let data = unfenced.data(using: .utf8),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let text = (object["reply"] ?? object["text"] ?? object["answer"]) as? String ?? ""
            let actions = (object["actions"] as? [[String: Any]] ?? []).prefix(3).compactMap { item -> CoachAction? in
                guard let type = item["type"] as? String else { return nil }
                let step = (item["step"] as? Double) ?? (item["step"] as? String).flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) }
                let exercises = (item["exercises"] as? [[String: Any]])?.prefix(12).compactMap { rawEx -> CoachTemplateItem? in
                    guard let name = (rawEx["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
                    let sets = (rawEx["sets"] as? Int)
                        ?? (rawEx["sets"] as? Double).map { Int($0) }
                        ?? (rawEx["sets"] as? String).flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }
                        ?? 3
                    let reps = (rawEx["reps"] as? Int)
                        ?? (rawEx["reps"] as? Double).map { Int($0) }
                        ?? (rawEx["reps"] as? String).flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }
                        ?? 10
                    let weight = (rawEx["weight"] as? Double)
                        ?? (rawEx["weight"] as? Int).map { Double($0) }
                        ?? (rawEx["weight"] as? String).flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) }
                    return CoachTemplateItem(
                        name: String(name.prefix(80)),
                        sets: min(Swift.max(sets, 1), 10),
                        reps: min(Swift.max(reps, 1), 100),
                        weight: weight.map { min(Swift.max($0, 0), 1000) }
                    )
                }
                return CoachAction(
                    type: type,
                    lift: item["lift"] as? String,
                    exercise: item["exercise"] as? String,
                    step: step,
                    to: item["to"] as? String,
                    scope: item["scope"] as? String,
                    title: item["title"] as? String,
                    exercises: exercises
                )
            }
            if !text.isEmpty { return Reply(text: text, actions: Array(actions)) }
        }
        return Reply(text: trimmed, actions: [])
    }

    /// Ключ недели для разбора: «2026-W43».
    static func reviewWeek(now: Date = Date()) -> String { WeeklyStatsBuilder.weekKey(for: now) }

    /// Разбор предлагаем в понедельник и вторник, если за эту неделю его ещё не было
    /// и на прошлой неделе были тренировки.
    static func needsReview(_ messages: [CoachMessage], profile: ProgramProfile, now: Date = Date(),
                            calendar: Calendar = WeeklyStatsBuilder.calendar) -> Bool {
        let weekday = calendar.component(.weekday, from: now)
        guard weekday == 2 || weekday == 3 else { return false }
        let week = reviewWeek(now: now)
        guard !messages.contains(where: { $0.reviewWeek == week }) else { return false }
        guard let thisWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start,
              let lastWeek = calendar.date(byAdding: .day, value: -7, to: thisWeek) else { return false }
        return profile.completionLog.contains { $0.date >= lastWeek && $0.date < thisWeek }
    }
}
