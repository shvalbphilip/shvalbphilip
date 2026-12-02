import Foundation
import UserNotifications

/// What should be scheduled, as plain data — so the rules are unit-testable without the notification center.
struct PlannedNote: Equatable {
    enum When: Equatable { case daily(hour: Int, minute: Int), at(Date) }
    var id: String
    var title: String
    var body: String
    var when: When
}

enum Reminders {
    static func plan(reminderOn: Bool, hour: Int, minute: Int,
                     charges: [(uid: String, name: String, amount: Double, cancelBy: Date?, active: Bool)],
                     wishes: [(uid: String, title: String, amount: Double, decideAfter: Date, waiting: Bool)],
                     now: Date) -> [PlannedNote] {
        var notes: [PlannedNote] = []
        if reminderOn {
            notes.append(PlannedNote(id: "daily", title: T("איך היה היום?", "How was today?"),
                                     body: T("10 שניות לרשום את ההוצאות של היום ולשמור על הרצף.", "10 seconds to log today's spending and keep your streak."),
                                     when: .daily(hour: hour, minute: minute)))
        }
        for c in charges where c.active {
            guard let by = c.cancelBy else { continue }
            let cal = Calendar.app
            let heads = cal.date(bySettingHour: 10, minute: 0, second: 0, of: by.addingDays(-3)) ?? by
            let fire = heads > now ? heads : (cal.date(bySettingHour: 10, minute: 0, second: 0, of: by) ?? by)
            guard fire > now else { continue }
            notes.append(PlannedNote(id: "cancel-\(c.uid)", title: T("לבטל את \(c.name)?", "Cancel \(c.name)?"),
                                     body: T("המועד האחרון מתקרב. \(Money.string(c.amount * 12)) בשנה על הכף.", "The deadline is close. \(Money.string(c.amount * 12)) a year is at stake."),
                                     when: .at(fire)))
        }
        for w in wishes where w.waiting && w.decideAfter > now {
            notes.append(PlannedNote(id: "wish-\(w.uid)", title: T("עדיין רוצים את \(w.title.isEmpty ? "זה" : w.title)?", "Still want \(w.title.isEmpty ? "it" : w.title)?"),
                                     body: T("עברו 24 שעות. \(Money.string(w.amount)) — קונים או נשאר אצלך?", "24 hours passed. \(Money.string(w.amount)) — buy it or keep it?"),
                                     when: .at(w.decideAfter)))
        }
        return notes
    }

    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func isAuthorized() async -> Bool {
        let s = await UNUserNotificationCenter.current().notificationSettings()
        return s.authorizationStatus == .authorized || s.authorizationStatus == .provisional
    }

    static func apply(_ notes: [PlannedNote]) async {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard await isAuthorized() else { return }
        for n in notes {
            let content = UNMutableNotificationContent()
            content.title = n.title
            content.body = n.body
            content.sound = .default
            let trigger: UNNotificationTrigger
            switch n.when {
            case .daily(let h, let m):
                trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: h, minute: m), repeats: true)
            case .at(let date):
                let c = Calendar.app.dateComponents([.year, .month, .day, .hour, .minute], from: date)
                trigger = UNCalendarNotificationTrigger(dateMatching: c, repeats: false)
            }
            try? await center.add(UNNotificationRequest(identifier: n.id, content: content, trigger: trigger))
        }
    }

    @MainActor
    static func sync(settings: AppSettings, charges: [FixedCharge], wishes: [WishItem]) async {
        let notes = plan(reminderOn: settings.reminderOn, hour: settings.reminderHour, minute: settings.reminderMinute,
                         charges: charges.map { ($0.uid.uuidString, $0.name, $0.amount, $0.cancelBy, $0.isActive) },
                         wishes: wishes.map { ($0.uid.uuidString, $0.title, $0.amount, $0.decideAfter, $0.stateRaw == 0) },
                         now: AppClock.now)
        await apply(notes)
    }

    @MainActor
    static func scheduleWish(_ w: WishItem) async {
        guard await isAuthorized() else { return }
        let content = UNMutableNotificationContent()
        content.title = T("עדיין רוצים את \(w.title.isEmpty ? "זה" : w.title)?", "Still want \(w.title.isEmpty ? "it" : w.title)?")
        content.body = T("עברו 24 שעות. \(Money.string(w.amount)) — קונים או נשאר אצלך?", "24 hours passed. \(Money.string(w.amount)) — buy it or keep it?")
        content.sound = .default
        let c = Calendar.app.dateComponents([.year, .month, .day, .hour, .minute], from: w.decideAfter)
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "wish-\(w.uid.uuidString)", content: content,
                                  trigger: UNCalendarNotificationTrigger(dateMatching: c, repeats: false)))
    }
}
