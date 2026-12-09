import XCTest
import SwiftData
@testable import Rega

final class ItemStoreTests: StoreTestCase {

    private let sentence = "החלטתי לפתוח את הריל בהכנת קפה; הצעד הבא הוא לצלם שלוש פתיחות"
    private let decision = "לפתוח את הריל בהכנת קפה"
    private let step = "לצלם שלוש פתיחות"

    @MainActor
    private func makeItem(_ store: ItemStore, title: String = "פריט", nextStep: String = "", minutes: Int? = nil,
                          isReference: Bool = false) throws -> Item {
        try store.create(title: title, sources: [.text("טקסט מקור")], nextStep: nextStep, minutes: minutes,
                         isReference: isReference)
    }

    // MARK: Create

    @MainActor
    func testCreateKeepsTextStepAndDecisionExactlyAsGiven() throws {
        let (store, _) = try makeTestStore()
        let item = try store.create(title: "ריל קפה", sources: [.text(sentence)], nextStep: step, decision: decision)

        XCTAssertEqual(item.title, "ריל קפה")
        XCTAssertEqual(item.sources.count, 1)
        XCTAssertEqual(item.sortedSources.first?.kind, .text)
        XCTAssertEqual(item.sortedSources.first?.text, sentence)
        XCTAssertEqual(item.nextStep, step)
        XCTAssertEqual(item.latestMarker?.text, decision)
        XCTAssertEqual(item.latestMarker?.kind, .decision)
    }

    @MainActor
    func testCreateInventsNothing() throws {
        let (store, reminders) = try makeTestStore()
        let item = try store.create(title: "ריל קפה", sources: [.text(sentence)], nextStep: step, decision: decision)

        XCTAssertEqual(item.notes.count, 1)
        XCTAssertNil(item.nextStepMinutes)
        XCTAssertNil(item.dueDate)
        XCTAssertNil(item.reminderAt)
        XCTAssertNil(item.pinnedDay)
        XCTAssertNil(item.waitingUntil)
        XCTAssertNil(item.completedAt)
        XCTAssertNil(item.captureID)
        XCTAssertEqual(item.status, .active)
        XCTAssertFalse(item.isReference)
        XCTAssertFalse(item.isArchived)
        XCTAssertFalse(item.isDemo)
        XCTAssertTrue(reminders.scheduled.isEmpty)
        XCTAssertNil(item.sortedSources.first?.urlString)
        XCTAssertNil(item.sortedSources.first?.ocrText)
        XCTAssertNil(item.sortedSources.first?.transcript)
    }

    @MainActor
    func testCreateFromParsedHintsOfTheHebrewSentence() throws {
        let (store, _) = try makeTestStore()
        let hints = TextHintParser.parse(sentence, now: TestClock.now)
        let item = try store.create(title: TextHintParser.defaultTitle(for: sentence), sources: [.text(sentence)],
                                    nextStep: hints.nextStep ?? "", decision: hints.decision ?? "")

        XCTAssertEqual(item.latestMarker?.text, "לפתוח את הריל בהכנת קפה")
        XCTAssertEqual(item.nextStep, "לצלם שלוש פתיחות")
        XCTAssertEqual(item.sortedSources.first?.text, sentence)
    }

    @MainActor
    func testCreateWithoutStepOrDecision() throws {
        let (store, _) = try makeTestStore()
        let item = try store.create(title: "רק טקסט", sources: [.text("משהו")])

        XCTAssertFalse(item.hasNextStep)
        XCTAssertEqual(item.nextStep, "")
        XCTAssertTrue(item.notes.isEmpty)
        XCTAssertNil(item.latestMarker)
    }

    @MainActor
    func testCreateTrimsTitleAndStep() throws {
        let (store, _) = try makeTestStore()
        let item = try store.create(title: "  כותרת \n", sources: [], nextStep: "  צעד  ", minutes: 5)

        XCTAssertEqual(item.title, "כותרת")
        XCTAssertEqual(item.nextStep, "צעד")
        XCTAssertEqual(item.nextStepMinutes, 5)
    }

    @MainActor
    func testCreateDropsMinutesWhenThereIsNoStep() throws {
        let (store, _) = try makeTestStore()
        let item = try store.create(title: "בלי צעד", sources: [], nextStep: "   ", minutes: 10)

        XCTAssertFalse(item.hasNextStep)
        XCTAssertNil(item.nextStepMinutes)
    }

    @MainActor
    func testCreateReferenceIgnoresNextStep() throws {
        let (store, _) = try makeTestStore()
        let item = try store.create(title: "לעיון", sources: [.text("x")], nextStep: "צעד", minutes: 5, isReference: true)

        XCTAssertTrue(item.isReference)
        XCTAssertFalse(item.hasNextStep)
        XCTAssertNil(item.nextStepMinutes)
    }

