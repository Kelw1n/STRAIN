import Foundation

enum HomePhase: Equatable {
    case ongoing, planned, finished, rest

    static func resolve(running: Bool, scheduled: Bool, completedToday: Bool, paused: Bool) -> Self {
        if running { return .ongoing }
        if completedToday { return .finished }
        return scheduled && !paused ? .planned : .rest
    }
}

struct LoadAdvice: Codable, Equatable, Sendable {
    struct Sample {
        let date: Date
        let loads: [Double]
        let reps: [Int]
        let effort: Int?
    }
    let base: Double
    let proposed: Double
    let easing: Bool
    var accepted = false

    static func recommend(history: [Sample], count: Int, target: Int, step: Double,
                          now: Date, calendar: Calendar = .current) -> Self? {
        guard count > 0, target > 0, step.isFinite, step > 0 else { return nil }
        let recent = history.filter { $0.date <= now }.sorted { $0.date < $1.date }.suffix(3)
        guard recent.count == 3, let first = recent.first, let last = recent.last,
              let base = first.loads.first, base > 0, base.isFinite,
              Set(recent.map { calendar.startOfDay(for: $0.date) }).count == 3,
              let cutoff = calendar.date(byAdding: .day, value: -21, to: now), last.date >= cutoff,
              recent.allSatisfy({ day in
                  day.loads.count == count && day.reps.count == count &&
                  day.loads.allSatisfy { abs($0 - base) < 0.001 } &&
                  day.reps.allSatisfy { $0 >= target } &&
                  (day.effort.map { (1...8).contains($0) } ?? true)
              }) else { return nil }
        let proposed = ((base + step) * 100).rounded() / 100
        guard proposed > base, proposed <= 1000 else { return nil }
        let scores = recent.compactMap(\.effort)
        let easing = scores.count == 3 && scores[0] >= scores[1] && scores[1] >= scores[2] && scores[2] < scores[0]
        return Self(base: base, proposed: proposed, easing: easing)
    }
}
