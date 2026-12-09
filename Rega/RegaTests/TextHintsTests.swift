import XCTest
@testable import Rega

final class TextHintsTests: XCTestCase {

    private let now = TestClock.now
    private let sentence = "החלטתי לפתוח את הריל בהכנת קפה; הצעד הבא הוא לצלם שלוש פתיחות"

    private func parse(_ text: String) -> TextHints {
        TextHintParser.parse(text, now: now)
    }

    // MARK: Hebrew

    func testHebrewSentenceGivesExactDecisionAndStep() {
        let hints = parse(sentence)

        XCTAssertEqual(hints.decision, "לפתוח את הריל בהכנת קפה")
        XCTAssertEqual(hints.nextStep, "לצלם שלוש פתיחות")
    }

    func testHebrewSentenceHasNoLinkAndNoDate() {
        let hints = parse(sentence)

        XCTAssertNil(hints.firstURL)
        XCTAssertEqual(hints.dates, [])
    }

    func testHintsAreSubstringsOfTheOriginalText() throws {
        let hints = parse(sentence)

        XCTAssertTrue(sentence.contains(try XCTUnwrap(hints.decision)))
        XCTAssertTrue(sentence.contains(try XCTUnwrap(hints.nextStep)))
    }

    func testHebrewNextStepWithColon() {
        XCTAssertEqual(parse("הצעד הבא: לצלם שלוש פתיחות").nextStep, "לצלם שלוש פתיחות")
    }

    func testHebrewNextStepWithoutCopula() {
        XCTAssertEqual(parse("הצעד הבא לצלם שלוש פתיחות").nextStep, "לצלם שלוש פתיחות")
    }

    func testHebrewClausesOnSeparateLines() {
        let hints = parse("רעיון לריל\nהחלטתי לפתוח בהכנת קפה\nהצעד הבא הוא לצלם שלוש פתיחות\n")

        XCTAssertEqual(hints.decision, "לפתוח בהכנת קפה")
        XCTAssertEqual(hints.nextStep, "לצלם שלוש פתיחות")
    }

    func testHebrewClausesSplitByPeriodAndTrailingPunctuationRemoved() {
        let hints = parse("החלטתי לפתוח בהכנת קפה. הצעד הבא הוא לצלם שלוש פתיחות.")

        XCTAssertEqual(hints.decision, "לפתוח בהכנת קפה")
        XCTAssertEqual(hints.nextStep, "לצלם שלוש פתיחות")
    }

    func testHebrewBothTriggersInOneClause() {
        let hints = parse("החלטתי לפתוח בהכנת קפה, והצעד הבא הוא לצלם שלוש פתיחות")

        XCTAssertEqual(hints.decision, "לפתוח בהכנת קפה")
        XCTAssertEqual(hints.nextStep, "לצלם שלוש פתיחות")
    }

    func testTriggerInTheMiddleOfAClause() {
        let hints = parse("אחרי הפגישה החלטתי לדחות את הצילום")

        XCTAssertEqual(hints.decision, "לדחות את הצילום")
        XCTAssertNil(hints.nextStep)
    }

    func testOnlyDecision() {
        let hints = parse("החלטתי לפתוח את הריל בהכנת קפה")

        XCTAssertEqual(hints.decision, "לפתוח את הריל בהכנת קפה")
        XCTAssertNil(hints.nextStep)
    }

    func testOnlyNextStep() {
        let hints = parse("הצעד הבא הוא לצלם שלוש פתיחות")

        XCTAssertNil(hints.decision)
        XCTAssertEqual(hints.nextStep, "לצלם שלוש פתיחות")
    }

    func testFirstOccurrenceWins() {
        let hints = parse("הצעד הבא הוא לצלם\nהצעד הבא הוא לערוך\nהחלטתי על קפה\nהחלטתי על תה")

        XCTAssertEqual(hints.nextStep, "לצלם")
        XCTAssertEqual(hints.decision, "על קפה")
    }

    func testStepWithNumberIsNotSplitAtTheDecimalPoint() {
        XCTAssertEqual(parse("הצעד הבא הוא לקצר ל-2.5 דקות").nextStep, "לקצר ל-2.5 דקות")
    }

    func testInnerPunctuationIsKept() {
        XCTAssertEqual(parse("הצעד הבא הוא לשאול את דנה: מתי מצלמים?").nextStep, "לשאול את דנה: מתי מצלמים?")
    }

    // MARK: English

    func testEnglishSentence() {
        let hints = parse("I decided to open the reel with making coffee; the next step is to film three openings")

        XCTAssertEqual(hints.decision, "open the reel with making coffee")
        XCTAssertEqual(hints.nextStep, "film three openings")
    }

