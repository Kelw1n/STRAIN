import Foundation

struct BetaGoal: Codable {
    enum Kind: String, Codable, CaseIterable {
        case bench = "Жим лёжа", mass = "Вес тела", pull = "Подтягивания", meet = "До соревнований"
        var unit: String {
            switch self {
            case .pull: return "повт."
            case .meet: return "трен."
            default: return "кг"
            }
        }
    }
    var kind: Kind
    var initial: Double
    var target: Double
    var start: Date
    var deadline: Date?
    var manual: Double?
    var manualDate: Date?
    var updates: [Date: Double]? = nil

    func progress(_ value: Double) -> Double {
        guard target != initial else { return 1 }
        return max(0, min(1, (value - initial) / (target - initial)))
    }

    func milestone(_ value: Double) -> Double {
        let step = kind == .bench ? 2.5 : 1.0
        return target > initial ? min(target, value + step) : max(target, value - step)
    }

    func forecast(_ value: Double, at date: Date) -> Date? {
        let elapsed = date.timeIntervalSince(start)
        guard elapsed >= 7 * 86400, progress(value) > 0, progress(value) < 1 else { return nil }
        return start.addingTimeInterval(elapsed / progress(value))
    }
}

enum BetaSeason {
    static let names = ["Bronze", "Silver", "Gold", "Diamond", "Elite", "Legend"]
    static func interval(_ date: Date, calendar: Calendar = .current) -> DateInterval {
        let origin = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        let n = calendar.dateComponents([.day], from: origin, to: date).day ?? 0
        let first = calendar.date(byAdding: .day, value: Int(floor(Double(n) / 30)) * 30, to: origin)!
        return DateInterval(start: first, end: calendar.date(byAdding: .day, value: 30, to: first)!)
    }

    static func points(days: Set<Int>, improved: Bool, metGoal: Bool) -> Int {
        let regularity = (0..<5).reduce(0) { score, week in
            score + min(3, days.filter { $0 >= 0 && $0 < 30 && $0 / 7 == week }.count) * 10
        }
        return regularity + (improved ? 10 : 0) + (metGoal ? 10 : 0)
    }
    static func tier(_ points: Int) -> Int { min(5, max(0, points / 25)) }
}

struct BetaFriend: Codable, Identifiable {
    var name: String
    var score: Int
    var season: String
    var id: String { name }
    var code: String { "STRAIN32|\(season)|\(score)|\(name)" }
    init(name: String, score: Int, season: String) {
        self.name = String(name.replacingOccurrences(of: "|", with: " ").prefix(40))
        self.score = score
        self.season = season
    }
    init?(code: String, season: String) {
        let parts = code.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "|")
        guard parts.count == 4, parts[0] == "STRAIN32", parts[1] == season,
              let score = Int(parts[2]), (0...160).contains(score), score % 10 == 0,
              !parts[3].isEmpty, parts[3].count <= 40 else { return nil }
        self.init(name: parts[3], score: score, season: season)
    }
}
