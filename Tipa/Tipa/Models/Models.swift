import Foundation
import SwiftData

@Model
final class Expense {
    var uid: UUID = UUID()
    var amount: Double = 0
    var title: String = ""
    var categoryID: String = "other"
    var date: Date = Date()
    var note: String = ""
    /// 0 = normal expense, 1 = pending hold/deposit (not counted), 2 = hold released (never charged),
    /// 3 = one-off money in (refund, gift): raises the budget of the cycle it falls in
    var holdRaw: Int = 0
    var createdAt: Date = Date()

    init(amount: Double, title: String, categoryID: String, date: Date, note: String = "", holdRaw: Int = 0) {
        self.uid = UUID()
        self.amount = amount
        self.title = title
        self.categoryID = categoryID
        self.date = date
        self.note = note
        self.holdRaw = holdRaw
        self.createdAt = AppClock.now
    }

    var isCounted: Bool { holdRaw == 0 }
    var isPendingHold: Bool { holdRaw == 1 }
    var isReleasedHold: Bool { holdRaw == 2 }
    var isIncome: Bool { holdRaw == 3 }
    var category: SpendCategory { SpendCategory.get(categoryID) }
    var displayTitle: String { title.isEmpty ? category.name : title }
    var point: SpendPoint { SpendPoint(amount: amount, date: date, categoryID: categoryID, title: displayTitle) }
}

/// A subscription or fixed monthly bill. Reserved out of the cycle budget when `includeInBudget` is on.
@Model
final class FixedCharge {
    var uid: UUID = UUID()
    var name: String = ""
    var amount: Double = 0
    var billingDay: Int = 1
    var isSubscription: Bool = true
    var cancelBy: Date?
    var isActive: Bool = true
    var includeInBudget: Bool = true
    var note: String = ""
    var createdAt: Date = Date()

    init(name: String, amount: Double, billingDay: Int, isSubscription: Bool = true, cancelBy: Date? = nil,
         includeInBudget: Bool = true, note: String = "") {
        self.uid = UUID()
        self.name = name
        self.amount = amount
        self.billingDay = billingDay
        self.isSubscription = isSubscription
        self.cancelBy = cancelBy
        self.isActive = true
        self.includeInBudget = includeInBudget
        self.note = note
        self.createdAt = AppClock.now
    }
}

@Model
final class Debt {
    var uid: UUID = UUID()
    var name: String = ""
    var originalBalance: Double = 0
    var balance: Double = 0
    var monthlyPayment: Double = 0
    var annualRate: Double = 0
    var paymentDay: Int = 1
    var createdAt: Date = Date()

    init(name: String, balance: Double, monthlyPayment: Double, annualRate: Double = 0, paymentDay: Int = 1) {
        self.uid = UUID()
        self.name = name
        self.originalBalance = balance
        self.balance = balance
        self.monthlyPayment = monthlyPayment
        self.annualRate = annualRate
        self.paymentDay = paymentDay
        self.createdAt = AppClock.now
    }

    var progress: Double { originalBalance > 0 ? min(1, max(0, 1 - balance / originalBalance)) : 0 }
}

@Model
final class Goal {
    var uid: UUID = UUID()
    var name: String = ""
    var emoji: String = "🎯"
    var target: Double = 0
    var saved: Double = 0
    var monthly: Double = 0
    var deadline: Date?
    var createdAt: Date = Date()

    init(name: String, emoji: String, target: Double, saved: Double = 0, monthly: Double = 0, deadline: Date? = nil) {
        self.uid = UUID()
        self.name = name
        self.emoji = emoji
        self.target = target
        self.saved = saved
        self.monthly = monthly
        self.deadline = deadline
        self.createdAt = AppClock.now
    }

    var progress: Double { target > 0 ? min(1, max(0, saved / target)) : 0 }
}

/// "Sleep on it" list: things you wanted to buy and decided to wait on.
@Model
final class WishItem {
    var uid: UUID = UUID()
    var title: String = ""
    var amount: Double = 0
    var createdAt: Date = Date()
    var decideAfter: Date = Date()
    /// 0 = waiting, 1 = bought, 2 = skipped (money kept)
    var stateRaw: Int = 0

    init(title: String, amount: Double, hours: Int = 24) {
        self.uid = UUID()
        self.title = title
        self.amount = amount
        self.createdAt = AppClock.now
        self.decideAfter = AppClock.now.addingTimeInterval(Double(hours) * 3600)
        self.stateRaw = 0
    }
}

enum Persistence {
    static let schema = Schema([Expense.self, FixedCharge.self, Debt.self, Goal.self, WishItem.self])
    static var shared: ModelContainer = make(inMemory: false)
    /// True when the on-disk store could not be opened and the app is running on a temporary one.
    static var storageFailed = false

    static func make(inMemory: Bool) -> ModelContainer {
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        do { return try ModelContainer(for: schema, configurations: [config]) }
        catch {
            // Last resort so the app still opens: an in-memory store. The UI warns that nothing will be kept.
            if !inMemory { storageFailed = true }
            let mem = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            return try! ModelContainer(for: schema, configurations: [mem])
        }
    }
}
