import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var store: ProStore
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query private var charges: [FixedCharge]
    @Query private var wishes: [WishItem]
    @Query private var expenses: [Expense]

    @State private var csvURL: URL?
    @State private var backupURL: URL?
    @State private var importing = false
    @State private var showImport = false
    @State private var confirmReset = false
    @State private var confirmDemo = false
    @State private var message: String?
    @State private var notificationsDenied = false

    private var reminderTime: Binding<Date> {
        Binding(get: {
            Calendar.app.date(bySettingHour: settings.reminderHour, minute: settings.reminderMinute, second: 0, of: AppClock.now) ?? AppClock.now
        }, set: { d in
            let c = Calendar.app.dateComponents([.hour, .minute], from: d)
            settings.reminderHour = c.hour ?? 19
            settings.reminderMinute = c.minute ?? 0
        })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { router.showPaywall = true } } label: {
                        HStack(spacing: 12) {
                            Image(systemName: store.isPro ? "checkmark.seal.fill" : "drop.fill").font(.title2).foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.isPro ? T("טיפה Pro פעיל", "Tipa Pro is active") : T("טיפה Pro", "Tipa Pro")).font(.headline).foregroundStyle(Color.primary)
                                Text(store.isPro ? T("תודה על התמיכה 💧", "Thanks for the support 💧") : T("תשלום חד־פעמי. בלי מנוי.", "Pay once. No subscription."))
                                    .font(.caption).foregroundStyle(Theme.subtle)
                            }
                            Spacer()
                            Image(systemName: "chevron.forward").font(.caption.weight(.bold)).foregroundStyle(Theme.subtle)
                        }
                    }
                    .accessibilityIdentifier("openPaywall")
                }

                Section(T("תקציב", "Budget")) {
                    HStack {
                        Text(T("תקציב למחזור", "Budget per cycle"))
                        AmountField(title: "0", value: $settings.cycleBudget).accessibilityIdentifier("budgetField")
                    }
                    Stepper(T("יום המשכורת: \(settings.paydayDay)", "Payday: day \(settings.paydayDay)"), value: $settings.paydayDay, in: 1...31)
                        .accessibilityIdentifier("paydayStepper")
                    Picker(T("מטבע", "Currency"), selection: $settings.currencySymbol) {
                        ForEach(["₪", "$", "€", "£"], id: \.self) { Text($0).tag($0) }
                    }
                    let reserved = BudgetMath.reserved(charges)
                    if reserved > 0 {
                        LabeledContent(T("אחרי מנויים וקבועים", "After fixed charges"), value: Money.string(max(0, settings.cycleBudget - reserved)))
                    }
                }

                Section {
                    Picker(T("מטבע הטיול", "Trip currency"), selection: $settings.tripCurrency) {
                        Text(T("כבוי", "Off")).tag("")
                        ForEach(QuickParser.foreign, id: \.code) { f in Text("\(f.code) \(f.symbol)").tag(f.code) }
                    }
                    .accessibilityIdentifier("tripCurrency")
                    if !settings.tripCurrency.isEmpty {
                        HStack {
                            Text(T("שער: 1 \(settings.tripCurrency) שווה", "Rate: 1 \(settings.tripCurrency) equals"))
                            AmountField(title: "0", value: $settings.tripRate).accessibilityIdentifier("tripRate")
                            Text(settings.currencySymbol).foregroundStyle(Theme.subtle)
                        }
                    }
                } header: { Text(T("מצב טיול", "Trip mode")) } footer: {
                    Text(T("בחו\"ל? כתבו \"קפה 4 eur\" והסכום יומר לתקציב לפי השער שהגדרתם. השער ידני, בלי חיבור לרשת.",
                           "Abroad? Type \"coffee 4 eur\" and the amount is converted into your budget at the rate you set. The rate is manual; nothing goes online."))
                }

                Section(T("תצוגה", "Display")) {
                    Picker(T("שפה", "Language"), selection: $settings.language) {
                        Text("עברית").tag("he")
                        Text("English").tag("en")
                    }
                    .accessibilityIdentifier("languagePicker")
                    Picker(T("מראה", "Appearance"), selection: $settings.appearance) {
                        Text(T("לפי המערכת", "System")).tag(0)
                        Text(T("בהיר", "Light")).tag(1)
                        Text(T("כהה", "Dark")).tag(2)
                    }
                    Toggle(T("רטט ומשוב מגע", "Haptics"), isOn: $settings.hapticsOn)
                }

                Section {
                    Toggle(T("תזכורת יומית לרישום", "Daily logging reminder"), isOn: $settings.reminderOn)
                        .accessibilityIdentifier("reminderToggle")
                    if settings.reminderOn {
                        DatePicker(T("שעה", "Time"), selection: reminderTime, displayedComponents: .hourAndMinute)
                    }
                    if notificationsDenied {
                        Label(T("ההתראות כבויות בהגדרות המכשיר. אפשר להפעיל אותן בהגדרות ← התראות ← טיפה.",
                                "Notifications are off in system Settings. Turn them on in Settings → Notifications → Tipa."),
                              systemImage: "bell.slash").font(.caption).foregroundStyle(Theme.warn)
                    }
                } header: { Text(T("תזכורות", "Reminders")) } footer: {
                    Text(T("כולל גם תזכורת לפני מועד ביטול מנוי, ו־24 שעות אחרי ״לישון על זה״.", "Also covers cancel-by dates and the 24-hour “sleep on it” follow-up."))
                }

                Section {
                    Toggle(T("נעילה עם Face ID", "Lock with Face ID"), isOn: $settings.lockEnabled)
                        .accessibilityIdentifier("lockToggle")
                } header: { Text(T("פרטיות", "Privacy")) } footer: {
                    Text(T("הנתונים נשמרים רק במכשיר הזה. אין חשבון, אין שרת, ואין חיבור לבנק.", "Your data lives only on this device. No account, no server, no bank connection."))
                }

                Section(T("הנתונים שלי", "My data")) {
                    exportRow(title: T("ייצוא הוצאות ל־CSV", "Export expenses as CSV"), symbol: "tablecells", url: csvURL, id: "exportCSV") {
                        csvURL = try? DataPort.exportCSV(ctx)
                    }
                    exportRow(title: T("גיבוי מלא (JSON)", "Full backup (JSON)"), symbol: "externaldrive", url: backupURL, id: "exportBackup") {
                        backupURL = try? DataPort.exportBackup(ctx, settings: settings)
                    }
                    Button { showImport = true } label: { Label(T("ייבוא הוצאות (CSV / הדבקה)", "Import expenses (CSV / paste)"), systemImage: "square.and.arrow.down") }
                        .accessibilityIdentifier("openImport")
                    Button { importing = true } label: { Label(T("שחזור מגיבוי", "Restore from backup"), systemImage: "arrow.down.doc") }
                    Button { confirmDemo = true } label: { Label(T("טעינת נתוני הדגמה", "Load demo data"), systemImage: "wand.and.stars") }
                        .accessibilityIdentifier("loadDemo")
                    Button(role: .destructive) { confirmReset = true } label: { Label(T("מחיקת כל הנתונים", "Erase all data"), systemImage: "trash") }
                        .accessibilityIdentifier("eraseAll")
                }

                #if DEBUG
                Section {
                    Toggle("Developer: unlock Pro", isOn: Binding(get: { store.forced }, set: { store.forced = $0; settings.debugPro = $0 }))
                } footer: { Text("Debug builds only. Not present in App Store builds.") }
                #endif

                Section {
                    LabeledContent(T("גרסה", "Version"), value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                    LabeledContent(T("הוצאות שמורות", "Saved expenses"), value: "\(expenses.count)")
                } footer: {
                    Text(T("טיפה היא כלי מעקב אישי ואינה ייעוץ פיננסי.", "Tipa is a personal tracking tool, not financial advice."))
                }
            }
            .navigationTitle(T("הגדרות", "Settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(T("סיום", "Done")) { dismiss() }.accessibilityIdentifier("settingsDone") }
            }
            .confirmationDialog(T("למחוק את כל הנתונים? אי אפשר לבטל.", "Erase all data? This can't be undone."), isPresented: $confirmReset, titleVisibility: .visible) {
                Button(T("מחיקה", "Erase"), role: .destructive) {
                    DemoData.clear(ctx); settings.closedDays = []; settings.learned = [:]
                    message = T("כל הנתונים נמחקו.", "All data erased.")
                }
            }
            .confirmationDialog(T("נתוני ההדגמה יחליפו את הנתונים הקיימים.", "Demo data will replace your current data."), isPresented: $confirmDemo, titleVisibility: .visible) {
                Button(T("טעינת הדגמה", "Load demo"), role: .destructive) {
                    DemoData.seed(ctx, settings: settings)
                    message = T("נתוני הדגמה נטענו. אלה לא נתונים אמיתיים.", "Demo data loaded. These are not real figures.")
                }
            }
            .sheet(isPresented: $showImport) { ImportSheet().withAppEnvironment(settings) }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get()
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    guard InputGuard.fileSize(url) <= InputGuard.maxBackupBytes else { throw InputTooLarge() }
                    let backup = try DataPort.decode(Data(contentsOf: url))
                    let n = DataPort.restore(backup, into: ctx, settings: settings)
                    message = T("שוחזרו \(n) הוצאות.", "Restored \(n) expenses.")
                } catch {
                    message = T("לא הצלחנו לקרוא את הקובץ. ודאו שזה גיבוי של טיפה.", "Couldn't read that file. Make sure it's a Tipa backup.")
                }
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button(T("אישור", "OK")) { message = nil }
            }
            .onChange(of: settings.reminderOn) { _, on in
                Task {
                    if on {
                        let ok = await Reminders.requestAuthorization()
                        notificationsDenied = !ok
                    }
                    await Reminders.sync(settings: settings, charges: charges, wishes: wishes)
                }
            }
            .onChange(of: settings.reminderHour) { _, _ in Task { await Reminders.sync(settings: settings, charges: charges, wishes: wishes) } }
            .onChange(of: settings.reminderMinute) { _, _ in Task { await Reminders.sync(settings: settings, charges: charges, wishes: wishes) } }
        }
    }

    @ViewBuilder
    private func exportRow(title: String, symbol: String, url: URL?, id: String, make: @escaping () -> Void) -> some View {
        if !store.isPro {
            Button { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { router.showPaywall = true } } label: {
                HStack { Label(title, systemImage: symbol); Spacer(); Image(systemName: "lock.fill").font(.caption).foregroundStyle(Theme.subtle) }
            }
        } else if let url {
            ShareLink(item: url) { Label(T("שיתוף הקובץ: \(url.lastPathComponent)", "Share file: \(url.lastPathComponent)"), systemImage: "square.and.arrow.up") }
                .accessibilityIdentifier(id + "Share")
        } else {
            Button(action: make) { Label(title, systemImage: symbol) }.accessibilityIdentifier(id)
        }
    }
}
