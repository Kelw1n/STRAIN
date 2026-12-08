import Foundation

/// Калькулятор блинов на штангу: распределяет целевой вес по сторонам грифа
/// и подбирает разминочные шаги под доступные в зале блины.
enum PlateCalculator {
    static let standardPlates: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25]

    static let barOptions: [(weight: Double, title: String)] = [
        (20, "20 кг · Олимпийский"),
        (15, "15 кг · Короткий"),
        (10, "10 кг · EZ / лёгкий"),
        (0, "0 кг · Без грифа")
    ]

    private static let barKey = "plate_calc_bar_weight"
    private static let platesKey = "plate_calc_enabled_plates"

    static var savedBarWeight: Double {
        get {
            guard UserDefaults.standard.object(forKey: barKey) != nil else { return 20 }
            return UserDefaults.standard.double(forKey: barKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: barKey)
        }
    }

    static var savedEnabledPlates: Set<Double> {
        get {
            guard let raw = UserDefaults.standard.array(forKey: platesKey) as? [Double], !raw.isEmpty else {
                return Set(standardPlates)
            }
            return Set(raw)
        }
        set {
            UserDefaults.standard.set(Array(newValue), forKey: platesKey)
        }
    }

    struct Breakdown: Equatable {
        let target: Double
        let bar: Double
        let perSide: [Double]
        let actual: Double
        let remainder: Double
    }

    struct WarmupStep: Identifiable, Equatable {
        let id: Int
        let label: String
        let weight: Double
        let perSide: [Double]
    }

    static func calculate(target: Double, bar: Double, available: [Double] = standardPlates) -> Breakdown {
        let plates = available.filter { $0 > 0 }.sorted(by: >)
        let safeBar = max(0, bar)
        let safeTarget = max(safeBar, target)
        var remaining = (safeTarget - safeBar) / 2.0
        var chosen: [Double] = []
        for plate in plates {
            while remaining + 0.001 >= plate {
                chosen.append(plate)
                remaining -= plate
            }
        }
        let actual = safeBar + chosen.reduce(0, +) * 2.0
        return Breakdown(
            target: safeTarget,
            bar: safeBar,
            perSide: chosen,
            actual: actual,
            remainder: safeTarget - actual
        )
    }

    static func warmupSteps(target: Double, bar: Double, available: [Double]) -> [WarmupStep] {
        guard target > bar + 10 else { return [] }
        let stepWeights: [(String, Double)] = {
            var list: [(String, Double)] = []
            if bar > 0 { list.append(("Пустой гриф", bar)) }
            list.append(("50%", max(bar, ((target * 0.5) / 2.5).rounded() * 2.5)))
            list.append(("70%", max(bar, ((target * 0.7) / 2.5).rounded() * 2.5)))
            list.append(("85%", max(bar, ((target * 0.85) / 2.5).rounded() * 2.5)))
            list.append(("Рабочий", target))
            return list
        }()

        var seenWeights: [Double] = []
        var result: [WarmupStep] = []
        for (idx, item) in stepWeights.enumerated() {
            let b = calculate(target: item.1, bar: bar, available: available)
            if seenWeights.contains(where: { abs($0 - b.actual) < 0.01 }) { continue }
            seenWeights.append(b.actual)
            result.append(WarmupStep(id: idx, label: item.0, weight: b.actual, perSide: b.perSide))
        }
        return result
    }

    static func formatPerSide(_ plates: [Double]) -> String {
        guard !plates.isEmpty else { return L("Только гриф") }
        return plates.map { WeightFormat.plain($0) }.joined(separator: " + ") + " " + L("кг")
    }
}
