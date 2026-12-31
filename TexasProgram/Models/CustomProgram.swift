import Foundation

/// Готовые схемы разбивки для своей программы.
///
/// Схема задаёт только каркас — сколько дней в неделю и как они называются.
/// Упражнения в них вписывает пользователь.
enum SplitTemplate: String, CaseIterable, Identifiable, Codable, Sendable {
    case fullBody = "Фулбади"
    case fullBodyEOD = "Фулбади через день"
    case upperLower = "Верх / Низ"
    case pushPullLegs = "Жим / Тяга / Ноги"
    case custom = "Свой"

    /// В копии с Android здесь имя константы, а не подпись.
    init(from decoder: Decoder) throws { self = try BackupEnum.decode(decoder) }

    var id: String { rawValue }

    /// Названия дней. Их количество и есть число тренировок в неделю.
    var dayTitles: [String] {
        switch self {
        case .fullBody: return ["ФУЛБАДИ А", "ФУЛБАДИ B", "ФУЛБАДИ C"]
        case .fullBodyEOD: return ["ФУЛБАДИ А", "ФУЛБАДИ B", "ФУЛБАДИ C", "ФУЛБАДИ D"]
        case .upperLower: return ["ВЕРХ ТЯЖЁЛЫЙ", "НИЗ ТЯЖЁЛЫЙ", "ВЕРХ ЛЁГКИЙ", "НИЗ ЛЁГКИЙ"]
        case .pushPullLegs: return ["ЖИМ", "ТЯГА", "НОГИ"]
        case .custom: return ["ДЕНЬ 1", "ДЕНЬ 2", "ДЕНЬ 3"]
        }
    }

    var explanation: String {
        switch self {
        case .fullBody:
            return "Всё тело за тренировку, три раза в неделю. Классика для новичка и для возвращения после перерыва."
        case .fullBodyEOD:
            return "Всё тело через день: четыре тренировки, дни недели плавают. Ставь режим «Очередь» в настройках."
        case .upperLower:
            return "Два верхних и два нижних дня. Больше объёма на движение, чем в фулбади."
        case .pushPullLegs:
            return "Жимовые, тяговые и ноги по отдельности. Нужен опыт: восстановление размазано тоньше."
        case .custom:
            return "Пустой каркас. Сам решаешь, сколько дней и что в них."
        }
    }
}

/// Одно упражнение своей программы.
struct CustomExercise: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: String = "own-" + UUID().uuidString
    var name: String
    var sets: Int
    var reps: String
    /// Вес в килограммах, если задан числом.
    var kilograms: Double?
    /// Свободная подпись нагрузки: «RPE 8», «свой вес».
    var loadText: String?
    /// Прибавка к весу за неделю. Ноль — вес не растёт.
    var weeklyIncrement: Double

    var load: LoadPrescription {
        if let kilograms { return .kilograms(kilograms) }
        if let loadText, !loadText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .repRange(loadText)
        }
        return .rpe("RPE 8")
    }

    /// Упражнение для конкретной недели: вес растёт от номера недели.
    func prescription(week: Int) -> ExercisePrescription {
        var value = load
        if let kilograms, weeklyIncrement != 0 {
            value = .kilograms(ProgramCalculator.roundToPlate(kilograms + Double(week - 1) * weeklyIncrement))
        }
        return ExercisePrescription(id: id, name: name, sets: sets, reps: reps, load: value)
    }

    var detail: String {
        let volume = sets > 0 ? "\(sets) × \(reps)" : reps
        let growth = weeklyIncrement != 0 ? " · +\(WeightFormat.plain(weeklyIncrement)) кг/нед" : ""
        return volume + " · " + load.displayText + growth
    }
}

/// День своей программы.
struct CustomDay: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: String = UUID().uuidString
    var number: Int
    var title: String
    var exercises: [CustomExercise] = []
}

