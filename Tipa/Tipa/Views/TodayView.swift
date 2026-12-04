import SwiftUI
import SwiftData
import Combine

struct TodayView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var router: AppRouter
    @Environment(\.modelContext) private var ctx
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @Query private var charges: [FixedCharge]

    @State private var now = AppClock.now
    @State private var celebrate = 0

    private var snap: CycleSnapshot { BudgetMath.snapshot(expenses: expenses, charges: charges, settings: settings, now: now) }
    private var todays: [Expense] {
        let start = now.startOfDay, end = now.startOfDay.addingDays(1)
        return expenses.filter { $0.date >= start && $0.date < end }
    }
    private var pendingHolds: [Expense] { expenses.filter(\.isPendingHold) }
    private var streak: Int {
        BudgetEngine.streak(activeDayKeys: BudgetMath.activeDayKeys(expenses: expenses, settings: settings), now: now)
    }

    var body: some View {
        let s = snap
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    header(s)
                    DropHero(snap: s)
                    Text(Mood.line(s))
                        .font(.subheadline).foregroundStyle(Theme.subtle)
                        .multilineTextAlignment(.center).padding(.horizontal, 24)
                        .contentTransition(.opacity)
                        .accessibilityIdentifier("moodLine")
                    actions
                    stats(s)
                    WeekStrip(expenses: expenses, now: now, baseDaily: s.baseDaily)
                    alerts(s)
                    todayList(s)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(AppBackground(status: s.status))
            .navigationTitle(T("טיפה", "Tipa"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill").foregroundStyle(streak > 0 ? Theme.warn : Theme.subtle)
                            .symbolEffect(.bounce, value: streak)
                        Text("\(streak)").rounded(.subheadline, .bold).contentTransition(.numericText())
                    }
                    .padding(.horizontal, 6)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(T("רצף של \(streak) ימים", "\(streak)-day streak"))
                    .accessibilityIdentifier("streak")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { router.showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel(T("הגדרות", "Settings"))
                        .accessibilityIdentifier("openSettings")
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { now = AppClock.now } }
        // An app left open across midnight must start the new day on its own.
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in now = AppClock.now }
        .onAppear { now = AppClock.now }
        .sensoryFeedback(trigger: celebrate) { _, _ in settings.hapticsOn ? .success : nil }
    }

    // MARK: Pieces

    private func header(_ s: CycleSnapshot) -> some View {
        VStack(spacing: 4) {
            Text(now.formattedDay()).font(.subheadline.weight(.medium)).foregroundStyle(Theme.subtle)
            Text(T("יום \(s.dayIndex) מתוך \(s.daysInCycle) · עוד \(s.daysLeft) ימים למשכורת",
                   "Day \(s.dayIndex) of \(s.daysInCycle) · \(s.daysLeft) days to payday"))
                .font(.caption).foregroundStyle(Theme.subtle)
        }
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
    }

    private var actions: some View {
        GlassEffectContainer(spacing: 14) {
            HStack(spacing: 12) {
                Button { router.add() } label: {
                    Label(T("הוצאה", "Expense"), systemImage: "plus")
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .accessibilityIdentifier("addExpense")

                Button { router.showWhatIf = true } label: {
                    Label(T("מה אם?", "What if?"), systemImage: "sparkles")
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.glass)
                .accessibilityIdentifier("whatIf")
            }
        }
    }

    private func stats(_ s: CycleSnapshot) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        return layout {
            StatChip(title: T("נשאר עד המשכורת", "Left this cycle"), value: Money.string(s.leftInCycle),
                     symbol: "calendar", tint: s.leftInCycle >= 0 ? Theme.accent : Theme.bad)
            StatChip(title: T("מחר יהיה לך", "Tomorrow you get"),
                     value: s.tomorrowAllowance.map { Money.string($0) } ?? T("משכורת", "Payday"),
                     symbol: "sunrise.fill", tint: Theme.warn)
            StatChip(title: s.projectedLeftover >= 0 ? T("צפוי להישאר בסוף", "Projected leftover") : T("צפוי לחסור בסוף", "Projected shortfall"),
                     value: Money.string(abs(s.projectedLeftover)),
                     symbol: s.projectedLeftover >= 0 ? "arrow.up.right" : "arrow.down.right",
                     tint: s.projectedLeftover >= 0 ? Theme.good : Theme.bad)
        }
    }

    @ViewBuilder
    private func alerts(_ s: CycleSnapshot) -> some View {
        let urgent = charges.filter { c in
            guard c.isActive, let by = c.cancelBy else { return false }
            let d = Calendar.app.dateComponents([.day], from: now.startOfDay, to: by.startOfDay).day ?? 99
            return d >= 0 && d <= 7
        }
        if !urgent.isEmpty || !pendingHolds.isEmpty {
            VStack(spacing: 10) {
                ForEach(urgent) { c in
                    let d = Calendar.app.dateComponents([.day], from: now.startOfDay, to: (c.cancelBy ?? now).startOfDay).day ?? 0
                    Button { router.tab = 3 } label: {
                        AlertRow(symbol: "scissors", tint: Theme.bad,
                                 title: T("לבטל את \(c.name)", "Cancel \(c.name)"),
                                 detail: d == 0 ? T("היום היום האחרון · \(Money.string(c.amount, decimals: true)) לחודש", "Last day today · \(Money.string(c.amount, decimals: true))/mo")
                                               : T("עוד \(d) ימים · \(Money.string(c.amount, decimals: true)) לחודש", "\(d) days left · \(Money.string(c.amount, decimals: true))/mo"))
                    }.buttonStyle(.plain)
                }
                if !pendingHolds.isEmpty {
                    Button { router.tab = 3 } label: {
                        AlertRow(symbol: "hourglass", tint: Theme.warn,
                                 title: T("\(pendingHolds.count) פיקדונות ממתינים", "\(pendingHolds.count) pending holds"),
                                 detail: T("\(Money.string(pendingHolds.reduce(0) { $0 + $1.amount }, decimals: true)) לא נספרו עדיין — שוחררו או חויבו?",
                                           "\(Money.string(pendingHolds.reduce(0) { $0 + $1.amount }, decimals: true)) not counted yet — released or charged?"))
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    private func todayList(_ s: CycleSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: T("היום", "Today"),
                         trailing: todays.isEmpty ? nil : Money.string(s.spentToday, decimals: true))
            if todays.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: settings.closedDays.contains(now.dayKey) ? "checkmark.seal.fill" : "drop")
                        .font(.system(size: 34)).foregroundStyle(Theme.accent)
                        .symbolEffect(.bounce, value: celebrate)
                    if settings.closedDays.contains(now.dayKey) {
                        Text(T("יום בלי הוצאות — נרשם. כל הכבוד.", "No-spend day — logged. Nice."))
                            .font(.subheadline).foregroundStyle(Theme.subtle)
                    } else {
                        Text(T("עוד לא נרשמו הוצאות היום.", "Nothing logged today yet."))
                            .font(.subheadline).foregroundStyle(Theme.subtle)
                        Button {
                            withAnimation(.bouncy) { settings.closeDay(now); celebrate += 1 }
                        } label: {
                            Label(T("לא הוצאתי כלום היום", "I spent nothing today"), systemImage: "checkmark")
                        }
                        .buttonStyle(.bordered).buttonBorderShape(.capsule)
                        .accessibilityIdentifier("closeDay")
                    }
                }
                .frame(maxWidth: .infinity)
                .tipaCard(padding: 22)
            } else {
                VStack(spacing: 0) {
                    ForEach(todays) { e in
                        Button { router.edit(e) } label: { ExpenseRow(expense: e).padding(.vertical, 10) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button { router.edit(e) } label: { Label(T("עריכה", "Edit"), systemImage: "pencil") }
                                Button(role: .destructive) { withAnimation { deleteExpense(e, ctx: ctx, router: router) } } label: {
                                    Label(T("מחיקה", "Delete"), systemImage: "trash")
                                }
                            }
                            .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .opacity))
                        if e.persistentModelID != todays.last?.persistentModelID { Divider().opacity(0.5) }
                    }
                }
                .tipaCard(padding: 14)
                .animation(.spring(duration: 0.5), value: todays.count)
            }
        }
    }
}

