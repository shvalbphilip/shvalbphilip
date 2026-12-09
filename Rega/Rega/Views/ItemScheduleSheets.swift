import SwiftUI
import UIKit

// MARK: Reminder

struct ReminderSheet: View {
    let item: Item
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var isWorking = false
    @State private var outcome: ReminderOutcome?
    @State private var pastDate = false

    init(item: Item, prefill: Date?) {
        self.item = item
        let now = Date.now
        let nextHour = Calendar.current.nextDate(after: now, matching: DateComponents(minute: 0),
                                                 matchingPolicy: .nextTime) ?? now.addingTimeInterval(3600)
        var start = prefill ?? item.reminderAt ?? nextHour
        if start <= now { start = nextHour }
        _date = State(initialValue: start)
    }

    private var existing: Date? {
        guard let at = item.reminderAt, at > Date.now else { return nil }
        return at
    }

    var body: some View {
        ItemSheetScaffold(title: "תזכורת", closeTitle: "סגירה") {
            if let existing {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    SectionLabel(title: "תזכורת קיימת", systemImage: "bell")
                    Text(existing, format: .dateTime.weekday(.wide).day().month().hour().minute())
                        .font(Theme.Fonts.body)
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Button("ביטול התזכורת") { clear() }
                        .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface, foreground: Theme.Colors.danger))
                }
                .regaCard(tint: Theme.Colors.lilac)
            }

            DatePicker("מתי להזכיר?", selection: $date, in: Date.now..., displayedComponents: [.date, .hourAndMinute])
                .datePickerStyle(.graphical)
                .tint(Theme.Colors.action)

            if outcome == .denied {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text("ההתראות של רגע כבויות במכשיר, אז אי אפשר לקבוע תזכורת כרגע. הפריט עצמו שמור.")
                        .font(Theme.Fonts.body)
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Button("פתיחת הגדרות המכשיר") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
                }
                .regaCard(tint: Theme.Colors.peach)
            }
        } bottomBar: {
            if pastDate {
                Text("הזמן הזה כבר עבר. אפשר לבחור זמן מאוחר יותר.")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.danger)
            }
            if outcome == .failed {
                Text("לא הצלחנו לקבוע את התזכורת. הפריט שמור — אפשר לנסות שוב.")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.danger)
            }
            Button(existing == nil ? "קביעת תזכורת" : "עדכון התזכורת") { schedule() }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(isWorking)
                .accessibilityIdentifier("reminder.save")
        }
    }

    private func schedule() {
        guard date > Date.now else {
            pastDate = true
            return
        }
        pastDate = false
        isWorking = true
        let when = date
        Task {
            let result = await model.store.setReminder(item, at: when)
            isWorking = false
            outcome = result
            if result == .scheduled {
                let formatted = when.formatted(date: .abbreviated, time: .shortened)
                model.hapticSuccess()
                model.say(String(localized: "תזכורת נקבעה ל־\(formatted)"))
                dismiss()
            }
        }
    }

    private func clear() {
        do {
            try model.store.clearReminder(item)
            model.say(String(localized: "התזכורת בוטלה"))
            dismiss()
        } catch {
            outcome = .failed
        }
    }
}

// MARK: Waiting

struct WaitingSheet: View {
    let item: Item
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var failed = false

    private let earliest: Date

    init(item: Item) {
        self.item = item
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: .now)) ?? Date.now
        earliest = tomorrow
        _date = State(initialValue: tomorrow)
    }

    var body: some View {
        ItemSheetScaffold(title: "עד מתי להמתין?", closeTitle: "ביטול") {
            Text("פריט בהמתנה לא יוצע ב״עכשיו״ עד התאריך שתבחר. אפשר גם בלי תאריך.")
                .font(Theme.Fonts.body)
                .foregroundStyle(Theme.Colors.textSecondary)
            DatePicker("תאריך חזרה", selection: $date, in: earliest..., displayedComponents: [.date])
                .datePickerStyle(.graphical)
                .tint(Theme.Colors.action)
        } bottomBar: {
            ItemInlineError(isVisible: failed, message: "לא הצלחנו לשמור את השינוי. אפשר לנסות שוב.")
            Button("להמתין עד התאריך הזה") { save(until: Calendar.current.startOfDay(for: date)) }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("waiting.save")
            Button("בלי תאריך") { save(until: nil) }
                .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
                .accessibilityIdentifier("waiting.noDate")
        }
    }

    private func save(until: Date?) {
        do {
            try model.store.setWaiting(item, until: until)
            model.say(String(localized: "הועבר להמתנה"))
            dismiss()
        } catch {
            failed = true
        }
    }
}

// MARK: Due date (only ever set by the user)

struct DueDateSheet: View {
    let item: Item
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var failed = false

    init(item: Item) {
        self.item = item
        _date = State(initialValue: item.dueDate ?? Calendar.current.startOfDay(for: .now))
    }

    var body: some View {
        ItemSheetScaffold(title: "מועד", closeTitle: "ביטול") {
            Text("מועד שבחרת בעצמך. הוא משפיע על מה שמוצע ב״עכשיו״.")
                .font(Theme.Fonts.body)
                .foregroundStyle(Theme.Colors.textSecondary)
            DatePicker("מועד", selection: $date, displayedComponents: [.date])
                .datePickerStyle(.graphical)
                .tint(Theme.Colors.action)
            if item.dueDate != nil {
                Button("הסרת המועד") { save(nil) }
                    .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface, foreground: Theme.Colors.danger))
            }
        } bottomBar: {
            ItemInlineError(isVisible: failed, message: "לא הצלחנו לשמור את השינוי. אפשר לנסות שוב.")
            Button(item.dueDate == nil ? "קביעת המועד" : "עדכון המועד") { save(date) }
                .buttonStyle(PrimaryButtonStyle())
        }
    }

    private func save(_ value: Date?) {
        do {
            try model.store.setDueDate(item, value)
            model.say(value == nil ? String(localized: "המועד הוסר") : String(localized: "המועד נשמר"))
            dismiss()
        } catch {
            failed = true
        }
    }
}