/// Своя программа целиком: сколько недель, какие дни, что в них.
struct CustomProgram: Codable, Equatable, Hashable, Sendable {
    var name: String = "Своя программа"
    var template: SplitTemplate = .fullBody
    var weeks: Int = 8
    var days: [CustomDay] = []
    var liftRules: [PersonalRule]? = nil

    /// Каркас по выбранной схеме — дни без упражнений.
    static func skeleton(template: SplitTemplate, name: String, weeks: Int) -> CustomProgram {
        CustomProgram(
            name: name,
            template: template,
            weeks: weeks,
            days: template.dayTitles.enumerated().map { CustomDay(number: $0.offset + 1, title: $0.element) }
        )
    }

    /// Готова ли программа к запуску: пустые дни тренировать нечем.
    var isRunnable: Bool {
        weeks > 0 && !days.isEmpty && days.allSatisfy { !$0.exercises.isEmpty }
    }

    var plan: WorkoutPlan {
        WorkoutPlan(weeks: (1...min(52, max(weeks, 1))).map { week in
            WorkoutWeekPlan(id: week, number: week, days: days.map { day in
                WorkoutDayPlan(
                    id: "\(week)-\(day.number)",
                    number: day.number,
                    title: day.title,
                    exercises: day.exercises.map { $0.prescription(week: week) }
                )
            })
        }, isPeaking: false)
    }
}

/// Привязка хранит исходный максимум и ключи реальных тренировок.
/// Сами веса и подходы всегда берём из штатного калькулятора.
struct PersonalRule: Codable, Hashable, Sendable {
    let lift: String
    let source: String
    let maximum: Double
    let level: Int
    var completed: [String] = []

    static let sources = ["TEXAS", "PRO_TEXAS", "FULL_BODY", "UPPER_LOWER"]
    static func title(_ code: String) -> String {
        switch code {
        case "TEXAS": return TrainingProgramKind.texas.rawValue
        case "PRO_TEXAS": return TrainingProgramKind.proTexas.rawValue
        case "FULL_BODY": return TrainingProgramKind.fullBody.rawValue
        case "UPPER_LOWER": return TrainingProgramKind.upperLower.rawValue
        default: return "Своя нагрузка"
        }
    }

    static func liftID(_ name: String) -> String? {
        switch ProgramProfile.weightStepKey(name) {
        case "жим лежа", "жим штанги лежа", "жим лежа со штангой", "bench press", "barbell bench press": return "bench"
        case "присед", "приседания", "присед со штангой", "приседания со штангой", "присед классический", "squat", "back squat": return "squat"
        case "становая тяга", "становая", "становая тяга со штангой", "классическая становая тяга", "deadlift": return "deadlift"
        default: return nil
        }
    }

    func stages() -> [PersonalStage] {
        guard maximum.isFinite, maximum >= (source == "PRO_TEXAS" ? 25 : 20), maximum <= 600 else { return [] }
        let input = ProgramInput(squat5RM: maximum, bench5RM: maximum, deadlift5RM: maximum, level: .intermediate,
                                 pull: nil, arms: nil, core: nil, back: nil, press: nil)
        let plan: WorkoutPlan
        var wave: [BenchSessionPlan] = []
        switch source {
        case "TEXAS": plan = ProgramCalculator.generate(input: input)
        case "PRO_TEXAS": plan = ProTexasCalculator.generate(input: input)
        case "FULL_BODY":
            guard FullBodyLevel.allCases.indices.contains(level) else { return [] }
            plan = FullBodyCalculator.generate(input: input, level: FullBodyLevel.allCases[level])
        case "UPPER_LOWER":
            let maxes = UpperLowerInput(squat1RM: maximum, bench1RM: maximum, deadlift1RM: maximum)
            plan = UpperLowerCalculator.generate(input: maxes)
            wave = UpperLowerCalculator.benchWave(input: maxes)
        default: return []
        }
        var result: [PersonalStage] = []
        for week in plan.weeks {
            for day in week.days {
                var sets: [BenchSetPlan] = []
                for row in day.exercises {
                    if let id = row.benchSession, lift == "bench" {
                        sets += wave.first { $0.id == id }?.sets ?? []
                    } else if let name = row.name.components(separatedBy: " · ").first,
                              Self.liftID(name) == lift, case .kilograms(let weight) = row.load {
                        for _ in 0..<row.sets {
                            sets.append(BenchSetPlan(id: sets.count + 1, percent: weight / maximum,
                                                     weight: weight, reps: row.reps, kind: .normal))
                        }
                    }
                }
                if !sets.isEmpty {
                    result.append(PersonalStage(source: source, week: week.number, day: day.number, sets: sets))
                }
            }
        }
        return result
    }
}

