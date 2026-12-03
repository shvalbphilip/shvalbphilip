import Foundation

/// Minimal value view of an expense, so the engine stays pure and unit-testable.
struct SpendPoint: Equatable {
    var amount: Double
    var date: Date
    var categoryID: String = "other"
    var title: String = ""
}

enum BudgetStatus: String { case good, low, over }

struct CycleSnapshot: Equatable {
    var cycleStart: Date
    var cycleEnd: Date            // exclusive
    var daysInCycle: Int
    var dayIndex: Int             // 1-based
    var daysLeft: Int             // including today
    var budget: Double
    var reserved: Double
    var spendable: Double
    var spentBeforeToday: Double
    var spentToday: Double
    var todayAllowance: Double
    var leftToday: Double
    var leftInCycle: Double
    var tomorrowAllowance: Double?
    var baseDaily: Double
    var averageDaily: Double
    var projectedLeftover: Double
    var fill: Double              // 0...1, how full today's drop is
    var status: BudgetStatus

    var spentInCycle: Double { spentBeforeToday + spentToday }
    var daysToPayday: Int { daysLeft }
}

enum BudgetEngine {

    /// The pay cycle containing `date`: from the most recent payday (inclusive) to the next (exclusive).
    /// A payday of 31 clamps to the last day of shorter months.
    static func cycle(containing date: Date, payday: Int, calendar: Calendar = .app) -> DateInterval {
        let day = calendar.startOfDay(for: date)
        let comps = calendar.dateComponents([.year, .month], from: day)
        let thisMonth = paydayDate(year: comps.year!, month: comps.month!, payday: payday, calendar: calendar)
        let start: Date
        if thisMonth <= day {
            start = thisMonth
        } else {
            let prev = calendar.date(byAdding: .month, value: -1, to: firstOfMonth(day, calendar))!
            let pc = calendar.dateComponents([.year, .month], from: prev)
            start = paydayDate(year: pc.year!, month: pc.month!, payday: payday, calendar: calendar)
        }
        let nextMonth = calendar.date(byAdding: .month, value: 1, to: firstOfMonth(start, calendar))!
        let nc = calendar.dateComponents([.year, .month], from: nextMonth)
        let end = paydayDate(year: nc.year!, month: nc.month!, payday: payday, calendar: calendar)
        return DateInterval(start: start, end: end)
    }

