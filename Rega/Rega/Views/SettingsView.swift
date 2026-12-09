import SwiftUI
import SwiftData
import UIKit

/// Secondary screen: appearance, notification status, smart suggestions, sample items, privacy.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppearanceChoice.storageKey) private var appearance = AppearanceChoice.system.rawValue
    @Query(filter: #Predicate<Item> { $0.isDemo }) private var demoItems: [Item]

    @State private var notifications: ReminderAuthorization?
    @State private var keyDraft = ""
    @State private var keyFailed = false
    @State private var demoFailed = false

    var body: some View {
        NavigationStack {
            Form {
                appearanceSection
                notificationsSection
                onDeviceSection
                externalSection
                demoSection
                privacySection
            }
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .regaScreen()
            .navigationTitle("הגדרות")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("סיום") { dismiss() }
                        .accessibilityIdentifier("settings.done")
                }
            }
        }
        .task { await refreshStatus() }
        .onChange(of: scenePhase) { _, phase in
            // Coming back from the device settings: show the current state, not a stale one.
            if phase == .active { Task { await refreshStatus() } }
        }
    }

    private func refreshStatus() async {
        AIService.shared.refresh()
        // Reads the current state only. Permission is requested when a reminder is set, never here.
        notifications = await model.store.reminders.authorizationState()
    }

    // MARK: Appearance

    private var appearanceSection: some View {
        Section {
            Picker("ערכת צבעים", selection: $appearance) {
                Text("לפי המכשיר").tag(AppearanceChoice.system.rawValue)
                Text("בהיר").tag(AppearanceChoice.light.rawValue)
                Text("כהה").tag(AppearanceChoice.dark.rawValue)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("settings.appearance")
        } header: {
            header("מראה")
        }
        .listRowBackground(Theme.Colors.surface)
    }

    // MARK: Notifications

    private var notificationsSection: some View {
        Section {
            switch notifications {
            case .some(.authorized):
                explanation("התראות מופעלות. תזכורת נשלחת רק אם קבעת אותה לפריט.")
            case .some(.denied):
                explanation("ההתראות כבויות, ולכן תזכורות לא יופיעו. כל השאר עובד כרגיל. אם תרצה תזכורות, אפשר להפעיל אותן בהגדרות המכשיר.")
                Button("פתיחת הגדרות המכשיר") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(QuietButtonStyle())
            case .some(.notDetermined):
                explanation("האפליקציה תבקש רשות להתראות רק כשתקבע תזכורת.")
            case .none:
                explanation("בודק את מצב ההתראות…")
            }
        } header: {
            header("התראות")
        }
        .listRowBackground(Theme.Colors.surface)
    }

    // MARK: Smart suggestions

    private var onDeviceSection: some View {
        Section {
            explanation(onDeviceText(AIService.shared.onDeviceStatus))
        } header: {
            header("הצעות חכמות (AI)")
        } footer: {
            Text("האפליקציה עובדת במלואה גם בלי הצעות חכמות. כל הצעה מסומנת כהצעה, ונכנסת רק אם תאשר אותה.")
        }
        .listRowBackground(Theme.Colors.surface)
    }

    private func onDeviceText(_ status: OnDeviceAIStatus) -> LocalizedStringKey {
        switch status {
        case .available:
            return "הצעות במכשיר זמינות. הטקסט מעובד במכשיר ולא יוצא ממנו."
        case .unsupportedLanguage:
            return "Apple Intelligence עדיין לא תומך בעברית, ולכן אין כרגע הצעות במכשיר בעברית."
        case .notEnabled:
            return "Apple Intelligence כבוי במכשיר הזה. אפשר להפעיל אותו בהגדרות המכשיר."
        case .notReady:
            return "המודל שבמכשיר עדיין לא מוכן. אפשר לנסות שוב מאוחר יותר."
        case .deviceNotEligible:
            return "המכשיר הזה לא תומך ב־Apple Intelligence, ולכן אין הצעות במכשיר."
        case .requiresNewerOS:
            return "הצעות במכשיר דורשות גרסת iOS חדשה יותר."
        }
    }

    private var externalSection: some View {
        @Bindable var ai = AIService.shared
        return Section {
            explanation("אפשר לחבר שירות חיצוני (Claude של Anthropic) עם מפתח API משלך. כשתבקש הצעה, הטקסט שתבחר יישלח לשרתים של Anthropic. בלי מפתח ובלי הסכמה, שום דבר לא נשלח.")
            if ai.hasExternalKey {
                Label("מפתח שמור במכשיר הזה", systemImage: "key")
                    .foregroundStyle(Theme.Colors.textPrimary)
                Button("הסרת המפתח", role: .destructive) {
                    ai.removeExternalKey()
                    keyFailed = false
                }
                .buttonStyle(QuietButtonStyle(tint: Theme.Colors.bg, foreground: Theme.Colors.danger))
            } else {
                SecureField("מפתח API", text: $keyDraft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: keyDraft) { _, _ in keyFailed = false }
                Button("שמירת המפתח") { saveKey() }
                    .buttonStyle(QuietButtonStyle())
                    .disabled(keyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if keyFailed {
                    failure("לא הצלחנו לשמור את המפתח. כדאי לבדוק אותו ולנסות שוב.")
                }
            }
            Toggle("הסכמה לשליחת הטקסט שאבחר לשירות החיצוני", isOn: $ai.externalConsent)
                .tint(Theme.Colors.action)
        } header: {
            header("שירות חיצוני (לא חובה)")
        } footer: {
            Text("המפתח נשמר ב־Keychain של המכשיר. אפשר להסיר אותו או לבטל את ההסכמה בכל רגע.")
        }
        .listRowBackground(Theme.Colors.surface)
    }

    private func saveKey() {
        let key = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try AIService.shared.setExternalKey(key)
            // The row switching to "מפתח שמור" is the confirmation; it appears only after the save succeeded.
            keyDraft = ""
            keyFailed = false
        } catch {
            keyFailed = true
        }
    }

    // MARK: Samples

    private var demoSection: some View {
        Section {
            if demoItems.isEmpty {
                Button("להוסיף דוגמאות") {
                    demoFailed = false
                    DemoData.seed(into: model.store)
                }
                .buttonStyle(QuietButtonStyle())
            } else {
                Button("למחוק את הדוגמאות", role: .destructive) {
                    do {
                        try model.store.deleteDemoItems()
                        demoFailed = false
                    } catch {
                        demoFailed = true
                    }
                }
                .buttonStyle(QuietButtonStyle(tint: Theme.Colors.bg, foreground: Theme.Colors.danger))
            }
            if demoFailed {
                failure("לא הצלחנו למחוק את הדוגמאות. אפשר לנסות שוב.")
            }
        } header: {
            header("דוגמאות")
        } footer: {
            Text("הדוגמאות מסומנות ״דוגמה״ ונמחקות בלי לגעת בדברים שלך.")
        }
        .listRowBackground(Theme.Colors.surface)
    }

    // MARK: Privacy

    private var privacySection: some View {
        Section {
            explanation("כל מה ששמרת נשאר במכשיר הזה. אין חשבון ואין סנכרון. הקלטה מתומללת רק לפי בקשה.")
            if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
                LabeledContent("גרסה", value: version)
            }
        } header: {
            header("פרטיות")
        }
        .listRowBackground(Theme.Colors.surface)
    }

    // MARK: Pieces

    /// Section header in the app's own voice instead of the stock grey caps.
    private func header(_ title: LocalizedStringKey) -> some View {
        SectionLabel(title: title).textCase(nil)
    }

    private func explanation(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(Theme.Fonts.body)
            .foregroundStyle(Theme.Colors.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func failure(_ text: LocalizedStringKey) -> some View {
        Label {
            Text(text).foregroundStyle(Theme.Colors.textPrimary)
        } icon: {
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Theme.Colors.danger)
        }
        .font(Theme.Fonts.label)
    }
}
