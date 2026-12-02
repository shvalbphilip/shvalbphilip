import Foundation
import SwiftUI

/// Tiny bilingual layer. Every user-facing string is written once, in both languages,
/// at the call site — so nothing can ship half-translated and the language can be
/// switched live from Settings.
enum Lang {
    static var current: String = "he"
    static var isHebrew: Bool { current == "he" }
    static var locale: Locale { Locale(identifier: isHebrew ? "he_IL" : "en_IL") }
    static var direction: LayoutDirection { isHebrew ? .rightToLeft : .leftToRight }
}

func T(_ he: String, _ en: String) -> String { Lang.isHebrew ? he : en }

/// Injectable clock so tests and screenshots are deterministic.
enum AppClock {
    static var fixed: Date?
    static var now: Date { fixed ?? Date() }
}

extension Calendar {
    /// Gregorian, device time zone, week starts on Sunday (Israeli work week).
    static var app: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 1
        return c
    }()
}

enum Money {
    static var symbol: String = "₪"

    /// "₪1,240" — wrapped in LTR isolates so it never flips inside Hebrew text.
    static func string(_ value: Double, decimals: Bool = false) -> String {
        let rounded = decimals ? (value * 100).rounded() / 100 : value.rounded()
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        f.maximumFractionDigits = decimals && rounded != rounded.rounded() ? 2 : 0
        f.minimumFractionDigits = f.maximumFractionDigits
        let body = f.string(from: NSNumber(value: abs(rounded))) ?? "0"
        let sign = rounded < 0 ? "−" : ""
        return "\u{2066}\(sign)\(symbol)\(body)\u{2069}"
    }

    static func plain(_ value: Double) -> String {
        let r = (value * 100).rounded() / 100
        return r == r.rounded() ? String(Int(r)) : String(format: "%.2f", r)
    }
}

extension Date {
    var dayKey: String {
        let c = Calendar.app.dateComponents([.year, .month, .day], from: self)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    var startOfDay: Date { Calendar.app.startOfDay(for: self) }
    func addingDays(_ n: Int) -> Date { Calendar.app.date(byAdding: .day, value: n, to: self) ?? self }

    func formattedDay() -> String {
        let f = DateFormatter()
        f.locale = Lang.locale
        f.calendar = .app
        f.setLocalizedDateFormatFromTemplate("EEEEdMMM")
        return f.string(from: self)
    }
    func formattedShort() -> String {
        let f = DateFormatter()
        f.locale = Lang.locale
        f.calendar = .app
        f.setLocalizedDateFormatFromTemplate("dMMM")
        return f.string(from: self)
    }
    func relativeDayTitle(now: Date = AppClock.now) -> String {
        let d = Calendar.app.dateComponents([.day], from: startOfDay, to: now.startOfDay).day ?? 0
        if d == 0 { return T("היום", "Today") }
        if d == 1 { return T("אתמול", "Yesterday") }
        return formattedDay()
    }
}
