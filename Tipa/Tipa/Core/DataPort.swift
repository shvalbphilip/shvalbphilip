import Foundation
import SwiftData

/// CSV export (for spreadsheets) and full JSON backup/restore. Everything stays on the device unless the user shares the file.
enum DataPort {
    struct Backup: Codable {
        struct E: Codable { var amount: Double; var title: String; var categoryID: String; var date: Date; var note: String; var holdRaw: Int }
        struct C: Codable { var name: String; var amount: Double; var billingDay: Int; var isSubscription: Bool; var cancelBy: Date?; var isActive: Bool; var includeInBudget: Bool; var note: String }
        struct D: Codable { var name: String; var originalBalance: Double; var balance: Double; var monthlyPayment: Double; var annualRate: Double; var paymentDay: Int }
        struct G: Codable { var name: String; var emoji: String; var target: Double; var saved: Double; var monthly: Double; var deadline: Date? }
        struct W: Codable { var title: String; var amount: Double; var createdAt: Date; var decideAfter: Date; var stateRaw: Int }
        var version = 1
        var exportedAt = Date()
        var cycleBudget: Double
        var paydayDay: Int
        var expenses: [E]
        var charges: [C]
        var debts: [D]
        var goals: [G]
        var wishes: [W]
        // Added after version 1 shipped; optional so older backup files still open.
        var closedDays: [String]? = nil
        var learned: [String: String]? = nil
        var currencySymbol: String? = nil
        var tripCurrency: String? = nil
        var tripRate: Double? = nil
    }

    static func csvField(_ s: String) -> String {
        if s.contains(",") || s.contains("\"") || s.contains("\n") { return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        return s
    }

    static func csv(_ rows: [(date: Date, amount: Double, title: String, category: String, status: String, note: String)]) -> String {
        var out = "date,amount,title,category,status,note\n"
        for r in rows.sorted(by: { $0.date < $1.date }) {
            out += [r.date.dayKey, Money.plain(r.amount), csvField(r.title), csvField(r.category), r.status, csvField(r.note)].joined(separator: ",") + "\n"
        }
        return out
    }

    @MainActor
    static func exportCSV(_ ctx: ModelContext) throws -> URL {
        let all = try ctx.fetch(FetchDescriptor<Expense>())
        let text = csv(all.map { ($0.date, $0.amount, $0.displayTitle, $0.category.he, $0.isCounted ? "counted" : ($0.isIncome ? "money-in" : ($0.isPendingHold ? "hold-pending" : "hold-released")), $0.note) })
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tipa-expenses-\(AppClock.now.dayKey).csv")
        // BOM so spreadsheet apps open Hebrew correctly.
        try ("\u{FEFF}" + text).data(using: .utf8)!.write(to: url, options: .atomic)
        return url
    }

    @MainActor
    static func makeBackup(_ ctx: ModelContext, settings: AppSettings) throws -> Backup {
        var b = try makeDataBackup(ctx, settings: settings)
        b.closedDays = settings.closedDays
        b.learned = settings.learned
        b.currencySymbol = settings.currencySymbol
        b.tripCurrency = settings.tripCurrency
        b.tripRate = settings.tripRate
        return b
    }

    @MainActor
    private static func makeDataBackup(_ ctx: ModelContext, settings: AppSettings) throws -> Backup {
        Backup(cycleBudget: settings.cycleBudget, paydayDay: settings.paydayDay,
               expenses: try ctx.fetch(FetchDescriptor<Expense>()).map { .init(amount: $0.amount, title: $0.title, categoryID: $0.categoryID, date: $0.date, note: $0.note, holdRaw: $0.holdRaw) },
               charges: try ctx.fetch(FetchDescriptor<FixedCharge>()).map { .init(name: $0.name, amount: $0.amount, billingDay: $0.billingDay, isSubscription: $0.isSubscription, cancelBy: $0.cancelBy, isActive: $0.isActive, includeInBudget: $0.includeInBudget, note: $0.note) },
               debts: try ctx.fetch(FetchDescriptor<Debt>()).map { .init(name: $0.name, originalBalance: $0.originalBalance, balance: $0.balance, monthlyPayment: $0.monthlyPayment, annualRate: $0.annualRate, paymentDay: $0.paymentDay) },
               goals: try ctx.fetch(FetchDescriptor<Goal>()).map { .init(name: $0.name, emoji: $0.emoji, target: $0.target, saved: $0.saved, monthly: $0.monthly, deadline: $0.deadline) },
               wishes: try ctx.fetch(FetchDescriptor<WishItem>()).map { .init(title: $0.title, amount: $0.amount, createdAt: $0.createdAt, decideAfter: $0.decideAfter, stateRaw: $0.stateRaw) })
    }

    static func encode(_ b: Backup) throws -> Data {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try enc.encode(b)
    }

    static func decode(_ data: Data) throws -> Backup {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try dec.decode(Backup.self, from: data)
    }

    @MainActor
    static func exportBackup(_ ctx: ModelContext, settings: AppSettings) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tipa-backup-\(AppClock.now.dayKey).json")
        try encode(try makeBackup(ctx, settings: settings)).write(to: url, options: .atomic)
        return url
    }

    /// Replaces everything with the backup's contents. Returns the number of expenses restored.
    @MainActor
    @discardableResult
    static func restore(_ b: Backup, into ctx: ModelContext, settings: AppSettings) -> Int {
        DemoData.clear(ctx)
        settings.cycleBudget = b.cycleBudget
        settings.paydayDay = b.paydayDay
        // The streak and learned categories belong to the restored data, not to whatever was here before.
        settings.closedDays = b.closedDays ?? []
        settings.learned = b.learned ?? [:]
        if let c = b.currencySymbol { settings.currencySymbol = c }
        if let t = b.tripCurrency { settings.tripCurrency = t }
        if let r = b.tripRate { settings.tripRate = r }
        for e in b.expenses { ctx.insert(Expense(amount: e.amount, title: e.title, categoryID: e.categoryID, date: e.date, note: e.note, holdRaw: e.holdRaw)) }
        for c in b.charges {
            let m = FixedCharge(name: c.name, amount: c.amount, billingDay: c.billingDay, isSubscription: c.isSubscription, cancelBy: c.cancelBy, includeInBudget: c.includeInBudget, note: c.note)
            m.isActive = c.isActive
            ctx.insert(m)
        }
        for d in b.debts {
            let m = Debt(name: d.name, balance: d.balance, monthlyPayment: d.monthlyPayment, annualRate: d.annualRate, paymentDay: d.paymentDay)
            m.originalBalance = d.originalBalance
            ctx.insert(m)
        }
        for g in b.goals { ctx.insert(Goal(name: g.name, emoji: g.emoji, target: g.target, saved: g.saved, monthly: g.monthly, deadline: g.deadline)) }
        for w in b.wishes {
            let m = WishItem(title: w.title, amount: w.amount)
            m.createdAt = w.createdAt; m.decideAfter = w.decideAfter; m.stateRaw = w.stateRaw
            ctx.insert(m)
        }
        try? ctx.save()
        return b.expenses.count
    }
}
