import Foundation

/// Turns free text like "קפה 14", "14.5 bird", "אתמול סופר 82 ש"ח" into a structured expense.
struct ParsedExpense: Equatable {
    var amount: Double?
    var title: String
    var categoryID: String
    var dayOffset: Int      // 0 = today, -1 = yesterday…
    /// A leading "+" marks money coming in (refund, gift) rather than an expense.
    var isIncome = false
    /// ISO code of a foreign currency named in the text ("12 eur", "€12"), if any.
    var currency: String?
    /// "120 /3" splits a shared bill: `amount` is already one share, this keeps the divisor for display.
    var splitBy: Int?
    /// The full bill before splitting.
    var splitTotal: Double?
}

enum QuickParser {
    private static let currencyTokens = ["₪", "ש\"ח", "ש״ח", "שח", "שקלים", "שקל", "nis", "ils", "$", "€", "£"]
    /// Foreign currencies recognised for trip mode. Letter tokens must stand alone as words.
    static let foreign: [(code: String, symbol: String, tokens: [String])] = [
        ("EUR", "€", ["€", "eur", "euro", "euros", "יורו", "אירו"]),
        ("USD", "$", ["$", "usd", "dollar", "dollars", "דולר", "דולרים"]),
        ("GBP", "£", ["£", "gbp", "pound", "pounds", "פאונד", "ליש\"ט"]),
        ("HUF", "Ft", ["huf", "ft", "forint", "פורינט"]),
    ]
    static func symbol(for code: String) -> String { foreign.first { $0.code == code }?.symbol ?? code }

    private static let dayWords: [(String, Int)] = [("שלשום", -2), ("אתמול", -1), ("yesterday", -1), ("היום", 0), ("today", 0)]
    private static let numberRegex = try! NSRegularExpression(pattern: "\\d{1,3}(?:,\\d{3})+(?:\\.\\d+)?|\\d+(?:[.,]\\d+)?")
    /// A number followed by "/n" or "÷n": a bill shared between n people.
    private static let splitRegex = try! NSRegularExpression(pattern: "(\\d+(?:[.,]\\d+)?)\\s*[/÷]\\s*(\\d{1,2})(?![\\d.,/])")

    /// `literal` is used when re-opening a saved expense: its title is kept as is (no day words, no bill split).
    static func parse(_ raw: String, learned: [String: String] = [:], literal: Bool = false) -> ParsedExpense {
        var text = String(raw.prefix(InputGuard.maxInputChars)).trimmingCharacters(in: .whitespacesAndNewlines)
        var offset = 0
        let isIncome = text.hasPrefix("+")
        if isIncome { text.removeFirst() }

        // Day words
        for (word, o) in dayWords where !literal {
            if let r = text.range(of: word, options: [.caseInsensitive]) , isWholeWord(text, r) {
                offset = o
                text.removeSubrange(r)
                break
            }
        }

        // Foreign currency marker (kept out of the title).
        var currency: String?
        outer: for f in foreign {
            for tok in f.tokens {
                guard let r = text.range(of: tok, options: [.caseInsensitive]) else { continue }
                let symbolic = !(tok.first?.isLetter ?? false)
                // Letter tokens must be whole words; a digit right before ("12eur") also counts.
                let digitBefore = r.lowerBound > text.startIndex && text[text.index(before: r.lowerBound)].isNumber
                let endsClean = r.upperBound == text.endIndex || !(text[r.upperBound].isLetter || text[r.upperBound].isNumber)
                if symbolic || isWholeWord(text, r) || (digitBefore && endsClean) {
                    currency = f.code
                    text.replaceSubrange(r, with: " ")
                    break outer
                }
            }
        }

        // Amount: prefer a number glued to a currency marker, otherwise the last number.
        let ns = text as NSString
        let matches = numberRegex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        var amount: Double?
        var amountRange: NSRange?
        var splitBy: Int?
        var splitTotal: Double?
        // A split counts only when nothing numeric follows it ("lunch 3/12 45" is 45, not a quarter).
        if !literal, let m = splitRegex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
           matches.last.map({ $0.range.location < m.range.location + m.range.length }) ?? true,
           let total = number(from: ns.substring(with: m.range(at: 1))),
           let n = Int(ns.substring(with: m.range(at: 2))), (2...20).contains(n) {
            amount = (total / Double(n) * 100).rounded() / 100
            amountRange = m.range
            splitBy = n
            splitTotal = total
        } else if !matches.isEmpty {
            var chosen = matches.last!
            for m in matches where touchesCurrency(ns, m.range) { chosen = m }
            amount = number(from: ns.substring(with: chosen.range))
            amountRange = chosen.range
        }
        var title = text
        if let r = amountRange { title = ns.replacingCharacters(in: r, with: " ") }
        for tok in currencyTokens {
            if tok.first?.isLetter ?? false {
                // Letter tokens only as whole words, so "tennis" keeps its "nis" and "משחק" its "שח".
                var from = title.startIndex
                while let r = title.range(of: tok, options: [.caseInsensitive], range: from..<title.endIndex) {
                    if isWholeWord(title, r) {
                        title.replaceSubrange(r, with: " ")
                        from = title.startIndex
                    } else {
                        from = r.upperBound
                    }
                }
            } else {
                title = title.replacingOccurrences(of: tok, with: " ")
            }
        }
        title = title.split(whereSeparator: { $0 == " " || $0 == "\t" }).joined(separator: " ")
        title = title.trimmingCharacters(in: CharacterSet(charactersIn: "-–—:,. "))

        let category = categorize(title, learned: learned)
        return ParsedExpense(amount: amount, title: title, categoryID: category, dayOffset: offset, isIncome: isIncome, currency: currency, splitBy: splitBy, splitTotal: splitTotal)
    }

