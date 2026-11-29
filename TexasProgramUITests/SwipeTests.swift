import XCTest

final class SwipeTests: XCTestCase {
    private let app = XCUIApplication()

    @MainActor
    func testWorkoutSheetsDismissWithRealGestures() {
        continueAfterFailure = false
        app.launchArguments = ["--verify-swipe"]
        app.launch()
        let calendarTitle = app.staticTexts["Твоя серия"].firstMatch
        let exercisesTitle = app.navigationBars["Упражнения"].firstMatch
        let goalTitle = app.navigationBars["Цель"].firstMatch

        open("Серия активностей", expecting: calendarTitle)
        let previous = app.buttons["Прошлый месяц"]
        let next = app.buttons["Следующий месяц"]
        XCTAssertFalse(next.isEnabled)
        previous.tap()
        XCTAssertTrue(next.isEnabled)
        next.tap()
        XCTAssertFalse(next.isEnabled)
        drag(from: CGVector(dx: 0.36, dy: 0.58), to: CGVector(dx: 0.48, dy: 0.58), velocity: .slow)
        XCTAssertTrue(calendarTitle.exists)
        drag(from: CGVector(dx: 0.31, dy: 0.56), to: CGVector(dx: 0.90, dy: 0.56), velocity: .slow)
        assertGone(calendarTitle)

        open("Упражнения", expecting: exercisesTitle)
        drag(from: CGVector(dx: 0.30, dy: 0.56), to: CGVector(dx: 0.90, dy: 0.56), velocity: .slow)
        assertGone(exercisesTitle)

        open("Цель", expecting: goalTitle)
        drag(from: CGVector(dx: 0.06, dy: 0.74), to: CGVector(dx: 0.93, dy: 0.74), velocity: .slow)
        assertGone(goalTitle)

        open("Серия активностей", expecting: calendarTitle)
        drag(from: CGVector(dx: 0.49, dy: 0.27), to: CGVector(dx: 0.49, dy: 0.91), velocity: .slow)
        assertGone(calendarTitle)
        XCTAssertTrue(app.staticTexts["Серия активностей"].firstMatch.isHittable)
    }

    @MainActor
    private func open(_ title: String, expecting presented: XCUIElement) {
        let card = app.staticTexts[title].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 8))
        card.tap()
        XCTAssertTrue(presented.waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 0.5)
    }

    @MainActor
    private func drag(from start: CGVector, to end: CGVector, velocity: XCUIGestureVelocity) {
        app.coordinate(withNormalizedOffset: start)
            .press(forDuration: 0.08, thenDragTo: app.coordinate(withNormalizedOffset: end),
                   withVelocity: velocity, thenHoldForDuration: 0.12)
    }

    @MainActor
    private func assertGone(_ element: XCUIElement) {
        let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        wait(for: [closed], timeout: 8)
    }
}
