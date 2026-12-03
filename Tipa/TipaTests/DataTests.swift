import XCTest
import SwiftData
import AppIntents
@testable import Tipa

@MainActor
final class DataTests: XCTestCase {
    private func freshSettings() -> AppSettings {
        let suite = "tipa.tests.\(UUID().uuidString)"
        return AppSettings(defaults: UserDefaults(suiteName: suite)!)
    }
    private func d(_ y: Int, _ m: Int, _ day: Int, _ h: Int = 12) -> Date {
        Calendar.app.date(from: DateComponents(year: y, month: m, day: day, hour: h))!
    }

    override func setUp() { AppClock.fixed = d(2026, 12, 10, 18); Lang.current = "he" }
    override func tearDown() { AppClock.fixed = nil }

    func testPersistAndFetchExpense() throws {
        let c = Persistence.make(inMemory: true)
        let ctx = c.mainContext
        ctx.insert(Expense(amount: 14, title: "קפה", categoryID: "eatout", date: AppClock.now))
        try ctx.save()
        let all = try ctx.fetch(FetchDescriptor<Expense>())
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all[0].amount, 14)
        XCTAssertTrue(all[0].isCounted)
    }

    func testHoldsAreNotCountedUntilCharged() throws {
        let c = Persistence.make(inMemory: true)
        let ctx = c.mainContext
        let s = freshSettings(); s.cycleBudget = 3100; s.paydayDay = 1
        let hold = Expense(amount: 52.5, title: "פיקדון", categoryID: "transit", date: AppClock.now, holdRaw: 1)
        ctx.insert(hold)
        var snap = BudgetMath.snapshot(expenses: try ctx.fetch(FetchDescriptor<Expense>()), charges: [], settings: s)
        XCTAssertEqual(snap.spentToday, 0)
        hold.holdRaw = 0
        snap = BudgetMath.snapshot(expenses: try ctx.fetch(FetchDescriptor<Expense>()), charges: [], settings: s)
        XCTAssertEqual(snap.spentToday, 52.5)
        hold.holdRaw = 2
        snap = BudgetMath.snapshot(expenses: try ctx.fetch(FetchDescriptor<Expense>()), charges: [], settings: s)
        XCTAssertEqual(snap.spentToday, 0)
    }

    func testMoneyInRaisesOnlyItsOwnCycle() throws {
        let c = Persistence.make(inMemory: true)
        let ctx = c.mainContext
        let s = freshSettings(); s.cycleBudget = 3100; s.paydayDay = 1
        let base = BudgetMath.snapshot(expenses: [], charges: [], settings: s)
        ctx.insert(Expense(amount: 220, title: "החזר", categoryID: "other", date: AppClock.now, holdRaw: 3))
        ctx.insert(Expense(amount: 999, title: "old refund", categoryID: "other", date: d(2026, 11, 20), holdRaw: 3))
        let all = try ctx.fetch(FetchDescriptor<Expense>())
        let snap = BudgetMath.snapshot(expenses: all, charges: [], settings: s)
        XCTAssertEqual(snap.budget, 3320)
        XCTAssertEqual(snap.spentToday, 0, "money in is not an expense")
        XCTAssertEqual(snap.leftInCycle, base.leftInCycle + 220, accuracy: 0.001)
        XCTAssertEqual(snap.todayAllowance, base.todayAllowance + 220 / Double(snap.daysLeft), accuracy: 0.001)
        let november = BudgetEngine.cycle(containing: d(2026, 11, 20), payday: 1)
        XCTAssertEqual(BudgetMath.spendable(settings: s, charges: [], expenses: all, cycle: november), 3100 + 999)
    }

    func testTripModeConvertsOnlyTheTripCurrency() {
        let s = freshSettings()
        XCTAssertNil(s.converted(10, currency: "EUR"), "off by default")
        s.tripCurrency = "EUR"; s.tripRate = 3.95
        XCTAssertEqual(s.converted(4, currency: "EUR"), 15.8)
        XCTAssertNil(s.converted(4, currency: "USD"))
        XCTAssertNil(s.converted(4, currency: nil))
        s.tripRate = 0
        XCTAssertNil(s.converted(4, currency: "EUR"), "no rate, no conversion")
    }

    func testParsedLineResolvesToHomeAmountAndKind() {
        let s = freshSettings()
        s.tripCurrency = "EUR"; s.tripRate = 4
        var r = s.resolved(QuickParser.parse("headphones 50 eur"))
        XCTAssertEqual(r?.amount, 200); XCTAssertEqual(r?.holdRaw, 0)
        r = s.resolved(QuickParser.parse("+200 refund"))
        XCTAssertEqual(r?.amount, 200); XCTAssertEqual(r?.holdRaw, 3)
        XCTAssertNil(s.resolved(QuickParser.parse("nothing")))
    }

    func testReservedOnlyCountsActiveIncludedCharges() {
        let a = FixedCharge(name: "A", amount: 20, billingDay: 1)
        let b = FixedCharge(name: "B", amount: 30, billingDay: 1); b.isActive = false
        let c = FixedCharge(name: "C", amount: 50, billingDay: 1, includeInBudget: false)
        XCTAssertEqual(BudgetMath.reserved([a, b, c]), 20)
    }

    func testDemoSeedProducesUsableState() throws {
        let c = Persistence.make(inMemory: true)
        let s = freshSettings()
        DemoData.seed(c.mainContext, settings: s)
        let expenses = try c.mainContext.fetch(FetchDescriptor<Expense>())
        XCTAssertGreaterThan(expenses.count, 30)
        XCTAssertEqual(expenses.filter(\.isPendingHold).count, 2)
        XCTAssertEqual(try c.mainContext.fetch(FetchDescriptor<FixedCharge>()).count, 4)
        let snap = BudgetMath.snapshot(expenses: expenses, charges: try c.mainContext.fetch(FetchDescriptor<FixedCharge>()), settings: s)
        XCTAssertEqual(snap.spentToday, 79, accuracy: 0.001)   // 14 + 46 + 19
        XCTAssertGreaterThan(snap.todayAllowance, 0)
    }

    func testBackupRoundTrip() throws {
        let c1 = Persistence.make(inMemory: true)
        let s1 = freshSettings()
        DemoData.seed(c1.mainContext, settings: s1)
        s1.closedDays = ["2026-12-01"]
        s1.learned = ["falafel": "eatout"]
        let data = try DataPort.encode(try DataPort.makeBackup(c1.mainContext, settings: s1))

        let c2 = Persistence.make(inMemory: true)
        let s2 = freshSettings()
        s2.closedDays = ["2020-01-01"]
        let restored = DataPort.restore(try DataPort.decode(data), into: c2.mainContext, settings: s2)
        XCTAssertEqual(restored, try c1.mainContext.fetch(FetchDescriptor<Expense>()).count)
        XCTAssertEqual(s2.cycleBudget, 4500)
        XCTAssertEqual(try c2.mainContext.fetch(FetchDescriptor<Debt>()).first?.balance, 24000)
        XCTAssertEqual(try c2.mainContext.fetch(FetchDescriptor<Goal>()).count, 2)
        XCTAssertEqual(try c2.mainContext.fetch(FetchDescriptor<WishItem>()).filter { $0.stateRaw == 2 }.count, 1)
        XCTAssertEqual(s2.closedDays, ["2026-12-01"], "the streak travels with the backup and replaces what was there")
        XCTAssertEqual(s2.learned["falafel"], "eatout")

        // A version-1 file (without the later fields) still opens.
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for k in ["closedDays", "learned", "currencySymbol", "tripCurrency", "tripRate"] { json.removeValue(forKey: k) }
        let old = try DataPort.decode(try JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(old.closedDays)
        XCTAssertEqual(old.expenses.count, restored)
    }

    func testCorruptBackupIsRejected() {
        XCTAssertThrowsError(try DataPort.decode(Data("not json".utf8)))
    }

    func testCSVEscapingAndOrder() {
        let csv = DataPort.csv([(d(2026, 12, 2), 14.5, "קפה, גדול", "אוכל", "counted", "אמר \"שלום\""),
                                (d(2026, 12, 1), 20, "Bird", "rides", "hold-pending", "")])
        let lines = csv.split(separator: "\n").map(String.init)
        XCTAssertEqual(lines[0], "date,amount,title,category,status,note")
        XCTAssertEqual(lines[1], "2026-12-01,20,Bird,rides,hold-pending,")
        XCTAssertEqual(lines[2], "2026-12-02,14.50,\"קפה, גדול\",אוכל,counted,\"אמר \"\"שלום\"\"\"")
    }

    func testLearningOnlyStoresDisagreements() {
        let s = freshSettings()
        s.learn(title: "Joker", categoryID: "groceries")
        XCTAssertEqual(s.learned["joker"], "groceries")
        s.learn(title: "קפה", categoryID: "eatout")          // same as keyword table → nothing stored
        XCTAssertNil(s.learned["קפה"])
        XCTAssertEqual(QuickParser.parse("joker 14", learned: s.learned).categoryID, "groceries")
    }

    func testSettingsPersistAcrossInstances() {
        let suite = "tipa.tests.\(UUID().uuidString)"
        let a = AppSettings(defaults: UserDefaults(suiteName: suite)!)
        a.cycleBudget = 5123; a.paydayDay = 10; a.language = "en"; a.closeDay(d(2026, 12, 9))
        let b = AppSettings(defaults: UserDefaults(suiteName: suite)!)
        XCTAssertEqual(b.cycleBudget, 5123)
        XCTAssertEqual(b.paydayDay, 10)
        XCTAssertEqual(b.language, "en")
        XCTAssertEqual(b.closedDays, ["2026-12-09"])
        Lang.current = "he"
    }

    func testReminderPlan() {
        let now = AppClock.now
        let notes = Reminders.plan(reminderOn: true, hour: 19, minute: 0,
                                   charges: [("a", "Duolingo", 89, now.addingDays(10), true),
                                             ("b", "Old", 10, now.addingDays(10), false),
                                             ("c", "Soon", 10, now.addingDays(1), true),
                                             ("d", "Past", 10, now.addingDays(-2), true)],
                                   wishes: [("w1", "אוזניות", 349, now.addingTimeInterval(3600), true),
                                            ("w2", "ג׳קט", 280, now.addingTimeInterval(3600), false)],
                                   now: now)
        XCTAssertEqual(notes.map(\.id), ["daily", "cancel-a", "cancel-c", "wish-w1"])
        XCTAssertEqual(notes[0].when, .daily(hour: 19, minute: 0))
        if case .at(let fire) = notes[1].when {
            XCTAssertEqual(fire.dayKey, now.addingDays(7).dayKey)   // 3 days before the deadline
        } else { XCTFail() }
        if case .at(let fire) = notes[2].when {
            XCTAssertEqual(fire.dayKey, now.addingDays(1).dayKey)   // heads-up already passed → fire on the day
        } else { XCTFail() }
        XCTAssertTrue(Reminders.plan(reminderOn: false, hour: 19, minute: 0, charges: [], wishes: [], now: now).isEmpty)
    }

    func testMoodAndReaction() {
        let snap = BudgetEngine.snapshot(now: d(2026, 12, 1, 18), budget: 3100, reserved: 0, payday: 1, spends: [])
        XCTAssertNil(Mood.reaction(amount: 20, snapshot: snap))
        XCTAssertNotNil(Mood.reaction(amount: 90, snapshot: snap))
        XCTAssertNotNil(Mood.reaction(amount: 200, snapshot: snap))
        XCTAssertFalse(Mood.line(snap).isEmpty)
    }

    func testLogExpenseIntentWritesToStore() async throws {
        Persistence.shared = Persistence.make(inMemory: true)
        AppSettings.shared = freshSettings()
        AppSettings.shared.cycleBudget = 3100
        var intent = LogExpenseIntent()
        intent.text = "אתמול קפה 14"
        _ = try await intent.perform()
        let all = try Persistence.shared.mainContext.fetch(FetchDescriptor<Expense>())
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all[0].amount, 14)
        XCTAssertEqual(all[0].categoryID, "eatout")
        XCTAssertEqual(all[0].date.dayKey, AppClock.now.addingDays(-1).dayKey)

        var bad = LogExpenseIntent()
        bad.text = "קפה"
        _ = try await bad.perform()
        XCTAssertEqual(try Persistence.shared.mainContext.fetch(FetchDescriptor<Expense>()).count, 1, "no amount → nothing logged")
        _ = try await LeftTodayIntent().perform()
    }
}
