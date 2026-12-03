import SwiftUI
import SwiftData

enum PlanSheet: Identifiable {
    case charge(FixedCharge?), debt(Debt?), goal(Goal?)
    var id: String {
        switch self {
        case .charge(let c): return "c-\(c?.uid.uuidString ?? "new")"
        case .debt(let d): return "d-\(d?.uid.uuidString ?? "new")"
        case .goal(let g): return "g-\(g?.uid.uuidString ?? "new")"
        }
    }
}

struct PlanView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var store: ProStore
    @Environment(\.modelContext) private var ctx
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @Query(sort: \FixedCharge.createdAt) private var charges: [FixedCharge]
    @Query(sort: \Debt.createdAt) private var debts: [Debt]
    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @Query(sort: \WishItem.createdAt, order: .reverse) private var wishes: [WishItem]

    @State private var sheet: PlanSheet?
    @State private var cheer = 0

    static let freeLimit = 2
    private var now: Date { AppClock.now }
    private var holds: [Expense] { expenses.filter(\.isPendingHold) }
    private var waiting: [WishItem] { wishes.filter { $0.stateRaw == 0 } }
    private var kept: Double { wishes.filter { $0.stateRaw == 2 }.reduce(0) { $0 + $1.amount } }
    private var activeCharges: [FixedCharge] { charges.filter(\.isActive) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    wishSection
                    if !holds.isEmpty { holdSection }
                    chargeSection
                    debtSection
                    goalSection
                }
                .padding(16)
            }
            .background(AppBackground())
            .navigationTitle(T("תכנון", "Plan"))
            .sheet(item: $sheet) { s in
                Group {
                    switch s {
                    case .charge(let c): ChargeForm(charge: c)
                    case .debt(let d): DebtForm(debt: d)
                    case .goal(let g): GoalForm(goal: g)
                    }
                }
                .withAppEnvironment(settings)
            }
            .sensoryFeedback(trigger: cheer) { _, _ in settings.hapticsOn ? .success : nil }
        }
    }

    private func gatedAdd(count: Int, _ make: PlanSheet) {
        if store.isPro || count < Self.freeLimit { sheet = make } else { router.showPaywall = true }
    }

    private func header(_ title: String, _ trailing: String? = nil, id: String, add: @escaping () -> Void) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).rounded(.title3, .bold).accessibilityAddTraits(.isHeader)
            if let trailing { Text(trailing).font(.subheadline).foregroundStyle(Theme.subtle) }
            Spacer()
            Button(action: add) { Image(systemName: "plus").font(.subheadline.weight(.bold)).frame(width: 30, height: 30) }
                .buttonStyle(.glass).buttonBorderShape(.circle)
                .accessibilityLabel(T("הוספה: \(title)", "Add: \(title)"))
                .accessibilityIdentifier(id)
        }
    }

    // MARK: Sleep on it

    private var wishSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            header(T("לישון על זה", "Sleep on it"), kept > 0 ? T("נשארו אצלך \(Money.string(kept))", "\(Money.string(kept)) kept") : nil, id: "addWish") {
                router.showWhatIf = true
            }
            if waiting.isEmpty {
                Text(T("רוצים לקנות משהו? בדקו קודם ב״מה אם?״ ושימו אותו כאן ל־24 שעות. הרבה פעמים הרצון עובר — והכסף נשאר.",
                       "Tempted by something? Run it through “What if?” and park it here for 24 hours. Often the urge passes — and the money stays."))
                    .font(.subheadline).foregroundStyle(Theme.subtle)
                    .tipaCard()
            } else {
                ForEach(waiting) { w in
                    let ready = now >= w.decideAfter
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: ready ? "bell.badge.fill" : "moon.zzz.fill")
                                .foregroundStyle(ready ? Theme.warn : Color(hex: 0x7C8CFF))
                                .symbolEffect(.bounce, value: ready)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(w.title.isEmpty ? T("קנייה", "Purchase") : w.title).font(.headline)
                                Text(ready ? T("עברו 24 שעות. עדיין רוצים?", "24 hours passed. Still want it?") : waitText(w))
                                    .font(.caption).foregroundStyle(Theme.subtle)
                            }
                            Spacer()
                            Text(Money.string(w.amount)).rounded(.headline, .bold)
                        }
                        HStack(spacing: 10) {
                            Button {
                                withAnimation(.bouncy) { w.stateRaw = 2 }
                                try? ctx.save(); cheer += 1
                                router.flash(T("\(Money.string(w.amount)) נשארו אצלך 💧", "\(Money.string(w.amount)) stays with you 💧"))
                            } label: { Label(T("ויתרתי", "Skip it"), systemImage: "hand.thumbsup.fill").frame(maxWidth: .infinity) }
                                .buttonStyle(.borderedProminent).tint(Theme.good)
                                .accessibilityIdentifier("wishSkip")
                            Button {
                                withAnimation(.snappy) { w.stateRaw = 1 }
                                ctx.insert(Expense(amount: w.amount, title: w.title, categoryID: QuickParser.categorize(w.title, learned: settings.learned), date: now))
                                try? ctx.save()
                                router.dripTick += 1
                            } label: { Label(T("קניתי", "Bought it"), systemImage: "bag.fill").frame(maxWidth: .infinity) }
                                .buttonStyle(.bordered)
                                .accessibilityIdentifier("wishBuy")
                        }
                    }
                    .tipaCard()
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
                }
            }
        }
    }

    private func waitText(_ w: WishItem) -> String {
        let h = max(1, Int((w.decideAfter.timeIntervalSince(now) / 3600).rounded(.up)))
        return T("מחכים עוד \(h) שעות לפני שמחליטים", "Waiting \(h) more hours before deciding")
    }

    // MARK: Holds

    private var holdSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(T("פיקדונות ממתינים", "Pending holds")).rounded(.title3, .bold)
                Text(Money.string(holds.reduce(0) { $0 + $1.amount }, decimals: true)).font(.subheadline).foregroundStyle(Theme.subtle)
                Spacer()
            }
            ForEach(holds) { h in
                VStack(spacing: 10) {
                    ExpenseRow(expense: h, showDate: true)
                    HStack(spacing: 10) {
                        Button {
                            withAnimation(.bouncy) { h.holdRaw = 2 }; try? ctx.save(); cheer += 1
                        } label: { Label(T("שוחרר", "Released"), systemImage: "checkmark").frame(maxWidth: .infinity) }
                            .buttonStyle(.borderedProminent).tint(Theme.good)
                            .accessibilityIdentifier("holdReleased")
                        Button {
                            withAnimation(.snappy) { h.holdRaw = 0 }; try? ctx.save(); router.dripTick += 1
                        } label: { Label(T("חויב בסוף", "Got charged"), systemImage: "creditcard").frame(maxWidth: .infinity) }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier("holdCharged")
                    }
                }
                .tipaCard()
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            }
        }
    }

    // MARK: Subscriptions & fixed charges

    private var chargeSection: some View {
        let monthly = activeCharges.reduce(0) { $0 + $1.amount }
        return VStack(alignment: .leading, spacing: 12) {
            header(T("מנויים וקבועים", "Subscriptions & fixed"),
                   monthly > 0 ? T("\(Money.string(monthly)) לחודש · \(Money.string(monthly * 12)) לשנה", "\(Money.string(monthly))/mo · \(Money.string(monthly * 12))/yr") : nil,
                   id: "addCharge") { gatedAdd(count: charges.count, .charge(nil)) }
            if charges.isEmpty {
                emptyHint("repeat.circle", T("הוסיפו מנויים וחיובים קבועים. הם ירדו אוטומטית מהתקציב היומי, ותקבלו תזכורת לפני מועד ביטול.",
                                             "Add subscriptions and fixed bills. They're set aside from your daily budget automatically, and you get a nudge before a cancel-by date."))
            } else {
                VStack(spacing: 0) {
                    ForEach(charges) { c in
                        Button { sheet = .charge(c) } label: { chargeRow(c) }.buttonStyle(.plain)
                        if c.uid != charges.last?.uid { Divider().opacity(0.5) }
                    }
                }
                .tipaCard(padding: 14)
            }
        }
    }

    private func chargeRow(_ c: FixedCharge) -> some View {
        let next = BudgetEngine.nextBilling(day: c.billingDay, from: now)
        let days = Calendar.app.dateComponents([.day], from: now.startOfDay, to: next).day ?? 0
        return HStack(spacing: 12) {
            Image(systemName: c.isSubscription ? "repeat" : "doc.text.fill")
                .foregroundStyle(c.isActive ? Theme.accent : Theme.subtle)
                .frame(width: 40, height: 40).background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(c.name).font(.body.weight(.medium)).strikethrough(!c.isActive)
                if !c.isActive {
                    Text(T("בוטל", "Cancelled")).font(.caption).foregroundStyle(Theme.good)
                } else if let by = c.cancelBy {
                    let d = Calendar.app.dateComponents([.day], from: now.startOfDay, to: by.startOfDay).day ?? 0
                    Label(d < 0 ? T("מועד הביטול עבר", "Cancel-by date passed") : (d == 0 ? T("לבטל היום", "Cancel today") : T("לבטל בתוך \(d) ימים", "Cancel within \(d) days")),
                          systemImage: "scissors")
                        .font(.caption.weight(.semibold)).foregroundStyle(d <= 7 ? Theme.bad : Theme.warn)
                } else {
                    Text(days == 0 ? T("מתחדש היום", "Renews today") : T("מתחדש בעוד \(days) ימים · \(next.formattedShort())", "Renews in \(days) days · \(next.formattedShort())"))
                        .font(.caption).foregroundStyle(Theme.subtle)
                }
            }
            Spacer()
            Text(Money.string(c.amount, decimals: true)).rounded(.body, .semibold).foregroundStyle(c.isActive ? Color.primary : Theme.subtle)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    // MARK: Debts

    private var debtSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            header(T("חובות", "Debts"), nil, id: "addDebt") { gatedAdd(count: debts.count, .debt(nil)) }
            if debts.isEmpty {
                emptyHint("flag.checkered", T("הוסיפו הלוואה ותראו מתי היא נגמרת — ואיך כל תשלום מקרב את הסוף.", "Add a loan to see when it ends — and how each payment pulls the finish line closer."))
            } else {
                ForEach(debts) { d in
                    let months = BudgetEngine.payoffMonths(balance: d.balance, monthlyPayment: d.monthlyPayment, annualRate: d.annualRate)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(d.name).font(.headline)
                                Text(T("\(Money.string(d.monthlyPayment)) בחודש", "\(Money.string(d.monthlyPayment))/month")).font(.caption).foregroundStyle(Theme.subtle)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(Money.string(d.balance)).rounded(.title3, .bold).contentTransition(.numericText(value: d.balance))
                                Text(T("נותר", "left")).font(.caption).foregroundStyle(Theme.subtle)
                            }
                        }
                        ProgressBar(value: d.progress, tint: Color(hex: 0x7C8CFF))
                        HStack {
                            Group {
                                if d.balance <= 0 {
                                    Label(T("נסגר! 🎉", "Paid off! 🎉"), systemImage: "checkmark.seal.fill").foregroundStyle(Theme.good)
                                } else if let m = months {
                                    let end = Calendar.app.date(byAdding: .month, value: m, to: now) ?? now
                                    Text(T("עוד \(m) תשלומים · סיום \(monthYear(end))", "\(m) payments left · done \(monthYear(end))"))
                                } else {
                                    Label(T("התשלום לא מכסה את הריבית", "Payment doesn't cover the interest"), systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.bad)
                                }
                            }
                            .font(.caption.weight(.medium)).foregroundStyle(Theme.subtle)
                            Spacer()
                            if d.balance > 0 {
                                Button {
                                    let interest = d.balance * d.annualRate / 100 / 12
                                    let principal = max(0, d.monthlyPayment - interest)
                                    withAnimation(.spring(duration: 0.6)) { d.balance = max(0, d.balance - principal) }
                                    try? ctx.save(); cheer += 1
                                } label: { Text(T("שילמתי תשלום", "Log payment")) }
                                    .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
                                    .accessibilityIdentifier("debtPay")
                            }
                        }
                    }
                    .tipaCard()
                    .contentShape(Rectangle())
                    .onTapGesture { sheet = .debt(d) }
                    .accessibilityAction(named: Text(T("עריכה", "Edit"))) { sheet = .debt(d) }
                }
            }
        }
    }

    // MARK: Goals

    private var goalSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            header(T("יעדי חיסכון", "Savings goals"), nil, id: "addGoal") { gatedAdd(count: goals.count, .goal(nil)) }
            if goals.isEmpty {
                emptyHint("target", T("טיול, כרית ביטחון, מעבר דירה — תנו ליעד שם ותראו אותו מתמלא.", "A trip, an emergency cushion, a move — name the goal and watch it fill."))
            } else {
                ForEach(goals) { g in
                    HStack(spacing: 14) {
                        ZStack {
                            Circle().stroke(Theme.accent.opacity(0.15), lineWidth: 7)
                            Circle().trim(from: 0, to: g.progress)
                                .stroke(LinearGradient(colors: Theme.liquid(.good), startPoint: .top, endPoint: .bottom), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .animation(.spring(duration: 0.8), value: g.progress)
                            Text(g.emoji).font(.title3)
                        }
                        .frame(width: 58, height: 58)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(g.name).font(.headline)
                            Text("\(Money.string(g.saved)) / \(Money.string(g.target))").rounded(.subheadline, .semibold).contentTransition(.numericText(value: g.saved))
                            Text(goalHint(g)).font(.caption).foregroundStyle(Theme.subtle)
                        }
                        Spacer()
                        if g.saved < g.target && g.monthly > 0 {
                            Button {
                                withAnimation(.spring(duration: 0.7)) { g.saved = min(g.target, g.saved + g.monthly) }
                                try? ctx.save(); cheer += 1
                            } label: { Image(systemName: "plus").font(.headline).frame(width: 34, height: 34) }
                                .buttonStyle(.glass).buttonBorderShape(.circle)
                                .accessibilityLabel(T("הפקדה של \(Money.plain(g.monthly)) ל\(g.name)", "Deposit \(Money.plain(g.monthly)) to \(g.name)"))
                                .accessibilityIdentifier("goalDeposit")
                        }
                    }
                    .tipaCard()
                    .contentShape(Rectangle())
                    .onTapGesture { sheet = .goal(g) }
                    .accessibilityAction(named: Text(T("עריכה", "Edit"))) { sheet = .goal(g) }
                }
            }
        }
    }

    private func goalHint(_ g: Goal) -> String {
        if g.saved >= g.target { return T("הושג! 🎉", "Reached! 🎉") }
        guard g.monthly > 0 else { return T("קבעו הפקדה חודשית כדי לראות תחזית", "Set a monthly deposit to see a forecast") }
        let m = Int(((g.target - g.saved) / g.monthly).rounded(.up))
        let end = Calendar.app.date(byAdding: .month, value: m, to: now) ?? now
        if let dl = g.deadline, end > dl {
            return T("בקצב הזה: \(monthYear(end)) — אחרי היעד", "At this pace: \(monthYear(end)) — past your deadline")
        }
        return T("עוד \(m) הפקדות · \(monthYear(end))", "\(m) deposits to go · \(monthYear(end))")
    }

    private func monthYear(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Lang.locale
        f.setLocalizedDateFormatFromTemplate("MMMyyyy")
        return f.string(from: d)
    }

    private func emptyHint(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Theme.accent)
            Text(text).font(.subheadline).foregroundStyle(Theme.subtle)
        }
        .tipaCard()
    }
}