struct PersonalStage: Codable, Hashable, Sendable {
    let source: String
    let week: Int
    let day: Int
    let sets: [BenchSetPlan]

    var mixed: Bool {
        sets.contains { $0.kind.isSpecial || $0.weight != sets.first?.weight || $0.reps != sets.first?.reps }
    }

    func applying(to row: ExercisePrescription) -> ExercisePrescription {
        guard let first = sets.first else { return row }
        var updated = ExercisePrescription(id: row.id, name: row.name, sets: sets.count, reps: first.reps,
                                           load: .kilograms(first.weight), isOptional: row.isOptional, supersetID: row.supersetID)
        updated.personal = self
        return updated
    }
}

extension ProgramProfile {
    func personalRule(for lift: String) -> PersonalRule? {
        guard programKind == .custom else { return nil }
        return customProgram?.liftRules?.first { $0.lift == lift }
    }

    // Вне очереди берём следующий фактический этап, даже если план показывал прогноз на более позднюю дату.
    func currentPersonal(_ rows: [ExercisePrescription], week: Int, day: Int) -> [ExercisePrescription] {
        guard programKind == .custom, week != Self.freeWeek, customProgram?.liftRules?.isEmpty == false,
              !isCompleted(week: week, day: day) else { return rows }
        var used = Set<String>()
        return rows.map { row in
            guard let lift = PersonalRule.liftID(row.name), let rule = personalRule(for: lift),
                  used.insert(lift).inserted else { return row }
            let stages = rule.stages()
            return stages.indices.contains(rule.completed.count) ? stages[rule.completed.count].applying(to: row) : row
        }
    }

    func applyingPersonal(_ plan: WorkoutPlan) -> WorkoutPlan {
        guard programKind == .custom, let rules = customProgram?.liftRules, !rules.isEmpty else { return plan }
        var stages: [String: [PersonalStage]] = [:]
        var cursor: [String: Int] = [:]
        for rule in rules {
            stages[rule.lift] = rule.stages()
            cursor[rule.lift] = rule.completed.count
        }
        // Незакрытые дни из прошлых недель уже не входят в очередь.
        let completed = Set(completedDayKeys)
        let firstWeek = plan.weeks.last { week in
            week.days.contains { completed.contains(dayKey(week: week.number, day: $0.number)) }
        }?.number ?? 1
        let weeks = plan.weeks.map { week in
            let days = week.days.map { day in
                let key = dayKey(week: week.number, day: day.number)
                let done = completed.contains(key)
                var used = Set<String>()
                let rows = day.exercises.map { row -> ExercisePrescription in
                    guard let lift = PersonalRule.liftID(row.name), let list = stages[lift],
                          let index = done ? personalRule(for: lift)?.completed.firstIndex(of: key) : cursor[lift],
                          list.indices.contains(index), used.insert(lift).inserted else { return row }
                    if !done && week.number >= firstWeek && !isSkipped(week: week.number, day: day.number) { cursor[lift] = index + 1 }
                    return list[index].applying(to: row)
                }
                return WorkoutDayPlan(id: day.id, number: day.number, title: day.title, exercises: rows)
            }
            return WorkoutWeekPlan(id: week.id, number: week.number, days: days)
        }
        return WorkoutPlan(weeks: weeks, isPeaking: plan.isPeaking)
    }
}
