import SwiftUI
import SwiftData
import WidgetKit

/// Builds the widget snapshot from the live data and hands it to the shared App Group.
enum GlancePublisher {
    static func make(expenses: [Expense], charges: [FixedCharge], settings: AppSettings, now: Date = AppClock.now) -> GlanceData {
        let cycle = BudgetEngine.cycle(containing: now, payday: settings.paydayDay)
        let days = BudgetEngine.dailyTotals(cycle: cycle, spends: BudgetMath.spends(expenses)).map(\.total)
        return GlanceData(language: settings.language, symbol: settings.currencySymbol, payday: settings.paydayDay,
                          baseBudget: settings.cycleBudget,
                          cycleBudget: settings.cycleBudget + BudgetMath.extra(expenses, in: cycle),
                          reserved: BudgetMath.reserved(charges), cycleStart: cycle.start, days: days,
                          hideAmounts: settings.lockEnabled)
    }

    static func publish(_ data: GlanceData) {
        if GlanceStore.save(data) { WidgetCenter.shared.reloadAllTimelines() }
    }

    /// For code that runs outside the views (Siri, Shortcuts).
    @MainActor
    static func publish(ctx: ModelContext, settings: AppSettings) {
        let expenses = (try? ctx.fetch(FetchDescriptor<Expense>())) ?? []
        let charges = (try? ctx.fetch(FetchDescriptor<FixedCharge>())) ?? []
        publish(make(expenses: expenses, charges: charges, settings: settings))
    }
}

/// Keeps the widgets in step with the app: republishes whenever the numbers behind "left today" change.
struct GlanceSync: ViewModifier {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.scenePhase) private var scenePhase
    @Query private var expenses: [Expense]
    @Query private var charges: [FixedCharge]

    func body(content: Content) -> some View {
        let data = GlancePublisher.make(expenses: expenses, charges: charges, settings: settings)
        content
            .onChange(of: data, initial: true) { _, new in push(new) }
            // Leaving the app is the moment a widget is looked at next.
            .onChange(of: scenePhase) { _, phase in if phase != .active { push(data) } }
    }

    private func push(_ data: GlanceData) {
        // Automated runs use a throwaway store; they must not write into the real shared container.
        guard !AppRouter.underUITest else { return }
        GlancePublisher.publish(data)
    }
}
