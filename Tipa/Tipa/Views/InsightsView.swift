import SwiftUI
import SwiftData
import Charts

struct InsightsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var store: ProStore
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @Query private var charges: [FixedCharge]
    @Query private var wishes: [WishItem]

    @State private var offset = 0          // 0 = current cycle, -1 = previous…
    @State private var selectedAngle: Double?
    @State private var shareImage: Image?

    private var now: Date { AppClock.now }

    private var cycle: DateInterval {
        var c = BudgetEngine.cycle(containing: now, payday: settings.paydayDay)
        if offset < 0 {
            for _ in 0..<(-offset) { c = BudgetEngine.cycle(containing: c.start.addingDays(-1), payday: settings.paydayDay) }
        }
        return c
    }
    private var spends: [SpendPoint] { BudgetMath.spends(expenses) }
    private var hasOlderData: Bool { expenses.contains { $0.date < cycle.start } }

    var body: some View {
        let cyc = cycle
        let days = BudgetEngine.dailyTotals(cycle: cyc, spends: spends)
        let cats = BudgetEngine.categoryTotals(cycle: cyc, spends: spends)
        let total = cats.reduce(0) { $0 + $1.total }
        let spendable = BudgetMath.spendable(settings: settings, charges: charges, expenses: expenses, cycle: cyc)
        let snap = BudgetMath.snapshot(expenses: expenses, charges: charges, settings: settings, now: now)

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    cyclePicker(cyc)
                    if total == 0 {
                        ContentUnavailableView {
                            Label(T("אין עדיין נתונים למחזור הזה", "No data for this cycle yet"), systemImage: "chart.bar.xaxis")
                        } description: {
                            Text(T("רשמו כמה הוצאות והתמונה תתחיל להתבהר.", "Log a few expenses and the picture will fill in."))
                        }
                        .tipaCard()
                    } else {
                        summaryCard(total: total, spendable: spendable, snap: snap)
                        dailyCard(days: days, base: spendable / Double(max(1, days.count)))
                        ProGate(title: T("לאן הכסף הולך", "Where the money goes")) { categoryCard(cats: cats, total: total) }
                        ProGate(title: T("החוזרים הגדולים", "Top repeats")) { topItemsCard(cyc) }
                        habitsCard(cyc, days: days)
                        shareCard(total: total, spendable: spendable, cats: cats, snap: snap)
                    }
                }
                .padding(16)
            }
            .background(AppBackground())
            .navigationTitle(T("תובנות", "Insights"))
        }
    }

    private func cyclePicker(_ cyc: DateInterval) -> some View {
        HStack {
            Button {
                if store.isPro { withAnimation(.snappy) { offset -= 1 } } else { router.showPaywall = true }
            } label: { Image(systemName: "chevron.backward").frame(width: 36, height: 36) }
                .buttonStyle(.glass).buttonBorderShape(.circle)
                .disabled(!hasOlderData)
                .accessibilityLabel(T("מחזור קודם", "Previous cycle"))
                .accessibilityIdentifier("prevCycle")
            Spacer()
            VStack(spacing: 2) {
                Text(offset == 0 ? T("המחזור הנוכחי", "Current cycle") : T("מחזור קודם", "Earlier cycle")).font(.subheadline.weight(.semibold))
                Text("\(cyc.start.formattedShort()) – \(cyc.end.addingDays(-1).formattedShort())").font(.caption).foregroundStyle(Theme.subtle)
            }
            Spacer()
            Button { withAnimation(.snappy) { offset = min(0, offset + 1) } } label: { Image(systemName: "chevron.forward").frame(width: 36, height: 36) }
                .buttonStyle(.glass).buttonBorderShape(.circle)
                .disabled(offset == 0)
                .accessibilityLabel(T("מחזור הבא", "Next cycle"))
        }
    }

    private func summaryCard(total: Double, spendable: Double, snap: CycleSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(Money.string(total)).font(.system(.largeTitle, design: .rounded, weight: .heavy)).contentTransition(.numericText(value: total))
                Text(T("מתוך \(Money.string(spendable))", "of \(Money.string(spendable))")).font(.subheadline).foregroundStyle(Theme.subtle)
            }
            ProgressBar(value: spendable > 0 ? total / spendable : 1, tint: total > spendable ? Theme.bad : Theme.accent)
            if offset == 0 {
                let ok = snap.projectedLeftover >= 0
                Label(ok ? T("בקצב הזה יישארו לך \(Money.string(snap.projectedLeftover)) בסוף המחזור.", "At this pace you'll finish the cycle with \(Money.string(snap.projectedLeftover)) to spare.")
                         : T("בקצב הזה יחסרו \(Money.string(-snap.projectedLeftover)) בסוף המחזור. \(Money.string(snap.tomorrowAllowance ?? 0)) ליום יחזירו אותך למסלול.",
                             "At this pace you'll be \(Money.string(-snap.projectedLeftover)) short. \(Money.string(snap.tomorrowAllowance ?? 0)) a day gets you back on track."),
                      systemImage: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.subheadline).foregroundStyle(ok ? Theme.good : Theme.warn)
                    .accessibilityIdentifier("paceLine")
            }
        }
        .tipaCard()
    }

    private func dailyCard(days: [(date: Date, total: Double)], base: Double) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: T("יום־יום", "Day by day"), trailing: T("קו = \(Money.string(base)) ליום", "line = \(Money.string(base))/day"))
            Chart {
                ForEach(days, id: \.date) { d in
                    BarMark(x: .value("day", d.date, unit: .day), y: .value("spent", d.total))
                        .foregroundStyle(d.total > base ? AnyShapeStyle(LinearGradient(colors: Theme.liquid(.low), startPoint: .top, endPoint: .bottom))
                                                        : AnyShapeStyle(LinearGradient(colors: Theme.liquid(.good), startPoint: .top, endPoint: .bottom)))
                        .cornerRadius(4)
                        .opacity(d.date > now ? 0.25 : 1)
                }
                RuleMark(y: .value("base", base))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .foregroundStyle(Theme.subtle)
            }
            .chartXAxis { AxisMarks(values: .stride(by: .day, count: 7)) { _ in AxisGridLine(); AxisValueLabel(format: .dateTime.day()) } }
            .chartYAxis { AxisMarks(position: .leading) }
            .frame(height: 180)
            .accessibilityIdentifier("dailyChart")
        }
        .tipaCard()
    }

    private func categoryCard(cats: [(id: String, total: Double)], total: Double) -> some View {
        let selected = selectedCategory(cats)
        return VStack(alignment: .leading, spacing: 14) {
            SectionTitle(text: T("לאן הכסף הולך", "Where the money goes"))
            Chart(cats, id: \.id) { c in
                SectorMark(angle: .value("total", c.total), innerRadius: .ratio(0.64), angularInset: 2)
                    .cornerRadius(6)
                    .foregroundStyle(SpendCategory.get(c.id).color)
                    .opacity(selected == nil || selected == c.id ? 1 : 0.35)
            }
            .chartAngleSelection(value: $selectedAngle)
            .chartLegend(.hidden)
            .frame(height: 210)
            .chartBackground { _ in
                VStack(spacing: 2) {
                    let sel = selected.flatMap { id in cats.first { $0.id == id } }
                    Text(sel.map { SpendCategory.get($0.id).name } ?? T("סה״כ", "Total")).font(.caption).foregroundStyle(Theme.subtle)
                    Text(Money.string(sel?.total ?? total)).rounded(.title2, .bold).contentTransition(.numericText())
                }
                .animation(.snappy, value: selected)
            }
            VStack(spacing: 10) {
                ForEach(cats.prefix(6), id: \.id) { c in
                    let cat = SpendCategory.get(c.id)
                    HStack(spacing: 10) {
                        CategoryIcon(category: cat, size: 30)
                        Text(cat.name).font(.subheadline)
                        Spacer()
                        Text("\(Int((c.total / max(total, 1) * 100).rounded()))%").font(.caption).foregroundStyle(Theme.subtle)
                        Text(Money.string(c.total)).rounded(.subheadline, .semibold)
                    }
                }
            }
        }
        .tipaCard()
    }

    private func selectedCategory(_ cats: [(id: String, total: Double)]) -> String? {
        guard let a = selectedAngle else { return nil }
        var acc = 0.0
        for c in cats { acc += c.total; if a <= acc { return c.id } }
        return nil
    }

    private func topItemsCard(_ cyc: DateInterval) -> some View {
        let inCycle = expenses.filter { $0.isCounted && $0.date >= cyc.start && $0.date < cyc.end }
        let grouped = Dictionary(grouping: inCycle) { QuickParser.normalize($0.displayTitle) }
        let rows = grouped.map { (title: $0.value.first!.displayTitle, count: $0.value.count, total: $0.value.reduce(0) { $0 + $1.amount }, cat: $0.value.first!.category) }
            .sorted { $0.total > $1.total }.prefix(5)
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: T("החוזרים הגדולים", "Top repeats"))
            ForEach(Array(rows), id: \.title) { r in
                HStack(spacing: 10) {
                    CategoryIcon(category: r.cat, size: 30)
                    VStack(alignment: .leading) {
                        Text(r.title).font(.subheadline.weight(.medium))
                        Text(T("\(r.count) פעמים", "\(r.count)×")).font(.caption).foregroundStyle(Theme.subtle)
                    }
                    Spacer()
                    Text(Money.string(r.total)).rounded(.subheadline, .semibold)
                }
            }
        }
        .tipaCard()
    }

    private func habitsCard(_ cyc: DateInterval, days: [(date: Date, total: Double)]) -> some View {
        let streak = BudgetEngine.streak(activeDayKeys: BudgetMath.activeDayKeys(expenses: expenses, settings: settings), now: now)
        let past = days.filter { $0.date <= now }
        let noSpend = past.filter { $0.total == 0 }.count
        let kept = wishes.filter { $0.stateRaw == 2 }.reduce(0) { $0 + $1.amount }
        let biggest = past.max { $0.total < $1.total }
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: T("הרגלים", "Habits"))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                habit("flame.fill", Theme.warn, "\(streak)", T("ימי רצף של רישום", "day logging streak"))
                habit("leaf.fill", Theme.good, "\(noSpend)", T("ימים בלי הוצאות", "no-spend days"))
                habit("moon.zzz.fill", Color(hex: 0x7C8CFF), Money.string(kept), T("נשאר אצלך כי חיכית", "kept by waiting"))
                habit("arrow.up.forward.circle.fill", Theme.bad, Money.string(biggest?.total ?? 0), T("היום הכי יקר", "priciest day"))
            }
        }
        .tipaCard()
    }

    private func habit(_ symbol: String, _ tint: Color, _ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text(value).rounded(.title3, .bold)
            Text(label).font(.caption).foregroundStyle(Theme.subtle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    @MainActor
    private func shareCard(total: Double, spendable: Double, cats: [(id: String, total: Double)], snap: CycleSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: T("כרטיס סיכום לשיתוף", "Shareable recap card"))
            Text(T("תמונה אחת עם האחוזים וההרגלים — בלי סכומים, כדי שאפשר יהיה לשתף.", "One image with percentages and habits — no amounts, so it's safe to share."))
                .font(.subheadline).foregroundStyle(Theme.subtle)
            if store.isPro {
                let card = RecapCard(cycle: cycle, usedShare: spendable > 0 ? total / spendable : 0, cats: cats, total: total,
                                     streak: BudgetEngine.streak(activeDayKeys: BudgetMath.activeDayKeys(expenses: expenses, settings: settings), now: now))
                    .environment(\.layoutDirection, Lang.direction)
                if let img = shareImage {
                    ShareLink(item: img, preview: SharePreview(T("הסיכום שלי בטיפה", "My Tipa recap"), image: img)) {
                        Label(T("שיתוף הכרטיס", "Share card"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent).controlSize(.large)
                    .accessibilityIdentifier("shareRecap")
                    img.resizable().scaledToFit().frame(maxHeight: 280).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .frame(maxWidth: .infinity)
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                } else {
                    Button {
                        let r = ImageRenderer(content: card)
                        r.scale = 3
                        if let ui = r.uiImage { withAnimation(.bouncy) { shareImage = Image(uiImage: ui) } }
                    } label: {
                        Label(T("יצירת כרטיס", "Create card"), systemImage: "sparkles").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent).controlSize(.large)
                    .accessibilityIdentifier("makeRecap")
                }
            } else {
                Button { router.showPaywall = true } label: {
                    Label(T("זמין ב־Pro", "Available in Pro"), systemImage: "lock.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass).controlSize(.large)
            }
        }
        .tipaCard()
        .onChange(of: offset) { _, _ in shareImage = nil }
    }
}

/// Blurs Pro-only content for free users and offers the unlock.
struct ProGate<Content: View>: View {
    @EnvironmentObject private var store: ProStore
    @EnvironmentObject private var router: AppRouter
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        if store.isPro {
            content
        } else {
            content
                .blur(radius: 9)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .overlay {
                    Button { router.showPaywall = true } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "lock.fill").font(.title3)
                            Text(title).font(.headline)
                            Text(T("נפתח עם טיפה Pro", "Unlock with Tipa Pro")).font(.caption)
                        }
                        .padding(.horizontal, 22).padding(.vertical, 14)
                    }
                    .buttonStyle(.glass)
                    .accessibilityIdentifier("proGate")
                }
        }
    }
}

