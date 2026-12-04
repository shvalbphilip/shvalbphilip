import AppIntents
import SwiftData

/// "Hey Siri, log an expense in Tipa" / Shortcuts / Action button.
struct LogExpenseIntent: AppIntent {
    static var title: LocalizedStringResource = "Log an expense"
    static var description = IntentDescription("Logs an expense from free text such as “coffee 14”.")

    @Parameter(title: "Expense", description: "What you bought and how much, e.g. coffee 14")
    var text: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let settings = AppSettings.shared
        let parsed = QuickParser.parse(text, learned: settings.learned)
        guard let entry = settings.resolved(parsed) else {
            return .result(dialog: IntentDialog(stringLiteral: T("לא מצאתי סכום. נסו למשל ״קפה 14״.", "I couldn't find an amount. Try “coffee 14”.")))
        }
        let ctx = Persistence.shared.mainContext
        ctx.insert(Expense(amount: entry.amount, title: InputGuard.title(parsed.title), categoryID: parsed.categoryID, date: AppClock.now.addingDays(parsed.dayOffset), holdRaw: entry.holdRaw))
        try ctx.save()
        GlancePublisher.publish(ctx: ctx, settings: settings)
        let snap = IntentSupport.snapshot(ctx: ctx, settings: settings)
        return .result(dialog: IntentDialog(stringLiteral: T("נרשם. נשאר להיום \(Money.plain(snap.leftToday.rounded())) \(Money.symbol).",
                                                              "Logged. \(Money.symbol)\(Money.plain(snap.leftToday.rounded())) left today.")))
    }
}

struct LeftTodayIntent: AppIntent {
    static var title: LocalizedStringResource = "How much is left today"
    static var description = IntentDescription("Tells you how much you can still spend today.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let settings = AppSettings.shared
        let snap = IntentSupport.snapshot(ctx: Persistence.shared.mainContext, settings: settings)
        let v = Money.plain(abs(snap.leftToday).rounded())
        let line = snap.leftToday >= 0
            ? T("נשאר לך להיום \(v) \(Money.symbol).", "You have \(Money.symbol)\(v) left today.")
            : T("חרגת היום ב־\(v) \(Money.symbol).", "You're \(Money.symbol)\(v) over today.")
        return .result(dialog: IntentDialog(stringLiteral: line))
    }
}

enum IntentSupport {
    @MainActor
    static func snapshot(ctx: ModelContext, settings: AppSettings) -> CycleSnapshot {
        let expenses = (try? ctx.fetch(FetchDescriptor<Expense>())) ?? []
        let charges = (try? ctx.fetch(FetchDescriptor<FixedCharge>())) ?? []
        return BudgetMath.snapshot(expenses: expenses, charges: charges, settings: settings)
    }
}

struct TipaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LeftTodayIntent(),
                    phrases: ["How much is left today in \(.applicationName)", "\(.applicationName) left today"],
                    shortTitle: "Left today", systemImageName: "drop.fill")
        AppShortcut(intent: LogExpenseIntent(),
                    phrases: ["Log an expense in \(.applicationName)", "Add expense to \(.applicationName)"],
                    shortTitle: "Log expense", systemImageName: "plus.circle.fill")
    }
}