/// The drop with today's number. It owns its own motion state, so tilting or splashing it redraws only this view
/// and not the whole screen (which would recompute the budget from every stored expense on each frame).
struct DropHero: View {
    let snap: CycleSnapshot
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    @State private var agitation = 0.0
    @State private var tilt = 0.0
    @State private var appeared = false
    @State private var pulse = 0
    /// Follows the text-size setting; the drop is a fixed vessel, so growth is capped and the text shrinks to fit.
    @ScaledMetric(relativeTo: .largeTitle) private var heroSize: CGFloat = 52

    var body: some View {
        let s = snap
        ZStack {
            // The falling drip that plays when an expense lands.
            Circle()
                .fill(LinearGradient(colors: Theme.liquid(s.status), startPoint: .top, endPoint: .bottom))
                .frame(width: 14, height: 14)
                .phaseAnimator([0, 1, 2], trigger: router.dripTick) { view, phase in
                    view.offset(y: phase == 0 ? 120 : (phase == 1 ? 150 : 215))
                        .opacity(phase == 1 ? 1 : 0)
                        .scaleEffect(phase == 2 ? 0.4 : 1)
                } animation: { phase in
                    phase == 1 ? .easeOut(duration: 0.12) : (phase == 2 ? .easeIn(duration: 0.45) : .linear(duration: 0.01))
                }
                .accessibilityHidden(true)

            LiquidDrop(fill: appeared ? s.fill : 0, agitation: agitation, tilt: tilt, status: s.status, reduceMotion: reduceMotion)
                .frame(width: 236, height: 300)
                .shadow(color: Theme.statusColor(s.status).opacity(0.35), radius: 28, y: 14)
                .animation(.spring(duration: 0.9, bounce: 0.25), value: s.fill)
                .animation(.spring(duration: 0.9, bounce: 0.25), value: appeared)
                .animation(.easeInOut(duration: 0.6), value: s.status)

            VStack(spacing: 2) {
                Text(s.leftToday >= 0 ? T("נשאר להיום", "Left today") : T("חריגה היום", "Over today"))
                    .font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.9))
                Text(Money.string(abs(s.leftToday)))
                    .font(.system(size: min(heroSize, 64), weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(value: s.leftToday))
                    .minimumScaleFactor(0.5).lineLimit(1)
                    .accessibilityIdentifier("leftToday")
                Text(T("מתוך \(Money.string(s.todayAllowance))", "of \(Money.string(s.todayAllowance))"))
                    .font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.9))
            }
            .shadow(color: .black.opacity(0.35), radius: 5, y: 2)
            .frame(width: 190)
            // White figures sit on bright liquid when the drop is full; a soft dark halo keeps them readable.
            .background {
                Ellipse().fill(Theme.vessel.opacity(contrast == .increased ? 0.8 : 0.42))
                    .frame(width: 200, height: 118).blur(radius: 22)
            }
            .offset(y: 46)
            .animation(.snappy(duration: 0.5), value: s.leftToday)
            .allowsHitTesting(false)
        }
        .frame(height: 310)
        .contentShape(Rectangle())
        // A pan that begins only for sideways movement. A vertical swipe makes it fail at once,
        // so the page still scrolls when the finger starts on the drop.
        .gesture(HorizontalPan(
            onChange: { dx, vx in
                guard !reduceMotion else { return }
                tilt = max(-1, min(1, Double(dx) / 90))
                agitation = min(1, Double(abs(vx)) / 900 + 0.2)
            },
            onEnd: {
                withAnimation(.interpolatingSpring(stiffness: 60, damping: 4)) { tilt = 0 }
                withAnimation(.easeOut(duration: 1.6)) { agitation = 0 }
            }))
        .onTapGesture { splash() }
        .onChange(of: router.dripTick) { _, _ in splash() }
        .onAppear { if !appeared { appeared = true } }
        .sensoryFeedback(trigger: pulse) { _, _ in settings.hapticsOn ? .impact(flexibility: .soft) : nil }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(s.leftToday >= 0
            ? T("נשאר להיום \(Money.plain(s.leftToday.rounded())) מתוך \(Money.plain(s.todayAllowance.rounded()))",
                "\(Money.plain(s.leftToday.rounded())) left today out of \(Money.plain(s.todayAllowance.rounded()))")
            : T("חריגה היום של \(Money.plain((-s.leftToday).rounded()))", "Over today by \(Money.plain((-s.leftToday).rounded()))"))
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("drop")
    }

    private func splash() {
        guard !reduceMotion else { return }
        pulse += 1
        agitation = 1
        withAnimation(.easeOut(duration: 1.8)) { agitation = 0 }
    }
}