/// Rendered off-screen to an image. Deliberately shows shares and habits, never absolute amounts.
struct RecapCard: View {
    let cycle: DateInterval
    let usedShare: Double
    let cats: [(id: String, total: Double)]
    let total: Double
    let streak: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Image(systemName: "drop.fill").font(.title2)
                Text(T("טיפה", "Tipa")).font(.system(.title2, design: .rounded, weight: .heavy))
                Spacer()
                Text("\(cycle.start.formattedShort()) – \(cycle.end.addingDays(-1).formattedShort())").font(.footnote)
            }
            Text(T("השתמשתי ב־\(Int((usedShare * 100).rounded()))% מהתקציב", "I've used \(Int((usedShare * 100).rounded()))% of my budget"))
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 10) {
                ForEach(cats.prefix(4), id: \.id) { c in
                    let cat = SpendCategory.get(c.id)
                    let share = c.total / max(total, 1)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Label(cat.name, systemImage: cat.symbol).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text("\(Int((share * 100).rounded()))%").font(.subheadline.weight(.bold))
                        }
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.white.opacity(0.18))
                                Capsule().fill(.white).frame(width: max(6, g.size.width * share))
                            }
                        }.frame(height: 6)
                    }
                }
            }
            HStack {
                Label(T("\(streak) ימי רצף", "\(streak)-day streak"), systemImage: "flame.fill")
                Spacer()
                Text(T("כמה נשאר לי להיום?", "How much is left today?")).opacity(0.8)
            }
            .font(.footnote.weight(.semibold))
        }
        .foregroundStyle(.white)
        .padding(26)
        .frame(width: 360)
        .background(
            LinearGradient(colors: [Color(hex: 0x0B3B45), Color(hex: 0x0FA79B), Color(hex: 0x5BE7C4)], startPoint: .topLeading, endPoint: .bottomTrailing)
        )
    }
}
