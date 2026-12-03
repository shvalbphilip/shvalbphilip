import SwiftUI
import SwiftData

/// Shown once when a new pay cycle begins: a calm look back at the cycle that just ended.
struct CycleWrapView: View {
    let cycle: DateInterval

    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var router: AppRouter
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var expenses: [Expense]
    @Query private var charges: [FixedCharge]
    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @State private var shown = false

    var body: some View {
        let spends = BudgetMath.spends(expenses)
        let cats = BudgetEngine.categoryTotals(cycle: cycle, spends: spends)
        let total = cats.reduce(0) { $0 + $1.total }
        let spendable = BudgetMath.spendable(settings: settings, charges: charges, expenses: expenses, cycle: cycle)
        let left = spendable - total
        let days = BudgetEngine.dailyTotals(cycle: cycle, spends: spends)
        let noSpend = days.filter { $0.total == 0 }.count
        let fill = spendable > 0 ? min(1, max(0, left / spendable)) : 0

        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Text("\(cycle.start.formattedShort()) – \(cycle.end.addingDays(-1).formattedShort())")
                        .font(.subheadline).foregroundStyle(Theme.subtle)
                    LiquidDrop(fill: shown ? fill : 0, status: left >= 0 ? .good : .over, reduceMotion: reduceMotion)
                        .frame(width: 150, height: 190)
                        .animation(.spring(duration: 1.6, bounce: 0.3), value: shown)
                    VStack(spacing: 6) {
                        Text(left >= 0 ? T("סיימת את המחזור עם", "You finished the cycle with") : T("המחזור נגמר בחריגה של", "The cycle ended over by"))
                            .font(.headline).foregroundStyle(Theme.subtle)
                        Text(Money.string(abs(shown ? left : 0)))
                            .font(.system(size: 56, weight: .heavy, design: .rounded))
                            .foregroundStyle(left >= 0 ? Theme.good : Theme.bad)
                            .contentTransition(.numericText(value: shown ? left : 0))
                            .animation(.smooth(duration: 1.2), value: shown)
                            .accessibilityIdentifier("wrapAmount")
                        Text(left >= 0 ? T("נשארו בכיס. שווה להעביר אותם ליעד חיסכון.", "left in your pocket. Worth moving to a savings goal.")
                                       : T("קורה. המחזור החדש מתחיל נקי.", "It happens. The new cycle starts clean."))
                            .font(.subheadline).foregroundStyle(Theme.subtle).multilineTextAlignment(.center)
                    }
                    HStack(spacing: 10) {
                        StatChip(title: T("הוצאת", "Spent"), value: Money.string(total), symbol: "creditcard.fill")
                        StatChip(title: T("ימים בלי הוצאות", "No-spend days"), value: "\(noSpend)", symbol: "leaf.fill", tint: Theme.good)
                        if let top = cats.first {
                            StatChip(title: SpendCategory.get(top.id).name, value: Money.string(top.total), symbol: SpendCategory.get(top.id).symbol, tint: SpendCategory.get(top.id).color)
                        }
                    }
                    if left >= 1 {
                        ForEach(goals.filter { $0.saved < $0.target }.prefix(2)) { g in
                            Button {
                                let moved = min(left.rounded(.down), g.target - g.saved)
                                g.saved += moved
                                try? ctx.save()
                                router.flash(T("\(Money.string(moved)) עברו ל\(g.name) \(g.emoji)", "\(Money.string(moved)) moved to \(g.name) \(g.emoji)"))
                                dismiss()
                            } label: {
                                Label(T("להעביר ל\(g.name) \(g.emoji)", "Move it to \(g.name) \(g.emoji)"), systemImage: "arrow.down.to.line")
                                    .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                            }
                            .buttonStyle(.glass).controlSize(.large)
                            .accessibilityIdentifier("wrapToGoal")
                        }
                    }
                    Button { dismiss() } label: {
                        Text(T("מתחילים מחזור חדש 💧", "Start the new cycle 💧")).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent).controlSize(.large)
                    .accessibilityIdentifier("wrapDone")
                }
                .padding(20)
            }
            .background(AppBackground(status: left >= 0 ? .good : .over))
            .navigationTitle(T("סיכום המחזור", "Cycle wrap-up"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear { withAnimation { shown = true } }
        .sensoryFeedback(.success, trigger: shown)
    }
}

/// Decides when the wrap-up should appear and remembers that it was seen.
struct CycleWrapPresenter: ViewModifier {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var router: AppRouter
    @Query private var expenses: [Expense]
    @State private var wrap: WrapItem?

    struct WrapItem: Identifiable { let cycle: DateInterval; var id: Date { cycle.start } }

    func body(content: Content) -> some View {
        content
            .sheet(item: $wrap) { w in CycleWrapView(cycle: w.cycle).withAppEnvironment(settings) }
            .onAppear(perform: check)
            .onChange(of: scenePhase) { _, p in if p == .active { check() } }
            .onChange(of: router.locked) { _, isLocked in if isLocked { wrap = nil } else { check() } }
    }

    private func check() {
        // Never show spending totals on top of the lock screen.
        guard !(settings.lockEnabled && router.locked) else { return }
        let current = BudgetEngine.cycle(containing: AppClock.now, payday: settings.paydayDay)
        let key = current.start.dayKey
        defer { settings.lastWrapCycle = key }
        // String day keys sort chronologically; a payday change that moves the cycle start backwards is not a new cycle.
        guard !settings.lastWrapCycle.isEmpty, settings.lastWrapCycle < key, settings.lastWrapPayday == 0 || settings.lastWrapPayday == settings.paydayDay else {
            settings.lastWrapPayday = settings.paydayDay
            return
        }
        settings.lastWrapPayday = settings.paydayDay
        let previous = BudgetEngine.cycle(containing: current.start.addingDays(-1), payday: settings.paydayDay)
        guard expenses.contains(where: { $0.isCounted && $0.date >= previous.start && $0.date < previous.end }) else { return }
        wrap = WrapItem(cycle: previous)
    }
}
