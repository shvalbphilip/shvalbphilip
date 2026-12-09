import XCTest

/// End-to-end flows through the real UI on the simulator. Screenshots are kept as evidence.
final class FlowUITests: XCTestCase {
    static let sentence = "החלטתי לפתוח את הריל בהכנת קפה; הצעד הבא הוא לצלם שלוש פתיחות"

    override func setUp() { continueAfterFailure = false }

    @discardableResult
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        // The simulator defaults to English; the product is Hebrew-first, so flows run in Hebrew unless a test says otherwise.
        let language = extra.contains("-AppleLanguages") ? [] : ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]
        app.launchArguments = extra + language
        app.launch()
        return app
    }

    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func waitFor(_ e: XCUIElement, _ t: TimeInterval = 15, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(e.waitForExistence(timeout: t), "missing \(e)", file: file, line: line)
    }

    private func tap(_ app: XCUIApplication, _ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let e = el(app, id)
        waitFor(e, file: file, line: line)
        e.tap()
    }

    private func type(_ app: XCUIApplication, _ id: String, _ text: String) {
        let field = el(app, id)
        waitFor(field)
        field.tap()
        // First keyboard appearance on a fresh simulator can show a one-time system tip.
        if app.buttons["Continue"].waitForExistence(timeout: 1) { app.buttons["Continue"].tap() }
        field.typeText(text)
    }

    private func shot(_ name: String) {
        usleep(600_000)
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func text(of e: XCUIElement) -> String { e.label.isEmpty ? (e.value as? String ?? "") : e.label }

    /// Criteria 1, 2, 4, 5: clean install → save a Hebrew thought in under 30 s with no permission prompt,
    /// relaunch, see exactly the decision and the step, complete it, set a new step, finish the item.
    func testCaptureRelaunchContinueAndFinish() {
        let started = Date()
        var app = launch(["-resetData"])
        waitFor(el(app, "add.button"))
        shot("01-now-empty-light")
        tap(app, "add.button")
        type(app, "capture.text", Self.sentence)
        let acceptStep = app.buttons["להגדיר כצעד הבא"].firstMatch
        waitFor(acceptStep, 8)
        acceptStep.tap()
        let acceptDecision = app.buttons["לשמור כהחלטה"].firstMatch
        waitFor(acceptDecision, 8)
        acceptDecision.tap()
        shot("02-capture-light")
        tap(app, "capture.save")
        waitFor(el(app, "now.primaryCard"))
        let seconds = Date().timeIntervalSince(started)
        print("MEASURE full-sentence-with-two-hints-seconds=\(String(format: "%.1f", seconds))")
        XCTAssertFalse(XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch.exists,
                       "no permission prompt may appear for a text capture")

        // Quit and reopen: everything must still be there.
        app.terminate()
        app = launch()
        waitFor(el(app, "now.primaryCard"))
        shot("03-now-light")
        tap(app, "now.primaryAction")
        let marker = el(app, "detail.marker")
        waitFor(marker)
        XCTAssertTrue(text(of: marker).contains("לפתוח את הריל בהכנת קפה"), "marker was: \(text(of: marker))")
        let step = el(app, "detail.nextStep")
        waitFor(step)
        XCTAssertEqual(text(of: step), "לצלם שלוש פתיחות")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", Self.sentence)).firstMatch.exists
                      || app.textViews.containing(NSPredicate(format: "value CONTAINS %@", Self.sentence)).firstMatch.exists
                      || el(app, "detail.source").exists, "the original text must be shown as the source")
        shot("04-detail-light")

        // Complete the step and set the next one in the same item.
        tap(app, "detail.completeStep")
        waitFor(el(app, "after.newStep"))
        shot("05-after-step-light")
        type(app, "after.newStep", "לבחור את הפתיחה הכי טובה")
        tap(app, "after.saveStep")
        let newStep = el(app, "detail.nextStep")
        waitFor(newStep)
        XCTAssertEqual(text(of: newStep), "לבחור את הפתיחה הכי טובה")

        // Complete again, then finish the whole item.
        tap(app, "detail.completeStep")
        tap(app, "after.finish")
        app.terminate()
        app = launch()
        app.tabBars.buttons.element(boundBy: 1).tap()
        tap(app, "items.filter.done")
        waitFor(el(app, "items.row"))
        shot("06-list-done-light")
    }

    /// Criterion 1 measured on its own: clean install → a short Hebrew note saved, driven by automation.
    func testFirstSaveTiming() {
        let started = Date()
        let app = launch(["-resetData"])
        waitFor(el(app, "add.button"))
        let ready = Date().timeIntervalSince(started)
        tap(app, "add.button")
        type(app, "capture.text", "לקנות חלב בדרך הביתה")
        tap(app, "capture.save")
        XCTAssertTrue(el(app, "capture.save").waitForNonExistence(timeout: 10))
        let total = Date().timeIntervalSince(started)
        print("MEASURE launch-to-ready=\(String(format: "%.1f", ready))s first-save-total=\(String(format: "%.1f", total))s taps=2")
        XCTAssertLessThan(total, 30, "first save from a clean install should take under 30 s")
        XCTAssertFalse(XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch.exists)
        app.tabBars.buttons.element(boundBy: 1).tap()
        waitFor(el(app, "items.row"))
    }

    /// Criterion 9: main screens in dark, large text and English, on sample data.
    func testScreensDark() {
        let app = launch(["-resetData", "-seedDemo", "-appearance", "dark"])
        tour(app, suffix: "dark")
    }

    func testScreensLargeText() {
        let app = launch(["-resetData", "-seedDemo", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        tour(app, suffix: "large-text")
    }

    func testScreensEnglish() {
        let app = launch(["-resetData", "-seedDemo", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        waitFor(el(app, "now.primaryCard"))
        shot("20-now-english")
        app.tabBars.buttons.element(boundBy: 1).tap()
        waitFor(el(app, "items.row"))
        shot("21-list-english")
    }

    private func tour(_ app: XCUIApplication, suffix: String) {
        waitFor(el(app, "now.primaryCard"))
        shot("10-now-\(suffix)")
        tap(app, "now.primaryAction")
        waitFor(el(app, "detail.title"))
        shot("11-detail-\(suffix)")
        app.navigationBars.buttons.firstMatch.tap()
        app.tabBars.buttons.element(boundBy: 1).tap()
        waitFor(el(app, "items.row"))
        shot("12-list-\(suffix)")
        tap(app, "add.button")
        type(app, "capture.text", "לבדוק את ההצעה מ-Wolt עד 14.3, בערך 120 ₪ https://example.com/offer")
        shot("13-capture-\(suffix)")
        tap(app, "capture.save")
        tap(app, "settings.button")
        waitFor(el(app, "settings.done"))
        shot("14-settings-\(suffix)")
    }
}
