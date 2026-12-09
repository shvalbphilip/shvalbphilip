import SwiftUI
import SwiftData
import UIKit

enum AppTab: Hashable {
    case now, items
}

enum AppearanceChoice: String, CaseIterable, Identifiable {
    case system, light, dark
    static let storageKey = "appearance"
    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct Toast: Identifiable {
    let id = UUID()
    let message: String
    var isError = false
    var undo: (@MainActor () -> Void)?
}

/// App-wide state: the store, navigation and the toast. Injected with `.environment(model)`.
@MainActor
@Observable
final class AppModel {
    let container: ModelContainer
    let store: ItemStore

    var tab: AppTab = .now
    /// Navigation paths of the two tabs; a value is the id of an open item.
    var nowPath: [UUID] = []
    var itemsPath: [UUID] = []
    var showCapture = false
    var showSettings = false
    var toast: Toast?
    /// Set when a step was completed outside the item screen ("עכשיו"); the item screen then offers "what now?".
    var pendingAfterStepID: UUID?
    var pendingAfterStepUndo: UndoableAction?
    /// True while a sheet holds unsaved input (capture, add material). Such a sheet is never force-closed.
    var hasOpenDraft = false
    /// An item to open once the current draft sheet is closed by the user.
    private(set) var pendingOpenID: UUID?

    init(container: ModelContainer, reminders: ReminderScheduling) {
        self.container = container
        self.store = ItemStore(context: container.mainContext, reminders: reminders)
    }

    // MARK: Navigation

    /// Opens an item's screen in the current tab.
    func open(_ id: UUID) {
        switch tab {
        case .now: if nowPath.last != id { nowPath.append(id) }
        case .items: if itemsPath.last != id { itemsPath.append(id) }
        }
    }

    /// Opens an item from outside the UI (notification tap): closes sheets and shows it in "הדברים שלי".
    func openFromOutside(_ id: UUID) {
        guard store.item(id: id) != nil else {
            say(String(localized: "הפריט הזה כבר לא קיים"), isError: true)
            return
        }
        if showCapture || hasOpenDraft {
            // Do not throw away what the user is typing or recording; open the item when they are done.
            pendingOpenID = id
            return
        }
        showSettings = false
        tab = .items
        itemsPath = [id]
    }

    /// Call when a draft sheet was dismissed: opens the item a notification asked for meanwhile.
    func routePendingOpen() {
        guard let id = pendingOpenID, !showCapture, !hasOpenDraft else { return }
        pendingOpenID = nil
        openFromOutside(id)
    }

    // MARK: Feedback

    /// Confirmation with an optional undo. Call only after the change was saved.
    func say(_ message: String, isError: Bool = false, undo: (@MainActor () -> Void)? = nil) {
        toast = Toast(message: message, isError: isError, undo: undo)
        if isError {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }

    func say(_ action: UndoableAction?) {
        guard let action else { return }
        toast = Toast(message: action.message, undo: action.undo)
    }

    /// Gentle haptic for a successful save or completion.
    func hapticSuccess() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    /// Runs a store change and reports failure in plain words instead of failing silently.
    func attempt(_ work: () throws -> Void) {
        do { try work() } catch {
            say(String(localized: "לא הצלחנו לשמור את השינוי. אפשר לנסות שוב."), isError: true)
        }
    }

    // MARK: Inbox

    /// Pulls in anything the share extension saved. Safe to call repeatedly.
    func importSharedCaptures() {
        guard let inbox = try? CaptureInbox.shared() else { return }
        let imported = InboxImporter(store: store, inbox: inbox).importAll()
        if imported > 0 {
            say(imported == 1 ? String(localized: "פריט ששיתפת נוסף לדברים שלי")
                              : String(localized: "\(imported) פריטים ששיתפת נוספו לדברים שלי"))
        }
    }
}
