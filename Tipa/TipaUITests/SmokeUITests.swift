import XCTest

/// End-to-end flows driven through the real UI on the simulator. Each test also captures screenshots as evidence.
final class FlowUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @discardableResult
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest", "-fixedNow", "2026-12-10T18:30"] + extra
        app.launch()
        return app
    }

    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func waitFor(_ e: XCUIElement, _ t: TimeInterval = 15, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(e.waitForExistence(timeout: t), "missing \(e)", file: file, line: line)
    }

    private func tab(_ app: XCUIApplication, _ he: String) {
        let b = app.tabBars.buttons[he]
        // The tab bar minimizes while scrolling down; scroll back to expand it.
        for _ in 0..<3 where !(b.waitForExistence(timeout: 3) && b.isHittable) { app.swipeDown() }
        waitFor(b)
        b.tap()
    }

    private func typeExpense(_ app: XCUIApplication, _ text: String) {
        let field = el(app, "expenseText")
        waitFor(field)
        field.tap()
        // First keyboard appearance on a fresh simulator shows a one-time system tip.
        if app.buttons["Continue"].waitForExistence(timeout: 1) { app.buttons["Continue"].tap() }
        field.typeText(text)
    }

    /// Scrolls until the element sits comfortably inside the visible area (clear of the nav bar and tab bar).
    private func reveal(_ app: XCUIApplication, _ e: XCUIElement) {
        let h = app.windows.firstMatch.frame.height
        for _ in 0..<8 {
            if e.exists {
                let y = e.frame.midY
                if y > 170 && y < h - 220 { return }
                let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                let dy: CGFloat = y <= 170 ? 0.22 : -0.22
                from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5 + dy)))
            } else {
                app.swipeUp(velocity: .slow)
            }
            usleep(400_000)
        }
    }

    /// Turns a SwiftUI Toggle on. The accessibility element spans the whole row, while only the knob reacts to taps,
    /// and the knob sits on the trailing side, which flips with layout direction.
    private func turnOn(_ app: XCUIApplication, _ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let sw = app.switches[id].firstMatch
        waitFor(sw, file: file, line: line)
        func isOn() -> Bool { (sw.value as? String) == "1" }
        // The switches of a sheet sit below the keyboard while a text field is being edited.
        if app.keyboards.firstMatch.exists {
            app.swipeUp(velocity: .slow)
            usleep(900_000)
        }
        if !sw.isHittable { reveal(app, sw) }
        for dx in [0.5, 0.08, 0.92] where !isOn() {
            sw.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.5)).tap()
            usleep(600_000)
        }
        XCTAssertTrue(isOn(), "could not turn on \(id)", file: file, line: line)
    }

    private func dropLabel(_ app: XCUIApplication) -> String { el(app, "drop").label }

    // MARK: Flows

    func test01Onboarding() {
        let app = launch()
        waitFor(app.buttons["onboardingNext"], 30)
        sleep(2)
        shot("10-onboarding-welcome")
        app.buttons["onboardingNext"].tap()
        waitFor(el(app, "onboardingBudget"))
        app.buttons["payday-10"].tap()
        sleep(1)
        XCTAssertTrue(el(app, "perDay").label.contains("129"), "4000 over a 31-day cycle = 129/day, got \(el(app, "perDay").label)")
        shot("11-onboarding-budget")
        app.buttons["onboardingNext"].tap()
        waitFor(el(app, "onboardingReminder"))
        shot("12-onboarding-reminder")
        app.buttons["onboardingNext"].tap()
        waitFor(app.buttons["addExpense"])
        sleep(2)
        shot("13-today-empty")
        // No-spend day ritual starts the streak.
        let close = app.buttons["closeDay"]
        if !close.isHittable { app.swipeUp() }
        waitFor(close)
        close.tap()
        sleep(1)
        XCTAssertFalse(app.buttons["closeDay"].exists)
        app.swipeDown()
        XCTAssertTrue(el(app, "streak").label.contains("1"), "streak should be 1, got \(el(app, "streak").label)")
    }

    func test02TodayAddExpenseAndLog() {
        let app = launch(["-seedDemo", "-pro"])
        waitFor(app.buttons["addExpense"], 30)
        sleep(2)
        XCTAssertTrue(dropLabel(app).contains("76"), "expected 76 left, got \(dropLabel(app))")
        shot("01-today-he")
        app.buttons["addExpense"].tap()
        typeExpense(app, "סושי 64")
        sleep(1)
        XCTAssertTrue(el(app, "parsedAmount").label.contains("64"))
        XCTAssertTrue(app.buttons["cat-eatout"].isSelected, "sushi should auto-categorise as eating out")
        shot("02-add-he")
        app.buttons["saveExpense"].tap()
        sleep(3)
        XCTAssertTrue(dropLabel(app).contains("12"), "expected 12 left after spending 64, got \(dropLabel(app))")
        shot("03-today-after-add")
        tab(app, "יומן")
        waitFor(app.staticTexts["סושי"])
        shot("04-log")
    }

    func test03QuickAddBarOverspendAndUndo() {
        let app = launch(["-seedDemo", "-pro"])
        waitFor(app.buttons["quickAdd"], 30)
        app.buttons["quickAdd"].tap()
        typeExpense(app, "jacket 300")
        app.buttons["saveExpense"].tap()
        sleep(3)
        XCTAssertTrue(dropLabel(app).contains("224"), "expected over by 224, got \(dropLabel(app))")
        shot("05-today-over")
        // Delete it from the log and undo.
        tab(app, "יומן")
        let row = app.staticTexts["jacket"].firstMatch
        waitFor(row)
        // The delete action is on the trailing edge; which physical side that is depends on layout direction.
        let del = app.buttons["מחיקה"]
        let undo = app.buttons["undoDelete"]
        let sheetDelete = app.buttons["deleteInSheet"]
        for attempt in 0..<4 where !del.exists && !undo.exists && !sheetDelete.exists {
            if attempt == 0 || attempt == 3 { row.swipeRight(velocity: .slow) } else { row.swipeLeft(velocity: .slow) }
            _ = del.waitForExistence(timeout: 2)
            shot("06a-after-swipe-\(attempt)")
        }
        if del.exists { del.tap() }
        // If the gesture landed as a tap, the edit sheet is open: delete from there instead.
        else if sheetDelete.exists { reveal(app, sheetDelete); sheetDelete.tap() }
        waitFor(undo, 5)
        shot("06-log-undo")
        app.buttons["undoDelete"].tap()
        waitFor(app.staticTexts["jacket"], 5)
    }

    func test04EditExpenseAndHold() {
        let app = launch(["-seedDemo", "-pro"])
        waitFor(app.buttons["addExpense"], 30)
        app.buttons["addExpense"].tap()
        typeExpense(app, "deposit 50")
        turnOn(app, "holdToggle")
        shot("02b-hold-on")
        app.buttons["saveExpense"].tap()
        sleep(2)
        XCTAssertTrue(dropLabel(app).contains("76"), "a hold must not change today's number, got \(dropLabel(app))")
        tab(app, "תכנון")
        waitFor(app.buttons["holdCharged"])
        shot("07-plan-top")
    }

    func test19PageScrollsFromTheDrop() {
        let app = launch(["-seedDemo", "-pro"])
        let drop = el(app, "drop")
        waitFor(drop, 30)
        sleep(2)
        func dragUp(from: CGFloat, to: CGFloat) {
            drop.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
                .press(forDuration: 0.05, thenDragTo: drop.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)))
            sleep(1)
        }
        // Control: a drag that starts just below the drop scrolls the page.
        var before = drop.frame.minY
        dragUp(from: 1.25, to: 0.6)
        XCTAssertLessThan(drop.frame.minY, before - 60, "control: the Today page must scroll when dragged below the drop")
        app.swipeDown(); sleep(1)
        // The case under test: the same slow drag starting on the drop itself.
        before = drop.frame.minY
        dragUp(from: 0.75, to: 0.1)
        XCTAssertLessThan(drop.frame.minY, before - 60, "a vertical drag that starts on the drop must scroll the page")
    }

    func test05Insights() {
        let app = launch(["-seedDemo", "-pro"])
        tab(app, "תובנות")
        waitFor(el(app, "paceLine"), 30)
        sleep(2)
        shot("20-insights-top")
        app.swipeUp()
        sleep(1)
        shot("21-insights-categories")
        app.swipeUp()
        app.swipeUp()
        let make = app.buttons["makeRecap"]
        waitFor(make)
        make.tap()
        waitFor(el(app, "shareRecap"))
        sleep(1)
        shot("22-insights-recap")
    }

    func test06PlanActions() {
        let app = launch(["-seedDemo", "-pro"])
        tab(app, "תכנון")
        waitFor(app.buttons["wishSkip"], 30)
        app.buttons["wishSkip"].tap()
        sleep(1)
        XCTAssertFalse(app.buttons["wishSkip"].exists, "skipped wish leaves the waiting list")
        waitFor(app.buttons["holdReleased"])
        app.buttons["holdReleased"].firstMatch.tap()
        sleep(1)
        XCTAssertEqual(app.buttons.matching(identifier: "holdReleased").count, 1, "one of two holds resolved")
        app.swipeUp()
        sleep(1)
        shot("30-plan-subscriptions")
        // Add a subscription through the form.
        let add = app.buttons["addCharge"]
        reveal(app, add)
        waitFor(add)
        add.tap()
        let name = el(app, "chargeName")
        waitFor(name)
        name.tap(); name.typeText("Netflix")
        let amount = el(app, "chargeAmount")
        amount.tap(); amount.typeText("55")
        shot("31-charge-form")
        app.buttons["formSave"].tap()
        waitFor(app.staticTexts["Netflix"])
        app.swipeUp()
        app.swipeUp()
        let pay = app.buttons["debtPay"]
        waitFor(pay)
        pay.tap()
        let dep = app.buttons["goalDeposit"].firstMatch
        waitFor(dep)
        dep.tap()
        sleep(1)
        shot("32-plan-debts-goals")
    }

    func test07WhatIfSleepOnIt() {
        let app = launch(["-seedDemo", "-pro"])
        waitFor(app.buttons["whatIf"], 30)
        app.buttons["whatIf"].tap()
        let f = el(app, "whatIfText")
        waitFor(f)
        f.typeText("guitar pedal 420")
        sleep(2)
        waitFor(el(app, "whatIfVerdict"))
        shot("40-whatif")
        app.buttons["whatIfSleep"].tap()
        sleep(1)
        shot("41-whatif-toast")
        tab(app, "תכנון")
        waitFor(app.staticTexts["guitar pedal"])
    }

    func test08SettingsLanguageSwitch() {
        let app = launch(["-seedDemo", "-pro"])
        waitFor(app.buttons["openSettings"], 30)
        app.buttons["openSettings"].tap()
        waitFor(el(app, "budgetField"))
        shot("50-settings-he")
        el(app, "languagePicker").tap()
        app.buttons["English"].tap()
        sleep(2)
        shot("51-settings-en")
        app.buttons["settingsDone"].tap()
        waitFor(app.tabBars.buttons["Today"])
        sleep(2)
        XCTAssertTrue(dropLabel(app).contains("left today"), "got \(dropLabel(app))")
        shot("52-today-en")
        app.tabBars.buttons["Plan"].tap()
        sleep(1)
        shot("53-plan-en")
    }

    func test09FreeTierGateAndPaywall() {
        let app = launch(["-seedDemo"])
        tab(app, "תובנות")
        waitFor(el(app, "paceLine"), 30)
        app.swipeUp()
        let gate = app.buttons["proGate"].firstMatch
        waitFor(gate)
        shot("60-insights-free")
        gate.tap()
        waitFor(app.buttons["buyPro"])
        waitFor(app.buttons["restorePro"])
        sleep(1)
        shot("61-paywall")
        app.buttons["closePaywall"].tap()
    }

    func test10DarkModeLargeText() {
        let app = launch(["-seedDemo", "-pro", "-dark", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"])
        waitFor(app.buttons["addExpense"], 30)
        sleep(2)
        shot("70-today-dark-large")
        tab(app, "תכנון")
        sleep(1)
        shot("72-plan-dark-large")
        tab(app, "היום")
        app.swipeUp()
        sleep(1)
        shot("71-today-dark-large-scrolled")
    }

    func test11DarkDefault() {
        let app = launch(["-seedDemo", "-pro", "-dark"])
        waitFor(app.buttons["addExpense"], 30)
        sleep(2)
        shot("73-today-dark")
        tab(app, "תובנות")
        sleep(2)
        shot("74-insights-dark")
    }

    func test12PersistenceAcrossRelaunch() {
        var app = launch(["-persist", "-wipe", "-onboarded"])
        waitFor(app.buttons["addExpense"], 30)
        app.buttons["addExpense"].tap()
        typeExpense(app, "falafel 23")
        app.buttons["saveExpense"].tap()
        sleep(2)
        app.terminate()
        sleep(2)   // let the simulator finish tearing the process down before relaunching
        app = launch(["-persist", "-onboarded"])
        waitFor(app.buttons["addExpense"], 30)
        waitFor(app.staticTexts["falafel"], 10)
        shot("80-persisted-after-relaunch")
        app.terminate()
        sleep(2)
        // Leave the simulator clean for the next test.
        app = launch(["-persist", "-wipe", "-onboarded"])
        _ = app.buttons["addExpense"].waitForExistence(timeout: 20)
        app.terminate()
    }

    func test13EmptyStates() {
        let app = launch(["-onboarded"])
        tab(app, "יומן")
        sleep(1)
        shot("90-log-empty")
        tab(app, "תובנות")
        sleep(1)
        shot("91-insights-empty")
        tab(app, "תכנון")
        sleep(1)
        shot("92-plan-empty")
    }

    func test14CycleWrapAndPastCycle() {
        let app = launch(["-seedDemo", "-pro", "-wrap"])
        waitFor(el(app, "wrapAmount"), 30)
        sleep(3)
        shot("95-cycle-wrap")
        // Move the leftover into the first savings goal.
        app.buttons["wrapToGoal"].firstMatch.tap()
        waitFor(el(app, "toast"), 5)
        shot("95b-wrap-moved-to-goal")
        tab(app, "תובנות")
        waitFor(app.buttons["prevCycle"])
        app.buttons["prevCycle"].tap()
        sleep(2)
        XCTAssertTrue(app.staticTexts["מחזור קודם"].exists)
        shot("96-insights-previous-cycle")
    }

    func test15MoneyInRaisesToday() {
        let app = launch(["-seedDemo", "-pro"])
        waitFor(app.buttons["quickAdd"], 30)
        XCTAssertTrue(dropLabel(app).contains("76"), "demo starts at 76, got \(dropLabel(app))")
        app.buttons["quickAdd"].tap()
        typeExpense(app, "+220 refund")
        sleep(1)
        shot("97-money-in-sheet")
        app.buttons["saveExpense"].tap()
        sleep(3)
        // 220 spread over the 22 days left = +10 a day.
        XCTAssertTrue(dropLabel(app).contains("86"), "expected 86 after money in, got \(dropLabel(app))")
        shot("98-today-after-money-in")
    }

    func test16ImportPastedRows() {
        let app = launch(["-onboarded"])
        waitFor(app.buttons["openSettings"], 30)
        app.buttons["openSettings"].tap()
        let open = app.buttons["openImport"]
        reveal(app, open)
        waitFor(open)
        open.tap()
        let editor = app.textViews["importText"]
        waitFor(editor)
        editor.tap()
        if app.buttons["Continue"].waitForExistence(timeout: 1) { app.buttons["Continue"].tap() }
        editor.typeText("2026-12-09,Falafel,32\n2026-12-08,Supermarket,148.90\nTotal,,180.90\n")
        sleep(1)
        XCTAssertTrue(el(app, "importCount").label.contains("2"), "two dated rows, got \(el(app, "importCount").label)")
        shot("99-import-preview")
        let run = app.buttons["importRun"]
        reveal(app, run)
        run.tap()
        waitFor(app.buttons["settingsDone"])
        app.buttons["settingsDone"].tap()
        tab(app, "יומן")
        waitFor(app.staticTexts["Falafel"])
        XCTAssertTrue(app.staticTexts["Supermarket"].exists)
        shot("99b-log-after-import")
    }

    func test17TripModeConvertsCurrency() {
        let app = launch(["-seedDemo", "-pro", "-trip"])
        waitFor(app.buttons["quickAdd"], 30)
        app.buttons["quickAdd"].tap()
        typeExpense(app, "museum 9 eur")
        waitFor(el(app, "convertedHint"))
        XCTAssertTrue(el(app, "parsedAmount").label.contains("36"), "9 EUR at 4 = 36, got \(el(app, "parsedAmount").label)")
        shot("97b-trip-conversion")
        app.buttons["saveExpense"].tap()
        sleep(3)
        XCTAssertTrue(dropLabel(app).contains("40"), "76 - 36 = 40, got \(dropLabel(app))")
    }

    func test18SplitBill() {
        let app = launch(["-seedDemo", "-pro"])
        waitFor(app.buttons["quickAdd"], 30)
        app.buttons["quickAdd"].tap()
        typeExpense(app, "pizza 120/3")
        waitFor(el(app, "splitHint"))
        XCTAssertTrue(el(app, "parsedAmount").label.contains("40"), "120 / 3 = 40, got \(el(app, "parsedAmount").label)")
        shot("97c-split-bill")
        app.buttons["saveExpense"].tap()
        sleep(3)
        XCTAssertTrue(dropLabel(app).contains("36"), "76 - 40 = 36, got \(dropLabel(app))")
    }
}
