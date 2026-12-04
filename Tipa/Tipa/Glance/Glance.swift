import Foundation

/// What the app hands to its widgets: just enough to work out "left today" on any later day
/// without opening the database. Written to the shared App Group; holds no titles, notes or categories.
struct GlanceData: Codable, Equatable {
    var language: String
    var symbol: String
    var payday: Int
    /// Cycle budget as set by the user, and the budget of the cycle below (which may include one-off money in).
    var baseBudget: Double
    var cycleBudget: Double
    var reserved: Double
    var cycleStart: Date
    /// Counted spend per day of that cycle; index 0 is `cycleStart`.
    var days: [Double]
    /// App lock is on: widgets show the level but no figures.
    var hideAmounts: Bool
}

/// The numbers a widget shows for one moment in time.
struct GlanceState: Equatable {
    var leftToday: Double
    var allowance: Double
    var leftInCycle: Double
    var daysLeft: Int
    var fill: Double
    var status: BudgetStatus
}

extension GlanceData {
    /// Rolls the stored cycle forward to `now`. A widget keeps counting days after the app was last opened:
    /// tomorrow's allowance is recomputed, and once payday passes a fresh cycle starts with nothing spent.
    func state(at now: Date, calendar: Calendar = .app) -> GlanceState {
        let cycle = BudgetEngine.cycle(containing: now, payday: payday, calendar: calendar)
        let sameCycle = calendar.isDate(cycle.start, inSameDayAs: cycleStart)
        var spends: [SpendPoint] = []
        if sameCycle {
            for (i, total) in days.enumerated() where total > 0 {
                if let day = calendar.date(byAdding: .day, value: i, to: cycle.start) { spends.append(SpendPoint(amount: total, date: day)) }
            }
        }
        let s = BudgetEngine.snapshot(now: now, budget: sameCycle ? cycleBudget : baseBudget, reserved: reserved,
                                      payday: payday, spends: spends, calendar: calendar)
        return GlanceState(leftToday: s.leftToday, allowance: s.todayAllowance, leftInCycle: s.leftInCycle,
                           daysLeft: s.daysLeft, fill: s.fill, status: s.status)
    }
}

enum GlanceStore {
    static let group = "group.app.tipa.Tipa"
    static let key = "glance.v1"
    static var shared: UserDefaults { UserDefaults(suiteName: group) ?? .standard }

    static func load(from defaults: UserDefaults = shared) -> GlanceData? {
        guard let raw = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(GlanceData.self, from: raw)
    }

    /// Returns true when the stored value actually changed, so callers reload widgets only when needed.
    @discardableResult
    static func save(_ data: GlanceData, to defaults: UserDefaults = shared) -> Bool {
        if load(from: defaults) == data { return false }
        guard let raw = try? JSONEncoder().encode(data) else { return false }
        defaults.set(raw, forKey: key)
        return true
    }

    static func clear(_ defaults: UserDefaults = shared) { defaults.removeObject(forKey: key) }
}

/// Ready-to-draw strings for one widget entry. Built from the stored language and currency symbol rather than
/// the app's global state, so the widget process and the app always agree.
struct GlanceModel: Equatable {
    var hasData: Bool
    var hebrew: Bool
    var hide: Bool
    var fill: Double
    var status: BudgetStatus
    var title: String
    var amount: String
    var detail: String
    var cycleLine: String
    var daysLine: String
    var spoken: String

    static func make(_ data: GlanceData?, at now: Date, calendar: Calendar = .app) -> GlanceModel {
        guard let data else {
            let he = (Locale.preferredLanguages.first ?? "he").hasPrefix("he")
            return GlanceModel(hasData: false, hebrew: he, hide: false, fill: 0.6, status: .good,
                               title: he ? "טיפה" : "Tipa",
                               amount: "—",
                               detail: he ? "פתחו את טיפה כדי להתחיל" : "Open Tipa to get started",
                               cycleLine: "", daysLine: "",
                               spoken: he ? "טיפה. פתחו את האפליקציה כדי להתחיל" : "Tipa. Open the app to get started")
        }
        let he = data.language == "he"
        let s = data.state(at: now, calendar: calendar)
        func money(_ v: Double) -> String {
            let f = NumberFormatter()
            f.numberStyle = .decimal
            f.locale = Locale(identifier: "en_US")
            f.maximumFractionDigits = 0
            let body = f.string(from: NSNumber(value: abs(v.rounded()))) ?? "0"
            return "\u{2066}\(data.symbol)\(body)\u{2069}"
        }
        let over = s.leftToday < -0.005
        let title = over ? (he ? "חריגה היום" : "Over today") : (he ? "נשאר להיום" : "Left today")
        let amount = data.hideAmounts ? "•••" : money(s.leftToday)
        let detail = data.hideAmounts ? (he ? "נעול" : "Locked") : (he ? "מתוך \(money(s.allowance))" : "of \(money(s.allowance))")
        let cycleLine = data.hideAmounts ? "" : (he ? "\(money(s.leftInCycle)) עד המשכורת" : "\(money(s.leftInCycle)) this cycle")
        let daysLine = s.daysLeft == 1 ? (he ? "מחר משכורת" : "Payday tomorrow") : (he ? "עוד \(s.daysLeft) ימים למשכורת" : "\(s.daysLeft) days to payday")
        let spoken = data.hideAmounts
            ? (he ? "טיפה נעולה. \(daysLine)" : "Tipa is locked. \(daysLine)")
            : "\(title) \(Int(abs(s.leftToday).rounded())) \(data.symbol). \(daysLine)"
        return GlanceModel(hasData: true, hebrew: he, hide: data.hideAmounts, fill: s.fill, status: s.status,
                           title: title, amount: amount, detail: detail, cycleLine: cycleLine, daysLine: daysLine, spoken: spoken)
    }

    /// The moments at which the picture changes without the app running: now, then each of the next midnights.
    static func timelineDates(from now: Date, days: Int = 7, calendar: Calendar = .app) -> [Date] {
        let start = calendar.startOfDay(for: now)
        return [now] + (1...max(1, days)).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }
}
