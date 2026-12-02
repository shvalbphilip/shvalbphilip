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
    static func spends(_ expenses: [Expense]) -> [SpendPoint] {
        expenses.filter(\.isCounted).map(\.point)
    }
    static func snapshot(expenses: [Expense], charges: [FixedCharge], settings: AppSettings, now: Date = AppClock.now) -> CycleSnapshot {
        BudgetEngine.snapshot(now: now, budget: settings.cycleBudget, reserved: reserved(charges),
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