    static func number(from s: String) -> Double? {
        if s.contains(",") && s.contains(".") { return Double(s.replacingOccurrences(of: ",", with: "")) }
        if let comma = s.firstIndex(of: ",") {
            let after = s[s.index(after: comma)...]
            // "1,200" → thousands separator; "14,5" → decimal comma
            let cleaned = after.count == 3 ? s.replacingOccurrences(of: ",", with: "") : s.replacingOccurrences(of: ",", with: ".")
            return Double(cleaned)
        }
        return Double(s)
    }

    static func normalize(_ s: String) -> String {
        s.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func categorize(_ title: String, learned: [String: String] = [:]) -> String {
        let t = normalize(title)
        guard !t.isEmpty else { return "other" }
        if let l = learned[t], SpendCategory.byID[l] != nil { return l }
        let tokens = t.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        var best: (id: String, len: Int)?
        for cat in SpendCategory.all {
            for kw in cat.keywords {
                let k = kw.lowercased()
                let hit: Bool
                if k.count <= 3 {
                    // Short keywords must match a whole word (optionally behind one Hebrew prefix letter).
                    hit = tokens.contains { $0 == k || (isHebrewPrefixed($0) && String($0.dropFirst()) == k) }
                } else {
                    hit = t.contains(k)
                }
                if hit && k.count > (best?.len ?? 0) { best = (cat.id, k.count) }
            }
        }
        return best?.id ?? "other"
    }

    private static func isHebrewPrefixed(_ token: String) -> Bool {
        guard let f = token.first else { return false }
        return "בלהמוכש".contains(f) && token.count > 2
    }

    private static func isWholeWord(_ text: String, _ r: Range<String.Index>) -> Bool {
        let before = r.lowerBound == text.startIndex ? nil : text[text.index(before: r.lowerBound)]
        let after = r.upperBound == text.endIndex ? nil : text[r.upperBound]
        func boundary(_ c: Character?) -> Bool { c == nil || !(c!.isLetter || c!.isNumber) }
        return boundary(before) && boundary(after)
    }

    private static func touchesCurrency(_ ns: NSString, _ r: NSRange) -> Bool {
        let start = max(0, r.location - 4)
        let end = min(ns.length, r.location + r.length + 5)
        let before = ns.substring(with: NSRange(location: start, length: r.location - start)).trimmingCharacters(in: .whitespaces).lowercased()
        let after = ns.substring(with: NSRange(location: r.location + r.length, length: end - (r.location + r.length))).trimmingCharacters(in: .whitespaces).lowercased()
        return currencyTokens.contains { before.hasSuffix($0) || after.hasPrefix($0) }
    }
}
