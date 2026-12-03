import XCTest

/// A scripted walk through the app, recorded by CI as a video so the animations can be reviewed in motion.
/// Kept apart from the functional suite: it asserts little and paces itself for the camera.
final class DemoTour: XCTestCase {
    func testTour() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest", "-fixedNow", "2026-12-10T18:30", "-seedDemo", "-pro"]
        app.launch()
        XCTAssertTrue(app.buttons["quickAdd"].waitForExistence(timeout: 40))
        sleep(4)                                  // drop fills, waves settle

        // Log an expense: the drop drains and reacts.
        app.buttons["quickAdd"].tap()
        let field = app.descendants(matching: .any)["expenseText"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        if app.buttons["Continue"].waitForExistence(timeout: 2) { app.buttons["Continue"].tap() }
        field.typeText("סושי 64")
        sleep(2)
        app.buttons["saveExpense"].tap()
        sleep(5)

        // A big one: tips into "over" and rebalances tomorrow.
        app.buttons["quickAdd"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("מעיל 300")
        sleep(1)
        app.buttons["saveExpense"].tap()
        sleep(5)

        // What-if.
        app.buttons["whatIf"].tap()
        let what = app.descendants(matching: .any)["whatIfText"].firstMatch
        if what.waitForExistence(timeout: 10) {
            what.typeText("אוזניות 349")
            sleep(4)
            app.buttons["whatIfSleep"].tap()
            sleep(3)
        }

        // Scroll the Today screen, then visit the other tabs.
        app.swipeUp(velocity: .slow); sleep(2)
        app.swipeDown(velocity: .slow); sleep(1)
        for name in ["יומן", "תובנות", "תכנון"] {
            let b = app.tabBars.buttons[name]
            if !b.waitForExistence(timeout: 3) { app.swipeDown() }
            if b.waitForExistence(timeout: 5) { b.tap() }
            sleep(3)
            app.swipeUp(velocity: .slow); sleep(2)
            app.swipeDown(velocity: .slow); sleep(1)
        }
        let home = app.tabBars.buttons["היום"]
        if !home.waitForExistence(timeout: 3) { app.swipeDown() }
        if home.waitForExistence(timeout: 5) { home.tap() }
        sleep(3)
    }
}
