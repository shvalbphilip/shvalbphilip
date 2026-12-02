import SwiftUI
import LocalAuthentication

/// Optional privacy screen. If the device has no biometrics or passcode, the app never locks the user out.
struct LockGate: ViewModifier {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.scenePhase) private var scenePhase
    @State private var locked = false
    @State private var failed = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if settings.lockEnabled && locked {
                    ZStack {
                        AppBackground()
                        VStack(spacing: 18) {
                            Image(systemName: "drop.fill").font(.system(size: 64)).foregroundStyle(Theme.accent)
                            Text(T("טיפה נעולה", "Tipa is locked")).rounded(.title2, .bold)
                            Button { authenticate() } label: {
                                Label(T("פתיחה", "Unlock"), systemImage: "faceid").font(.headline).padding(.horizontal, 12).padding(.vertical, 4)
                            }
                            .buttonStyle(.glassProminent)
                            .accessibilityIdentifier("unlock")
                            if failed {
                                Text(T("האימות לא הצליח. נסו שוב.", "Authentication failed. Try again.")).font(.footnote).foregroundStyle(Theme.subtle)
                            }
                        }
                    }
                    .transition(.opacity)
                }
            }
            .onAppear { if settings.lockEnabled { locked = true; authenticate() } }
            .onChange(of: scenePhase) { _, phase in
                guard settings.lockEnabled else { return }
                if phase == .background { locked = true }
                if phase == .active && locked { authenticate() }
            }
            .onChange(of: settings.lockEnabled) { _, on in if !on { locked = false } }
    }

    private func authenticate() {
        let ctx = LAContext()
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            locked = false   // nothing to authenticate with — don't trap the user
            return
        }
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: T("פתיחת טיפה", "Unlock Tipa")) { ok, _ in
            DispatchQueue.main.async {
                withAnimation(.smooth) { locked = !ok; failed = !ok }
            }
        }
    }
}