/// UIKit pan recognizer that declines to begin unless the movement is mostly horizontal.
struct HorizontalPan: UIGestureRecognizerRepresentable {
    var onChange: (_ translationX: CGFloat, _ velocityX: CGFloat) -> Void
    var onEnd: () -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let v = pan.velocity(in: pan.view)
            return abs(v.x) > abs(v.y)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .changed: onChange(pan.translation(in: pan.view).x, pan.velocity(in: pan.view).x)
        case .ended, .cancelled, .failed: onEnd()
        default: break
        }
    }
}

struct AlertRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let detail: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.headline).foregroundStyle(tint)
                .frame(width: 40, height: 40).background(tint.opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(Theme.subtle)
            }
            Spacer()
            Image(systemName: "chevron.forward").font(.caption.weight(.bold)).foregroundStyle(Theme.subtle)
        }
        .tipaCard(padding: 12)
        .accessibilityElement(children: .combine)
    }
}

/// Last seven days as small liquid bars. Tall bar = heavy day; tinted when above the base daily amount.
struct WeekStrip: View {
    let expenses: [Expense]
    let now: Date
    let baseDaily: Double

    /// One pass over the expenses instead of one filter per day.
    private var days: [(date: Date, total: Double)] {
        let start = now.startOfDay.addingDays(-6)
        var totals = [Double](repeating: 0, count: 7)
        for e in expenses where e.isCounted && e.date >= start {
            let i = Calendar.app.dateComponents([.day], from: start, to: e.date.startOfDay).day ?? -1
            if i >= 0 && i < 7 { totals[i] += e.amount }
        }
        return (0..<7).map { (start.addingDays($0), totals[$0]) }
    }

