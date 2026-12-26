import XCTest

final class LauncherTests: XCTestCase {
    @MainActor
    func testLocalScreensWithoutLoadingGame() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["play"].isHittable)
        XCTAssertTrue(app.webViews.count == 0)
        app.buttons["bookmarks"].tap()
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 5))
        app.buttons["done"].tap()
        app.buttons["cache"].tap()
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 5))
        for _ in 0..<4 where !app.buttons["clearCache"].exists { app.swipeUp() }
        XCTAssertTrue(app.buttons["clearCache"].waitForExistence(timeout: 5))
        app.buttons["done"].tap()
        app.buttons["about"].tap()
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout: 5))
        app.buttons["done"].tap()
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.webViews.count == 0)
    }
}
