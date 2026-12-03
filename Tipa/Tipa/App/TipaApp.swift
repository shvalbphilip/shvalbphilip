import SwiftUI
import SwiftData

@main
struct TipaApp: App {
    @StateObject private var settings: AppSettings
    @StateObject private var store: ProStore
    @StateObject private var router = AppRouter()

    init() {
        let args = ProcessInfo.processInfo.arguments
        func value(_ flag: String) -> String? {
            guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        _ = value
        let proStore = ProStore()
        InputGuard.purgeExports()
        // Test hooks (throwaway store, fixed clock, forced Pro) exist only in debug builds.
        // A release build ignores every one of these arguments; CI checks the release binary for their names.
        #if DEBUG
        if args.contains("-uiTest") {
            // Hermetic launch for automated tests: throwaway defaults, in-memory database, optional fixed clock.
            let suite = "app.tipa.uitest"
            // "-persist" keeps data on disk between launches (used to prove persistence); "-wipe" starts it clean.
            let persist = args.contains("-persist")
            if !persist || args.contains("-wipe") { UserDefaults.standard.removePersistentDomain(forName: suite) }
            let defaults = UserDefaults(suiteName: suite) ?? .standard
            if !persist || args.contains("-wipe") { defaults.removePersistentDomain(forName: suite) }
            AppSettings.shared = AppSettings(defaults: defaults)
            Persistence.shared = Persistence.make(inMemory: !persist)
            if persist && args.contains("-wipe") { DemoData.clear(Persistence.shared.mainContext) }
            if let iso = value("-fixedNow") {
                let f = DateFormatter()
                f.locale = Locale(identifier: "en_US_POSIX")
                f.dateFormat = "yyyy-MM-dd'T'HH:mm"
                AppClock.fixed = f.date(from: iso)
            }
            let s = AppSettings.shared
            s.language = value("-lang") ?? "he"
            if args.contains("-dark") { s.appearance = 2 }
            if args.contains("-onboarded") { s.onboarded = true }
            if args.contains("-seedDemo") {
                DemoData.seed(Persistence.shared.mainContext, settings: s)
                s.onboarded = true
            }
            if args.contains("-pro") { proStore.forced = true }
            if args.contains("-trip") { s.tripCurrency = "EUR"; s.tripRate = 4 }
            if args.contains("-wrap") { s.lastWrapCycle = "2000-01-01" }   // force the cycle wrap-up to appear
        }
        #endif
        _settings = StateObject(wrappedValue: AppSettings.shared)
        _store = StateObject(wrappedValue: proStore)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environmentObject(store)
                .environmentObject(router)
                .modelContainer(Persistence.shared)
                // Under unit tests the store must stay untouched until the test installs its StoreKit test session;
                // an earlier request binds this process to the real App Store and the session's products never appear.
                .task {
                    let hostedByTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil || NSClassFromString("XCTestCase") != nil
                    if !hostedByTests { store.start() }
                }
        }
    }
}
