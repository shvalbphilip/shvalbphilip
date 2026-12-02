import XCTest

final class FlowUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest", "-fixedNow", "2026-12-10T18:30"] + extra
        app.launch()
        return app
    }

    func testTodayAndAddExpense() {
        let app = launch(["-seedDemo", "-pro"])
        XCTAssertTrue(app.buttons["addExpense"].waitForExistence(timeout: 30))
        sleep(2)
        shot("01-today-he")
        app.buttons["addExpense"].tap()
        let field = app.textFields["expenseText"].exists ? app.textFields["expenseText"] : app.textViews["expenseText"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.typeText("סושי 64")
        sleep(1)
        shot("02-add-he")
        app.buttons["saveExpense"].tap()
        sleep(3)
        shot("03-today-after-add")
        app.tabBars.buttons.element(boundBy: 1).tap()
        sleep(1)
        shot("04-log")
    }
}
