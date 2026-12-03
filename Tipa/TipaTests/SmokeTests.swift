import XCTest
@testable import Tipa

final class EngineTests: XCTestCase {
    private var cal: Calendar { Calendar.app }
    private func d(_ y: Int, _ m: Int, _ day: Int, _ h: Int = 12) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: day, hour: h))!
    }

    func testCycleFromPaydayOne() {
        let c = BudgetEngine.cycle(containing: d(2026, 12, 10), payday: 1)
        XCTAssertEqual(c.start, d(2026, 12, 1, 0))
        XCTAssertEqual(c.end, d(2027, 1, 1, 0))
    }

    func testCycleBeforePaydayBelongsToPreviousMonth() {
        let c = BudgetEngine.cycle(containing: d(2026, 12, 5), payday: 10)
        XCTAssertEqual(c.start, d(2026, 11, 10, 0))
        XCTAssertEqual(c.end, d(2026, 12, 10, 0))
    }

    func testCycleOnPaydayStartsToday() {
        let c = BudgetEngine.cycle(containing: d(2026, 12, 10, 23), payday: 10)
        XCTAssertEqual(c.start, d(2026, 12, 10, 0))
    }

    func testPayday31ClampsToShortMonths() {
        let c = BudgetEngine.cycle(containing: d(2027, 2, 15), payday: 31)
        XCTAssertEqual(c.start, d(2027, 1, 31, 0))
        XCTAssertEqual(c.end, d(2027, 2, 28, 0))
    }

    func testSnapshotEvenSplit() {
        let s = BudgetEngine.snapshot(now: d(2026, 12, 1), budget: 3100, reserved: 0, payday: 1, spends: [])
        XCTAssertEqual(s.daysInCycle, 31)
        XCTAssertEqual(s.dayIndex, 1)
        XCTAssertEqual(s.daysLeft, 31)
        XCTAssertEqual(s.todayAllowance, 100, accuracy: 0.001)
        XCTAssertEqual(s.leftToday, 100, accuracy: 0.001)
        XCTAssertEqual(s.fill, 1, accuracy: 0.001)
        XCTAssertEqual(s.status, .good)
    }

    func testOverspendRebalancesTomorrow() {
        // 10 days left incl. today, 1000 left before today → 100/day. Spend 190 today.
        let spends = [SpendPoint(amount: 2100, date: d(2026, 12, 5)), SpendPoint(amount: 190, date: d(2026, 12, 22, 9))]
        let s = BudgetEngine.snapshot(now: d(2026, 12, 22, 18), budget: 3100, reserved: 0, payday: 1, spends: spends)
        XCTAssertEqual(s.daysLeft, 10)
        XCTAssertEqual(s.todayAllowance, 100, accuracy: 0.001)
        XCTAssertEqual(s.leftToday, -90, accuracy: 0.001)
        XCTAssertEqual(s.status, .over)
        XCTAssertEqual(s.tomorrowAllowance!, 90, accuracy: 0.001)   // (1000-190)/9
        XCTAssertEqual(s.fill, 0)
    }

    func testReservedChargesReduceSpendable() {
        let s = BudgetEngine.snapshot(now: d(2026, 12, 1), budget: 3100, reserved: 310, payday: 1, spends: [])
        XCTAssertEqual(s.spendable, 2790, accuracy: 0.001)
        XCTAssertEqual(s.todayAllowance, 90, accuracy: 0.001)
    }

    func testSpendsOutsideCycleIgnored() {
        let spends = [SpendPoint(amount: 500, date: d(2026, 11, 30)), SpendPoint(amount: 500, date: d(2027, 1, 1))]
        let s = BudgetEngine.snapshot(now: d(2026, 12, 15), budget: 3100, reserved: 0, payday: 1, spends: spends)
        XCTAssertEqual(s.spentInCycle, 0)
    }

    func testLastDayHasNoTomorrow() {
        let s = BudgetEngine.snapshot(now: d(2026, 12, 31), budget: 3100, reserved: 0, payday: 1, spends: [])
        XCTAssertEqual(s.daysLeft, 1)
        XCTAssertNil(s.tomorrowAllowance)
        XCTAssertEqual(s.todayAllowance, 3100, accuracy: 0.001)
    }

    func testLowStatusUnderThirtyPercent() {
        let s = BudgetEngine.snapshot(now: d(2026, 12, 1, 18), budget: 3100, reserved: 0, payday: 1,
                                      spends: [SpendPoint(amount: 80, date: d(2026, 12, 1, 9))])
        XCTAssertEqual(s.status, .low)
        XCTAssertEqual(s.fill, 0.2, accuracy: 0.001)
    }

    func testProjection() {
        // 10 days in, 1000 spent → 100/day → 3100 over 31 days → leftover 0 on a 3100 budget.
        let s = BudgetEngine.snapshot(now: d(2026, 12, 10), budget: 3100, reserved: 0, payday: 1,
                                      spends: [SpendPoint(amount: 1000, date: d(2026, 12, 3))])
        XCTAssertEqual(s.projectedLeftover, 0, accuracy: 0.001)
    }

    func testDailyAndCategoryTotals() {
        let cyc = BudgetEngine.cycle(containing: d(2026, 12, 10), payday: 1)
        let spends = [SpendPoint(amount: 10, date: d(2026, 12, 1), categoryID: "eatout"),
                      SpendPoint(amount: 5, date: d(2026, 12, 1, 20), categoryID: "rides"),
                      SpendPoint(amount: 30, date: d(2026, 12, 3), categoryID: "eatout")]
        let days = BudgetEngine.dailyTotals(cycle: cyc, spends: spends)
        XCTAssertEqual(days.count, 31)
        XCTAssertEqual(days[0].total, 15)
        XCTAssertEqual(days[2].total, 30)
        let cats = BudgetEngine.categoryTotals(cycle: cyc, spends: spends)
        XCTAssertEqual(cats.first?.id, "eatout")
        XCTAssertEqual(cats.first?.total, 40)
    }

    func testStreakCountsBackFromTodayOrYesterday() {
        let now = d(2026, 12, 10)
        let keys: Set<String> = [d(2026, 12, 9).dayKey, d(2026, 12, 8).dayKey, d(2026, 12, 6).dayKey]
        XCTAssertEqual(BudgetEngine.streak(activeDayKeys: keys, now: now), 2)
        XCTAssertEqual(BudgetEngine.streak(activeDayKeys: keys.union([now.dayKey]), now: now), 3)
        XCTAssertEqual(BudgetEngine.streak(activeDayKeys: [], now: now), 0)
    }

    func testPayoffMonths() {
        XCTAssertEqual(BudgetEngine.payoffMonths(balance: 1200, monthlyPayment: 100, annualRate: 0), 12)
        XCTAssertEqual(BudgetEngine.payoffMonths(balance: 0, monthlyPayment: 100, annualRate: 5), 0)
        XCTAssertNil(BudgetEngine.payoffMonths(balance: 100_000, monthlyPayment: 100, annualRate: 12))
        let m = BudgetEngine.payoffMonths(balance: 10_000, monthlyPayment: 500, annualRate: 12)!
        XCTAssertTrue((21...23).contains(m), "got \(m)")
    }

    func testNextBilling() {
        XCTAssertEqual(BudgetEngine.nextBilling(day: 18, from: d(2026, 12, 10)), d(2026, 12, 18, 0))
        XCTAssertEqual(BudgetEngine.nextBilling(day: 3, from: d(2026, 12, 10)), d(2027, 1, 3, 0))
        XCTAssertEqual(BudgetEngine.nextBilling(day: 10, from: d(2026, 12, 10)), d(2026, 12, 10, 0))
    }
}

