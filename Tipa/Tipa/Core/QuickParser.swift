import Foundation

/// Turns free text like "קפה 14", "14.5 bird", "אתמול סופר 82 ש"ח" into a structured expense.
struct ParsedExpense: Equatable {
    var amount: Double?
    var title: String
    var categoryID: String
    var dayOffset: Int      // 0 = today, -1 = yesterday…
    /// A leading "+" marks money coming in (refund, gift) rather than an expense.
    var isIncome = false
}

enum QuickParser {
    private static let currencyTokens = ["₪", "ש\"ח", "ש״ח", "שח", "שקלים", "שקל", "nis", "ils", "$", "€", "£"]
    private static let dayWords: [(String, Int)] = [("שלשום", -2), ("אתמול", -1), ("yesterday", -1), ("היום", 0), ("today", 0)]
    private static let numberRegex = try! NSRegularExpression(pattern: "\\d+(?:[.,]\\d+)?")

    static func parse(_ raw: String, learned: [String: String] = [:]) -> ParsedExpense {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var offset = 0
        let isIncome = text.hasPrefix("+")
        if isIncome { text.removeFirst() }

        // Day words
        for (word, o) in dayWords {
            if let r = text.range(of: word, options: [.caseInsensitive]) , isWholeWord(text, r) {
                offset = o
                text.removeSubrange(r)
                break
            }
        }

        // Amount: prefer a number glued to a currency marker, otherwise the last number.
        let ns = text as NSString
        let matches = numberRegex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        var amount: Double?
        var amountRange: NSRange?
        if !matches.isEmpty {
            var chosen = matches.last!
            for m in matches where touchesCurrency(ns, m.range) { chosen = m }
            amount = number(from: ns.substring(with: chosen.range))
            amountRange = chosen.range
        }
        var title = text
        if let r = amountRange { title = ns.replacingCharacters(in: r, with: " ") }
        for tok in currencyTokens {
            title = title.replacingOccurrences(of: tok, with: " ", options: [.caseInsensitive])
        }
        title = title.split(whereSeparator: { $0 == " " || $0 == "\t" }).joined(separator: " ")
        title = title.trimmingCharacters(in: CharacterSet(charactersIn: "-–—:,. "))

        let category = categorize(title, learned: learned)
        return ParsedExpense(amount: amount, title: title, categoryID: category, dayOffset: offset, isIncome: isIncome)
    }

    static func number(from s: String) -> Double? {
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
