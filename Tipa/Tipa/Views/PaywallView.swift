import SwiftUI

struct PaywallView: View {
    @EnvironmentObject private var store: ProStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fill = 0.2
    @State private var celebrate = 0

    private let features: [(String, String, String)] = [
        ("chart.pie.fill", "לאן הכסף הולך", "Where the money goes"),
        ("moon.zzz.fill", "״לישון על זה״ ללא הגבלה", "Unlimited “sleep on it”"),
        ("calendar.badge.clock", "מנויים, חובות ויעדים ללא הגבלה", "Unlimited subscriptions, debts and goals"),
        ("clock.arrow.circlepath", "מחזורים קודמים והשוואה", "Past cycles"),
        ("square.and.arrow.up.fill", "ייצוא CSV, גיבוי וכרטיס סיכום", "CSV export, backup and recap card"),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    LiquidDrop(fill: fill, status: .good, reduceMotion: reduceMotion)
                        .frame(width: 120, height: 152)
                        .animation(.spring(duration: 1.4, bounce: 0.3), value: fill)
                        .padding(.top, 8)
                    VStack(spacing: 6) {
                        Text(store.isPro ? T("טיפה Pro פעיל", "Tipa Pro is active") : T("טיפה Pro", "Tipa Pro"))
                            .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                        Text(T("פעם אחת. שלך לתמיד. בלי מנוי — כי אפליקציית תקציב לא אמורה להיות עוד הוראת קבע.",
                               "Once. Yours forever. No subscription — a budgeting app shouldn't be another recurring charge."))
                            .font(.subheadline).foregroundStyle(Theme.subtle).multilineTextAlignment(.center)
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(features, id: \.0) { f in
                            HStack(spacing: 12) {
                                Image(systemName: f.0).foregroundStyle(Theme.accent).frame(width: 28)
                                Text(T(f.1, f.2)).font(.body)
                                Spacer()
                                Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(Theme.good)
                            }
                        }
                    }
                    .tipaCard()

                    if store.isPro {
                        Label(T("הכול פתוח. תודה!", "Everything's unlocked. Thank you!"), systemImage: "checkmark.seal.fill")
                            .font(.headline).foregroundStyle(Theme.good)
                            .symbolEffect(.bounce, value: celebrate)
                            .accessibilityIdentifier("proActive")
                    } else {
                        VStack(spacing: 10) {
                            Button {
                                Task { if await store.buy() { celebrate += 1 } }
                            } label: {
                                HStack {
                                    if store.busy { ProgressView().tint(.white) }
                                    Text(T("פתיחה ב־\(store.displayPrice) · חד־פעמי", "Unlock for \(store.displayPrice) · one time"))
                                }
                                .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                            }
                            .buttonStyle(.glassProminent).controlSize(.large)
                            .disabled(store.busy)
                            .accessibilityIdentifier("buyPro")

                            Button(T("שחזור רכישה", "Restore purchase")) { Task { await store.restore() } }
                                .font(.subheadline).disabled(store.busy)
                                .accessibilityIdentifier("restorePro")

                            if store.loadFailed {
                                Label(T("לא הצלחנו לטעון את המחיר מהחנות. בדקו חיבור ונסו שוב.", "Couldn't load the price from the store. Check your connection and retry."),
                                      systemImage: "wifi.exclamationmark").font(.caption).foregroundStyle(Theme.warn)
                                Button(T("ניסיון חוזר", "Retry")) { Task { await store.load() } }.font(.caption)
                            }
                        }
                    }
                    Text(T("הגרסה החינמית נשארת שימושית לגמרי: המספר היומי, רישום הוצאות, יומן ותזכורות.",
                           "The free version stays fully useful: the daily number, logging, the log and reminders."))
                        .font(.caption).foregroundStyle(Theme.subtle).multilineTextAlignment(.center)
                }
                .padding(20)
            }
            .background(AppBackground())
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("סגירה", "Close")) { dismiss() }.accessibilityIdentifier("closePaywall") } }
            .alert(store.lastError ?? "", isPresented: Binding(get: { store.lastError != nil }, set: { if !$0 { store.lastError = nil } })) {
                Button(T("אישור", "OK")) { store.lastError = nil }
            }
            .sensoryFeedback(trigger: celebrate) { _, _ in settings.hapticsOn ? .success : nil }
            .onAppear { fill = store.isPro ? 1 : 0.85 }
            .onChange(of: store.isPro) { _, pro in if pro { fill = 1 } }
        }
    }
}
