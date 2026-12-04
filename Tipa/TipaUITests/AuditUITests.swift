import XCTest

/// Runs Apple's built-in accessibility audit on the main screens and records what it reports.
/// It never fails the run by itself: the findings are written to the log (lines starting "A11Y|")
/// and published with the evidence, so they can be read and fixed one by one.
final class AuditUITests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private func name(_ t: XCUIAccessibilityAuditType) -> String {
        var parts: [String] = []
        if t.contains(.contrast) { parts.append("contrast") }
        if t.contains(.elementDetection) { parts.append("elementDetection") }
        if t.contains(.hitRegion) { parts.append("hitRegion") }
        if t.contains(.sufficientElementDescription) { parts.append("description") }
        if t.contains(.dynamicType) { parts.append("dynamicType") }
        if t.contains(.textClipped) { parts.append("textClipped") }
        if t.contains(.trait) { parts.append("trait") }
        return parts.isEmpty ? "other" : parts.joined(separator: "+")
    }

    private func audit(_ app: XCUIApplication, _ screen: String) {
        var count = 0
        do {
            try app.performAccessibilityAudit(for: [.contrast, .hitRegion, .sufficientElementDescription, .dynamicType, .textClipped, .trait]) { issue in
                count += 1
                let el = issue.element
                let who = el.map { "\($0.elementType.rawValue):\($0.identifier.isEmpty ? $0.label : $0.identifier)" } ?? "-"
                print("A11Y|\(screen)|\(self.name(issue.auditType))|\(who.prefix(70))|\(issue.compactDescription)")
                return true   // recorded, not failed
            }
            print("A11Y|\(screen)|TOTAL|\(count)|")
        } catch {
            print("A11Y|\(screen)|ERROR|-|\(error.localizedDescription.prefix(120))")
        }
    }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest", "-fixedNow", "2026-12-10T18:30", "-seedDemo", "-pro"] + extra
        app.launch()
        XCTAssertTrue(app.buttons["addExpense"].waitForExistence(timeout: 40))
        sleep(2)
        return app
    }

    func testAuditMainScreens() {
        let app = launch([])
        audit(app, "today")
        for (title, screen) in [("יומן", "log"), ("תובנות", "insights"), ("תכנון", "plan")] {
            let b = app.tabBars.buttons[title]
            if b.waitForExistence(timeout: 5) { b.tap(); sleep(2); audit(app, screen) }
        }
        app.tabBars.buttons["היום"].tap()
        app.buttons["addExpense"].tap()
        sleep(2)
        audit(app, "add-sheet")
    }

    func testAuditDarkAndEnglish() {
        let app = launch(["-dark", "-lang", "en"])
        audit(app, "today-dark-en")
        app.buttons["openSettings"].tap()
        sleep(2)
        audit(app, "settings-dark-en")
    }
}
