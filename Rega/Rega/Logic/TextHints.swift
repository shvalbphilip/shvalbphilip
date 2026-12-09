import Foundation

/// What plain rules can read out of a text. This is pattern matching, NOT AI: every value is a
/// substring of what the user wrote (or a link / date the system detector found in it).
/// The UI shows these as a suggestion ("הצעה") and applies them only when the user accepts.
struct TextHints: Equatable {
    /// From "החלטתי …" / "I decided …" — the clause as the user wrote it.
    var decision: String?
    /// From "הצעד הבא הוא …" / "הצעד הבא: …" / "next step is …".
    var nextStep: String?
    /// First http(s) link in the text.
    var firstURL: URL?
    /// Explicit dates found by NSDataDetector, future only, ascending.
    var dates: [Date]

    static let none = TextHints(decision: nil, nextStep: nil, firstURL: nil, dates: [])
}

enum TextHintParser {

    static func parse(_ text: String, now: Date = .now) -> TextHints {
        var hints = TextHints.none
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return hints }

        for clause in clauses(of: text) {
            if hints.decision != nil && hints.nextStep != nil { break }
            let ns = clause as NSString
            let decisionMatch = earliestMatch(of: decisionPatterns, in: ns)
            let stepMatch = earliestMatch(of: nextStepPatterns, in: ns)

            if hints.decision == nil, let match = decisionMatch {
                // When both triggers share one clause, the decision ends where the next-step trigger begins.
                let limit: Int? = stepMatch.flatMap { $0.triggerStart > match.triggerStart ? $0.triggerStart : nil }
                hints.decision = value(of: match, in: ns, endingBefore: limit)
            }
            if hints.nextStep == nil, let match = stepMatch {
                let limit: Int? = decisionMatch.flatMap { $0.triggerStart > match.triggerStart ? $0.triggerStart : nil }
                hints.nextStep = value(of: match, in: ns, endingBefore: limit)
            }
        }

