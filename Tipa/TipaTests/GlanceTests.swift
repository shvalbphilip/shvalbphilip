import XCTest
import SwiftUI
import SwiftData
@testable import Tipa

/// The widget's numbers come from a small snapshot, not the database. These tests pin that the snapshot
/// agrees with the app and keeps being right on later days, when the app has not been opened.
@MainActor
final class GlanceTests: XCTestCase {
    private func d(_ y: Int, _ m: Int, _ day: Int, _ h: Int = 12) -> Date {
        Calendar.app.date(from: DateComponents(year: y, month: m, day: day, hour: h))!
    }
    private func freshSettings() -> AppSettings {
        AppSettings(defaults: UserDefaults(suiteName: "tipa.tests.\(UUID().uuidString)")!)
    }
    private func fixture() -> (expenses: [Expense], charges: [FixedCharge], settings: AppSettings) {
        let s = freshSettings()
        s.cycleBudget = 4500; s.paydayDay = 1; s.language = "he"
        let expenses = [
            Expense(amount: 120, title: "סופר", categoryID: "groceries", date: d(2026, 12, 3)),
            Expense(amount: 60, title: "קפה", categoryID: "eatout", date: d(2026, 12, 9)),
            Expense(amount: 40, title: "אוטובוס", categoryID: "transit", date: d(2026, 12, 10, 9)),
            Expense(amount: 500, title: "פיקדון", categoryID: "other", date: d(2026, 12, 10), holdRaw: 1),   // pending hold: not counted
            Expense(amount: 200, title: "החזר", categoryID: "other", date: d(2026, 12, 5), holdRaw: 3),      // money in
            Expense(amount: 999, title: "חודש שעבר", categoryID: "other", date: d(2026, 11, 20)),
        ]
        let charges = [FixedCharge(name: "חדר כושר", amount: 200, billingDay: 5)]
        return (expenses, charges, s)
    }

    override func setUp() { AppClock.fixed = d(2026, 12, 10, 18); Lang.current = "he" }
    override func tearDown() { AppClock.fixed = nil }

    func testWidgetAgreesWithTheAppToday() {
        let f = fixture()
        let now = AppClock.now
        let app = BudgetMath.snapshot(expenses: f.expenses, charges: f.charges, settings: f.settings, now: now)
        let glance = GlancePublisher.make(expenses: f.expenses, charges: f.charges, settings: f.settings, now: now).state(at: now)
        XCTAssertEqual(glance.leftToday, app.leftToday, accuracy: 0.001)
        XCTAssertEqual(glance.allowance, app.todayAllowance, accuracy: 0.001)
        XCTAssertEqual(glance.leftInCycle, app.leftInCycle, accuracy: 0.001)
        XCTAssertEqual(glance.daysLeft, app.daysLeft)
        XCTAssertEqual(glance.status, app.status)
    }

    func testWidgetRollsForwardWithoutTheApp() {
        let f = fixture()
        let data = GlancePublisher.make(expenses: f.expenses, charges: f.charges, settings: f.settings, now: AppClock.now)
        // Three days later, app never opened: must equal what the app itself would compute on that day.
        let later = d(2026, 12, 13, 8)
        let app = BudgetMath.snapshot(expenses: f.expenses, charges: f.charges, settings: f.settings, now: later)
        let glance = data.state(at: later)
        XCTAssertEqual(glance.leftToday, app.leftToday, accuracy: 0.001)
        XCTAssertEqual(glance.daysLeft, app.daysLeft)
        XCTAssertEqual(glance.leftToday, glance.allowance, accuracy: 0.001, "nothing spent yet on a new day")
    }

    func testWidgetStartsAFreshCycleAfterPayday() {
        let f = fixture()
        let data = GlancePublisher.make(expenses: f.expenses, charges: f.charges, settings: f.settings, now: AppClock.now)
        let january = d(2027, 1, 1, 9)
        let s = data.state(at: january)
        // New cycle: the one-off refund is gone, the fixed charge is still reserved, nothing is spent.
        XCTAssertEqual(s.leftInCycle, 4300, accuracy: 0.001)
        XCTAssertEqual(s.daysLeft, 31)
        XCTAssertEqual(s.leftToday, 4300.0 / 31, accuracy: 0.001)
    }

    func testSnapshotCarriesNoPersonalText() throws {
        let f = fixture()
        let data = GlancePublisher.make(expenses: f.expenses, charges: f.charges, settings: f.settings, now: AppClock.now)
        let json = String(data: try JSONEncoder().encode(data), encoding: .utf8)!
        for word in ["סופר", "קפה", "פיקדון", "חדר כושר", "groceries", "eatout"] {
            XCTAssertFalse(json.contains(word), "the shared snapshot must not contain \(word)")
        }
    }

