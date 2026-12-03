import Foundation

/// Reads expenses out of loosely structured tabular text: a CSV export from a bank or another app,
/// or rows copied out of a spreadsheet (tab separated). Columns are detected, not assumed.
enum CSVImport {
    struct Row: Equatable {
        var date: Date
        var amount: Double
        var title: String
        /// Record kind when the file says so (Tipa's own export): 0 expense, 1 pending hold, 2 released hold, 3 money in.
        var kind: Int = 0
    }
    struct Result: Equatable {
        var rows: [Row] = []
        var skipped = 0
    }

    /// Splits one line, honouring double-quoted fields with "" escapes.
    static func split(_ line: String, delimiter: Character) -> [String] {
        var out: [String] = []
        var cur = ""
        var quoted = false
        var chars = Array(line)[...]
        while let c = chars.first {
            chars = chars.dropFirst()
            if quoted {
                if c == "\"" {
                    if chars.first == "\"" { cur.append("\""); chars = chars.dropFirst() } else { quoted = false }
                } else { cur.append(c) }
            } else if c == "\"" {
                quoted = true
            } else if c == delimiter {
                out.append(cur); cur = ""
            } else {
                cur.append(c)
            }
        }
        out.append(cur)
        return out.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    static func delimiter(for text: String) -> Character {
        let sample = text.split(whereSeparator: \.isNewline).prefix(5).joined(separator: "\n")
        let candidates: [Character] = ["\t", ";", ","]
        return candidates.max { a, b in sample.filter { $0 == a }.count < sample.filter { $0 == b }.count } ?? ","
    }

    private static let formats = ["yyyy-MM-dd", "dd/MM/yyyy", "dd.MM.yyyy", "dd-MM-yyyy", "d/M/yyyy", "d.M.yyyy", "dd/MM/yy", "d/M/yy", "dd.MM.yy", "d.M.yy", "yyyy/MM/dd"]
    private static let formatters: [DateFormatter] = formats.map {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = .app
        f.timeZone = Calendar.app.timeZone
        f.dateFormat = $0
        f.isLenient = false
        return f
    }

    static func date(from s: String) -> Date? {
        let t = s.trimmingCharacters(in: .whitespaces)
        // Drop a time part such as "2026-12-01 14:22" or "2026-12-01T14:22:00Z".
        let head = t.split(whereSeparator: { $0 == " " || $0 == "T" }).first.map(String.init) ?? t
        guard head.count >= 6, head.count <= 10, head.contains(where: { "/.-".contains($0) }) else { return nil }
        for f in formatters {
            if let d = f.date(from: head), let y = Calendar.app.dateComponents([.year], from: d).year, (2000...2100).contains(y) {
                return Calendar.app.date(bySettingHour: 12, minute: 0, second: 0, of: d)
            }
        }
        return nil
    }

    static func amount(from s: String) -> Double? {
        var t = s.trimmingCharacters(in: .whitespaces)
        for junk in ["₪", "ש\"ח", "ש״ח", "$", "€", "£", "NIS", "ILS", "\u{200E}", "\u{200F}", " "] { t = t.replacingOccurrences(of: junk, with: "") }
        guard !t.isEmpty, t.allSatisfy({ $0.isNumber || ".,-+()".contains($0) }), t.contains(where: \.isNumber) else { return nil }
        let negative = t.hasPrefix("-") || t.hasPrefix("(")
        t = t.filter { $0.isNumber || $0 == "." || $0 == "," }
        // "1,234.50" → thousands comma; "12,50" → decimal comma.
        if t.contains(",") && t.contains(".") {
            t = t.replacingOccurrences(of: ",", with: "")
        } else if let comma = t.lastIndex(of: ","), t.distance(from: comma, to: t.endIndex) == 3, t.filter({ $0 == "," }).count == 1 {
            t = t.replacingOccurrences(of: ",", with: ".")
        } else {
            t = t.replacingOccurrences(of: ",", with: "")
        }
        guard let v = Double(t) else { return nil }
        return negative ? -v : v
    }

    /// Parses the text. A row is kept when it has a recognisable date and a non-zero amount; the title is the
    /// longest remaining text cell. Bank exports list charges as negatives, so the sign is ignored.
    static func parse(_ text: String) -> Result {
        // Bound the work: a hostile or accidental giant paste must not freeze or kill the app.
        let clean = String(text.prefix(InputGuard.maxImportBytes)).replacingOccurrences(of: "\u{FEFF}", with: "")
        let allLines = clean.split(whereSeparator: \.isNewline).map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !allLines.isEmpty else { return Result() }
        let lines = Array(allLines.prefix(InputGuard.maxImportRows + 1))
        let overflow = allLines.count - lines.count
        let delim = delimiter(for: clean)
        let table = lines.map { split($0, delimiter: delim) }

        // Vote for the date and amount columns across all rows.
        let width = table.map(\.count).max() ?? 0
        var dateVotes = [Int](repeating: 0, count: width)
        var amountVotes = [Int](repeating: 0, count: width)
        for row in table {
            for (i, cell) in row.enumerated() {
                if date(from: cell) != nil { dateVotes[i] += 1 } else if amount(from: cell) != nil { amountVotes[i] += 1 }
            }
        }
        guard let dateCol = dateVotes.indices.max(by: { dateVotes[$0] < dateVotes[$1] }), dateVotes[dateCol] > 0 else {
            return Result(rows: [], skipped: lines.count)
        }
        // Prefer a header that names the amount column; otherwise the most numeric one.
        let header = table[0].map { $0.lowercased() }
        let namedAmount = header.indices.first { i in
            i != dateCol && amountVotes[i] > 0 && ["amount", "סכום", "חיוב", "sum", "price", "מחיר"].contains { header[i].contains($0) }
        }
        let votedAmount = amountVotes.indices.filter { $0 != dateCol }.max(by: { amountVotes[$0] < amountVotes[$1] })
        guard let amountCol = namedAmount ?? votedAmount, amountVotes[amountCol] > 0 else {
            return Result(rows: [], skipped: lines.count)
        }
        let namedTitle = header.firstIndex { h in ["title", "name", "description", "תיאור", "שם", "פירוט", "בית עסק"].contains { h.contains($0) } }

        // Tipa's own export carries a status column; honour it so money-in and holds don't come back as expenses.
        let statusCol = header.firstIndex(of: "status")
        let kinds = ["counted": 0, "hold-pending": 1, "hold-released": 2, "money-in": 3]

        var result = Result()
        for (n, row) in table.enumerated() {
            guard dateCol < row.count, amountCol < row.count,
                  let d = date(from: row[dateCol]), let a = amount(from: row[amountCol]), a != 0 else {
                if n > 0 || date(from: row.first ?? "") != nil { result.skipped += 1 }   // the header row is not "skipped"
                continue
            }
            var title = ""
            if let t = namedTitle, t < row.count, t != dateCol, t != amountCol { title = row[t] }
            if title.isEmpty {
                title = row.enumerated().filter { $0.offset != dateCol && $0.offset != amountCol && amount(from: $0.element) == nil && date(from: $0.element) == nil }
                    .map(\.element).max(by: { $0.count < $1.count }) ?? ""
            }
            var kind = 0
            if let sc = statusCol, sc < row.count { kind = kinds[row[sc].lowercased()] ?? 0 }
            guard let safeAmount = InputGuard.amount(abs(a)) else { result.skipped += 1; continue }
            result.rows.append(Row(date: d, amount: safeAmount, title: InputGuard.title(InputGuard.csvUnsafe(title)), kind: kind))
        }
        result.skipped += overflow
        return result
    }
}
