import XCTest

final class SwipeTests: XCTestCase {
    @MainActor
    func testLensDragCommitsOnce() {
        let app = XCUIApplication()
        app.launchArguments = ["--verify-swipe"]
        app.launch()
        let state = app.staticTexts["selection"]
        XCTAssertTrue(state.waitForExistence(timeout: 6))
        let frame = app.frame
        let first = app.buttons["Главное"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 6))
        let y = first.frame.midY
        func point(_ index: Int) -> XCUICoordinate {
            let x = 14 + (frame.width - 28) * (CGFloat(index) + 0.5) / 6
            return app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
        }
        point(0).press(forDuration: 0.6, thenDragTo: point(4), withVelocity: .slow, thenHoldForDuration: 0.7)
        XCTAssertEqual(state.label, "4 / 1 / 0")
        point(4).tap()
        XCTAssertEqual(state.label, "4 / 1 / 1")
        point(4).press(forDuration: 0.35, thenDragTo: point(0), withVelocity: .slow, thenHoldForDuration: 0.6)
        XCTAssertEqual(state.label, "0 / 2 / 1")
    }
}