    func testStoreRoundTripAndChangeDetection() {
        let defaults = UserDefaults(suiteName: "tipa.tests.\(UUID().uuidString)")!
        let f = fixture()
        let data = GlancePublisher.make(expenses: f.expenses, charges: f.charges, settings: f.settings, now: AppClock.now)
        XCTAssertNil(GlanceStore.load(from: defaults))
        XCTAssertTrue(GlanceStore.save(data, to: defaults))
        XCTAssertFalse(GlanceStore.save(data, to: defaults), "an unchanged snapshot must not trigger a widget reload")
        XCTAssertEqual(GlanceStore.load(from: defaults), data)
        var changed = data; changed.days[9] += 10
        XCTAssertTrue(GlanceStore.save(changed, to: defaults))
    }

    func testLockedAppShowsNoFigures() {
        let f = fixture()
        f.settings.lockEnabled = true
        let data = GlancePublisher.make(expenses: f.expenses, charges: f.charges, settings: f.settings, now: AppClock.now)
        let m = GlanceModel.make(data, at: AppClock.now)
        XCTAssertTrue(m.hide)
        // The days-to-payday count may show; money may not.
        for text in [m.amount, m.detail, m.cycleLine] {
            XCTAssertTrue(text.filter(\.isNumber).isEmpty, "no figure may appear while the app lock is on: \(text)")
        }
        XCTAssertEqual(m.spoken.filter(\.isNumber), "\(data.state(at: AppClock.now).daysLeft)")
        XCTAssertEqual(m.amount, "•••")
        XCTAssertEqual(m.cycleLine, "")
    }

    func testModelTextAndTimeline() {
        let f = fixture()
        let now = AppClock.now
        let app = BudgetMath.snapshot(expenses: f.expenses, charges: f.charges, settings: f.settings, now: now)
        let m = GlanceModel.make(GlancePublisher.make(expenses: f.expenses, charges: f.charges, settings: f.settings, now: now), at: now)
        XCTAssertEqual(m.title, "נשאר להיום")
        XCTAssertTrue(m.amount.contains("₪\(Int(app.leftToday.rounded()))"), m.amount)
        XCTAssertTrue(m.hebrew)
        let empty = GlanceModel.make(nil, at: now)
        XCTAssertFalse(empty.hasData)
        let dates = GlanceModel.timelineDates(from: now)
        XCTAssertEqual(dates.count, 8)
        XCTAssertEqual(dates[1], d(2026, 12, 11, 0))
        XCTAssertEqual(dates.last, d(2026, 12, 17, 0))
    }

    /// Draws the widget layouts to images. This proves the views lay out with real numbers in Hebrew;
    /// it is a render of the widget's views, not a capture of a Home Screen.
    func testRenderWidgetLayouts() throws {
        let f = fixture()
        let now = AppClock.now
        let model = GlanceModel.make(GlancePublisher.make(expenses: f.expenses, charges: f.charges, settings: f.settings, now: now), at: now)
        f.settings.lockEnabled = true
        let locked = GlanceModel.make(GlancePublisher.make(expenses: f.expenses, charges: f.charges, settings: f.settings, now: now), at: now)

        func card<V: View>(_ v: V, _ w: CGFloat, _ h: CGFloat) -> some View {
            v.padding(16).frame(width: w, height: h)
                .background(GlancePalette.background, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .padding(8).background(Color(white: 0.12))
        }
        let renders: [(String, AnyView)] = [
            ("widget-small", AnyView(card(GlanceSmallView(model: model), 170, 170))),
            ("widget-medium", AnyView(card(GlanceMediumView(model: model, addURL: URL(string: "tipa://add")), 364, 170))),
            ("widget-small-locked", AnyView(card(GlanceSmallView(model: locked), 170, 170))),
            ("widget-lock-rect", AnyView(GlanceRectangularView(model: model).foregroundStyle(.white).padding(10).frame(width: 190, height: 80).background(Color.black))),
        ]
        let out = ProcessInfo.processInfo.environment["GLANCE_OUT"]
        if let out { try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true) }
        for (name, view) in renders {
            let r = ImageRenderer(content: view)
            r.scale = 3
            let image = try XCTUnwrap(r.uiImage, "\(name) did not render")
            XCTAssertGreaterThan(image.size.width, 100)
            let png = try XCTUnwrap(image.pngData())
            let a = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
            a.name = name; a.lifetime = .keepAlways
            add(a)
            if let out { try png.write(to: URL(fileURLWithPath: out).appendingPathComponent("\(name).png")) }
        }
    }
}