    func testEnglishNextStepWithColon() {
        XCTAssertEqual(parse("Next step: film three openings.").nextStep, "film three openings")
    }

    func testEnglishIsCaseInsensitive() {
        let hints = parse("NEXT STEP IS call the studio\ni DECIDED to wait")

        XCTAssertEqual(hints.nextStep, "call the studio")
        XCTAssertEqual(hints.decision, "wait")
    }

    func testEnglishContractionAndPlural() {
        XCTAssertEqual(parse("I've decided that the intro stays short").decision, "the intro stays short")
        XCTAssertEqual(parse("We decided to ship on Monday").decision, "ship on Monday")
    }

    func testEnglishNegatedDecisionKeepsItsWords() {
        XCTAssertEqual(parse("I decided not to use music").decision, "not to use music")
    }

    func testEnglishBothTriggersInOneClause() {
        let hints = parse("I decided to open with coffee, and the next step is to film three openings")

        XCTAssertEqual(hints.decision, "open with coffee")
        XCTAssertEqual(hints.nextStep, "film three openings")
    }

    func testMixedHebrewAndEnglish() {
        let hints = parse("החלטתי להשתמש ב-CapCut לעריכה\nNext step: export a 9:16 draft")

        XCTAssertEqual(hints.decision, "להשתמש ב-CapCut לעריכה")
        XCTAssertEqual(hints.nextStep, "export a 9:16 draft")
    }

    // MARK: No false positives

    func testPlainTextGivesNothing() {
        XCTAssertEqual(parse("לקנות פילטרים לקפה ולהחזיר את החבילה"), .none)
        XCTAssertEqual(parse("Buy coffee filters and return the parcel"), .none)
    }

    func testEmptyTextGivesNothing() {
        XCTAssertEqual(parse(""), .none)
        XCTAssertEqual(parse("  \n\t"), .none)
    }

    func testUndecidedIsNotADecision() {
        XCTAssertNil(parse("לא החלטתי עדיין איך לפתוח את הריל").decision)
        XCTAssertNil(parse("טרם החלטתי").decision)
        XCTAssertNil(parse("I haven't decided how to open the reel").decision)
        XCTAssertNil(parse("Still undecided about the intro").decision)
    }

    func testSimilarWordsDoNotTrigger() {
        XCTAssertNil(parse("ההחלטה על הפתיחה עוד פתוחה").decision)
        XCTAssertNil(parse("הצעדים הבאים עוד לא ברורים").nextStep)
        XCTAssertNil(parse("The next steps are unclear").nextStep)
        XCTAssertNil(parse("She decided to leave").decision)
    }

    func testTriggerWithNothingAfterItGivesNil() {
        XCTAssertNil(parse("החלטתי.").decision)
        XCTAssertNil(parse("הצעד הבא:").nextStep)
        XCTAssertNil(parse("Next step:\n").nextStep)
    }

    func testNoDateIsInventedFromPlainText() {
        XCTAssertEqual(parse("לצלם שלוש פתיחות ולערוך אחת").dates, [])
    }

    // MARK: Links

    func testMixedTextWithURL() throws {
        let text = "החלטתי לקרוא את המדריך https://example.com/guide.html?x=1\nהצעד הבא הוא לסכם שלוש נקודות"
        let hints = parse(text)

        XCTAssertEqual(hints.firstURL, URL(string: "https://example.com/guide.html?x=1"))
        XCTAssertEqual(hints.decision, "לקרוא את המדריך https://example.com/guide.html?x=1")
        XCTAssertEqual(hints.nextStep, "לסכם שלוש נקודות")
    }

    func testURLInsideStepIsNotSplitAtItsDots() {
        let hints = parse("Next step: read https://example.com/a.b/c today")

        XCTAssertEqual(hints.nextStep, "read https://example.com/a.b/c today")
        XCTAssertEqual(hints.firstURL, URL(string: "https://example.com/a.b/c"))
    }

    func testFirstOfSeveralLinks() {
        let hints = parse("ראשון http://example.org/one ושני https://example.com/two")
        XCTAssertEqual(hints.firstURL, URL(string: "http://example.org/one"))
    }

    func testURLAloneGivesOnlyTheLink() {
        let hints = parse("https://example.com/article")

        XCTAssertEqual(hints.firstURL, URL(string: "https://example.com/article"))
        XCTAssertNil(hints.decision)
        XCTAssertNil(hints.nextStep)
    }

    func testMailAddressIsNotALink() {
        XCTAssertNil(parse("לכתוב ל-someone@example.com על ההזמנה").firstURL)
    }

    func testOtherSchemesAreNotLinks() {
        XCTAssertNil(parse("הקובץ נמצא ב-ftp://example.com/file.zip").firstURL)
    }

