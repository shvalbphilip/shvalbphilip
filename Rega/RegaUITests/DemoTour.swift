import XCTest

/// A paced walk through the core loop, recorded by CI as the demo video. Not part of the pass/fail suite.
final class DemoTour: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private var app: XCUIApplication!
    private func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    private func pause(_ seconds: Double) { usleep(UInt32(seconds * 1_000_000)) }
    private func tap(_ id: String, wait: Double = 1.2) {
        let e = el(id)
        guard e.waitForExistence(timeout: 10) else { return }
        e.tap()
        pause(wait)
    }

    func testTour() {
        app = XCUIApplication()
        app.launchArguments = ["-resetData", "-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]
        app.launch()
        _ = el("add.button").waitForExistence(timeout: 20)
        pause(2.5)

        // Save a thought.
        tap("add.button")
        let field = el("capture.text")
        _ = field.waitForExistence(timeout: 10)
        field.tap()
        if app.buttons["Continue"].waitForExistence(timeout: 1) { app.buttons["Continue"].tap() }
        field.typeText("החלטתי לפתוח את הריל בהכנת קפה; הצעד הבא הוא לצלם שלוש פתיחות")
        pause(1.5)
        for label in ["להגדיר כצעד הבא", "לשמור כהחלטה"] {
            let b = app.buttons[label].firstMatch
            if b.waitForExistence(timeout: 6) { b.tap(); pause(1.2) }
        }
        pause(1.5)
        tap("capture.save", wait: 3)

        // Come back to it with the context.
        pause(2)
        tap("now.primaryAction", wait: 3.5)

        // Move forward: finish the step, set the next one.
        tap("detail.completeStep", wait: 2)
        let next = el("after.newStep")
        if next.waitForExistence(timeout: 8) {
            next.tap()
            next.typeText("לבחור את הפתיחה הכי טובה")
            pause(1.2)
            tap("after.saveStep", wait: 3)
        }

        // Leave a marker for next time.
        tap("detail.stopNote", wait: 1.2)
        let stop = el("stop.text")
        if stop.waitForExistence(timeout: 6) {
            stop.tap()
            stop.typeText("צילמתי שלוש, השנייה הכי טבעית")
            pause(1)
            tap("stop.save", wait: 3)
        }

        // Back to "עכשיו", then the list, then dark mode.
        app.navigationBars.buttons.firstMatch.tap()
        pause(3)
        tap("now.time.10", wait: 2)
        tap("now.time.any", wait: 1.5)
        app.tabBars.buttons.element(boundBy: 1).tap()
        pause(2.5)
        tap("settings.button", wait: 1.5)
        let dark = app.buttons["כהה"].firstMatch
        if dark.waitForExistence(timeout: 5) { dark.tap(); pause(2) }
        tap("settings.done", wait: 2)
        app.tabBars.buttons.element(boundBy: 0).tap()
        pause(4)
    }
}
