import XCTest
@testable import Tipa

final class ImportTests: XCTestCase {
    private func key(_ d: Date) -> String { d.dayKey }

    func testPlainCommaRowsWithoutHeader() {
        let r = CSVImport.parse("2026-12-09, פלאפל, 32\n2026-12-08, סופר, 148.90\n")
        XCTAssertEqual(r.rows.count, 2)
        XCTAssertEqual(r.skipped, 0)
        XCTAssertEqual(key(r.rows[0].date), "2026-12-09")
        XCTAssertEqual(r.rows[0].title, "פלאפל")
        XCTAssertEqual(r.rows[0].amount, 32)
        XCTAssertEqual(r.rows[1].amount, 148.9, accuracy: 0.001)
    }

    func testHeaderQuotedFieldsAndIsraeliDates() {
        let text = "תאריך,בית עסק,סכום חיוב,הערות\n09/12/2026,\"קפה, מאפה\",\"1,234.50\",x\n8.12.26,רכבת ישראל,₪27,\nסה\"כ,,1261.50,\n"
        let r = CSVImport.parse(text)
        XCTAssertEqual(r.rows.count, 2)
        XCTAssertEqual(r.rows[0].title, "קפה, מאפה")
        XCTAssertEqual(r.rows[0].amount, 1234.5, accuracy: 0.001)
        XCTAssertEqual(key(r.rows[0].date), "2026-12-09")
        XCTAssertEqual(key(r.rows[1].date), "2026-12-08")
        XCTAssertEqual(r.rows[1].amount, 27)
        XCTAssertEqual(r.skipped, 1, "the totals row has no date")
    }

    func testTabSeparatedSpreadsheetPasteAndNegativeAmounts() {
        let r = CSVImport.parse("Date\tDescription\tAmount\n2026-12-01\tWolt\t-89.00\n2026-12-02\tSpotify\t(23.90)\n")
        XCTAssertEqual(r.rows.map(\.title), ["Wolt", "Spotify"])
        XCTAssertEqual(r.rows.map(\.amount), [89, 23.9])
    }

    func testOwnExportRoundTrips() {
        let d = Calendar.app.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12))!
        let csv = DataPort.csv([(d, 46, "ארוחת צהריים", "אוכל בחוץ", "counted", ""), (d, 14.5, "קפה, גדול", "אוכל בחוץ", "counted", "note")])
        let r = CSVImport.parse(csv)
        XCTAssertEqual(r.rows.count, 2)
        XCTAssertEqual(Set(r.rows.map(\.title)), ["ארוחת צהריים", "קפה, גדול"])
        XCTAssertEqual(r.rows.map(\.amount).reduce(0, +), 60.5, accuracy: 0.001)
        XCTAssertEqual(r.rows.map(\.kind), [0, 0])
    }

    func testOwnExportKeepsMoneyInAndHolds() {
        let d = Calendar.app.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12))!
        let csv = DataPort.csv([(d, 200, "refund", "other", "money-in", ""), (d, 50, "deposit", "other", "hold-pending", ""), (d, 14, "coffee", "food", "counted", "")])
        let r = CSVImport.parse(csv)
        XCTAssertEqual(r.rows.count, 3)
        XCTAssertEqual(r.rows.first { $0.title == "refund" }?.kind, 3)
        XCTAssertEqual(r.rows.first { $0.title == "deposit" }?.kind, 1)
        XCTAssertEqual(r.rows.first { $0.title == "coffee" }?.kind, 0)
    }

    func testGarbageAndDecimalComma() {
        XCTAssertEqual(CSVImport.parse("hello world\nno numbers here").rows.count, 0)
        XCTAssertEqual(CSVImport.parse("").rows.count, 0)
        XCTAssertEqual(CSVImport.amount(from: "12,50"), 12.5)
        XCTAssertEqual(CSVImport.amount(from: "1,250"), 1250)
        XCTAssertNil(CSVImport.amount(from: "abc"))
        XCTAssertNil(CSVImport.date(from: "148.90"))
    }
}
