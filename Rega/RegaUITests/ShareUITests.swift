import XCTest

/// Drives the real share extension through the system share sheet: text shared from an item goes through
/// RegaShare, lands in the App Group inbox and is imported exactly once.
final class ShareUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func shot(_ name: String) {
        usleep(600_000)
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func testShareSheetSavesThroughTheExtensionAndImportsOnce() {
        let hebrew = ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]
        var app = XCUIApplication()
        app.launchArguments = ["-resetData", "-seedDemo"] + hebrew
        app.launch()
        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(el(app, "items.row").waitForExistence(timeout: 15))
        let before = app.descendants(matching: .any).matching(identifier: "items.row").count
        el(app, "items.row").tap()
        XCTAssertTrue(el(app, "detail.more").waitForExistence(timeout: 10))
        el(app, "detail.more").tap()
        let share = app.buttons["שיתוף"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        share.tap()

        // The extension is listed in the share sheet under the app's display name.
        let target = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR label == %@", "רגע", "Rega")).firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 15), "the share extension is not offered in the share sheet")
        shot("30-share-sheet")
        target.tap()
        let save = el(app, "share.save")
        XCTAssertTrue(save.waitForExistence(timeout: 15), "the extension UI did not appear")
        shot("31-share-extension")
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 15))

        // Reopen twice: the capture is imported once, not twice.
        for _ in 0..<2 {
            app.terminate()
            app = XCUIApplication()
            app.launchArguments = hebrew
            app.launch()
            app.tabBars.buttons.element(boundBy: 1).tap()
            XCTAssertTrue(el(app, "items.row").waitForExistence(timeout: 15))
            let rows = app.descendants(matching: .any).matching(identifier: "items.row")
            let deadline = Date().addingTimeInterval(8)
            while rows.count != before + 1 && Date() < deadline { usleep(300_000) }
            usleep(1_000_000) // a late duplicate would show up here
            XCTAssertEqual(rows.count, before + 1)
        }
        shot("32-list-after-share")
    }
}
