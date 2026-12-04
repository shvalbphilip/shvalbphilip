import SwiftUI
import SwiftData

struct AddExpenseSheet: View {
    let context: AddContext

    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var router: AppRouter
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @Query private var charges: [FixedCharge]

    @State private var text = ""
    @State private var categoryOverride: String?
    @State private var date = AppClock.now
    @State private var dateTouched = false
    @State private var isHold = false
    @State private var incomeOn = false
    @State private var note = ""
    @FocusState private var focused: Bool

    private var parsed: ParsedExpense { QuickParser.parse(text, learned: settings.learned, literal: context.editing != nil) }
    private var categoryID: String { categoryOverride ?? parsed.categoryID }
    private var effectiveDate: Date { dateTouched ? date : AppClock.now.addingDays(parsed.dayOffset) }
    /// The amount in home currency: converted when the text names the trip currency.
    private var homeAmount: Double? { parsed.amount.map { settings.converted($0, currency: parsed.currency) ?? $0 } }
    private var isConverted: Bool { parsed.amount != nil && settings.converted(parsed.amount ?? 0, currency: parsed.currency) != nil }
    private var canSave: Bool { homeAmount.flatMap(InputGuard.amount) != nil }
    private var isIncome: Bool { incomeOn || parsed.isIncome }

    /// Most frequent recent entries, offered as one-tap repeats.
    private var suggestions: [(title: String, amount: Double)] {
        var counts: [String: (title: String, amount: Double, n: Int)] = [:]
        for e in expenses.prefix(120) where !e.title.isEmpty && e.isCounted {
            let k = QuickParser.normalize(e.title)
            let cur = counts[k]
            counts[k] = (e.title, cur?.amount ?? e.amount, (cur?.n ?? 0) + 1)
        }
        return counts.values.sorted { $0.n > $1.n }.prefix(6).map { ($0.title, $0.amount) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    TextField(T("קפה 14", "coffee 14"), text: $text, axis: .vertical)
                        .font(.system(.title, design: .rounded, weight: .semibold))
                        .focused($focused)
                        .submitLabel(.done)
                        .autocorrectionDisabled()
                        .onChange(of: text) { _, new in
                            // Return key on a vertical field inserts a newline: treat it as "save".
                            if new.contains("\n") {
                                text = new.replacingOccurrences(of: "\n", with: "")
                                if canSave { save() }
                            }
                        }
                        .padding(16)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.accent.opacity(focused ? 0.7 : 0.2), lineWidth: 1.5))
                        .accessibilityIdentifier("expenseText")

                    preview

