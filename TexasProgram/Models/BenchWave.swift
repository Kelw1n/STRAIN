import SwiftUI

/// Тип подхода в волне из 14 жимовых тренировок.
enum BenchSetKind: String, Codable, Hashable, Sendable {
    case normal = "обычный"
    case negative = "негатив"
    case test = "тест"
    case record = "рекорд"

    var isSpecial: Bool { self != .normal }

    var systemImage: String {
        switch self {
        case .normal: return "circle.dashed"
        case .negative: return "arrow.down.circle.fill"
        case .test: return "flame.fill"
        case .record: return "trophy.fill"
        }
    }

    var tint: Color {
        switch self {
        case .normal: return Theme.accent
        case .negative: return Theme.accentDeep
        case .test: return Theme.warning
        case .record: return Theme.record
        }
    }

    var gradient: LinearGradient {
        switch self {
        case .normal: return Theme.accentGradient
        case .negative: return Theme.deepGradient
        case .test, .record: return Theme.recordGradient
        }
    }

    var hint: String {
        switch self {
        case .normal: return "Рабочий подход"
        case .negative: return "Негатив — только со страхующим"
        case .test: return "Подход на максимум повторов"
        case .record: return "Попытка нового рекорда"
        }
    }
}

/// Форматирование весов вынесено сюда: `Double.formatted` дорогой, и вызывать его
/// на каждом кадре прокрутки нельзя. Все строки считаются один раз при сборке волны.
enum WeightFormat {
    /// Общая граница ввода совпадает с полями активной тренировки.
    /// Infinity и огромные числа нельзя отдавать расчётам или JSON-хранилищу.
    static func input(_ text: String, minimum: Double = 0, maximum: Double = 1000) -> Double? {
        let cleaned = text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Double(cleaned), value.isFinite, (minimum...maximum).contains(value) else { return nil }
        return value
    }

    /// Число без единиц. Половинки килограмма сохраняем: веса идут с шагом 2,5,
    /// и округление до целого показывало 53 кг вместо 52,5 — такой вес
    /// на штангу не собрать.
    static func short(_ value: Double) -> String {
        decimal(value)
    }

    static func kilograms(_ value: Double) -> String {
        short(value) + (L10n.isEnglish ? " kg" : " кг")
    }

    /// Тоннаж: до тонны — в килограммах, дальше — в тоннах с одним знаком.
    static func tonnage(_ value: Double) -> String {
        if value < 1000 { return String(Int(value.rounded())) + (L10n.isEnglish ? " kg" : " кг") }
        let tons = String(format: "%.1f", value / 1000)
        return L10n.isEnglish ? tons + " t" : tons.replacingOccurrences(of: ".", with: ",") + " т"
    }

    /// Число без единиц — для полей ввода, куда «кг» подставлять нельзя.
    static func plain(_ value: Double) -> String {
        decimal(value)
    }

    /// До двух знаков без хвостовых нулей: 52,5 и 56,25 — оба реальные веса
    /// (шаг 1,25 на тренажёрах), а «56,2» такого веса не существует.
    static func decimal(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        if abs(value) >= Double(Int.max) / 100 { return String(format: "%.0f", value) }
        let hundredths = (value * 100).rounded()
        if hundredths.truncatingRemainder(dividingBy: 100) == 0 { return String(Int(hundredths / 100)) }
        let format = hundredths.truncatingRemainder(dividingBy: 10) == 0 ? "%.1f" : "%.2f"
        let text = String(format: format, hundredths / 100)
        // В английском дробная часть через точку: 52.5, а не 52,5.
        return L10n.isEnglish ? text : text.replacingOccurrences(of: ".", with: ",")
    }

    /// Веса основных программ идут с шагом 2,5 кг, поэтому дробная часть — только «,5».
    static func kilogramsPrecise(_ value: Double) -> String {
        decimal(value) + (L10n.isEnglish ? " kg" : " кг")
    }
}

/// Один подход жима: процент от 1ПМ, посчитанный вес и повторы.
struct BenchSetPlan: Identifiable, Hashable, Codable, Sendable {
    let id: Int
    let percent: Double
    let weight: Double
    let reps: String
    let kind: BenchSetKind
    let percentText: String
    let weightText: String

    init(id: Int, percent: Double, weight: Double, reps: String, kind: BenchSetKind) {
        self.id = id
        self.percent = percent
        self.weight = weight
        self.reps = reps
        self.kind = kind
        self.percentText = String(Int((percent * 100).rounded())) + "%"
        self.weightText = WeightFormat.kilograms(weight)
    }
}

/// Одна из 14 жимовых тренировок волнового цикла.
struct BenchSessionPlan: Identifiable, Hashable, Codable, Sendable {
    let id: Int
    let week: Int
    let dayNumber: Int
    let dayTitle: String
    let sets: [BenchSetPlan]
    /// Первый нестандартный подход задаёт характер тренировки.
    let highlight: BenchSetKind?
    let exerciseName: String
    let topWeight: Double
    let topWeightText: String
    let repsText: String
    let weightsText: String

    init(id: Int, week: Int, dayNumber: Int, dayTitle: String, sets: [BenchSetPlan]) {
        self.id = id
        self.week = week
        self.dayNumber = dayNumber
        self.dayTitle = dayTitle
        self.sets = sets

        let special = sets.first(where: { $0.kind.isSpecial })?.kind
        self.highlight = special
        self.exerciseName = special.map { "Жим лёжа · \($0.rawValue)" } ?? "Жим лёжа"

        let top = sets.map(\.weight).max() ?? 0
        self.topWeight = top
        self.topWeightText = WeightFormat.kilograms(top)
        self.repsText = sets.map(\.reps).joined(separator: " / ")
        self.weightsText = sets.map { WeightFormat.short($0.weight) }.joined(separator: " / ") + (L10n.isEnglish ? " kg" : " кг")
    }

    func deloaded(step: Double, factor: Double = 0.8) -> BenchSessionPlan {
        let lightSets = sets.map { set in
            let w = min(set.weight, max(step, ProgramProfile.roundWeight(set.weight * factor, step: step)))
            return BenchSetPlan(id: set.id, percent: set.percent, weight: w, reps: set.reps, kind: set.kind)
        }
        return BenchSessionPlan(id: id, week: week, dayNumber: dayNumber, dayTitle: dayTitle, sets: lightSets)
    }

    var accent: LinearGradient { highlight?.gradient ?? Theme.accentGradient }
    var accentColor: Color { highlight?.tint ?? Theme.accent }
}