        if let detector {
            let ns = text as NSString
            var dates: [Date] = []
            for match in detector.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length)) {
                if match.resultType == .link {
                    if hints.firstURL == nil, let url = match.url, isWebLink(url, written: ns.substring(with: match.range)) {
                        hints.firstURL = url
                    }
                } else if match.resultType == .date {
                    if let date = match.date, date > now, !dates.contains(date) { dates.append(date) }
                }
            }
            hints.dates = dates.sorted()
        }
        return hints
    }

    /// First non-empty line, trimmed to ~60 chars at a word boundary. Used as the default title.
    static func defaultTitle(for text: String) -> String {
        let limit = 60
        let firstLine = text
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""
        guard firstLine.count > limit else { return firstLine }

        let head = String(firstLine.prefix(limit))
        var cut = head
        // Only break at a space when the next character does not already end a word there.
        let nextIndex = firstLine.index(firstLine.startIndex, offsetBy: limit)
        if !firstLine[nextIndex].isWhitespace, let space = head.lastIndex(where: { $0.isWhitespace }) {
            let candidate = String(head[..<space])
            // A very early space would leave almost nothing; then a hard cut reads better.
            if candidate.count >= limit / 3 { cut = candidate }
        }
        let trimmed = cut.trimmingCharacters(in: trailingNoise)
        return (trimmed.isEmpty ? head : trimmed) + "…"
    }

    // MARK: Clauses

    /// Splits on newline and ";", and on "." only when it ends a sentence (followed by whitespace or the end),
    /// so links ("example.com/a.b") and numbers ("2.5") stay whole.
    static func clauses(of text: String) -> [String] {
        var result: [String] = []
        var current = ""
        let characters = Array(text)
        for (index, character) in characters.enumerated() {
            var isBreak = character.isNewline || character == ";" || character == "؛"
            if character == "." {
                let next: Character? = index + 1 < characters.count ? characters[index + 1] : nil
                isBreak = next == nil || next!.isWhitespace
            }
            if isBreak {
                result.append(current)
                current = ""
            } else {
                current.append(character)
            }
        }
        result.append(current)
        return result
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    // MARK: Patterns

    /// Not preceded / followed by a letter, so the trigger is a whole word.
    private static let notAfterLetter = #"(?<![\p{L}\p{M}])"#
    private static let notBeforeLetter = #"(?![\p{L}\p{M}])"#
    private static let separator = #"\s*[:\-–—]?\s*"#

    /// Group 1 is always the user's own words after the trigger.
    private static let decisionPatterns: [NSRegularExpression] = compile([
        // "החלטתי …", "והחלטתי …", "החלטנו: …" — but not "לא החלטתי" / "טרם החלטתי".
        notAfterLetter + #"(?<!לא\s)(?<!טרם\s)[וש]?(?:החלטתי|החלטנו)"# + notBeforeLetter + separator + "(.*)$",
        // "I decided to …", "I've decided that …", "we decided: …"
        notAfterLetter + #"(?:i|we)(?:\s+have|['’]ve)?\s+decided"# + notBeforeLetter + separator
            + #"(?:(?:to|that)\s+)?(.*)$"#,
    ])

    private static let nextStepPatterns: [NSRegularExpression] = compile([
        // "הצעד הבא הוא …", "הצעד הבא: …", "והצעד הבא שלי יהיה …"
        notAfterLetter + #"[וש]?הצעד\s+הבא"# + notBeforeLetter
            + #"(?:\s+שלי"# + notBeforeLetter + ")?"
            + #"(?:\s+(?:הוא|יהיה|זה)"# + notBeforeLetter + ")?" + separator + "(.*)$",
        // "next step is …", "the next step: …", "and my next step will be to …"
        notAfterLetter + #"(?:and\s+)?(?:(?:the|my)\s+)?next\s+step"# + notBeforeLetter
            + #"(?:\s+(?:is|will\s+be|would\s+be)"# + notBeforeLetter + ")?" + separator
            + #"(?:to\s+)?(.*)$"#,
    ])

    private static func compile(_ patterns: [String]) -> [NSRegularExpression] {
        patterns.compactMap { try? NSRegularExpression(pattern: $0, options: [.caseInsensitive]) }
    }

    private static let detector: NSDataDetector? = {
        let types: NSTextCheckingResult.CheckingType = [.link, .date]
        return try? NSDataDetector(types: types.rawValue)
    }()

    private struct TriggerMatch {
        var triggerStart: Int
        var valueRange: NSRange
    }

    private static func earliestMatch(of patterns: [NSRegularExpression], in clause: NSString) -> TriggerMatch? {
        var best: TriggerMatch?
        let whole = NSRange(location: 0, length: clause.length)
        for pattern in patterns {
            guard let match = pattern.firstMatch(in: clause as String, options: [], range: whole),
                  match.numberOfRanges > 1 else { continue }
            let valueRange = match.range(at: 1)
            guard valueRange.location != NSNotFound else { continue }
            if best == nil || match.range.location < best!.triggerStart {
                best = TriggerMatch(triggerStart: match.range.location, valueRange: valueRange)
            }
        }
        return best
    }

    private static func value(of match: TriggerMatch, in clause: NSString, endingBefore limit: Int?) -> String? {
        var range = match.valueRange
        if let limit, limit > range.location, limit < range.location + range.length {
            range.length = limit - range.location
        }
        return cleaned(clause.substring(with: range))
    }

    private static let leadingNoise = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ":-–—,"))
    private static let trailingNoise = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".,;:؛،…-–—"))

    /// Removes separators around the value; the words themselves are never changed.
    private static func cleaned(_ raw: String) -> String? {
        var scalars = raw.unicodeScalars
        while let first = scalars.first, leadingNoise.contains(first) { scalars.removeFirst() }
        while let last = scalars.last, trailingNoise.contains(last) { scalars.removeLast() }
        let result = String(scalars)
        return result.isEmpty ? nil : result
    }

    /// Only links the user wrote as links: an http(s) scheme or a "www." prefix.
    /// The detector also reports mail addresses and bare words that look like a domain; those are ignored.
    private static func isWebLink(_ url: URL, written: String) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return false }
        let lower = written.lowercased()
        return lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("www.")
    }
}
