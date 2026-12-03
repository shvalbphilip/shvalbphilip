import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Brings existing records in: paste rows from a spreadsheet or open a CSV file, review, import.
struct ImportSheet: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var router: AppRouter
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query private var expenses: [Expense]

    @State private var text = ""
    @State private var picking = false
    @State private var fileError: String?

    /// Older Israeli bank exports are often Windows-1255 rather than UTF-8.
    private static let hebrewWindows = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.windowsHebrew.rawValue)))

    private var parsed: CSVImport.Result { CSVImport.parse(text) }

    /// Rows that are not already in the log (same day, amount and title).
    private var fresh: [CSVImport.Row] {
        let existing = Set(expenses.map { "\($0.date.dayKey)|\($0.amount)|\(QuickParser.normalize($0.title))" })
        return parsed.rows.filter { !existing.contains("\($0.date.dayKey)|\($0.amount)|\(QuickParser.normalize($0.title))") }
    }

    var body: some View {
        let rows = fresh
        let duplicates = parsed.rows.count - rows.count
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(T("הדביקו שורות מגיליון או מקובץ CSV. צריך עמודת תאריך ועמודת סכום; השאר מזוהה לבד.",
                           "Paste rows from a spreadsheet or a CSV file. A date column and an amount column are needed; the rest is detected."))
                        .font(.subheadline).foregroundStyle(Theme.subtle)

                    TextEditor(text: $text)
                        .font(.system(.footnote, design: .monospaced))
                        .frame(minHeight: 130)
                        .scrollContentBackground(.hidden)
                        .accessibilityIdentifier("importText")
                        .padding(10)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(alignment: .topLeading) {
                            if text.isEmpty {
                                Text("2026-12-09, פלאפל, 32\n2026-12-08, סופר, 148.90")
                                    .font(.system(.footnote, design: .monospaced)).foregroundStyle(Theme.subtle.opacity(0.6))
                                    .padding(18).allowsHitTesting(false).accessibilityHidden(true)
                            }
                        }
                        .environment(\.layoutDirection, .leftToRight)

                    HStack(spacing: 10) {
                        PasteButton(payloadType: String.self) { strings in text = strings.joined(separator: "\n") }
                            .buttonBorderShape(.capsule)
                        Button { picking = true } label: { Label(T("קובץ CSV", "CSV file"), systemImage: "doc") }
                            .buttonStyle(.glass)
                            .accessibilityIdentifier("importFile")
                    }
                    if let fileError { Text(fileError).font(.footnote).foregroundStyle(Theme.bad) }

                    if !text.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(T("\(rows.count) הוצאות לייבוא", "\(rows.count) expenses to import")).font(.headline)
                                    .accessibilityIdentifier("importCount")
                                Spacer()
                                Text(Money.string(rows.reduce(0) { $0 + $1.amount })).rounded(.headline, .bold)
                            }
                            if duplicates > 0 {
                                Text(T("\(duplicates) כבר קיימות ביומן", "\(duplicates) already in your log")).font(.caption).foregroundStyle(Theme.subtle)
                            }
                            if parsed.skipped > 0 {
                                Text(parsed.skipped == 1 ? T("שורה אחת בלי תאריך או סכום דולגה", "1 row without a date or amount skipped") : T("\(parsed.skipped) שורות בלי תאריך או סכום דולגו", "\(parsed.skipped) rows without a date or amount skipped"))
                                    .font(.caption).foregroundStyle(Theme.subtle)
                            }
                            ForEach(Array(rows.prefix(6).enumerated()), id: \.offset) { _, r in
                                let cat = SpendCategory.get(QuickParser.categorize(r.title, learned: settings.learned))
                                HStack(spacing: 10) {
                                    CategoryIcon(category: cat, size: 32)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(r.title.isEmpty ? cat.name : r.title).font(.subheadline.weight(.medium)).lineLimit(1)
                                        Text(r.date.formattedShort()).font(.caption).foregroundStyle(Theme.subtle)
                                    }
                                    Spacer()
                                    Text(Money.string(r.amount, decimals: true)).rounded(.subheadline, .semibold)
                                }
                            }
                            if rows.count > 6 {
                                Text(T("ועוד \(rows.count - 6)…", "and \(rows.count - 6) more…")).font(.caption).foregroundStyle(Theme.subtle)
                            }
                        }
                        .tipaCard()
                        .transition(.opacity)
                    }

                    Button { runImport(rows) } label: {
                        Text(T("ייבוא \(rows.count) הוצאות", "Import \(rows.count) expenses")).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent).controlSize(.large)
                    .disabled(rows.isEmpty)
                    .accessibilityIdentifier("importRun")
                }
                .padding(16)
                .animation(.snappy, value: rows.count)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .navigationTitle(T("ייבוא הוצאות", "Import expenses"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("ביטול", "Cancel")) { dismiss() } } }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText]) { result in
                guard case .success(let url) = result else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if InputGuard.fileSize(url) > InputGuard.maxImportBytes {
                    fileError = T("הקובץ גדול מדי (עד 2MB). פצלו אותו לכמה קבצים.", "That file is too large (2 MB max). Split it into smaller files.")
                } else if let data = try? Data(contentsOf: url), let s = String(data: data, encoding: .utf8) ?? String(data: data, encoding: Self.hebrewWindows) {
                    text = s; fileError = nil
                } else {
                    fileError = T("לא הצלחנו לקרוא את הקובץ. נסו לשמור אותו כ־CSV בקידוד UTF-8.", "We couldn't read that file. Try saving it as CSV with UTF-8 encoding.")
                }
            }
        }
    }

    private func runImport(_ rows: [CSVImport.Row]) {
        for r in rows {
            ctx.insert(Expense(amount: r.amount, title: r.title, categoryID: QuickParser.categorize(r.title, learned: settings.learned), date: r.date, holdRaw: r.kind))
        }
        try? ctx.save()
        router.flash(T("יובאו \(rows.count) הוצאות", "Imported \(rows.count) expenses"))
        dismiss()
    }
}
