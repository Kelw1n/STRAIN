import XCTest
#if canImport(TexasProgram)
@testable import TexasProgram
#endif

final class SessionGuidanceTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func testHome() {
        for mask in 0..<16 {
            let active = mask & 1 != 0
            let scheduled = mask & 2 != 0
            let finished = mask & 4 != 0
            let paused = mask & 8 != 0
            let phase = HomePhase.resolve(running: active, scheduled: scheduled, completedToday: finished, paused: paused)
            if active { XCTAssertEqual(phase, .ongoing) }
            else if finished { XCTAssertEqual(phase, .finished) }
            else if paused || !scheduled { XCTAssertEqual(phase, .rest) }
            else { XCTAssertEqual(phase, .planned) }
        }
    }
    private func session(_ days: Int, _ score: Int? = nil, _ reps: [Int] = [5,5,5], _ weights: [Double] = [100,100,100]) -> LoadAdvice.Sample {
        .init(date: now.addingTimeInterval(-86400 * Double(days)), loads: weights, reps: reps, effort: score)
    }
    private func advice(_ samples: [LoadAdvice.Sample], step: Double = 2.5) -> LoadAdvice? {
        LoadAdvice.recommend(history: samples, count: 3, target: 5, step: step, now: now)
    }
    func testProgression() throws {
        let easy = [session(1,6), session(8,8), session(4,7)]
        let result = try XCTUnwrap(advice(easy))
        XCTAssertEqual(result.proposed, 102.5)
        XCTAssertFalse(result.accepted)
        XCTAssertTrue(result.easing)
        XCTAssertEqual(advice(easy, step: 1.25)?.proposed, 101.25)
        XCTAssertEqual(advice([session(1),session(2),session(3)])?.easing, false)
        XCTAssertEqual(try JSONDecoder().decode(LoadAdvice.self, from: JSONEncoder().encode(result)), result)
    }
    func testRejectsUnreliableProgress() {
        let past = [session(8), session(4)]
        XCTAssertNil(advice(past))
        for bad in [session(1,9),session(1,10),session(1,6,[5,4,5]),session(1,6,[5,5],[100,100]),
                    session(1,6,[5,5,5],[100,80,100]),session(4),session(-1)] {
            XCTAssertNil(advice(past + [bad]))
        }
        XCTAssertNil(advice([session(30),session(27),session(23)]))
        XCTAssertNil(advice(past + [session(1)], step: 0))
        XCTAssertNil(advice(past + [session(1)], step: .infinity))
    }
}

#if canImport(TexasProgram)
@MainActor
final class BetaSessionIntegrationTests: XCTestCase {
    func testConfirmationAndUndoSurviveRestore() throws {
        let profile = ProgramProfile(input: .demo)
        let manager = WorkoutSessionManager.shared
        manager.forgetForTesting()
        defer { manager.discardWorkout(profile: profile); manager.forgetForTesting() }
        let name = "Жим штанги лёжа"
        let now = Date.now
        profile.setWeightStep(2.5, for: name)
        let exercise = ExercisePrescription(name: name, sets: 3, reps: "5", load: .kilograms(100))
        for offset in [9,6,3] {
            let date = now.addingTimeInterval(-Double(offset) * 86400)
            let workout = profile.startFreeWorkout(title: "Жим", exercises: [exercise], now: date)
            for i in 0..<3 {
                profile.recordSet(week: 0, day: workout.day.number, exercise: workout.day.exercises[0], index: i, reps: 5, weight: 100)
            }
            profile.setFreeCompleted(workout.day.number, true, now: date, effort: "7/10")
        }
        let workout = profile.startFreeWorkout(title: "Сегодня", exercises: [exercise], now: now)
        let log = profile.setLog
        manager.startWorkout(workout: workout, profile: profile, now: now)
        let first = try XCTUnwrap(manager.exercises.first)
        let advice = try XCTUnwrap(first.visibleAdvice)
        XCTAssertEqual(first.sets.map(\.weight), [100,100,100])
        XCTAssertTrue(manager.toggleAdvice(id: first.id, expected: advice, profile: profile))
        XCTAssertFalse(manager.toggleAdvice(id: first.id, expected: advice, profile: profile))
        manager.forgetForTesting()
        manager.restoreIfNeeded(for: profile)
        let resumed = try XCTUnwrap(manager.exercises.first)
        XCTAssertEqual(resumed.sets.map(\.weight), [102.5,102.5,102.5])
        let applied = try XCTUnwrap(resumed.visibleAdvice)
        XCTAssertTrue(manager.toggleAdvice(id: first.id, expected: applied, profile: profile))
        XCTAssertEqual(manager.exercises.first?.sets.map(\.weight), [100,100,100])
        manager.setWeight(98, exIdx: 0, sIdx: 0, profile: profile)
        XCTAssertFalse(manager.toggleAdvice(id: first.id, expected: advice, profile: profile))
        XCTAssertEqual(profile.setLog, log)
    }
}
#endif