final class ParserTests: XCTestCase {
    func testHebrewTitleThenAmount() {
        let p = QuickParser.parse("קפה 14")
        XCTAssertEqual(p.amount, 14)
        XCTAssertEqual(p.title, "קפה")
        XCTAssertEqual(p.categoryID, "eatout")
        XCTAssertEqual(p.dayOffset, 0)
    }
    func testLeadingPlusMeansMoneyIn() {
        let p = QuickParser.parse("+200 החזר")
        XCTAssertTrue(p.isIncome)
        XCTAssertEqual(p.amount, 200)
        XCTAssertEqual(p.title, "החזר")
        XCTAssertFalse(QuickParser.parse("קפה 14").isIncome)
    }
    func testAmountFirstAndDecimal() {
        let p = QuickParser.parse("22.8 Lime")
        XCTAssertEqual(p.amount, 22.8)
        XCTAssertEqual(p.title, "Lime")
        XCTAssertEqual(p.categoryID, "rides")
    }
    func testCurrencyMarkersAndYesterday() {
        let p = QuickParser.parse("אתמול שופרסל 82.40 ש\"ח")
        XCTAssertEqual(p.amount, 82.4)
        XCTAssertEqual(p.title, "שופרסל")
        XCTAssertEqual(p.categoryID, "groceries")
        XCTAssertEqual(p.dayOffset, -1)
    }
    func testCurrencyWordsInsideOtherWordsSurvive() {
        XCTAssertEqual(QuickParser.parse("tennis 50").title, "tennis")
        XCTAssertEqual(QuickParser.parse("משחק 200").title, "משחק")
        XCTAssertEqual(QuickParser.parse("pilsner 30").title, "pilsner")
        let p = QuickParser.parse("קפה 14 שח")
        XCTAssertEqual(p.title, "קפה"); XCTAssertEqual(p.amount, 14)
        XCTAssertEqual(QuickParser.parse("14 nis bagel").title, "bagel")
    }

    func testThousandsWithDecimals() {
        let p = QuickParser.parse("laptop 1,200.50")
        XCTAssertEqual(p.amount, 1200.5); XCTAssertEqual(p.title, "laptop")
        XCTAssertEqual(QuickParser.number(from: "1,200.50"), 1200.5)
    }

