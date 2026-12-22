import XCTest
#if canImport(TexasProgram)
@testable import TexasProgram
#endif

final class BetaProgressTests: XCTestCase {
    func testGoals() {
        let start = Date(timeIntervalSince1970: 0)
        let g = BetaGoal(kind: .mass, initial: 80, target: 75, start: start)
        XCTAssertEqual(g.progress(78), 0.4)
        XCTAssertEqual(g.progress(83), 0)
        XCTAssertEqual(g.progress(74), 1)
        XCTAssertEqual(g.milestone(75.3), 75)
        XCTAssertNil(g.forecast(79, at: start))
        XCTAssertNil(g.forecast(82, at: start.addingTimeInterval(10*86400)))
        XCTAssertEqual(g.forecast(79, at: start.addingTimeInterval(10*86400)), start.addingTimeInterval(50*86400))
        let bench = BetaGoal(kind: .bench, initial: 80, target: 100, start: start)
        XCTAssertEqual(bench.milestone(95), 97.5)
        XCTAssertEqual(bench.progress(90), 0.5)
    }

    func testSeason() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let date = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29))!
        let range = BetaSeason.interval(date, calendar: calendar)
        XCTAssertTrue(range.contains(date))
        XCTAssertEqual(calendar.dateComponents([.day], from: range.start, to: range.end).day, 30)
        XCTAssertEqual(BetaSeason.interval(range.end, calendar: calendar).start, range.end)
        XCTAssertEqual(BetaSeason.points(days: [-1,0,1,2,3,7,30], improved: false, metGoal: true), 50)
        XCTAssertEqual(BetaSeason.points(days: Set(0..<30), improved: true, metGoal: true), 160)
        XCTAssertEqual(BetaSeason.tier(160), 5)
    }

    func testResultCodes() {
        let row = BetaFriend(name: "Друг", score: 50, season: "A")
        XCTAssertEqual(BetaFriend(code: row.code, season: "A")?.score, 50)
        XCTAssertNil(BetaFriend(code: row.code, season: "B"))
        XCTAssertNil(BetaFriend(code: "STRAIN32|A|170|User", season: "A"))
        XCTAssertNil(BetaFriend(code: "STRAIN32|A|-10|User", season: "A"))
    }
}
