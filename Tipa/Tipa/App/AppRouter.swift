import SwiftUI

struct AddContext: Identifiable {
    let id = UUID()
    var editing: Expense?
    var prefill: String = ""
}

struct UndoItem: Equatable {
    var amount: Double
    var title: String
    var categoryID: String
    var date: Date
    var note: String
    var holdRaw: Int
}

final class AppRouter: ObservableObject {
    /// True only in a debug build launched by the UI tests.
    static var underUITest: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-uiTest")
        #else
        return false
        #endif
    }
    /// Set by the lock screen; sheets that reveal figures wait while it is true.
    @Published var locked = AppSettings.shared.lockEnabled
    @Published var tab = 0
    @Published var addContext: AddContext?
    @Published var showSettings = false
    @Published var showPaywall = false
    @Published var showWhatIf = false
    /// Bumped whenever an expense lands, so Today can play the drip.
    @Published var dripTick = 0
    @Published var toast: String?
    @Published var undo: UndoItem?

    func add(prefill: String = "") { addContext = AddContext(editing: nil, prefill: prefill) }
    func edit(_ e: Expense) { addContext = AddContext(editing: e) }

    private var addPending = false
    /// Opens the add sheet now, or as soon as the lock screen clears. `resume` only replays a request that was waiting.
    func addWhenUnlocked(resume: Bool = false) {
        if resume && !addPending { return }
        if locked { addPending = true; return }
        addPending = false
        if addContext == nil { add() }
    }

    func flash(_ message: String) {
        toast = message
        let current = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in
            if self?.toast == current { withAnimation(.snappy) { self?.toast = nil } }
        }
    }
}

enum BudgetMath {
    static func reserved(_ charges: [FixedCharge]) -> Double {
        charges.filter { $0.isActive && $0.includeInBudget }.reduce(0) { $0 + $1.amount }
    }
    /// One-off money in (refunds, gifts) logged inside the given cycle.
    static func extra(_ expenses: [Expense], in cycle: DateInterval) -> Double {
        expenses.filter { $0.isIncome && $0.date >= cycle.start && $0.date < cycle.end }.reduce(0) { $0 + $1.amount }
    }
    /// The cycle budget including one-off money in for the cycle containing `date`.
    static func budget(settings: AppSettings, expenses: [Expense], at date: Date = AppClock.now) -> Double {
        settings.cycleBudget + extra(expenses, in: BudgetEngine.cycle(containing: date, payday: settings.paydayDay))
    }
    /// What can actually be spent in the given cycle: budget + money in − reserved fixed charges.
    static func spendable(settings: AppSettings, charges: [FixedCharge], expenses: [Expense], cycle: DateInterval) -> Double {
        max(0, settings.cycleBudget + extra(expenses, in: cycle) - reserved(charges))
    }
    static func spends(_ expenses: [Expense]) -> [SpendPoint] {
        expenses.filter(\.isCounted).map(\.point)
    }
    static func snapshot(expenses: [Expense], charges: [FixedCharge], settings: AppSettings, now: Date = AppClock.now) -> CycleSnapshot {
        BudgetEngine.snapshot(now: now, budget: budget(settings: settings, expenses: expenses, at: now), reserved: reserved(charges),
                              payday: settings.paydayDay, spends: spends(expenses))
    }
    static func activeDayKeys(expenses: [Expense], settings: AppSettings) -> Set<String> {
        var s = Set(settings.closedDays)
        for e in expenses { s.insert(e.date.dayKey) }
        return s
    }
}

enum Mood {
    static func line(_ s: CycleSnapshot) -> String {
        switch s.status {
        case .over:
            let over = Money.string(-s.leftToday)
            if let t = s.tomorrowAllowance {
                return T("חרגת היום ב־\(over). מחר מתאזן ל־\(Money.string(t)) — בלי דרמה.",
                         "You're \(over) over today. Tomorrow rebalances to \(Money.string(t)) — no drama.")
            }
            return T("חרגת היום ב־\(over). מחר משכורת.", "You're \(over) over today. Payday is tomorrow.")
        case .low:
            return T("נשארו טיפות אחרונות להיום. לאט לאט.", "Just a few drops left for today. Easy does it.")
        case .good:
            if s.spentToday == 0 { return T("טיפה מלאה. היום עוד לא נגעת בה.", "A full drop. You haven't touched today yet.") }
            return T("יש אוויר. ממשיכים רגוע.", "Plenty of room. Keep it easy.")
        }
    }

    static func reaction(amount: Double, snapshot: CycleSnapshot) -> String? {
        guard snapshot.todayAllowance > 0 else { return nil }
        let share = amount / snapshot.todayAllowance
        if share >= 1.5 { return T("אוּף, זאת הייתה טיפה רצינית 🌊", "Whoa, that was a big splash 🌊") }
        if share >= 0.8 { return T("כמעט כל היום בקנייה אחת 👀", "Nearly the whole day in one go 👀") }
        return nil
    }
}