    private static func firstOfMonth(_ date: Date, _ calendar: Calendar) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date))!
    }

    private static func paydayDate(year: Int, month: Int, payday: Int, calendar: Calendar) -> Date {
        let first = calendar.date(from: DateComponents(year: year, month: month, day: 1))!
        let length = calendar.range(of: .day, in: .month, for: first)!.count
        let d = min(max(payday, 1), length)
        return calendar.date(from: DateComponents(year: year, month: month, day: d))!
    }

    static func snapshot(now: Date,
                         budget: Double,
                         reserved: Double,
                         payday: Int,
                         spends: [SpendPoint],
                         calendar: Calendar = .app) -> CycleSnapshot {
        let cyc = cycle(containing: now, payday: payday, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        let daysInCycle = max(1, calendar.dateComponents([.day], from: cyc.start, to: cyc.end).day ?? 30)
        let dayIndex = (calendar.dateComponents([.day], from: cyc.start, to: today).day ?? 0) + 1
        let daysLeft = max(1, daysInCycle - dayIndex + 1)

        var before = 0.0, todaySpent = 0.0
        for s in spends where s.date >= cyc.start && s.date < cyc.end {
            if s.date < today { before += s.amount }
            else if s.date < tomorrow { todaySpent += s.amount }
            // future-dated spends inside the cycle are ignored until their day comes
        }
        let spendable = max(0, budget - reserved)
        let allowance = max(0, (spendable - before) / Double(daysLeft))
        let leftToday = allowance - todaySpent
        let leftInCycle = spendable - before - todaySpent
        let tomorrowAllowance: Double? = daysLeft > 1 ? max(0, leftInCycle / Double(daysLeft - 1)) : nil
        let avg = (before + todaySpent) / Double(max(1, dayIndex))
        let projected = spendable - avg * Double(daysInCycle)
        let fill = allowance > 0 ? min(1, max(0, leftToday / allowance)) : 0
        let status: BudgetStatus = leftToday < -0.005 ? .over : (fill < 0.3 ? .low : .good)

        return CycleSnapshot(cycleStart: cyc.start, cycleEnd: cyc.end, daysInCycle: daysInCycle,
                             dayIndex: dayIndex, daysLeft: daysLeft, budget: budget, reserved: reserved,
                             spendable: spendable, spentBeforeToday: before, spentToday: todaySpent,
                             todayAllowance: allowance, leftToday: leftToday, leftInCycle: leftInCycle,
                             tomorrowAllowance: tomorrowAllowance, baseDaily: spendable / Double(daysInCycle),
                             averageDaily: avg, projectedLeftover: projected, fill: fill, status: status)
    }

    /// Spend per day for every day of the cycle (index 0 = cycle start).
    static func dailyTotals(cycle: DateInterval, spends: [SpendPoint], calendar: Calendar = .app) -> [(date: Date, total: Double)] {
        let n = max(1, calendar.dateComponents([.day], from: cycle.start, to: cycle.end).day ?? 30)
        var totals = [Double](repeating: 0, count: n)
        for s in spends where s.date >= cycle.start && s.date < cycle.end {
            let i = calendar.dateComponents([.day], from: cycle.start, to: calendar.startOfDay(for: s.date)).day ?? 0
            if i >= 0 && i < n { totals[i] += s.amount }
        }
        return (0..<n).map { (date: calendar.date(byAdding: .day, value: $0, to: cycle.start)!, total: totals[$0]) }
    }

    static func categoryTotals(cycle: DateInterval, spends: [SpendPoint]) -> [(id: String, total: Double)] {
        var map: [String: Double] = [:]
        for s in spends where s.date >= cycle.start && s.date < cycle.end { map[s.categoryID, default: 0] += s.amount }
        let rows: [(id: String, total: Double)] = map.map { (id: $0.key, total: $0.value) }
        return rows.sorted { $0.total > $1.total }
    }

    /// Consecutive days (ending today or yesterday) on which the user either logged something or closed the day.
    static func streak(activeDayKeys: Set<String>, now: Date, calendar: Calendar = .app) -> Int {
        var day = calendar.startOfDay(for: now)
        if !activeDayKeys.contains(day.dayKey) { day = calendar.date(byAdding: .day, value: -1, to: day)! }
        var n = 0
        while activeDayKeys.contains(day.dayKey) {
            n += 1
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        return n
    }

    /// Months until a debt is paid off. `annualRate` in percent; nil result = the payment never covers the interest.
    static func payoffMonths(balance: Double, monthlyPayment: Double, annualRate: Double) -> Int? {
        guard balance > 0 else { return 0 }
        guard monthlyPayment > 0 else { return nil }
        let r = annualRate / 100 / 12
        if r <= 0 { return Int((balance / monthlyPayment).rounded(.up)) }
        let x = 1 - r * balance / monthlyPayment
        guard x > 0 else { return nil }
        return Int((-log(x) / log(1 + r)).rounded(.up))
    }

    /// Next occurrence (today or later) of a monthly billing day.
    static func nextBilling(day: Int, from now: Date, calendar: Calendar = .app) -> Date {
        let today = calendar.startOfDay(for: now)
        let c = calendar.dateComponents([.year, .month], from: today)
        let this = paydayDate(year: c.year!, month: c.month!, payday: day, calendar: calendar)
        if this >= today { return this }
        let next = calendar.date(byAdding: .month, value: 1, to: firstOfMonth(today, calendar))!
        let nc = calendar.dateComponents([.year, .month], from: next)
        return paydayDate(year: nc.year!, month: nc.month!, payday: day, calendar: calendar)
    }
}
