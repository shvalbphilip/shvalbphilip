import SwiftUI
import SwiftData

struct RootView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        Group {
            if settings.onboarded { MainTabs() } else { OnboardingView() }
        }
        .environment(\.layoutDirection, Lang.direction)
        .environment(\.locale, Lang.locale)
        .preferredColorScheme(settings.colorScheme)
        .tint(Theme.accent)
        .id(settings.language)   // rebuild everything when the language flips
        .modifier(LockGate())
        .animation(.smooth(duration: 0.5), value: settings.onboarded)
    }
}

struct MainTabs: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var store: ProStore
    @Environment(\.modelContext) private var ctx
    @State private var storageAlert = Persistence.storageFailed

    var body: some View {
        TabView(selection: $router.tab) {
            Tab(T("היום", "Today"), systemImage: "drop.fill", value: 0) { TodayView() }
            Tab(T("יומן", "Log"), systemImage: "list.bullet", value: 1) { HistoryView() }
            Tab(T("תובנות", "Insights"), systemImage: "chart.bar.xaxis", value: 2) { InsightsView() }
            Tab(T("תכנון", "Plan"), systemImage: "calendar.badge.clock", value: 3) { PlanView() }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory { QuickAddBar() }
        .sheet(item: $router.addContext) { c in
            AddExpenseSheet(context: c).withAppEnvironment(settings)
        }
        .sheet(isPresented: $router.showSettings) { SettingsView().withAppEnvironment(settings) }
        .sheet(isPresented: $router.showPaywall) { PaywallView().withAppEnvironment(settings) }
        .sheet(isPresented: $router.showWhatIf) { WhatIfView().withAppEnvironment(settings) }
        .overlay(alignment: .top) { ToastView() }
        .alert(T("הנתונים לא נשמרים כרגע", "Your data isn't being saved"), isPresented: $storageAlert) {
            Button(T("הבנתי", "OK"), role: .cancel) {}
        } message: {
            Text(T("לא הצלחנו לפתוח את מאגר הנתונים במכשיר. מה שתרשמו עכשיו יימחק כשהאפליקציה תיסגר. נסו לסגור ולפתוח מחדש.",
                   "The on-device database couldn't be opened. Anything you log now will be lost when the app closes. Try closing and reopening it."))
        }
        .modifier(ReminderSync())
        .modifier(GlanceSync())
        // The widget's "+" opens the app with tipa://add. While the app is locked the sheet waits for the unlock.
        .onOpenURL { url in
            guard url.scheme == "tipa" else { return }
            router.tab = 0
            if url.host == "add" { router.addWhenUnlocked() }
        }
        .onChange(of: router.locked) { _, locked in if !locked { router.addWhenUnlocked(resume: true) } }
        .modifier(CycleWrapPresenter())
        .sensoryFeedback(trigger: router.dripTick) { _, _ in settings.hapticsOn ? .impact(weight: .medium) : nil }
        .sensoryFeedback(trigger: router.tab) { _, _ in settings.hapticsOn ? .selection : nil }
    }
}

extension View {
    /// Sheets are separate presentations; re-apply direction, locale and appearance explicitly.
    func withAppEnvironment(_ settings: AppSettings) -> some View {
        self.environment(\.layoutDirection, Lang.direction)
            .environment(\.locale, Lang.locale)
            .preferredColorScheme(settings.colorScheme)
            .tint(Theme.accent)
    }
}

/// Lives in the Liquid Glass accessory above the tab bar: one tap from any tab to log an expense.
struct QuickAddBar: View {
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        Button { router.add() } label: {
            HStack(spacing: 10) {
                Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(Theme.accent)
                Text(T("הוצאה חדשה… למשל ״קפה 14״", "New expense… e.g. “coffee 14”"))
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("quickAdd")
        .accessibilityLabel(T("הוספת הוצאה", "Add expense"))
    }
}

struct ToastView: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.modelContext) private var ctx
    var body: some View {
        VStack(spacing: 8) {
            if let t = router.toast {
                Text(t).font(.subheadline.weight(.medium))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .glassEffect(.regular, in: .capsule)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .accessibilityIdentifier("toast")
            }
            if let u = router.undo {
                Button {
                    ctx.insert(Expense(amount: u.amount, title: u.title, categoryID: u.categoryID, date: u.date, note: u.note, holdRaw: u.holdRaw))
                    try? ctx.save()
                    withAnimation(.snappy) { router.undo = nil }
                } label: {
                    Label(T("נמחק · ביטול", "Deleted · Undo"), systemImage: "arrow.uturn.backward")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 6)
                }
                .buttonStyle(.glass)
                .transition(.move(edge: .top).combined(with: .opacity))
                .accessibilityIdentifier("undoDelete")
                .task(id: u) {
                    try? await Task.sleep(for: .seconds(8))
                    if !Task.isCancelled { withAnimation(.snappy) { router.undo = nil } }
                }
            }
        }
        .padding(.top, 6)
        .animation(.snappy, value: router.toast)
        .animation(.snappy, value: router.undo)
    }
}

/// Shared delete-with-undo used by Today and the Log.
func deleteExpense(_ e: Expense, ctx: ModelContext, router: AppRouter) {
    let u = UndoItem(amount: e.amount, title: e.title, categoryID: e.categoryID, date: e.date, note: e.note, holdRaw: e.holdRaw)
    ctx.delete(e)
    try? ctx.save()
    withAnimation(.snappy) { router.undo = u }
}

/// Re-plans local notifications whenever the things they depend on change.
struct ReminderSync: ViewModifier {
    @EnvironmentObject private var settings: AppSettings
    @Query private var charges: [FixedCharge]
    @Query private var wishes: [WishItem]

    private var signature: String {
        charges.map { "\($0.uid)|\($0.isActive)|\($0.cancelBy?.timeIntervalSince1970 ?? 0)" }.joined(separator: ",")
            + "#" + wishes.map { "\($0.uid)|\($0.stateRaw)" }.joined(separator: ",")
    }

    func body(content: Content) -> some View {
        content.task(id: signature) {
            guard !AppRouter.underUITest else { return }
            await Reminders.sync(settings: settings, charges: charges, wishes: wishes)
        }
    }
}