                    if context.editing == nil && text.isEmpty && !suggestions.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(T("שוב אותו דבר?", "Same again?")).font(.footnote.weight(.semibold)).foregroundStyle(Theme.subtle)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(suggestions, id: \.title) { s in
                                        Button { text = "\(s.title) \(Money.plain(s.amount))" } label: {
                                            Chip(text: "\(s.title) · \(Money.string(s.amount, decimals: true))", selected: false)
                                        }.buttonStyle(.plain)
                                    }
                                }
                            }
                            .scrollClipDisabled()
                        }
                        .transition(.opacity)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text(T("קטגוריה", "Category")).font(.footnote.weight(.semibold)).foregroundStyle(Theme.subtle)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(SpendCategory.all) { c in
                                    Button { withAnimation(.snappy) { categoryOverride = c.id } } label: {
                                        Chip(text: c.name, symbol: c.symbol, selected: c.id == categoryID, tint: c.color)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("cat-\(c.id)")
                                }
                            }
                        }
                        .scrollClipDisabled()
                    }

                    VStack(spacing: 0) {
                        DatePicker(T("תאריך", "Date"), selection: Binding(get: { effectiveDate }, set: { date = $0; dateTouched = true }),
                                   in: ...AppClock.now.addingDays(1), displayedComponents: .date)
                            .padding(.vertical, 6)
                        Divider().opacity(0.5)
                        Toggle(isOn: $isHold) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(T("פיקדון / תפיסת מסגרת", "Deposit / card hold"))
                                Text(T("לא נספר בתקציב עד שיתברר אם חויב", "Not counted until you know if it was charged"))
                                    .font(.caption).foregroundStyle(Theme.subtle)
                            }
                        }
                        .padding(.vertical, 6)
                        .accessibilityIdentifier("holdToggle")
                        .disabled(isIncome)
                        Divider().opacity(0.5)
                        Toggle(isOn: Binding(get: { isIncome }, set: { on in
                            incomeOn = on
                            if on { isHold = false } else if text.hasPrefix("+") { text.removeFirst() }
                        })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(T("כסף שנכנס", "Money in"))
                                Text(T("החזר, מתנה, ביט מחבר. מגדיל את התקציב של המחזור. אפשר גם להקליד ‎+200", "Refund, gift, a friend paying you back. Raises this cycle's budget. You can also type +200"))
                                    .font(.caption).foregroundStyle(Theme.subtle)
                            }
                        }
                        .tint(Theme.good)
                        .padding(.vertical, 6)
                        .accessibilityIdentifier("incomeToggle")
                        Divider().opacity(0.5)
                        TextField(T("הערה (לא חובה)", "Note (optional)"), text: $note)
                            .padding(.vertical, 10)
                    }
                    .tipaCard(padding: 14)

                    if context.editing != nil {
                        Button(role: .destructive) {
                            if let e = context.editing { deleteExpense(e, ctx: ctx, router: router) }
                            dismiss()
                        } label: {
                            Label(T("מחיקת ההוצאה", "Delete expense"), systemImage: "trash").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered).controlSize(.large)
                        .accessibilityIdentifier("deleteInSheet")
                    }
                }
                .padding(16)
            }
            // Everything below the text field sits under the keyboard; any scroll towards it puts the keyboard away.
            .scrollDismissesKeyboard(.immediately)
            .background(AppBackground())
            .navigationTitle(context.editing == nil ? T("הוצאה חדשה", "New expense") : T("עריכת הוצאה", "Edit expense"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(T("ביטול", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("שמירה", "Save")) { save() }
                        .disabled(!canSave)
                        .accessibilityIdentifier("saveExpense")
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear(perform: load)
    }

    private var preview: some View {
        let cat = SpendCategory.get(categoryID)
        return HStack(spacing: 12) {
            CategoryIcon(category: cat, size: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text(parsed.title.isEmpty ? cat.name : parsed.title).font(.headline).lineLimit(1)
                Text("\(cat.name) · \(effectiveDate.relativeDayTitle())").font(.caption).foregroundStyle(Theme.subtle)
                if isConverted, let raw = parsed.amount, let code = parsed.currency {
                    Text(T("\u{2066}\(Money.plain(raw)) \(code)\u{2069} לפי שער \(Money.plain(settings.tripRate))", "\(Money.plain(raw)) \(code) at \(Money.plain(settings.tripRate))"))
                        .font(.caption).foregroundStyle(Theme.accent)
                        .accessibilityIdentifier("convertedHint")
                }
                if let n = parsed.splitBy, let total = parsed.splitTotal {
                    Text(T("החלק שלך: \u{2066}\(Money.plain(total)) ÷ \(n)\u{2069}", "Your share: \(Money.plain(total)) ÷ \(n)"))
                        .font(.caption).foregroundStyle(Theme.accent)
                        .accessibilityIdentifier("splitHint")
                }
                if !isConverted, let code = parsed.currency, parsed.amount != nil {
                    Text(T("כדי להמיר \(code) אוטומטית, הפעילו מצב טיול בהגדרות", "To convert \(code) automatically, turn on trip mode in Settings"))
                        .font(.caption).foregroundStyle(Theme.warn)
                }
            }
            Spacer()
            Text(homeAmount.map { (isIncome ? "+" : "") + Money.string($0, decimals: true) } ?? T("סכום?", "Amount?"))
                .font(.system(.title2, design: .rounded, weight: .bold))
                .foregroundStyle(canSave ? (isIncome ? Theme.good : Color.primary) : Theme.subtle)
                .contentTransition(.numericText(value: homeAmount ?? 0))
                .accessibilityIdentifier("parsedAmount")
        }
        .tipaCard(padding: 14)
        .animation(.snappy(duration: 0.3), value: parsed)
        .animation(.snappy(duration: 0.3), value: categoryID)
    }

    private func load() {
        if let e = context.editing {
            text = e.title.isEmpty ? Money.plain(e.amount) : "\(e.title) \(Money.plain(e.amount))"
            categoryOverride = e.categoryID
            date = e.date
            dateTouched = true
            isHold = e.isPendingHold
            incomeOn = e.isIncome
            note = e.note
        } else {
            text = context.prefill
            focused = true
        }
    }

    private func save() {
        guard let amount = homeAmount.flatMap(InputGuard.amount) else { return }
        let title = InputGuard.title(parsed.title)
        note = InputGuard.note(note)
        // Keep the original foreign amount with the record.
        if isConverted, let raw = parsed.amount, let code = parsed.currency, !note.contains(code) {
            note = [note, "\(Money.plain(raw)) \(code)"].filter { !$0.isEmpty }.joined(separator: " · ")
        }
        if let n = parsed.splitBy, let total = parsed.splitTotal, !note.contains("÷") {
            note = [note, "\(Money.plain(total)) ÷ \(n)"].filter { !$0.isEmpty }.joined(separator: " · ")
        }
        if categoryOverride != nil { settings.learn(title: title, categoryID: categoryID) }
        if let e = context.editing {
            e.amount = amount
            e.title = title
            e.categoryID = categoryID
            e.date = effectiveDate
            e.note = note
            if isIncome { e.holdRaw = 3 } else if isHold { e.holdRaw = 1 } else if e.holdRaw == 1 || e.holdRaw == 3 { e.holdRaw = 0 }
        } else {
            let before = BudgetMath.snapshot(expenses: expenses, charges: charges, settings: settings)
            ctx.insert(Expense(amount: amount, title: title, categoryID: categoryID, date: effectiveDate, note: note, holdRaw: isIncome ? 3 : (isHold ? 1 : 0)))
            if isIncome {
                router.flash(T("נכנסו \(Money.string(amount)). הטיפה התמלאה קצת 💧", "\(Money.string(amount)) came in. The drop filled up a bit 💧"))
            } else if !isHold, effectiveDate.dayKey == AppClock.now.dayKey, let r = Mood.reaction(amount: amount, snapshot: before) {
                router.flash(r)
            }
        }
        try? ctx.save()
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { router.dripTick += 1 }
    }
}
