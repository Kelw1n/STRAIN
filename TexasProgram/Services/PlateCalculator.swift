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
        let safeBar = bar.isFinite ? max(0, bar) : 0
        guard target.isFinite else {
            return Breakdown(target: safeBar, bar: safeBar, perSide: [], actual: safeBar, remainder: 0)
        }
        let requested = min(max(0, target), 2000)
        if requested <= safeBar {
            return Breakdown(
                target: requested,
                bar: safeBar,
                perSide: [],
                actual: safeBar,
                remainder: requested - safeBar
            )
        }
        let plates = available.filter { $0.isFinite && $0 >= 0.05 }.sorted(by: >)
        let perSideTarget = (requested - safeBar) / 2.0
        let chosen = solvePerSide(target: perSideTarget, plates: plates)
        let actual = safeBar + chosen.reduce(0, +) * 2.0
        return Breakdown(
            target: requested,
            bar: safeBar,
            perSide: chosen,
            actual: actual,
            remainder: requested - actual
        )
    }

    /// Подбирает точный (минимальный остаток, затем минимум блинов) набор на одну сторону.
    private static func solvePerSide(target: Double, plates: [Double]) -> [Double] {
        guard target >= 0.001, !plates.isEmpty else { return [] }
        let scale = 20.0 // шаг дискретизации 0.05 кг
        let capUnits = min(Int((target * scale + 0.001).rounded()), 20_000)
        let plateUnits = plates.map { max(1, Int(($0 * scale).rounded())) }
        let maxPlates = 40

        if capUnits <= 8_000 {
            var bestCount = Array(repeating: Int.max, count: capUnits + 1)
            var prevSum = Array(repeating: -1, count: capUnits + 1)
            var pickedIndex = Array(repeating: -1, count: capUnits + 1)
            bestCount[0] = 0

            for (pIdx, u) in plateUnits.enumerated() where u <= capUnits {
                for s in u...capUnits {
                    let prev = bestCount[s - u]
                    if prev < maxPlates, prev + 1 < bestCount[s] {
                        bestCount[s] = prev + 1
                        prevSum[s] = s - u
                        pickedIndex[s] = pIdx
                    }
                }
            }
            for s in stride(from: capUnits, through: 0, by: -1) where bestCount[s] < Int.max {
                var out: [Double] = []
                var cur = s
                while cur > 0, pickedIndex[cur] >= 0 {
                    out.append(plates[pickedIndex[cur]])
                    cur = prevSum[cur]
                }
                return out.sorted(by: >)
            }
        }

        var remaining = target
        var chosen: [Double] = []
        for plate in plates {
            while remaining + 0.001 >= plate, chosen.count < maxPlates {
                chosen.append(plate)
                remaining -= plate
            }
        }
        return chosen
    }

    static func warmupSteps(target: Double, bar: Double, available: [Double]) -> [WarmupStep] {
        guard target.isFinite, bar.isFinite else { return [] }
        let safeBar = max(0, bar)
        guard target > safeBar + 10 else { return [] }
        let stepWeights: [(String, Double)] = {
            var list: [(String, Double)] = []
            if safeBar > 0 { list.append(("Пустой гриф", safeBar)) }
            list.append(("50%", max(safeBar, ((target * 0.5) / 2.5).rounded() * 2.5)))
            list.append(("70%", max(safeBar, ((target * 0.7) / 2.5).rounded() * 2.5)))
            list.append(("85%", max(safeBar, ((target * 0.85) / 2.5).rounded() * 2.5)))
            list.append(("Рабочий", target))
            return list
        }()

        var result: [WarmupStep] = []
        for (idx, item) in stepWeights.enumerated() {
            let b = calculate(target: item.1, bar: safeBar, available: available)
            if let existingIdx = result.firstIndex(where: { abs($0.weight - b.actual) < 0.01 }) {
                if item.0 == "Рабочий" {
                    result[existingIdx] = WarmupStep(id: result[existingIdx].id, label: item.0, weight: b.actual, perSide: b.perSide)
                }
                continue
            }
            result.append(WarmupStep(id: idx, label: item.0, weight: b.actual, perSide: b.perSide))
        }
        return result
    }

    static func formatPerSide(_ plates: [Double], bar: Double = 20) -> String {
        guard !plates.isEmpty else { return bar > 0 ? L("Только гриф") : L("Без блинов") }
        return plates.map { WeightFormat.plain($0) }.joined(separator: " + ") + " " + L("кг")
    }

    /// Определяет, выполняется ли упражнение со штангой / EZ-грифом / в Смите.
    static func isBarbellExercise(name: String, custom: [LibraryExercise] = []) -> Bool {
        if let entry = ExerciseLibrary.find(named: name, custom: custom) {
            switch entry.equipment.lowercased() {
            case "barbell", "ez", "smith": return true
            case "dumbbell", "cable", "machine", "body", "kettlebell", "band": return false
            default: break
            }
        }
        let norm = ExerciseLibrary.normalized(name)
        let excluded = ["гантел", "блок", "кроссовер", "тренажер", "гир", "отжимани", "подтягиван", "планк", "махи", "dumbbell", "cable", "machine"]
        if excluded.contains(where: { norm.contains($0) }) { return false }
        let included = ["штанг", "гриф", "жим лежа", "присед", "становая", "румынск", "армейск", "французск", "смит", "barbell", "squat", "deadlift", "bench press"]
        return included.contains(where: { norm.contains($0) })
    }

    /// Компактная подсказка раскладки блинов на одну сторону грифа для панели над клавиатурой.
    static func compactPerSideHint(
        weight: Double,
        exerciseName: String,
        bar: Double = savedBarWeight,
        available: [Double] = Array(savedEnabledPlates),
        custom: [LibraryExercise] = []
    ) -> String? {
        guard isBarbellExercise(name: exerciseName, custom: custom),
              weight.isFinite,
              weight > 0 else { return nil }
        let b = calculate(target: weight, bar: bar, available: available)
        guard weight + 0.001 >= b.bar else { return nil }
        guard !b.perSide.isEmpty else {
            return b.bar > 0 ? L("гриф") : nil
        }
        let core: String
        if b.perSide.count <= 4 {
            core = b.perSide.map { WeightFormat.plain($0) }.joined(separator: " + ")
        } else {
            var groups: [(Double, Int)] = []
            for p in b.perSide {
                if let last = groups.last, abs(last.0 - p) < 0.001 {
                    groups[groups.count - 1] = (last.0, last.1 + 1)
                } else {
                    groups.append((p, 1))
                }
            }
            core = groups.map { plate, count in
                let label = WeightFormat.plain(plate)
                return count > 1 ? "\(label)×\(count)" : label
            }.joined(separator: " + ")
        }
        return abs(b.remainder) >= 0.05 ? "≈" + core : core
    }
}
