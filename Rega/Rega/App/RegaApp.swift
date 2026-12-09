import SwiftUI
import SwiftData

@main
struct RegaApp: App {
    @State private var model: AppModel?
    @AppStorage(AppearanceChoice.storageKey) private var appearance = AppearanceChoice.system.rawValue
    @Environment(\.scenePhase) private var scenePhase

    init() {
        #if DEBUG
        // Test hook, debug builds only: start from an empty store.
        if CommandLine.arguments.contains("-resetData") { Self.wipeLocalData() }
        #endif
        NotificationRouter.shared.install()
        if let container = try? RegaSchema.container() {
            let model = AppModel(container: container, reminders: LocalReminderScheduler())
            #if DEBUG
            if CommandLine.arguments.contains("-seedDemo") { DemoData.seed(into: model.store) }
            #endif
            _model = State(initialValue: model)
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let model {
                    RootView()
                        .environment(model)
                        .modelContainer(model.container)
                        .onAppear { connectNotifications(model) }
                        .onChange(of: scenePhase) { _, phase in
                            if phase == .active {
                                model.store.sweepFiredReminders()
                                model.importSharedCaptures()
                            }
                        }
                } else {
                    StorageFailureView()
                }
            }
            .preferredColorScheme(AppearanceChoice(rawValue: appearance)?.colorScheme)
            .tint(Theme.Colors.action)
        }
    }

    private func connectNotifications(_ model: AppModel) {
        NotificationRouter.shared.onOpenItem = { id in model.openFromOutside(id) }
        if let pending = NotificationRouter.shared.consumePending() { model.openFromOutside(pending) }
        model.store.sweepFiredReminders()
        model.importSharedCaptures()
    }

    #if DEBUG
    private static func wipeLocalData() {
        let fm = FileManager.default
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        for name in (try? fm.contentsOfDirectory(atPath: support.path)) ?? [] {
            try? fm.removeItem(at: support.appendingPathComponent(name))
        }
        if let inbox = AppGroup.inboxURL { try? fm.removeItem(at: inbox) }
        if let domain = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: domain) }
    }
    #endif
}

/// Shown only if the local database cannot be opened. Says so plainly instead of showing an empty app.
private struct StorageFailureView: View {
    var body: some View {
        VStack(spacing: Theme.Space.l) {
            Image(systemName: "externaldrive.badge.exclamationmark")
                .font(.largeTitle)
                .foregroundStyle(Theme.Colors.danger)
            Text("לא הצלחנו לפתוח את הנתונים השמורים")
                .font(Theme.Fonts.hero)
                .foregroundStyle(Theme.Colors.textPrimary)
            Text("הנתונים שלך לא נמחקו. כדאי לסגור את האפליקציה ולפתוח שוב; אם זה חוזר, לבדוק שיש מקום פנוי במכשיר.")
                .font(Theme.Fonts.body)
                .foregroundStyle(Theme.Colors.textSecondary)
        }
        .multilineTextAlignment(.center)
        .padding(Theme.Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .regaScreen()
    }
}
