import SwiftUI
import SwiftData

/// "Before you buy": type a price, watch what it does to today and to the rest of the cycle,
/// then buy, sleep on it for 24h, or let it go.
struct WhatIfView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var store: ProStore
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var expenses: [Expense]
    @Query private var charges: [FixedCharge]
    @Query private var wishes: [WishItem]

    @State private var text = ""
    @FocusState private var focused: Bool

    private var parsed: ParsedExpense { QuickParser.parse(text, learned: settings.learned) }
    private var amount: Double { settings.resolved(parsed)?.amount ?? 0 }
    private var before: CycleSnapshot { BudgetMath.snapshot(expenses: expenses, charges: charges, settings: settings) }
    private var after: CycleSnapshot {
        var spends = BudgetMath.spends(expenses)
        if amount > 0 { spends.append(SpendPoint(amount: amount, date: AppClock.now)) }
        return BudgetEngine.snapshot(now: AppClock.now, budget: BudgetMath.budget(settings: settings, expenses: expenses), reserved: BudgetMath.reserved(charges),
                                     payday: settings.paydayDay, spends: spends)
    }
    private var freeUsesLeft: Int { max(0, 3 - wishes.count) }
    private var canPark: Bool { store.isPro || freeUsesLeft > 0 }

    var body: some View {
        let b = before, a = after
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    TextField(T("אוזניות 349", "headphones 349"), text: $text)
                        .font(.system(.title, design: .rounded, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .focused($focused)
                        .autocorrectionDisabled()
                        .padding(16)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .accessibilityIdentifier("whatIfText")

                    HStack(alignment: .bottom, spacing: 26) {
                        dropColumn(T("עכשיו", "Now"), b)
                        Image(systemName: "arrow.forward").font(.title3.weight(.bold)).foregroundStyle(Theme.subtle).padding(.bottom, 70)
                        dropColumn(T("אחרי", "After"), a)
                    }
                    .padding(.top, 4)

                    if amount > 0 {
                        VStack(spacing: 0) {
                            impactRow("sun.max.fill", T("היום", "Today"), b.leftToday, a.leftToday)
                            Divider().opacity(0.5)
                            impactRow("sunrise.fill", T("מחר", "Tomorrow"), b.tomorrowAllowance ?? 0, a.tomorrowAllowance ?? 0)
                            Divider().opacity(0.5)
                            impactRow("calendar", T("עד המשכורת", "Until payday"), b.leftInCycle, a.leftInCycle)
                        }
                        .tipaCard(padding: 14)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))

                        Text(verdict(b, a))
                            .font(.subheadline.weight(.medium)).multilineTextAlignment(.center)
                            .foregroundStyle(a.leftInCycle < 0 ? Theme.bad : (a.status == .over ? Theme.warn : Theme.good))
                            .padding(.horizontal, 12)
                            .accessibilityIdentifier("whatIfVerdict")

                        VStack(spacing: 10) {
                            Button {
                                if canPark {
                                    let w = WishItem(title: parsed.title, amount: amount)
                                    ctx.insert(w); try? ctx.save()
                                    Task { await Reminders.scheduleWish(w) }
                                    router.flash(T("נשמר ל־24 שעות. נדבר מחר 🌙", "Parked for 24 hours. Talk tomorrow 🌙"))
                                    dismiss()
                                } else {
                                    dismiss()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { router.showPaywall = true }
                                }
                            } label: {
                                Label(T("לישון על זה 24 שעות", "Sleep on it for 24h"), systemImage: "moon.zzz.fill").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glassProminent).controlSize(.large)
                            .accessibilityIdentifier("whatIfSleep")

                            HStack(spacing: 10) {
                                Button {
                                    ctx.insert(Expense(amount: amount, title: parsed.title, categoryID: parsed.categoryID, date: AppClock.now))
                                    try? ctx.save()
                                    dismiss()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { router.dripTick += 1 }
                                } label: { Label(T("קונה עכשיו", "Buying now"), systemImage: "bag").frame(maxWidth: .infinity) }
                                    .buttonStyle(.glass).controlSize(.large)
                                    .accessibilityIdentifier("whatIfBuy")
                                Button {
                                    let w = WishItem(title: parsed.title, amount: amount)
                                    w.stateRaw = 2
                                    ctx.insert(w); try? ctx.save()
                                    router.flash(T("\(Money.string(amount)) נשארו אצלך 💧", "\(Money.string(amount)) stays with you 💧"))
                                    dismiss()
                                } label: { Label(T("מוותר", "Skip it"), systemImage: "hand.thumbsup").frame(maxWidth: .infinity) }
                                    .buttonStyle(.glass).controlSize(.large)
                                    .accessibilityIdentifier("whatIfSkip")
                            }
                            if !store.isPro {
                                Text(T("בגרסה החינמית: עוד \(freeUsesLeft) פריטים ברשימת ״לישון על זה״", "Free plan: \(freeUsesLeft) more “sleep on it” items"))
                                    .font(.caption).foregroundStyle(Theme.subtle)
                            }
                        }
                    } else {
                        Text(T("כתבו מה רוצים לקנות וכמה זה עולה — ונראה מה זה עושה לטיפה שלכם, לפני שהכסף יוצא.",
                               "Type what you want and what it costs — see what it does to your drop before the money leaves."))
                            .font(.subheadline).foregroundStyle(Theme.subtle).multilineTextAlignment(.center).padding(.horizontal, 20)
                    }
                }
                .padding(16)
                .animation(.spring(duration: 0.5), value: amount > 0)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground(status: a.status))
            .navigationTitle(T("מה אם?", "What if?"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("סגירה", "Close")) { dismiss() } } }
        }
        .presentationDetents([.large])
        .onAppear { focused = true }
    }

    private func dropColumn(_ title: String, _ s: CycleSnapshot) -> some View {
        VStack(spacing: 8) {
            LiquidDrop(fill: s.fill, status: s.status, reduceMotion: reduceMotion)
                .frame(width: 104, height: 132)
                .animation(.spring(duration: 0.8, bounce: 0.3), value: s.fill)
            Text(Money.string(s.leftToday)).rounded(.headline, .bold).contentTransition(.numericText(value: s.leftToday))
                .foregroundStyle(s.leftToday < 0 ? Theme.bad : Color.primary)
                .animation(.snappy, value: s.leftToday)
            Text(title).font(.caption).foregroundStyle(Theme.subtle)
        }
        .accessibilityElement(children: .combine)
    }

    private func impactRow(_ symbol: String, _ title: String, _ from: Double, _ to: Double) -> some View {
        HStack {
            Label(title, systemImage: symbol).font(.subheadline)
            Spacer()
            Text(Money.string(from)).font(.subheadline).foregroundStyle(Theme.subtle).strikethrough()
            Image(systemName: "arrow.forward").font(.caption2).foregroundStyle(Theme.subtle)
            Text(Money.string(to)).rounded(.subheadline, .bold).foregroundStyle(to < 0 ? Theme.bad : Color.primary)
                .contentTransition(.numericText(value: to))
        }
        .padding(.vertical, 9)
        .animation(.snappy, value: to)
    }

    private func verdict(_ b: CycleSnapshot, _ a: CycleSnapshot) -> String {
        let days = b.baseDaily > 0 ? amount / b.baseDaily : 0
        let dayText = String(format: "%.1f", days)
        if a.leftInCycle < 0 {
            return T("זה יותר ממה שנשאר עד המשכורת. שווה לחכות.", "That's more than you have left until payday. Worth waiting.")
        }
        if a.status == .over {
            return T("זה שווה \(dayText) ימי תקציב. אפשרי — אבל הימים הבאים יירדו ל־\(Money.string(a.tomorrowAllowance ?? 0)).",
                     "That's \(dayText) days of budget. Doable — but the coming days drop to \(Money.string(a.tomorrowAllowance ?? 0)).")
        }
        return T("נכנס בתקציב של היום. לבריאות.", "Fits in today's budget. Enjoy it.")
    }
}
