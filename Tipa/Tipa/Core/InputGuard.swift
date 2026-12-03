import Foundation

/// Limits and clean-up for everything that enters the app from outside: imported files, pasted text,
/// backups and Siri input. The app has no network code, so these are its whole attack surface.
enum InputGuard {
    static let maxInputChars = 300          // one quick-entry line
    static let maxImportBytes = 2_000_000   // CSV / pasted table
    static let maxImportRows = 5_000
    static let maxBackupBytes = 10_000_000
    static let maxBackupItems = 50_000
    static let maxTitle = 80
    static let maxNote = 200
    static let maxAmount = 10_000_000.0

    /// Removes control characters, zero-width characters and bidirectional overrides (used to disguise text), then trims and truncates.
    static func text(_ s: String, limit: Int) -> String {
        var out = String.UnicodeScalarView()
        for u in s.unicodeScalars {
            if u.properties.generalCategory == .control { continue }
            switch u.value {
            case 0x202A...0x202E, 0x2066...0x2069, 0x200B...0x200F, 0xFEFF: continue
            default: out.append(u)
            }
        }
        return String(String(out).trimmingCharacters(in: .whitespaces).prefix(limit))
    }

    static func title(_ s: String) -> String { text(s, limit: maxTitle) }
    static func note(_ s: String) -> String { text(s, limit: maxNote) }

    /// A usable money amount: finite, positive, below the ceiling, rounded to agorot. nil otherwise.
    static func amount(_ v: Double) -> Double? {
        guard v.isFinite, v > 0, v <= maxAmount else { return nil }
        return (v * 100).rounded() / 100
    }

    /// Like `amount`, but zero is allowed (balances, savings).
    static func balance(_ v: Double) -> Double {
        guard v.isFinite, v > 0 else { return 0 }
        return (min(v, maxAmount) * 100).rounded() / 100
    }

    private static let formulaStarts: Set<Character> = ["=", "+", "-", "@", "\t", "\r"]

    /// Spreadsheet apps run a cell that starts with = + - @ as a formula. A leading apostrophe makes it plain text.
    static func csvSafe(_ s: String) -> String {
        guard let f = s.first, formulaStarts.contains(f) else { return s }
        return "'" + s
    }

    /// Undoes `csvSafe` when the file comes back in.
    static func csvUnsafe(_ s: String) -> String {
        guard s.hasPrefix("'"), let second = s.dropFirst().first, formulaStarts.contains(second) else { return s }
        return String(s.dropFirst())
    }

    static func fileSize(_ url: URL) -> Int {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
    }

    /// Exports are plain files in the temporary folder; remove the ones the user has finished sharing.
    @discardableResult
    static func purgeExports(olderThan age: TimeInterval = 3600, now: Date = Date(), in dir: URL = FileManager.default.temporaryDirectory) -> Int {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]) else { return 0 }
        var removed = 0
        for url in items where url.lastPathComponent.hasPrefix("tipa-") {
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if now.timeIntervalSince(modified) >= age, (try? fm.removeItem(at: url)) != nil { removed += 1 }
        }
        return removed
    }
}

struct InputTooLarge: Error {}
