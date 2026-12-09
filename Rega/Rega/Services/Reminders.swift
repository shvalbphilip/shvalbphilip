import Foundation
import UserNotifications

enum ReminderAuthorization: Equatable {
    case notDetermined, authorized, denied
}

/// Local notifications behind a protocol so state transitions can be tested with a fake.
protocol ReminderScheduling: AnyObject {
    func authorizationState() async -> ReminderAuthorization
    /// Shows the system prompt. Call only from an action the user chose ("set a reminder").
    func requestAuthorization() async -> Bool
    /// Scheduling with an existing `id` replaces the pending request.
    func schedule(id: String, title: String, body: String, at date: Date, itemID: UUID) async throws
    func cancel(id: String)
}

final class LocalReminderScheduler: ReminderScheduling {
    static let itemIDKey = "itemID"
    private let center = UNUserNotificationCenter.current()

    func authorizationState() async -> ReminderAuthorization {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        default: return .authorized
        }
    }

    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func schedule(id: String, title: String, body: String, at date: Date, itemID: UUID) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = [Self.itemIDKey: itemID.uuidString]
        // Calendar and time zone travel with the components, so the reminder fires at the chosen moment
        // even if the device's calendar or time zone changes before then.
        let calendar = Calendar.current
        var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        parts.calendar = calendar
        parts.timeZone = calendar.timeZone
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    func cancel(id: String) {
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
}

/// Routes a tapped notification to its item and lets reminders show while the app is open.
/// Main-actor isolated: the system's completion handlers must be called on the main thread.
@MainActor
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationRouter()
    /// Set by the app at launch; called on the main actor with the item to open.
    var onOpenItem: ((UUID) -> Void)?
    /// A tap that arrived before the UI was ready (cold start from a notification).
    private(set) var pendingItemID: UUID?

    func install() { UNUserNotificationCenter.current().delegate = self }

    func consumePending() -> UUID? {
        defer { pendingItemID = nil }
        return pendingItemID
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        guard let raw = response.notification.request.content.userInfo[LocalReminderScheduler.itemIDKey] as? String,
              let id = UUID(uuidString: raw) else { return }
        if let onOpenItem { onOpenItem(id) } else { pendingItemID = id }
    }
}