    @MainActor
    func testCreateUsesGivenCreationDateAndCaptureID() throws {
        let (store, _) = try makeTestStore()
        let created = TestClock.now.addingTimeInterval(-3600)
        let item = try store.create(title: "שותף", sources: [.text("x")], captureID: "cap-1", createdAt: created)

        XCTAssertEqual(item.createdAt, created)
        XCTAssertEqual(item.captureID, "cap-1")
        XCTAssertEqual(store.item(captureID: "cap-1")?.id, item.id)
        XCTAssertNil(store.item(captureID: "cap-missing"))
    }

    @MainActor
    func testCreateStampsWithStoreClock() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store)

        XCTAssertEqual(item.createdAt, TestClock.now)
        XCTAssertEqual(item.updatedAt, TestClock.now)
    }

    @MainActor
    func testLinkSourceKeepsURLAndCaption() throws {
        let (store, _) = try makeTestStore()
        let url = try XCTUnwrap(URL(string: "https://example.com/a?b=1"))
        let item = try store.create(title: "קישור", sources: [.link(url, caption: "לקרוא")])
        let entry = try XCTUnwrap(item.sortedSources.first)

        XCTAssertEqual(entry.kind, .link)
        XCTAssertEqual(entry.url, url)
        XCTAssertEqual(entry.text, "לקרוא")
        XCTAssertNil(entry.fileName)
    }

    @MainActor
    func testLookupByID() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store)

        XCTAssertEqual(store.item(id: item.id)?.title, item.title)
        XCTAssertNil(store.item(id: UUID()))
    }

    // MARK: Persistence

    @MainActor
    private func openDiskStore(at url: URL) throws -> (ItemStore, ModelContainer) {
        let config = ModelConfiguration(url: url)
        let container = try ModelContainer(for: Item.self, SourceEntry.self, ProgressNote.self, configurations: config)
        let store = ItemStore(context: container.mainContext, reminders: FakeReminders())
        store.now = { TestClock.now }
        return (store, container)
    }

    @MainActor
    private func writeItemToDisk(at url: URL, link: URL) throws -> UUID {
        let (store, container) = try openDiskStore(at: url)
        let item = try store.create(title: "ריל קפה", sources: [.text(sentence), .link(link, caption: "השראה")],
                                    nextStep: step, minutes: 10, decision: decision)
        try store.addNote(.stoppedAt, text: "עצרתי אחרי הפתיחה השנייה", to: item)
        let id = item.id
        // Keep the container alive until here; it is released when this function returns.
        withExtendedLifetime(container) {}
        return id
    }

    @MainActor
    func testItemSurvivesReopeningTheStoreFromDisk() throws {
        MediaStore.directory = makeTempDirectory("Media")
        let storeURL = makeTempDirectory("Disk").appendingPathComponent("Rega.store")
        let link = try XCTUnwrap(URL(string: "https://example.com/reel"))

        let id = try writeItemToDisk(at: storeURL, link: link)

        let (reopened, container) = try openDiskStore(at: storeURL)
        self.container = container
        let item = try XCTUnwrap(reopened.item(id: id))

        XCTAssertEqual(item.title, "ריל קפה")
        XCTAssertEqual(item.nextStep, step)
        XCTAssertEqual(item.nextStepMinutes, 10)
        XCTAssertEqual(item.status, .active)

        XCTAssertEqual(item.sources.count, 2)
        let text = try XCTUnwrap(item.sources.first { $0.kind == .text })
        XCTAssertEqual(text.text, sentence)
        let linkEntry = try XCTUnwrap(item.sources.first { $0.kind == .link })
        XCTAssertEqual(linkEntry.url, link)
        XCTAssertEqual(linkEntry.text, "השראה")

        XCTAssertEqual(item.notes.count, 2)
        XCTAssertEqual(item.notes.first { $0.kind == .decision }?.text, decision)
        XCTAssertEqual(item.notes.first { $0.kind == .stoppedAt }?.text, "עצרתי אחרי הפתיחה השנייה")
    }

    @MainActor
    func testEditsSurviveReopeningTheStoreFromDisk() throws {
        MediaStore.directory = makeTempDirectory("Media")
        let storeURL = makeTempDirectory("Disk").appendingPathComponent("Rega.store")
        let link = try XCTUnwrap(URL(string: "https://example.com/reel"))
        let id = try writeItemToDisk(at: storeURL, link: link)

        try editOnDisk(at: storeURL, id: id)

        let (reopened, container) = try openDiskStore(at: storeURL)
        self.container = container
        let item = try XCTUnwrap(reopened.item(id: id))
        XCTAssertEqual(item.title, "ריל קפה של בוקר")
        XCTAssertEqual(item.nextStep, "לערוך את הפתיחה")
        XCTAssertEqual(item.nextStepMinutes, 25)
        XCTAssertEqual(item.notes.filter { $0.kind == .stepDone }.map(\.text), [step])
    }

    @MainActor
    private func editOnDisk(at url: URL, id: UUID) throws {
        let (store, container) = try openDiskStore(at: url)
        let item = try XCTUnwrap(store.item(id: id))
        try store.rename(item, to: "ריל קפה של בוקר")
        try store.completeStep(item)
        try store.setNextStep(item, text: "לערוך את הפתיחה", minutes: 25)
        withExtendedLifetime(container) {}
    }

    // MARK: Media

    @MainActor
    func testImageSourceWritesFileAndDeleteRemovesIt() throws {
        let (store, _) = try makeTestStore()
        let data = Data([0x89, 0x50, 0x4E, 0x47, 0x01, 0x02])
        let item = try store.create(title: "תמונה", sources: [.image(data, fileExtension: "png", caption: "צילום מסך")])
        let entry = try XCTUnwrap(item.sortedSources.first)
        let fileURL = try XCTUnwrap(entry.fileURL)

        XCTAssertEqual(entry.kind, .image)
        XCTAssertEqual(entry.text, "צילום מסך")
        XCTAssertEqual(fileURL.pathExtension, "png")
        XCTAssertEqual(try Data(contentsOf: fileURL), data)
        XCTAssertEqual(fileURL.deletingLastPathComponent().standardizedFileURL.path,
                       MediaStore.directory.standardizedFileURL.path)

        let id = item.id
        try store.delete(item)

        XCTAssertFalse(FileManager.default.fileExists(atPath: fileURL.path))
        XCTAssertNil(store.item(id: id))
    }

    @MainActor
    func testAudioSourceIsMovedIntoMediaFolder() throws {
        let (store, _) = try makeTestStore()
        let recording = makeTempDirectory("Rec").appendingPathComponent("take.m4a")
        try Data([1, 2, 3, 4]).write(to: recording)

        let item = try store.create(title: "הקלטה", sources: [.audio(fileURL: recording, duration: 12.5, caption: "")])
        let entry = try XCTUnwrap(item.sortedSources.first)
        let fileURL = try XCTUnwrap(entry.fileURL)

        XCTAssertEqual(entry.kind, .audio)
        XCTAssertEqual(entry.durationSeconds, 12.5)
        XCTAssertEqual(try Data(contentsOf: fileURL), Data([1, 2, 3, 4]))
        XCTAssertFalse(FileManager.default.fileExists(atPath: recording.path))
    }

    @MainActor
    func testAddSourceAndDeleteSourceHandleTheFile() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store)
        let entry = try store.addSource(.image(Data([9, 9]), fileExtension: "jpg", caption: ""), to: item)
        let fileURL = try XCTUnwrap(entry.fileURL)

        XCTAssertEqual(item.sources.count, 2)
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))

        try store.deleteSource(entry)

        XCTAssertFalse(FileManager.default.fileExists(atPath: fileURL.path))
        XCTAssertEqual(item.sources.count, 1)
        XCTAssertEqual(item.sources.first?.kind, .text)
    }

    @MainActor
    func testFailedCreateLeavesNoItemAndNoFile() throws {
        let (store, _) = try makeTestStore()
        let missing = makeTempDirectory("Rec").appendingPathComponent("missing.m4a")

        XCTAssertThrowsError(try store.create(title: "לא נשמר", sources: [
            .image(Data([1]), fileExtension: "png", caption: ""),
            .audio(fileURL: missing, duration: 1, caption: ""),
        ]))

        XCTAssertTrue(TestFiles.fileNames(in: MediaStore.directory).isEmpty)
        XCTAssertFalse(try allItems(store).contains { $0.title == "לא נשמר" })
    }

    @MainActor
    func testFailedCreateGivesTheRecordingBack() throws {
        let (store, _) = try makeTestStore()
        let folder = makeTempDirectory("Rec")
        let recording = folder.appendingPathComponent("take.m4a")
        try Data([1, 2, 3, 4]).write(to: recording)
        let missing = folder.appendingPathComponent("missing.m4a")

        // The first recording is moved into the media folder, then the second source fails.
        XCTAssertThrowsError(try store.create(title: "לא נשמר", sources: [
            .audio(fileURL: recording, duration: 3, caption: ""),
            .audio(fileURL: missing, duration: 1, caption: ""),
        ]))

        XCTAssertEqual(try Data(contentsOf: recording), Data([1, 2, 3, 4]), "the user's only copy is back in place")
        XCTAssertTrue(TestFiles.fileNames(in: MediaStore.directory).isEmpty)
        XCTAssertFalse(try allItems(store).contains { $0.title == "לא נשמר" })
    }

    // MARK: Undo after the item is gone

    @MainActor
    func testUndoFinishAfterDeleteDoesNothing() async throws {
        let (store, reminders) = try makeTestStore()
        let item = try makeItem(store, nextStep: step)
        let id = item.id
        _ = await store.setReminder(item, at: TestClock.now.addingTimeInterval(2 * 3600))
        let undo = try store.finish(item)
        try store.delete(item)
        let callsBefore = reminders.scheduleCalls

        undo.undo()
        await waitUntil(timeout: 0.2) { reminders.scheduleCalls != callsBefore }

        XCTAssertNil(store.item(id: id))
        XCTAssertEqual(reminders.scheduleCalls, callsBefore, "nothing is rescheduled for a deleted item")
        XCTAssertTrue(reminders.scheduled.isEmpty)
    }

    @MainActor
    func testUndoArchiveAfterDeleteDoesNothing() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store)
        let id = item.id
        let undo = try store.archive(item)
        try store.delete(item)

        undo.undo()

        XCTAssertNil(store.item(id: id))
        XCTAssertTrue(try allItems(store).isEmpty)
    }

    @MainActor
    func testUndoCompleteStepAfterDeleteDoesNothing() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store, nextStep: step, minutes: 10)
        let id = item.id
        let undo = try XCTUnwrap(try store.completeStep(item))
        try store.delete(item)

        undo.undo()

        XCTAssertNil(store.item(id: id))
        XCTAssertTrue(try allItems(store).isEmpty)
    }

    @MainActor
    func testUndoCompleteStepDoesNotOverwriteANewerStep() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store, nextStep: step, minutes: 10)
        let undo = try XCTUnwrap(try store.completeStep(item))
        try store.setNextStep(item, text: "צעד חדש", minutes: 5)

        undo.undo()

        XCTAssertEqual(item.nextStep, "צעד חדש")
        XCTAssertEqual(item.nextStepMinutes, 5)
        XCTAssertEqual(item.notes.filter { $0.kind == .stepDone }.count, 1, "the completed step stays in the history")
    }

    // MARK: Reminders that already fired

    @MainActor
    func testSweepClearsOnlyRemindersThatPassed() async throws {
        let (store, reminders) = try makeTestStore()
        let past = try makeItem(store, title: "עבר")
        let future = try makeItem(store, title: "עתידי")
        let none = try makeItem(store, title: "בלי")
        _ = await store.setReminder(past, at: TestClock.now.addingTimeInterval(600))
        _ = await store.setReminder(future, at: TestClock.now.addingTimeInterval(3 * 3600))
        let updatedBefore = past.updatedAt

        // One hour later the first reminder has fired.
        store.now = { TestClock.now.addingTimeInterval(3600) }
        let cleared = store.sweepFiredReminders()

        XCTAssertEqual(cleared, 1)
        XCTAssertNil(past.reminderAt)
        XCTAssertEqual(past.updatedAt, updatedBefore, "sweeping is not an edit")
        XCTAssertEqual(future.reminderAt, TestClock.now.addingTimeInterval(3 * 3600))
        XCTAssertNil(none.reminderAt)
        XCTAssertNotNil(reminders.scheduled[future.reminderIdentifier], "a pending reminder is left alone")
        XCTAssertEqual(store.sweepFiredReminders(), 0)
    }

    @MainActor
    func testSweepWithNoRemindersDoesNothing() throws {
        let (store, _) = try makeTestStore()
        _ = try makeItem(store)

        XCTAssertEqual(store.sweepFiredReminders(), 0)
    }

    // MARK: Recognised text that can be trusted

    func testRecognisedTextIsKeptWhenHebrewIsSupported() {
        let lines: [(text: String, confidence: Float)] = [(text: "שלום", confidence: 0.3), (text: "עולם", confidence: 0.9)]

        XCTAssertEqual(TextRecognizer.trustedText(from: lines, hebrewSupported: true), "שלום\nעולם")
    }

    func testLowConfidenceImageGivesNoTextWithoutHebrewSupport() {
        let lines: [(text: String, confidence: Float)] = [(text: "DI7W", confidence: 0.2), (text: "D71y", confidence: 0.3)]

        XCTAssertNil(TextRecognizer.trustedText(from: lines, hebrewSupported: false))
    }

    func testOnlyConfidentLinesAreKeptWithoutHebrewSupport() {
        let lines: [(text: String, confidence: Float)] = [
            (text: "Invoice 2031", confidence: 0.95), (text: "n1nn", confidence: 0.3), (text: "Total 40", confidence: 0.9),
        ]

        XCTAssertEqual(TextRecognizer.trustedText(from: lines, hebrewSupported: false), "Invoice 2031\nTotal 40")
        XCTAssertNil(TextRecognizer.trustedText(from: [], hebrewSupported: false))
    }

    func testHebrewLanguageIdentifiers() {
        XCTAssertTrue(Transcriber.isHebrew("he"))
        XCTAssertTrue(Transcriber.isHebrew("he-IL"))
        XCTAssertTrue(Transcriber.isHebrew("iw_IL"))
        XCTAssertFalse(Transcriber.isHebrew("en-US"))
        XCTAssertFalse(Transcriber.isHebrew("hed"))
    }

    // MARK: Editing

    @MainActor
    func testRenameTrims() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store)
        try store.rename(item, to: "  שם חדש ")
        XCTAssertEqual(item.title, "שם חדש")
    }

    @MainActor
    func testEditingTouchesUpdatedAt() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store)
        let later = TestClock.now.addingTimeInterval(600)
        store.now = { later }

        try store.rename(item, to: "אחר")

        XCTAssertEqual(item.updatedAt, later)
        XCTAssertEqual(item.createdAt, TestClock.now)
    }

    @MainActor
    func testSetNextStepSetsTextAndMinutes() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store)
        try store.setNextStep(item, text: " לצלם ", minutes: 10)

        XCTAssertEqual(item.nextStep, "לצלם")
        XCTAssertEqual(item.nextStepMinutes, 10)
    }

    @MainActor
    func testSetNextStepClearsMinutesWhenEmptied() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store, nextStep: "לצלם", minutes: 10)

        try store.setNextStep(item, text: "  ", minutes: 10)

        XCTAssertFalse(item.hasNextStep)
        XCTAssertEqual(item.nextStep, "")
        XCTAssertNil(item.nextStepMinutes)
    }

    @MainActor
    func testSetNextStepOnReferenceMakesItActionable() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store, isReference: true)

        try store.setNextStep(item, text: "לקרוא", minutes: nil)

        XCTAssertFalse(item.isReference)
        XCTAssertEqual(item.nextStep, "לקרוא")
    }

    @MainActor
    func testSetReference() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store)

        try store.setReference(item, true)
        XCTAssertTrue(item.isReference)
        try store.setReference(item, false)
        XCTAssertFalse(item.isReference)
    }

    @MainActor
    func testReferenceItemIsNotANowCandidate() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store, nextStep: "לקרוא")
        try store.setReference(item, true)

        XCTAssertFalse(NowEngine.isEligible(item.nowCandidate, now: TestClock.now))
    }

    @MainActor
    func testAddNoteStoresTrimmedTextAndIgnoresEmpty() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store)

        let note = try store.addNote(.stoppedAt, text: " עצרתי כאן ", to: item)
        let nothing = try store.addNote(.note, text: "  \n", to: item)

        XCTAssertEqual(note?.text, "עצרתי כאן")
        XCTAssertEqual(note?.kind, .stoppedAt)
        XCTAssertNil(nothing)
        XCTAssertEqual(item.notes.count, 1)
    }

    @MainActor
    func testLatestMarkerIsTheNewestDecisionOrStopLine() throws {
        let (store, _) = try makeTestStore()
        let item = try store.create(title: "פריט", sources: [], nextStep: step, decision: decision)

        store.now = { TestClock.now.addingTimeInterval(60) }
        try store.addNote(.stoppedAt, text: "עצרתי באמצע", to: item)
        store.now = { TestClock.now.addingTimeInterval(120) }
        try store.addNote(.note, text: "הערה חופשית", to: item)
        try store.completeStep(item)

        XCTAssertEqual(item.latestMarker?.text, "עצרתי באמצע")
    }

    @MainActor
    func testDeleteNote() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store)
        let note = try XCTUnwrap(try store.addNote(.note, text: "הערה", to: item))

        try store.deleteNote(note)

        XCTAssertTrue(item.notes.isEmpty)
    }

    @MainActor
    func testDueDateIsStoredAndCleared() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store)
        let due = TestClock.now.addingTimeInterval(86_400)

        try store.setDueDate(item, due)
        XCTAssertEqual(item.dueDate, due)
        try store.setDueDate(item, nil)
        XCTAssertNil(item.dueDate)
    }

    @MainActor
    func testPinTodayAndUnpin() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store)

        try store.setPinnedToday(item, true)
        XCTAssertEqual(item.pinnedDay, TestClock.calendar.startOfDay(for: TestClock.now))
        XCTAssertTrue(store.isPinnedToday(item))

        try store.setPinnedToday(item, false)
        XCTAssertNil(item.pinnedDay)
        XCTAssertFalse(store.isPinnedToday(item))
    }

    @MainActor
    func testPinDoesNotCarryOverToTheNextDay() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store)
        try store.setPinnedToday(item, true)

        store.now = { TestClock.now.addingTimeInterval(86_400) }

        XCTAssertFalse(store.isPinnedToday(item))
    }

    // MARK: Completing a step

    @MainActor
    func testCompleteStepMovesItIntoHistory() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store, nextStep: step, minutes: 10)

        let action = try store.completeStep(item)

        XCTAssertNotNil(action)
        XCTAssertFalse(item.hasNextStep)
        XCTAssertNil(item.nextStepMinutes)
        let done = item.notes.filter { $0.kind == .stepDone }
        XCTAssertEqual(done.map(\.text), [step])
        XCTAssertEqual(item.status, .active, "completing a step does not finish the item")
        XCTAssertNil(item.completedAt)
    }

    @MainActor
    func testUndoCompleteStepRestoresStepAndMinutes() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store, nextStep: step, minutes: 10)
        let action = try XCTUnwrap(try store.completeStep(item))

        action.undo()

        XCTAssertEqual(item.nextStep, step)
        XCTAssertEqual(item.nextStepMinutes, 10)
        XCTAssertTrue(item.notes.filter { $0.kind == .stepDone }.isEmpty)
    }

    @MainActor
    func testCompleteStepWithoutStepDoesNothing() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store)

        let action = try store.completeStep(item)

        XCTAssertNil(action)
        XCTAssertTrue(item.notes.isEmpty)
    }

    @MainActor
    func testCompleteStepDoesNotReplaceTheMarker() throws {
        let (store, _) = try makeTestStore()
        let item = try store.create(title: "פריט", sources: [], nextStep: step, decision: decision)

        try store.completeStep(item)

        XCTAssertEqual(item.latestMarker?.text, decision)
    }

    // MARK: Finish / archive / waiting

    @MainActor
    func testFinishMarksDoneAndClearsPinAndWaiting() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store, nextStep: step)
        try store.setPinnedToday(item, true)

        try store.finish(item)

        XCTAssertEqual(item.status, .done)
        XCTAssertEqual(item.completedAt, TestClock.now)
        XCTAssertNil(item.pinnedDay)
        XCTAssertNil(item.waitingUntil)
        XCTAssertFalse(NowEngine.isEligible(item.nowCandidate, now: TestClock.now))
    }

    @MainActor
    func testUndoFinishRestoresPreviousState() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store, nextStep: step)
        try store.setPinnedToday(item, true)
        let pinned = item.pinnedDay
        let action = try store.finish(item)

        action.undo()

        XCTAssertEqual(item.status, .active)
        XCTAssertNil(item.completedAt)
        XCTAssertEqual(item.pinnedDay, pinned)
        XCTAssertEqual(item.nextStep, step)
    }

    @MainActor
    func testUndoFinishRestoresWaiting() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store, nextStep: step)
        let until = TestClock.now.addingTimeInterval(3 * 86_400)
        try store.setWaiting(item, until: until)
        let action = try store.finish(item)
        XCTAssertNil(item.waitingUntil)

        action.undo()

        XCTAssertEqual(item.status, .waiting)
        XCTAssertEqual(item.waitingUntil, until)
    }

    @MainActor
    func testReopenFinishedItem() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store, nextStep: step)
        try store.finish(item)

        try store.reopen(item)

        XCTAssertEqual(item.status, .active)
        XCTAssertNil(item.completedAt)
        XCTAssertFalse(item.isArchived)
        XCTAssertEqual(item.nextStep, step)
    }

    @MainActor
    func testReopenAlsoLeavesTheArchive() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store)
        try store.finish(item)
        try store.archive(item)

        try store.reopen(item)

        XCTAssertFalse(item.isArchived)
        XCTAssertEqual(item.status, .active)
    }

    @MainActor
    func testArchiveAndUndo() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store, nextStep: step)
        try store.setPinnedToday(item, true)
        let pinned = item.pinnedDay

        let action = try store.archive(item)
        XCTAssertTrue(item.isArchived)
        XCTAssertNil(item.pinnedDay)
        XCTAssertEqual(item.status, .active, "archiving does not change the status")
        XCTAssertFalse(NowEngine.isEligible(item.nowCandidate, now: TestClock.now))

        action.undo()
        XCTAssertFalse(item.isArchived)
        XCTAssertEqual(item.pinnedDay, pinned)
    }

    @MainActor
    func testUnarchive() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store)
        try store.archive(item)

        try store.unarchive(item)

        XCTAssertFalse(item.isArchived)
    }

    @MainActor
    func testSetWaitingWithDate() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store, nextStep: step)
        try store.setPinnedToday(item, true)
        let until = TestClock.now.addingTimeInterval(2 * 86_400)

        try store.setWaiting(item, until: until)

        XCTAssertEqual(item.status, .waiting)
        XCTAssertEqual(item.waitingUntil, until)
        XCTAssertNil(item.pinnedDay)
        XCTAssertFalse(NowEngine.isEligible(item.nowCandidate, now: TestClock.now))
        XCTAssertTrue(NowEngine.isEligible(item.nowCandidate, now: until))
    }

    @MainActor
    func testSetWaitingWithoutDate() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store, nextStep: step)

        try store.setWaiting(item, until: nil)

        XCTAssertEqual(item.status, .waiting)
        XCTAssertNil(item.waitingUntil)
    }

    @MainActor
    func testClearWaiting() throws {
        let (store, _) = try makeTestStore()
        let item = try makeItem(store, nextStep: step)
        try store.setWaiting(item, until: TestClock.now.addingTimeInterval(86_400))

        try store.clearWaiting(item)

        XCTAssertEqual(item.status, .active)
        XCTAssertNil(item.waitingUntil)
        XCTAssertTrue(NowEngine.isEligible(item.nowCandidate, now: TestClock.now))
    }

    @MainActor
    func testDeleteRemovesItemWithItsSourcesAndNotes() throws {
        let (store, _) = try makeTestStore()
        let item = try store.create(title: "למחיקה", sources: [.text("a"), .text("b")], nextStep: step, decision: decision)
        let id = item.id

        try store.delete(item)

        XCTAssertNil(store.item(id: id))
        XCTAssertTrue(try store.context.fetch(FetchDescriptor<SourceEntry>()).isEmpty)
        XCTAssertTrue(try store.context.fetch(FetchDescriptor<ProgressNote>()).isEmpty)
    }

    // MARK: Reminders

    private var reminderDate: Date { TestClock.now.addingTimeInterval(2 * 3600) }

    @MainActor
    func testSetReminderSchedulesWithItemIdentifier() async throws {
        let (store, reminders) = try makeTestStore()
        let item = try makeItem(store, title: "ריל קפה", nextStep: step)

        let outcome = await store.setReminder(item, at: reminderDate)

        XCTAssertEqual(outcome, .scheduled)
        XCTAssertEqual(item.reminderIdentifier, "item-\(item.id.uuidString)")
        XCTAssertEqual(reminders.scheduled, [item.reminderIdentifier: reminderDate])
        XCTAssertEqual(item.reminderAt, reminderDate)
        let request = try XCTUnwrap(reminders.requests[item.reminderIdentifier])
        XCTAssertEqual(request.title, "ריל קפה")
        XCTAssertEqual(request.body, step)
        XCTAssertEqual(request.itemID, item.id)
        XCTAssertEqual(reminders.requestCount, 0, "already authorized: no prompt")
    }

    @MainActor
    func testReminderForItemWithoutStepHasEmptyBody() async throws {
        let (store, reminders) = try makeTestStore()
        let item = try makeItem(store)

        _ = await store.setReminder(item, at: reminderDate)

        XCTAssertEqual(reminders.requests[item.reminderIdentifier]?.body, "")
    }

    @MainActor
    func testMovingReminderReplacesIt() async throws {
        let (store, reminders) = try makeTestStore()
        let item = try makeItem(store)
        let moved = reminderDate.addingTimeInterval(86_400)

        _ = await store.setReminder(item, at: reminderDate)
        let outcome = await store.setReminder(item, at: moved)

        XCTAssertEqual(outcome, .scheduled)
        XCTAssertEqual(reminders.scheduled, [item.reminderIdentifier: moved], "one pending request, at the new date")
        XCTAssertEqual(item.reminderAt, moved)
    }

    @MainActor
    func testDeniedAuthorizationStoresNothing() async throws {
        let (store, reminders) = try makeTestStore(authorization: .denied)
        let item = try makeItem(store)

        let outcome = await store.setReminder(item, at: reminderDate)

        XCTAssertEqual(outcome, .denied)
        XCTAssertTrue(reminders.scheduled.isEmpty)
        XCTAssertNil(item.reminderAt)
        XCTAssertEqual(reminders.requestCount, 0, "a refusal is not asked again")
    }

    @MainActor
    func testFirstReminderAsksForPermissionAndSchedulesWhenGranted() async throws {
        let (store, reminders) = try makeTestStore(authorization: .notDetermined)
        reminders.requestResult = true
        let item = try makeItem(store)

        let outcome = await store.setReminder(item, at: reminderDate)

        XCTAssertEqual(outcome, .scheduled)
        XCTAssertEqual(reminders.requestCount, 1)
        XCTAssertEqual(item.reminderAt, reminderDate)
    }

    @MainActor
    func testFirstReminderRefusedInPromptStoresNothing() async throws {
        let (store, reminders) = try makeTestStore(authorization: .notDetermined)
        reminders.requestResult = false
        let item = try makeItem(store)

        let outcome = await store.setReminder(item, at: reminderDate)

        XCTAssertEqual(outcome, .denied)
        XCTAssertEqual(reminders.requestCount, 1)
        XCTAssertTrue(reminders.scheduled.isEmpty)
        XCTAssertNil(item.reminderAt)
    }

    @MainActor
    func testSchedulingFailureStoresNothing() async throws {
        let (store, reminders) = try makeTestStore()
        reminders.failScheduling = true
        let item = try makeItem(store)

        let outcome = await store.setReminder(item, at: reminderDate)

        XCTAssertEqual(outcome, .failed)
        XCTAssertNil(item.reminderAt)
    }

    @MainActor
    func testNoPermissionPromptWithoutAReminder() throws {
        let (store, reminders) = try makeTestStore(authorization: .notDetermined)
        let item = try makeItem(store, nextStep: step)
        try store.completeStep(item)
        try store.finish(item)

        XCTAssertEqual(reminders.requestCount, 0)
    }

    @MainActor
    func testClearReminderCancels() async throws {
        let (store, reminders) = try makeTestStore()
        let item = try makeItem(store)
        _ = await store.setReminder(item, at: reminderDate)

        try store.clearReminder(item)

        XCTAssertTrue(reminders.cancelled.contains(item.reminderIdentifier))
        XCTAssertTrue(reminders.scheduled.isEmpty)
        XCTAssertNil(item.reminderAt)
    }

    @MainActor
    func testFinishCancelsReminder() async throws {
        let (store, reminders) = try makeTestStore()
        let item = try makeItem(store)
        _ = await store.setReminder(item, at: reminderDate)

        try store.finish(item)

        XCTAssertTrue(reminders.cancelled.contains(item.reminderIdentifier))
        XCTAssertTrue(reminders.scheduled.isEmpty)
        XCTAssertNil(item.reminderAt)
    }

    @MainActor
    func testArchiveCancelsReminder() async throws {
        let (store, reminders) = try makeTestStore()
        let item = try makeItem(store)
        _ = await store.setReminder(item, at: reminderDate)

        try store.archive(item)

        XCTAssertTrue(reminders.cancelled.contains(item.reminderIdentifier))
        XCTAssertTrue(reminders.scheduled.isEmpty)
        XCTAssertNil(item.reminderAt)
    }

    @MainActor
    func testDeleteCancelsReminder() async throws {
        let (store, reminders) = try makeTestStore()
        let item = try makeItem(store)
        _ = await store.setReminder(item, at: reminderDate)
        let identifier = item.reminderIdentifier

        try store.delete(item)

        XCTAssertTrue(reminders.cancelled.contains(identifier))
        XCTAssertTrue(reminders.scheduled.isEmpty)
    }

    @MainActor
    func testUndoFinishReschedulesFutureReminder() async throws {
        let (store, reminders) = try makeTestStore()
        let item = try makeItem(store)
        let date = reminderDate
        _ = await store.setReminder(item, at: date)
        let identifier = item.reminderIdentifier
        let action = try store.finish(item)
        XCTAssertNil(reminders.scheduled[identifier])

        action.undo()
        await waitUntil { reminders.scheduled[identifier] != nil && item.reminderAt != nil }

        XCTAssertEqual(reminders.scheduled[identifier], date)
        XCTAssertEqual(item.reminderAt, date)
        XCTAssertEqual(item.status, .active)
    }

    @MainActor
    func testUndoArchiveReschedulesFutureReminder() async throws {
        let (store, reminders) = try makeTestStore()
        let item = try makeItem(store)
        let date = reminderDate
        _ = await store.setReminder(item, at: date)
        let identifier = item.reminderIdentifier
        let action = try store.archive(item)

        action.undo()
        await waitUntil { reminders.scheduled[identifier] != nil && item.reminderAt != nil }

        XCTAssertEqual(reminders.scheduled[identifier], date)
        XCTAssertEqual(item.reminderAt, date)
    }

    @MainActor
    func testUndoFinishDoesNotRescheduleAReminderThatAlreadyPassed() async throws {
        let (store, reminders) = try makeTestStore()
        let item = try makeItem(store)
        let date = reminderDate
        _ = await store.setReminder(item, at: date)
        let identifier = item.reminderIdentifier
        store.now = { date.addingTimeInterval(60) }
        let action = try store.finish(item)

        action.undo()
        for _ in 0..<20 {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 5_000_000)
        }

        XCTAssertNil(reminders.scheduled[identifier])
        XCTAssertNil(item.reminderAt)
        XCTAssertEqual(item.status, .active)
    }

    @MainActor
    func testRefreshReminderTextFollowsEditedStep() async throws {
        let (store, reminders) = try makeTestStore()
        let item = try makeItem(store, title: "ריל", nextStep: step)
        _ = await store.setReminder(item, at: reminderDate)

        try store.setNextStep(item, text: "לערוך", minutes: nil)
        try store.rename(item, to: "ריל קפה")
        await store.refreshReminderText(item)

        let request = try XCTUnwrap(reminders.requests[item.reminderIdentifier])
        XCTAssertEqual(request.title, "ריל קפה")
        XCTAssertEqual(request.body, "לערוך")
        XCTAssertEqual(request.date, reminderDate)
    }

    @MainActor
    func testRefreshReminderTextWithoutReminderSchedulesNothing() async throws {
        let (store, reminders) = try makeTestStore()
        let item = try makeItem(store, nextStep: step)

        await store.refreshReminderText(item)

        XCTAssertTrue(reminders.scheduled.isEmpty)
    }

    // MARK: Demo data

    @MainActor
    func testDemoSeedCreatesLabelledExamples() throws {
        let (store, reminders) = try makeTestStore()

        DemoData.seed(into: store)

        let items = try allItems(store)
        XCTAssertTrue((3...4).contains(items.count))
        XCTAssertTrue(items.allSatisfy(\.isDemo))
        XCTAssertTrue(items.allSatisfy { !$0.title.isEmpty && !$0.sources.isEmpty })
        XCTAssertTrue(items.contains { $0.hasNextStep })
        XCTAssertTrue(items.contains { $0.isReference })
        XCTAssertTrue(items.allSatisfy { $0.reminderAt == nil && $0.dueDate == nil })
        XCTAssertTrue(reminders.scheduled.isEmpty)
    }

    @MainActor
    func testDemoSeedIsIdempotent() throws {
        let (store, _) = try makeTestStore()

        DemoData.seed(into: store)
        let first = try allItems(store).count
        DemoData.seed(into: store)

        XCTAssertEqual(try allItems(store).count, first)
    }

    @MainActor
    func testDeleteDemoItemsLeavesRealItems() throws {
        let (store, _) = try makeTestStore()
        let real = try makeItem(store, title: "שלי")
        DemoData.seed(into: store)

        try store.deleteDemoItems()

        let items = try allItems(store)
        XCTAssertEqual(items.map(\.id), [real.id])
    }
}