    func testSplitNeedsToBeTheLastNumberAndIsOffWhenEditing() {
        var p = QuickParser.parse("lunch 3/12 45")
        XCTAssertEqual(p.amount, 45); XCTAssertNil(p.splitBy)
        p = QuickParser.parse("Today cafe 3/12 150", literal: true)
        XCTAssertEqual(p.amount, 150); XCTAssertEqual(p.title, "Today cafe 3/12"); XCTAssertEqual(p.dayOffset, 0); XCTAssertNil(p.splitBy)
        p = QuickParser.parse("gym 24/7", literal: true)
        XCTAssertNil(p.splitBy)
    }

    func testSplitBill() {
        var p = QuickParser.parse("פיצה 120/3")
        XCTAssertEqual(p.amount, 40); XCTAssertEqual(p.splitBy, 3); XCTAssertEqual(p.splitTotal, 120); XCTAssertEqual(p.title, "פיצה")
        p = QuickParser.parse("dinner 250 ÷ 4")
        XCTAssertEqual(p.amount, 62.5); XCTAssertEqual(p.title, "dinner")
        p = QuickParser.parse("taxi 100 / 3")
        XCTAssertEqual(p.amount, 33.33); XCTAssertEqual(p.splitBy, 3)
        p = QuickParser.parse("bar 90/2 eur")
        XCTAssertEqual(p.amount, 45); XCTAssertEqual(p.currency, "EUR")
        XCTAssertNil(QuickParser.parse("coffee 14").splitBy)
        XCTAssertNil(QuickParser.parse("ticket 80/1").splitBy, "dividing by one is not a split")
        XCTAssertNil(QuickParser.parse("ticket 80/45").splitBy, "more than 20 people is not a split")
    }

    func testForeignCurrencyMarkers() {
        var p = QuickParser.parse("קפה 4 eur")
        XCTAssertEqual(p.currency, "EUR"); XCTAssertEqual(p.amount, 4); XCTAssertEqual(p.title, "קפה")
        p = QuickParser.parse("€12.5 lunch")
        XCTAssertEqual(p.currency, "EUR"); XCTAssertEqual(p.amount, 12.5); XCTAssertEqual(p.title, "lunch")
        p = QuickParser.parse("langos 1500ft")
        XCTAssertEqual(p.currency, "HUF"); XCTAssertEqual(p.amount, 1500); XCTAssertEqual(p.title, "langos")
        p = QuickParser.parse("מונית 20 דולר")
        XCTAssertEqual(p.currency, "USD"); XCTAssertEqual(p.title, "מונית")
        XCTAssertNil(QuickParser.parse("gift 50").currency, "ft inside a word is not forint")
        XCTAssertNil(QuickParser.parse("קפה 14 ₪").currency)
        XCTAssertNil(QuickParser.parse("europe trip 300").currency)
    }
    func testShekelSymbolPrefersAdjacentNumber() {
        let p = QuickParser.parse("2 בירות ₪64")
        XCTAssertEqual(p.amount, 64)
    }
    func testThousandsAndDecimalComma() {
        XCTAssertEqual(QuickParser.parse("שכירות 3,200").amount, 3200)
        XCTAssertEqual(QuickParser.parse("קפה 14,5").amount, 14.5)
    }
    func testNoAmount() {
        let p = QuickParser.parse("קפה")
        XCTAssertNil(p.amount)
        XCTAssertEqual(p.title, "קפה")
    }
    func testAmountOnly() {
        let p = QuickParser.parse("37")
        XCTAssertEqual(p.amount, 37)
        XCTAssertEqual(p.title, "")
        XCTAssertEqual(p.categoryID, "other")
    }
    func testShortKeywordNeedsWholeWord() {
        XCTAssertEqual(QuickParser.categorize("בר"), "eatout")
        XCTAssertEqual(QuickParser.categorize("חבר"), "other")
        XCTAssertEqual(QuickParser.categorize("לבר"), "eatout")
    }
    func testLearnedOverridesKeywords() {
        XCTAssertEqual(QuickParser.categorize("Joker", learned: ["joker": "groceries"]), "groceries")
        XCTAssertEqual(QuickParser.categorize("Joker"), "other")
    }
    func testEnglish() {
        let p = QuickParser.parse("yesterday pizza $12")
        XCTAssertEqual(p.amount, 12)
        XCTAssertEqual(p.title, "pizza")
        XCTAssertEqual(p.categoryID, "eatout")
        XCTAssertEqual(p.dayOffset, -1)
    }
    func testMoneyFormatting() {
        Money.symbol = "₪"
        XCTAssertEqual(Money.string(1240), "\u{2066}₪1,240\u{2069}")
        XCTAssertEqual(Money.string(-20.4), "\u{2066}−₪20\u{2069}")
        XCTAssertEqual(Money.string(14.5, decimals: true), "\u{2066}₪14.50\u{2069}")
        XCTAssertEqual(Money.plain(14.0), "14")
    }
}
