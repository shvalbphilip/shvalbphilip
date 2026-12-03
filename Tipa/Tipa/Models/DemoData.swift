import Foundation
import SwiftData

/// Invented sample data (not anyone's real finances), loaded only on request (Settings → "טען נתוני הדגמה") or by UI tests.
enum DemoData {
    static func seed(_ ctx: ModelContext, settings: AppSettings, now: Date = AppClock.now) {
        clear(ctx)
        settings.cycleBudget = 4500
        settings.paydayDay = 1
        let cal = Calendar.app
        func at(_ daysAgo: Int, _ h: Int) -> Date {
            cal.date(bySettingHour: h, minute: 10, second: 0, of: now.addingDays(-daysAgo)) ?? now
        }
        let rows: [(Int, Int, Double, String, String)] = [
            (0, 8, 14, "קפה", "eatout"), (0, 13, 46, "ארוחת צהריים", "eatout"), (0, 17, 19, "Bird", "rides"),
            (1, 9, 82.4, "שופרסל", "groceries"), (1, 20, 150, "בר", "eatout"),
            (2, 8, 14, "קפה", "eatout"), (2, 18, 22.8, "Lime", "rides"), (2, 19, 39, "ספר", "hobby"),
            (3, 12, 54.5, "מכולת", "groceries"), (3, 21, 68, "וולט", "eatout"),
            (4, 7, 27, "רכבת", "transit"), (4, 14, 35, "סופר פארם", "health"),
            (5, 10, 119, "זארה", "shopping"), (5, 16, 16, "קפה ומאפה", "eatout"),
            (6, 9, 61, "רמי לוי", "groceries"), (6, 20, 44, "פיצה", "eatout"),
            (7, 8, 27, "רכבת", "transit"), (7, 13, 42, "חומוס", "eatout"),
            (8, 19, 90, "מתנה ליום הולדת", "gifts"),
        ]
        let cyc = BudgetEngine.cycle(containing: now, payday: settings.paydayDay)
        for r in rows {
            let d = at(r.0, r.1)
            guard d >= cyc.start else { continue }
            ctx.insert(Expense(amount: r.2, title: r.3, categoryID: r.4, date: d))
        }
        // A lighter previous cycle, so past-cycle navigation and the cycle wrap-up have something to show.
        let previous: [(Int, Double, String, String)] = [
            (1, 64, "סושי", "eatout"), (2, 210, "שופרסל", "groceries"), (4, 27, "רכבת", "transit"), (5, 120, "בר", "eatout"),
            (7, 340, "נעליים", "shopping"), (9, 88, "רמי לוי", "groceries"), (11, 45, "וולט", "eatout"), (13, 14, "קפה", "eatout"),
            (15, 260, "מתנה", "gifts"), (17, 95, "סופר פארם", "health"), (19, 72, "מכולת", "groceries"), (22, 180, "הופעה", "eatout"),
            (24, 33, "Bird", "rides"), (26, 150, "שופרסל", "groceries"),
        ]
        for p in previous {
            let d = cal.date(bySettingHour: 13, minute: 0, second: 0, of: cyc.start.addingDays(-p.0)) ?? cyc.start
            ctx.insert(Expense(amount: p.1 * 2.1, title: p.2, categoryID: p.3, date: d))
        }
        ctx.insert(Expense(amount: 52.5, title: T("פיקדון קורקינט", "Scooter deposit"), categoryID: "rides", date: at(1, 7), holdRaw: 1))
        ctx.insert(Expense(amount: 52.5, title: T("פיקדון קורקינט", "Scooter deposit"), categoryID: "rides", date: at(2, 7), holdRaw: 1))

        ctx.insert(FixedCharge(name: "Spotify", amount: 23.9, billingDay: 12))
        ctx.insert(FixedCharge(name: "iCloud+", amount: 11.9, billingDay: 3))
        ctx.insert(FixedCharge(name: "Duolingo", amount: 89, billingDay: 18, cancelBy: now.addingDays(4),
                               note: T("לבדוק סוג תוכנית לפני ביטול", "Check plan type before cancelling")))
        ctx.insert(FixedCharge(name: T("חדר כושר", "Gym"), amount: 75, billingDay: 1, isSubscription: false))
        ctx.insert(Debt(name: T("הלוואה", "Loan"), balance: 24000, monthlyPayment: 800, annualRate: 9.5, paymentDay: 10))
        ctx.insert(Goal(name: T("טיול ליוון", "Greece trip"), emoji: "✈️", target: 4500, saved: 3000, monthly: 1500,
                        deadline: now.addingDays(55)))
        ctx.insert(Goal(name: T("כרית ביטחון", "Emergency fund"), emoji: "🛟", target: 6000, saved: 1500, monthly: 500))
        ctx.insert(WishItem(title: T("אוזניות", "Headphones"), amount: 349))
        let skipped = WishItem(title: T("ג׳קט", "Jacket"), amount: 280)
        skipped.stateRaw = 2
        ctx.insert(skipped)
        settings.closedDays = (0...8).map { now.addingDays(-$0).dayKey }
        settings.lastWrapCycle = cyc.start.dayKey
        try? ctx.save()
    }

    static func clear(_ ctx: ModelContext) {
        try? ctx.delete(model: Expense.self)
        try? ctx.delete(model: FixedCharge.self)
        try? ctx.delete(model: Debt.self)
        try? ctx.delete(model: Goal.self)
        try? ctx.delete(model: WishItem.self)
        try? ctx.save()
    }
}