    func testWwwLinkIsAccepted() {
        let url = parse("לקרוא את www.example.com/guide בערב").firstURL

        XCTAssertEqual(url?.host(), "www.example.com")
        XCTAssertTrue(url?.scheme == "http" || url?.scheme == "https")
    }

    // MARK: Dates

    func testExplicitFutureDateIsFound() throws {
        let hints = parse("Call the bank on March 14, 2031 at 10:00")

        let date = try XCTUnwrap(hints.dates.first)
        // The detector reads the text in the device's time zone.
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        XCTAssertEqual(parts.year, 2031)
        XCTAssertEqual(parts.month, 3)
        XCTAssertEqual(parts.day, 14)
        XCTAssertTrue(hints.dates.allSatisfy { $0 > now })
    }

    func testDateThatAlreadyPassedIsDropped() {
        let later = Date(timeIntervalSince1970: 1_970_000_000) // June 2032
        let hints = TextHintParser.parse("Call the bank on March 14, 2031 at 10:00", now: later)

        XCTAssertEqual(hints.dates, [])
    }

    func testOldDateIsDropped() {
        XCTAssertEqual(parse("The invoice from January 5, 2020 is attached").dates, [])
    }

    func testDatesAreSortedAndOnlyFutureOnesKept() {
        let hints = parse("Second call on May 2, 2031. First call on March 14, 2031. Old one on January 5, 2020.")

        XCTAssertEqual(hints.dates.count, 2)
        XCTAssertEqual(hints.dates, hints.dates.sorted())
        XCTAssertTrue(hints.dates.allSatisfy { $0 > now })
    }

    func testDateDoesNotBecomeAStepOrDecision() {
        let hints = parse("Dentist on March 14, 2031 at 10:00")

        XCTAssertNil(hints.nextStep)
        XCTAssertNil(hints.decision)
    }

    // MARK: Default title

    func testDefaultTitleIsFirstNonEmptyLine() {
        XCTAssertEqual(TextHintParser.defaultTitle(for: "\n\n  רעיון לריל  \nשורה שנייה"), "רעיון לריל")
    }

    func testDefaultTitleKeepsShortTextAsIs() {
        XCTAssertEqual(TextHintParser.defaultTitle(for: "Buy filters ל-V60"), "Buy filters ל-V60")
    }

    func testDefaultTitleOfEmptyTextIsEmpty() {
        XCTAssertEqual(TextHintParser.defaultTitle(for: ""), "")
        XCTAssertEqual(TextHintParser.defaultTitle(for: " \n \n"), "")
    }

    func testDefaultTitleOfExactlySixtyCharactersIsUnchanged() {
        let line = String(repeating: "ab ", count: 20).trimmingCharacters(in: .whitespaces) + "c"
        XCTAssertEqual(line.count, 60)
        XCTAssertEqual(TextHintParser.defaultTitle(for: line), line)
    }

    func testDefaultTitleCutsLongLineAtWordBoundary() {
        // The 61st character is a space, so the first 60 characters end exactly on a word.
        let line = "לבדוק עם הספק אם אפשר להקדים את המשלוח של הפילטרים לשבוע הבא ולעדכן את כולם"

        XCTAssertEqual(TextHintParser.defaultTitle(for: line),
                       "לבדוק עם הספק אם אפשר להקדים את המשלוח של הפילטרים לשבוע הבא…")
    }

    func testDefaultTitleNeverCutsInsideAWord() {
        let line = "Remember to compare the three opening shots and choose which one works best for the reel"
        let title = TextHintParser.defaultTitle(for: line)

        XCTAssertTrue(title.hasSuffix("…"))
        XCTAssertLessThanOrEqual(title.count, 61)
        let kept = String(title.dropLast())
        XCTAssertTrue(line.hasPrefix(kept))
        XCTAssertGreaterThan(kept.count, 30)
        let next = line[line.index(line.startIndex, offsetBy: kept.count)]
        XCTAssertTrue(next.isWhitespace, "the cut is at a word boundary")
        XCTAssertFalse(kept.hasSuffix(" "))
    }

    func testDefaultTitleOfLongSingleWordIsHardCut() {
        let line = String(repeating: "א", count: 150)
        let title = TextHintParser.defaultTitle(for: line)

        XCTAssertEqual(title, String(repeating: "א", count: 60) + "…")
    }

    func testDefaultTitleUsesOnlyTheFirstLineEvenWhenLong() {
        let first = String(repeating: "מילה ", count: 30)
        let title = TextHintParser.defaultTitle(for: first + "\nשורה שנייה")

        XCTAssertFalse(title.contains("שנייה"))
        XCTAssertLessThanOrEqual(title.count, 61)
    }
}
