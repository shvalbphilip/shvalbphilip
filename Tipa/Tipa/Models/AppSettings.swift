import SwiftUI
import Combine

final class AppSettings: ObservableObject {
    static var shared = AppSettings(defaults: .standard)

    private let d: UserDefaults

    @Published var language: String { didSet { d.set(language, forKey: "language"); Lang.current = language } }
    @Published var onboarded: Bool { didSet { d.set(onboarded, forKey: "onboarded") } }
    @Published var cycleBudget: Double { didSet { d.set(cycleBudget, forKey: "cycleBudget") } }
    @Published var paydayDay: Int { didSet { d.set(paydayDay, forKey: "paydayDay") } }
    @Published var currencySymbol: String { didSet { d.set(currencySymbol, forKey: "currencySymbol"); Money.symbol = currencySymbol } }
    @Published var appearance: Int { didSet { d.set(appearance, forKey: "appearance") } }   // 0 system, 1 light, 2 dark
    @Published var hapticsOn: Bool { didSet { d.set(hapticsOn, forKey: "hapticsOn") } }
    @Published var reminderOn: Bool { didSet { d.set(reminderOn, forKey: "reminderOn") } }
    @Published var reminderHour: Int { didSet { d.set(reminderHour, forKey: "reminderHour") } }
    @Published var reminderMinute: Int { didSet { d.set(reminderMinute, forKey: "reminderMinute") } }
    @Published var lockEnabled: Bool { didSet { d.set(lockEnabled, forKey: "lockEnabled") } }
    @Published var learned: [String: String] { didSet { d.set(learned, forKey: "learned") } }
    @Published var closedDays: [String] { didSet { d.set(closedDays, forKey: "closedDays") } }
    @Published var debugPro: Bool { didSet { d.set(debugPro, forKey: "debugPro") } }
    /// Trip mode: a foreign currency code ("" = off) and how many units of home currency one unit costs.
    @Published var tripCurrency: String { didSet { d.set(tripCurrency, forKey: "tripCurrency") } }
    @Published var tripRate: Double { didSet { d.set(tripRate, forKey: "tripRate") } }
    /// Start-day key of the last cycle whose wrap-up was shown (or skipped).
    @Published var lastWrapCycle: String { didSet { d.set(lastWrapCycle, forKey: "lastWrapCycle") } }
    /// Payday in force when `lastWrapCycle` was recorded (0 = unknown), so a payday change isn't mistaken for a finished cycle.
    var lastWrapPayday: Int {
        get { d.integer(forKey: "lastWrapPayday") }
        set { d.set(newValue, forKey: "lastWrapPayday") }
    }

    init(defaults: UserDefaults) {
        d = defaults
        let lang = defaults.string(forKey: "language")
            ?? ((Locale.preferredLanguages.first ?? "he").hasPrefix("he") ? "he" : "en")
        language = lang
        onboarded = defaults.bool(forKey: "onboarded")
        cycleBudget = defaults.object(forKey: "cycleBudget") as? Double ?? 4000
        paydayDay = defaults.object(forKey: "paydayDay") as? Int ?? 1
        currencySymbol = defaults.string(forKey: "currencySymbol") ?? "₪"
        appearance = defaults.integer(forKey: "appearance")
        hapticsOn = defaults.object(forKey: "hapticsOn") as? Bool ?? true
        reminderOn = defaults.bool(forKey: "reminderOn")
        reminderHour = defaults.object(forKey: "reminderHour") as? Int ?? 19
        reminderMinute = defaults.object(forKey: "reminderMinute") as? Int ?? 0
        lockEnabled = defaults.bool(forKey: "lockEnabled")
        learned = defaults.dictionary(forKey: "learned") as? [String: String] ?? [:]
        closedDays = defaults.stringArray(forKey: "closedDays") ?? []
        debugPro = defaults.bool(forKey: "debugPro")
        tripCurrency = defaults.string(forKey: "tripCurrency") ?? ""
        tripRate = defaults.double(forKey: "tripRate")
        lastWrapCycle = defaults.string(forKey: "lastWrapCycle") ?? ""
        Lang.current = lang
        Money.symbol = currencySymbol
    }

    var tripActive: Bool { !tripCurrency.isEmpty && tripRate > 0 }

    /// Converts an amount typed in the trip currency into home currency; nil when it isn't the trip currency.
    func converted(_ amount: Double, currency: String?) -> Double? {
        guard tripActive, let currency, currency == tripCurrency else { return nil }
        return (amount * tripRate * 100).rounded() / 100
    }

    /// What a parsed line means in the books: home-currency amount and the record kind (0 expense, 3 money in).
    func resolved(_ p: ParsedExpense) -> (amount: Double, holdRaw: Int)? {
        guard let raw = p.amount, raw > 0, let amount = InputGuard.amount(converted(raw, currency: p.currency) ?? raw) else { return nil }
        return (amount, p.isIncome ? 3 : 0)
    }

    var colorScheme: ColorScheme? { appearance == 1 ? .light : (appearance == 2 ? .dark : nil) }

    func learn(title: String, categoryID: String) {
        let key = QuickParser.normalize(title)
        guard !key.isEmpty else { return }
        // Only remember when the user's choice differs from what the keyword table already says.
        if QuickParser.categorize(title) != categoryID { learned[key] = categoryID }
        else { learned.removeValue(forKey: key) }
    }

    func closeDay(_ date: Date) {
        let k = date.dayKey
        if !closedDays.contains(k) { closedDays.append(k) }
    }
}
