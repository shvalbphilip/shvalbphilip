import SwiftUI
import SwiftData

struct OnboardingView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.modelContext) private var ctx
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = 0
    @State private var budget = 4000.0
    @State private var payday = 1
    @State private var wantsReminder = true
    @State private var fill = 0.0
    @FocusState private var budgetFocused: Bool

    private var perDay: Double {
        BudgetEngine.snapshot(now: AppClock.now, budget: budget, reserved: 0, payday: payday, spends: []).todayAllowance
    }

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 0) {
                HStack {
                    Button(settings.language == "he" ? "English" : "עברית") { settings.language = settings.language == "he" ? "en" : "he" }
                        .font(.subheadline.weight(.medium)).buttonStyle(.glass)
                        .accessibilityIdentifier("langToggle")
                    Spacer()
                    HStack(spacing: 6) {
                        ForEach(0..<3, id: \.self) { i in
                            Capsule().fill(i == step ? Theme.accent : Theme.cardStroke).frame(width: i == step ? 22 : 7, height: 7)
                        }
                    }
                    .animation(.spring(duration: 0.4), value: step)
                    .accessibilityHidden(true)
                }
                .padding(.horizontal, 20).padding(.top, 12)

                Spacer(minLength: 12)

                Group {
                    switch step {
                    case 0: welcome
                    case 1: budgetStep
                    default: reminderStep
                    }
                }
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
                .padding(.horizontal, 24)

                Spacer(minLength: 12)

                Button(action: next) {
                    Text(step == 2 ? T("יאללה, מתחילים", "Let's go") : T("המשך", "Continue"))
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
                }
                .buttonStyle(.glassProminent).controlSize(.large)
                .disabled(step == 1 && budget <= 0)
                .padding(.horizontal, 24).padding(.bottom, 20)
                .accessibilityIdentifier("onboardingNext")
            }
        }
        .onAppear { withAnimation(.spring(duration: 1.6, bounce: 0.3).delay(0.3)) { fill = 0.72 } }
    }

    private var welcome: some View {
        VStack(spacing: 22) {
            LiquidDrop(fill: fill, status: .good, reduceMotion: reduceMotion)
                .frame(width: 200, height: 254)
                .shadow(color: Theme.good.opacity(0.35), radius: 30, y: 16)
            VStack(spacing: 10) {
                Text(T("כמה נשאר לי להיום?", "How much is left today?"))
                    .font(.system(.largeTitle, design: .rounded, weight: .heavy)).multilineTextAlignment(.center)
                Text(T("טיפה הופכת את התקציב החודשי למספר אחד פשוט ליום. רושמים הוצאה בשתי שניות, והטיפה מתעדכנת.",
                       "Tipa turns your monthly budget into one simple number a day. Log a purchase in two seconds and watch the drop update."))
                    .font(.body).foregroundStyle(Theme.subtle).multilineTextAlignment(.center)
            }
        }
    }

    private var budgetStep: some View {
        VStack(spacing: 20) {
            Text(T("כמה כסף יש לך לבזבוזים בחודש?", "How much can you spend each month?"))
                .font(.system(.title, design: .rounded, weight: .bold)).multilineTextAlignment(.center)
            Text(T("אחרי שכירות, חשבונות והחזרי הלוואות. אפשר לשנות אחר כך.", "After rent, bills and loan payments. You can change it later."))
                .font(.subheadline).foregroundStyle(Theme.subtle).multilineTextAlignment(.center)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Money.symbol).font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(Theme.subtle)
                TextField("0", value: $budget, format: .number.grouping(.never))
                    .keyboardType(.numberPad)
                    .font(.system(size: 54, weight: .heavy, design: .rounded))
                    .multilineTextAlignment(.center)
                    .focused($budgetFocused)
                    .fixedSize()
                    .accessibilityIdentifier("onboardingBudget")
            }
            .environment(\.layoutDirection, .leftToRight)
            HStack(spacing: 8) {
                ForEach([2500.0, 4000, 5500, 7000], id: \.self) { v in
                    Button { withAnimation(.snappy) { budget = v }; budgetFocused = false } label: { Chip(text: Money.string(v), selected: budget == v) }.buttonStyle(.plain)
                }
            }
            VStack(spacing: 8) {
                Text(T("באיזה יום נכנסת המשכורת?", "Which day does your salary land?")).font(.subheadline.weight(.semibold))
                HStack(spacing: 8) {
                    ForEach([1, 9, 10, 15], id: \.self) { d in
                        Button { withAnimation(.snappy) { payday = d } } label: { Chip(text: "\(d)", selected: payday == d) }.buttonStyle(.plain)
                            .accessibilityIdentifier("payday-\(d)")
                    }
                    Stepper(T("יום המשכורת", "Payday"), value: $payday, in: 1...31).labelsHidden()
                }
            }
            Text(T("זה יוצא בערך \(Money.string(perDay)) ליום", "That's about \(Money.string(perDay)) a day"))
                .rounded(.headline, .bold).foregroundStyle(Theme.accent)
                .contentTransition(.numericText(value: perDay))
                .animation(.snappy, value: perDay)
                .accessibilityIdentifier("perDay")
        }
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button(T("סיום", "Done")) { budgetFocused = false } } }
    }

    private var reminderStep: some View {
        VStack(spacing: 20) {
            Image(systemName: "bell.badge.fill").font(.system(size: 58)).foregroundStyle(Theme.accent)
                .symbolEffect(.bounce, value: step)
            Text(T("תזכורת קטנה בערב?", "A small nudge in the evening?"))
                .font(.system(.title, design: .rounded, weight: .bold)).multilineTextAlignment(.center)
            Text(T("פעם ביום, ב־19:00: עשר שניות לרשום את מה שהוצאת. בלי הטפות ובלי ספאם.",
                   "Once a day at 19:00: ten seconds to log what you spent. No lectures, no spam."))
                .font(.body).foregroundStyle(Theme.subtle).multilineTextAlignment(.center)
            Toggle(T("כן, תזכירו לי", "Yes, remind me"), isOn: $wantsReminder)
                .tipaCard(padding: 14)
                .accessibilityIdentifier("onboardingReminder")
            Label(T("הכול נשמר רק במכשיר שלך. בלי חשבון ובלי חיבור לבנק.", "Everything stays on your device. No account, no bank login."), systemImage: "lock.shield.fill")
                .font(.footnote).foregroundStyle(Theme.subtle)
        }
    }

    private func next() {
        budgetFocused = false
        if step < 2 {
            withAnimation(.spring(duration: 0.5)) { step += 1 }
            return
        }
        settings.cycleBudget = budget
        settings.paydayDay = payday
        let isTest = ProcessInfo.processInfo.arguments.contains("-uiTest")
        if wantsReminder && !isTest {
            Task {
                if await Reminders.requestAuthorization() {
                    settings.reminderOn = true
                    await Reminders.sync(settings: settings, charges: [], wishes: [])
                }
            }
        }
        settings.onboarded = true
    }
}