    var body: some View {
        let data = days
        let maxV = max(baseDaily, data.map(\.total).max() ?? 1, 1)
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: T("7 ימים אחרונים", "Last 7 days"),
                         trailing: T("ממוצע \(Money.string(data.map(\.total).reduce(0, +) / 7))", "avg \(Money.string(data.map(\.total).reduce(0, +) / 7))"))
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(data, id: \.date) { d in
                    let over = d.total > baseDaily + 0.5
                    VStack(spacing: 6) {
                        ZStack(alignment: .bottom) {
                            Capsule().fill(Theme.cardStroke.opacity(0.5)).frame(height: 64)
                            Capsule()
                                .fill(LinearGradient(colors: Theme.liquid(over ? .low : .good), startPoint: .top, endPoint: .bottom))
                                .frame(height: max(d.total > 0 ? 8 : 0, 64 * d.total / maxV))
                        }
                        .frame(maxWidth: 26)
                        Text(weekday(d.date)).font(.caption2.weight(d.date.dayKey == now.dayKey ? .bold : .regular))
                            .foregroundStyle(d.date.dayKey == now.dayKey ? Color.primary : Theme.subtle)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(d.date.formattedDay()): \(Money.plain(d.total))")
                }
            }
            .animation(.spring(duration: 0.7), value: data.map(\.total))
        }
        .tipaCard()
    }

    private func weekday(_ d: Date) -> String { DayFormat.string(d, template: "EEEEE") }
}
