import SwiftUI
import SwiftData

private struct FormShell<Content: View>: View {
    let title: String
    let canSave: Bool
    let onSave: () -> Void
    var onDelete: (() -> Void)? = nil
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                content
                if let onDelete {
                    Section {
                        Button(role: .destructive) { onDelete(); dismiss() } label: { Label(T("מחיקה", "Delete"), systemImage: "trash") }
                            .accessibilityIdentifier("formDelete")
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("ביטול", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("שמירה", "Save")) { onSave(); dismiss() }.disabled(!canSave).accessibilityIdentifier("formSave")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct ChargeForm: View {
    let charge: FixedCharge?
    @Environment(\.modelContext) private var ctx
    @EnvironmentObject private var router: AppRouter
    @State private var name = ""
    @State private var amount = 0.0
    @State private var billingDay = 1
    @State private var isSubscription = true
    @State private var hasCancelBy = false
    @State private var cancelBy = AppClock.now.addingDays(7)
    @State private var includeInBudget = true
    @State private var isActive = true
    @State private var note = ""

    var body: some View {
        FormShell(title: charge == nil ? T("חיוב קבוע חדש", "New fixed charge") : T("עריכת חיוב", "Edit charge"),
                  canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty && amount > 0, onSave: save,
                  onDelete: charge == nil ? nil : { if let c = charge { ctx.delete(c); try? ctx.save() } }) {
            Section {
                TextField(T("שם (Spotify, ארנונה…)", "Name (Spotify, rent…)"), text: $name).accessibilityIdentifier("chargeName")
                HStack { Text(T("סכום חודשי", "Monthly amount")); AmountField(title: "0", value: $amount).accessibilityIdentifier("chargeAmount") }
                Stepper(T("יום חיוב: \(billingDay)", "Billing day: \(billingDay)"), value: $billingDay, in: 1...31)
                Picker(T("סוג", "Type"), selection: $isSubscription) {
                    Text(T("מנוי", "Subscription")).tag(true)
                    Text(T("חשבון קבוע", "Fixed bill")).tag(false)
                }
            }
            Section {
                Toggle(T("להוריד מהתקציב היומי", "Set aside from daily budget"), isOn: $includeInBudget)
                Toggle(T("יש מועד אחרון לביטול", "Has a cancel-by date"), isOn: $hasCancelBy.animation())
                if hasCancelBy { DatePicker(T("לבטל עד", "Cancel by"), selection: $cancelBy, displayedComponents: .date) }
                if charge != nil {
                    Toggle(T("פעיל", "Active"), isOn: $isActive).accessibilityIdentifier("chargeActive")
                }
            } footer: {
                Text(T("תזכורת תישלח 3 ימים לפני מועד הביטול (אם התראות מופעלות).", "You'll get a reminder 3 days before the cancel-by date (if notifications are on)."))
            }
            Section { TextField(T("הערה", "Note"), text: $note, axis: .vertical) }
        }
        .onAppear {
            guard let c = charge else { return }
            name = c.name; amount = c.amount; billingDay = c.billingDay; isSubscription = c.isSubscription
            hasCancelBy = c.cancelBy != nil; cancelBy = c.cancelBy ?? cancelBy
            includeInBudget = c.includeInBudget; isActive = c.isActive; note = c.note
        }
    }

    private func save() {
        let wasActive = charge?.isActive ?? true
        let c = charge ?? FixedCharge(name: name, amount: amount, billingDay: billingDay)
        c.name = name.trimmingCharacters(in: .whitespaces); c.amount = amount; c.billingDay = billingDay
        c.isSubscription = isSubscription; c.cancelBy = hasCancelBy ? cancelBy : nil
        c.includeInBudget = includeInBudget; c.isActive = isActive; c.note = note
        if charge == nil { ctx.insert(c) }
        try? ctx.save()
        if wasActive && !isActive {
            router.flash(T("בוטל. \(Money.string(amount * 12)) בשנה חזרו אליך 🎉", "Cancelled. \(Money.string(amount * 12)) a year back in your pocket 🎉"))
        }
    }
}

struct DebtForm: View {
    let debt: Debt?
    @Environment(\.modelContext) private var ctx
    @State private var name = ""
    @State private var balance = 0.0
    @State private var monthly = 0.0
    @State private var rate = 0.0
    @State private var day = 1

    var body: some View {
        FormShell(title: debt == nil ? T("חוב חדש", "New debt") : T("עריכת חוב", "Edit debt"),
                  canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty && balance >= 0 && monthly > 0, onSave: save,
                  onDelete: debt == nil ? nil : { if let d = debt { ctx.delete(d); try? ctx.save() } }) {
            Section {
                TextField(T("שם (הלוואה מהבנק…)", "Name (bank loan…)"), text: $name).accessibilityIdentifier("debtName")
                HStack { Text(T("יתרה נוכחית", "Current balance")); AmountField(title: "0", value: $balance).accessibilityIdentifier("debtBalance") }
                HStack { Text(T("החזר חודשי", "Monthly payment")); AmountField(title: "0", value: $monthly).accessibilityIdentifier("debtMonthly") }
                HStack { Text(T("ריבית שנתית %", "Annual rate %")); AmountField(title: "0", value: $rate) }
                Stepper(T("יום חיוב: \(day)", "Payment day: \(day)"), value: $day, in: 1...31)
            } footer: {
                if let m = BudgetEngine.payoffMonths(balance: balance, monthlyPayment: monthly, annualRate: rate), balance > 0, monthly > 0 {
                    Text(T("בתנאים האלה: \(m) תשלומים עד הסוף. הערכה בלבד, לפי ריבית קבועה.", "On these terms: \(m) payments to go. An estimate assuming a fixed rate."))
                }
            }
        }
        .onAppear {
            guard let d = debt else { return }
            name = d.name; balance = d.balance; monthly = d.monthlyPayment; rate = d.annualRate; day = d.paymentDay
        }
    }

    private func save() {
        if let d = debt {
            d.name = name; d.monthlyPayment = monthly; d.annualRate = rate; d.paymentDay = day
            if balance > d.originalBalance { d.originalBalance = balance }
            d.balance = balance
        } else {
            ctx.insert(Debt(name: name.trimmingCharacters(in: .whitespaces), balance: balance, monthlyPayment: monthly, annualRate: rate, paymentDay: day))
        }
        try? ctx.save()
    }
}

struct GoalForm: View {
    let goal: Goal?
    @Environment(\.modelContext) private var ctx
    @State private var name = ""
    @State private var emoji = "🎯"
    @State private var target = 0.0
    @State private var saved = 0.0
    @State private var monthly = 0.0
    @State private var hasDeadline = false
    @State private var deadline = AppClock.now.addingDays(90)
    private let emojis = ["🎯", "✈️", "🛟", "🏠", "🎸", "🚗", "💻", "🎓", "🎁", "🏖️"]

    var body: some View {
        FormShell(title: goal == nil ? T("יעד חדש", "New goal") : T("עריכת יעד", "Edit goal"),
                  canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty && target > 0, onSave: save,
                  onDelete: goal == nil ? nil : { if let g = goal { ctx.delete(g); try? ctx.save() } }) {
            Section {
                TextField(T("שם היעד", "Goal name"), text: $name).accessibilityIdentifier("goalName")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(emojis, id: \.self) { e in
                            Button { emoji = e } label: {
                                Text(e).font(.title2).frame(width: 42, height: 42)
                                    .background(emoji == e ? Theme.accent.opacity(0.25) : Color.clear, in: Circle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
            Section {
                HStack { Text(T("סכום יעד", "Target")); AmountField(title: "0", value: $target).accessibilityIdentifier("goalTarget") }
                HStack { Text(T("נחסך עד עכשיו", "Saved so far")); AmountField(title: "0", value: $saved) }
                HStack { Text(T("הפקדה חודשית", "Monthly deposit")); AmountField(title: "0", value: $monthly).accessibilityIdentifier("goalMonthly") }
                Toggle(T("יש תאריך יעד", "Has a deadline"), isOn: $hasDeadline.animation())
                if hasDeadline { DatePicker(T("עד", "By"), selection: $deadline, displayedComponents: .date) }
            }
        }
        .onAppear {
            guard let g = goal else { return }
            name = g.name; emoji = g.emoji; target = g.target; saved = g.saved; monthly = g.monthly
            hasDeadline = g.deadline != nil; deadline = g.deadline ?? deadline
        }
    }

    private func save() {
        let g = goal ?? Goal(name: name, emoji: emoji, target: target)
        g.name = name.trimmingCharacters(in: .whitespaces); g.emoji = emoji; g.target = target; g.saved = saved; g.monthly = monthly
        g.deadline = hasDeadline ? deadline : nil
        if goal == nil { ctx.insert(g) }
        try? ctx.save()
    }
}
