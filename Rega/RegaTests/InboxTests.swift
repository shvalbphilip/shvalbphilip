import XCTest
import SwiftData
@testable import Rega

final class InboxTests: StoreTestCase {

    /// Whole seconds: the payload is stored as ISO-8601 without fractions.
    private let createdAt = Date(timeIntervalSince1970: 1_907_480_000)
    private let imageData = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x10, 0x20, 0x30])

    private func makeInbox() -> CaptureInbox {
        CaptureInbox(root: makeTempDirectory("Inbox").appendingPathComponent("Inbox", isDirectory: true))
    }

    private func textPayload(_ text: String = "לקנות פילטרים לקפה", id: String = UUID().uuidString,
                             nextStep: String = "", offset: TimeInterval = 0) -> CapturePayload {
        CapturePayload(id: id, createdAt: createdAt.addingTimeInterval(offset), text: text, nextStep: nextStep)
    }

    private func imagePayload(text: String = "", id: String = UUID().uuidString) -> CapturePayload {
        CapturePayload(id: id, createdAt: createdAt, text: text,
                       attachments: [.init(kind: .image, fileName: "image-0.jpg")])
    }

    private func folderExists(_ inbox: CaptureInbox, _ id: String) -> Bool {
        FileManager.default.fileExists(atPath: inbox.folder(for: id).path)
    }

    @MainActor
    private func items(_ store: ItemStore, captureID: String) throws -> [Item] {
        try allItems(store).filter { $0.captureID == captureID }
    }

    // MARK: CaptureInbox

    func testWriteThenPendingRoundTrips() throws {
        let inbox = makeInbox()
        let payload = CapturePayload(id: "cap-1", createdAt: createdAt, text: "טקסט עם English ו-https://example.com",
                                     urlString: "https://example.com/a?b=1", nextStep: "לקרוא",
                                     attachments: [.init(kind: .image, fileName: "image-0.jpg")])

        try inbox.write(payload, files: ["image-0.jpg": imageData])

        XCTAssertEqual(inbox.pending(), [payload])
        XCTAssertEqual(try Data(contentsOf: inbox.fileURL("image-0.jpg", in: "cap-1")), imageData)
    }

    func testPendingOnMissingFolderIsEmpty() {
        XCTAssertTrue(makeInbox().pending().isEmpty)
    }

    func testPendingIsOldestFirst() throws {
        let inbox = makeInbox()
        let newest = textPayload("שלישי", offset: 200)
        let oldest = textPayload("ראשון", offset: 0)
        let middle = textPayload("שני", offset: 100)
        for payload in [newest, oldest, middle] { try inbox.write(payload, files: [:]) }

        XCTAssertEqual(inbox.pending().map(\.text), ["ראשון", "שני", "שלישי"])
    }

    func testWriteLeavesNoStagingFolder() throws {
        let inbox = makeInbox()
        let payload = textPayload()

        try inbox.write(payload, files: [:])

        XCTAssertEqual(TestFiles.fileNames(in: inbox.root), [payload.id])
    }

    func testStagingFoldersAreIgnored() throws {
        let inbox = makeInbox()
        let payload = textPayload(id: "half-written")
        // A complete payload file inside a staging folder: the rename that publishes it never happened.
        let staging = inbox.root.appendingPathComponent(".staging-half-written", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(payload).write(to: staging.appendingPathComponent(CaptureInbox.payloadFileName))

        XCTAssertTrue(inbox.pending().isEmpty)
    }

    func testFoldersWithoutPayloadAreIgnored() throws {
        let inbox = makeInbox()
        let folder = inbox.folder(for: "no-payload")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try imageData.write(to: folder.appendingPathComponent("image-0.jpg"))
        let good = textPayload()
        try inbox.write(good, files: [:])

        XCTAssertEqual(inbox.pending(), [good])
    }

    func testUnreadablePayloadIsIgnored() throws {
        let inbox = makeInbox()
        let folder = inbox.folder(for: "broken")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: folder.appendingPathComponent(CaptureInbox.payloadFileName))

        XCTAssertTrue(inbox.pending().isEmpty)
    }

    func testWriteWithEmptyContentThrows() {
        let inbox = makeInbox()
        let empty = CapturePayload(id: "empty", createdAt: createdAt)

        XCTAssertThrowsError(try inbox.write(empty, files: [:])) { error in
            XCTAssertEqual(error as? CaptureInboxError, .nothingToSave)
        }
        XCTAssertTrue(inbox.pending().isEmpty)
        XCTAssertFalse(folderExists(inbox, "empty"))
    }

    func testWriteWithWhitespaceOnlyTextThrows() {
        let inbox = makeInbox()
        let blank = CapturePayload(id: "blank", createdAt: createdAt, text: "  \n\t ", nextStep: "צעד בלי תוכן")

        XCTAssertThrowsError(try inbox.write(blank, files: [:]))
        XCTAssertTrue(inbox.pending().isEmpty)
    }

    func testLinkOnlyAndImageOnlyCapturesAreAccepted() throws {
        let inbox = makeInbox()
        let link = CapturePayload(id: "link", createdAt: createdAt, urlString: "https://example.com")
        let image = imagePayload(id: "image")

        try inbox.write(link, files: [:])
        try inbox.write(image, files: ["image-0.jpg": imageData])

        XCTAssertEqual(Set(inbox.pending().map(\.id)), ["link", "image"])
    }

    func testWritingTheSameIDAgainReplacesTheCapture() throws {
        let inbox = makeInbox()
        try inbox.write(textPayload("גרסה ראשונה", id: "same"), files: [:])
        try inbox.write(textPayload("גרסה שנייה", id: "same"), files: [:])

        XCTAssertEqual(inbox.pending().map(\.text), ["גרסה שנייה"])
    }

    func testRemoveDeletesTheCaptureFolder() throws {
        let inbox = makeInbox()
        let payload = imagePayload()
        try inbox.write(payload, files: ["image-0.jpg": imageData])

        inbox.remove(payload.id)

        XCTAssertFalse(folderExists(inbox, payload.id))
        XCTAssertTrue(inbox.pending().isEmpty)
    }

    // MARK: InboxImporter

    @MainActor
    func testImportCreatesOneItemPerCapture() throws {
        let (store, _) = try makeTestStore()
        let inbox = makeInbox()
        let first = textPayload("ראשון", offset: 0)
        let second = textPayload("שני", offset: 10)
        let third = CapturePayload(createdAt: createdAt.addingTimeInterval(20), urlString: "https://example.com/x")
        for payload in [first, second, third] { try inbox.write(payload, files: [:]) }

        let created = InboxImporter(store: store, inbox: inbox).importAll()

        XCTAssertEqual(created, 3)
        for payload in [first, second, third] {
            XCTAssertEqual(try items(store, captureID: payload.id).count, 1)
            XCTAssertFalse(folderExists(inbox, payload.id), "imported captures are removed from the inbox")
        }
        XCTAssertTrue(inbox.pending().isEmpty)
    }

    @MainActor
    func testImportingAgainCreatesNothing() throws {
        let (store, _) = try makeTestStore()
        let inbox = makeInbox()
        let payload = textPayload()
        try inbox.write(payload, files: [:])
        let importer = InboxImporter(store: store, inbox: inbox)

        XCTAssertEqual(importer.importAll(), 1)
        let countAfterFirst = try allItems(store).count
        XCTAssertEqual(importer.importAll(), 0)

        XCTAssertEqual(try allItems(store).count, countAfterFirst)
        XCTAssertEqual(try items(store, captureID: payload.id).count, 1)
    }

    @MainActor
    func testSameCaptureDeliveredAgainIsNotDuplicated() throws {
        let (store, _) = try makeTestStore()
        let inbox = makeInbox()
        let payload = textPayload()
        let importer = InboxImporter(store: store, inbox: inbox)
        try inbox.write(payload, files: [:])
        XCTAssertEqual(importer.importAll(), 1)

        // The extension writes the very same capture once more (e.g. a retried save).
        try inbox.write(payload, files: [:])

        XCTAssertEqual(importer.importAll(), 0)
        XCTAssertEqual(try items(store, captureID: payload.id).count, 1)
        XCTAssertFalse(folderExists(inbox, payload.id))
    }

    @MainActor
    func testCrashAfterSaveBeforeCleanupDoesNotImportTwice() throws {
        let (store, _) = try makeTestStore()
        let inbox = makeInbox()
        let payload = imagePayload(text: "צילום מסך של הזמנה")
        try inbox.write(payload, files: ["image-0.jpg": imageData])
        // Simulated crash: the item was saved, but the capture folder is still in the inbox.
        try store.create(title: "צילום מסך של הזמנה", sources: [.text("כבר יובא")], captureID: payload.id,
                         createdAt: payload.createdAt)
        XCTAssertTrue(folderExists(inbox, payload.id))

        let created = InboxImporter(store: store, inbox: inbox).importAll()

        XCTAssertEqual(created, 0)
        let found = try items(store, captureID: payload.id)
        XCTAssertEqual(found.count, 1)
        XCTAssertEqual(found.first?.sortedSources.first?.text, "כבר יובא", "the existing item is left untouched")
        XCTAssertFalse(folderExists(inbox, payload.id), "the leftover folder is cleaned up")
        XCTAssertTrue(TestFiles.fileNames(in: MediaStore.directory).isEmpty, "no second copy of the image")
    }

    @MainActor
    func testTextCaptureBecomesTextSourceWithStepAndDate() throws {
        let (store, _) = try makeTestStore()
        let inbox = makeInbox()
        let text = "כותרת השיתוף\nשורה שנייה עם פרטים"
        let payload = textPayload(text, nextStep: "לבדוק מחר")
        try inbox.write(payload, files: [:])

        InboxImporter(store: store, inbox: inbox).importAll()

        let item = try XCTUnwrap(store.item(captureID: payload.id))
        XCTAssertEqual(item.title, "כותרת השיתוף")
        XCTAssertEqual(item.sources.count, 1)
        XCTAssertEqual(item.sortedSources.first?.kind, .text)
        XCTAssertEqual(item.sortedSources.first?.text, text)
        XCTAssertEqual(item.nextStep, "לבדוק מחר")
        XCTAssertNil(item.nextStepMinutes)
        XCTAssertEqual(item.createdAt, payload.createdAt)
        XCTAssertTrue(item.notes.isEmpty)
        XCTAssertFalse(item.isReference)
    }

    @MainActor
    func testCaptureWithoutStepHasNoStep() throws {
        let (store, _) = try makeTestStore()
        let inbox = makeInbox()
        let payload = textPayload()
        try inbox.write(payload, files: [:])

        InboxImporter(store: store, inbox: inbox).importAll()

        let item = try XCTUnwrap(store.item(captureID: payload.id))
        XCTAssertFalse(item.hasNextStep)
        XCTAssertNil(item.dueDate)
        XCTAssertNil(item.reminderAt)
    }

    @MainActor
    func testLinkCaptureBecomesLinkSourceWithTextAsCaption() throws {
        let (store, _) = try makeTestStore()
        let inbox = makeInbox()
        let payload = CapturePayload(createdAt: createdAt, text: "מאמר על קפה", urlString: "https://example.com/coffee?x=1")
        try inbox.write(payload, files: [:])

        InboxImporter(store: store, inbox: inbox).importAll()

        let item = try XCTUnwrap(store.item(captureID: payload.id))
        XCTAssertEqual(item.sources.count, 1, "the text is the link's caption, not a second source")
        let entry = try XCTUnwrap(item.sortedSources.first)
        XCTAssertEqual(entry.kind, .link)
        XCTAssertEqual(entry.urlString, "https://example.com/coffee?x=1")
        XCTAssertEqual(entry.text, "מאמר על קפה")
        XCTAssertEqual(item.title, "מאמר על קפה")
    }

    @MainActor
    func testLinkWithoutTextIsTitledByHost() throws {
        let (store, _) = try makeTestStore()
        let inbox = makeInbox()
        let payload = CapturePayload(createdAt: createdAt, urlString: "https://example.com/coffee")
        try inbox.write(payload, files: [:])

        InboxImporter(store: store, inbox: inbox).importAll()

        let item = try XCTUnwrap(store.item(captureID: payload.id))
        XCTAssertEqual(item.title, "example.com")
        XCTAssertEqual(item.sortedSources.first?.kind, .link)
        XCTAssertEqual(item.sortedSources.first?.text, "")
    }

    @MainActor
    func testImageAttachmentIsCopiedIntoMediaStore() throws {
        let (store, _) = try makeTestStore()
        let inbox = makeInbox()
        let payload = imagePayload(text: "קבלה מהחנות")
        try inbox.write(payload, files: ["image-0.jpg": imageData])

        let created = InboxImporter(store: store, inbox: inbox).importAll()

        XCTAssertEqual(created, 1)
        let item = try XCTUnwrap(store.item(captureID: payload.id))
        XCTAssertEqual(item.captureID, payload.id)
        XCTAssertEqual(item.sources.count, 1, "the text is the image's caption, not a second source")
        let entry = try XCTUnwrap(item.sortedSources.first)
        XCTAssertEqual(entry.kind, .image)
        XCTAssertEqual(entry.text, "קבלה מהחנות")
        let fileURL = try XCTUnwrap(entry.fileURL)
        XCTAssertEqual(fileURL.pathExtension, "jpg")
        XCTAssertEqual(try Data(contentsOf: fileURL), imageData)
        XCTAssertEqual(TestFiles.fileNames(in: MediaStore.directory), [fileURL.lastPathComponent])
        XCTAssertFalse(folderExists(inbox, payload.id), "the inbox copy is removed after the item was saved")
    }

    @MainActor
    func testImageWithoutTextGetsGenericTitle() throws {
        let (store, _) = try makeTestStore()
        let inbox = makeInbox()
        let payload = imagePayload()
        try inbox.write(payload, files: ["image-0.jpg": imageData])

        InboxImporter(store: store, inbox: inbox).importAll()

        let item = try XCTUnwrap(store.item(captureID: payload.id))
        XCTAssertFalse(item.title.isEmpty)
        XCTAssertEqual(item.sortedSources.first?.text, "")
    }

    @MainActor
    func testLinkWithImageKeepsBothAndCaptionsTheLink() throws {
        let (store, _) = try makeTestStore()
        let inbox = makeInbox()
        let payload = CapturePayload(createdAt: createdAt, text: "מתכון", urlString: "https://example.com/recipe",
                                     attachments: [.init(kind: .image, fileName: "image-0.jpg")])
        try inbox.write(payload, files: ["image-0.jpg": imageData])

        InboxImporter(store: store, inbox: inbox).importAll()

        let item = try XCTUnwrap(store.item(captureID: payload.id))
        XCTAssertEqual(item.sources.count, 2)
        XCTAssertEqual(item.sources.first { $0.kind == .link }?.text, "מתכון")
        XCTAssertEqual(item.sources.first { $0.kind == .image }?.text, "")
    }

    @MainActor
    func testSeveralImagesOnlyFirstCarriesTheCaption() throws {
        let (store, _) = try makeTestStore()
        let inbox = makeInbox()
        let payload = CapturePayload(createdAt: createdAt, text: "שתי תמונות",
                                     attachments: [.init(kind: .image, fileName: "image-0.jpg"),
                                                   .init(kind: .image, fileName: "image-1.png")])
        try inbox.write(payload, files: ["image-0.jpg": imageData, "image-1.png": Data([1, 2, 3])])

        InboxImporter(store: store, inbox: inbox).importAll()

        let item = try XCTUnwrap(store.item(captureID: payload.id))
        let images = item.sources.filter { $0.kind == .image }
        XCTAssertEqual(images.count, 2)
        XCTAssertEqual(images.map(\.text).sorted(), ["", "שתי תמונות"])
        XCTAssertEqual(Set(images.compactMap { $0.fileURL?.pathExtension }), ["jpg", "png"])
        XCTAssertEqual(TestFiles.fileNames(in: MediaStore.directory).count, 2)
    }

    @MainActor
    func testCaptureWithMissingAttachmentKeepsItsTextAndIsNotRetriedForever() throws {
        let (store, _) = try makeTestStore()
        let inbox = makeInbox()
        let payload = imagePayload(text: "תמונה שלא נכתבה")
        try inbox.write(payload, files: [:])
        let importer = InboxImporter(store: store, inbox: inbox)

        XCTAssertEqual(importer.importAll(), 1)
        let item = try XCTUnwrap(store.item(captureID: payload.id))
        XCTAssertEqual(item.sources.map(\.kind), [.text])
        XCTAssertEqual(item.sources.first?.text, "תמונה שלא נכתבה")
        XCTAssertFalse(folderExists(inbox, payload.id))
        XCTAssertEqual(importer.importAll(), 0)
    }

    @MainActor
    func testOneBadCaptureDoesNotBlockTheOthers() throws {
        let (store, _) = try makeTestStore()
        let inbox = makeInbox()
        let bad = imagePayload(text: "חסר קובץ")
        let good = textPayload("תקין", offset: 50)
        try inbox.write(bad, files: [:])
        try inbox.write(good, files: [:])

        let created = InboxImporter(store: store, inbox: inbox).importAll()

        XCTAssertEqual(created, 2)
        XCTAssertNotNil(store.item(captureID: good.id))
        XCTAssertNotNil(store.item(captureID: bad.id), "the text of a capture with an unreadable image is still kept")
    }

    @MainActor
    func testCaptureWithNothingReadableIsDroppedAndNotCounted() throws {
        let (store, _) = try makeTestStore()
        let inbox = makeInbox()
        // An image-only capture whose file never arrived: there is nothing to turn into an item.
        let payload = imagePayload()
        try inbox.write(payload, files: [:])

        let created = InboxImporter(store: store, inbox: inbox).importAll()

        XCTAssertEqual(created, 0, "only real items are counted")
        XCTAssertNil(store.item(captureID: payload.id))
        XCTAssertFalse(folderExists(inbox, payload.id), "an empty capture is not retried forever")
    }

    @MainActor
    func testUnreadableAttachmentKeepsTheCaptureForARetry() throws {
        let (store, _) = try makeTestStore()
        let inbox = makeInbox()
        let payload = imagePayload(text: "תמונה שאי אפשר לקרוא כרגע")
        try inbox.write(payload, files: [:])
        // Something is there under the attachment's name, but it cannot be read as a file.
        try FileManager.default.createDirectory(at: inbox.fileURL("image-0.jpg", in: payload.id),
                                                withIntermediateDirectories: true)
        let importer = InboxImporter(store: store, inbox: inbox)

        XCTAssertEqual(importer.importAll(), 0)
        XCTAssertNil(store.item(captureID: payload.id), "no item is created without the attachment")
        XCTAssertTrue(folderExists(inbox, payload.id), "the capture stays for the next try")

        // Once the file is readable the capture is imported in full.
        try FileManager.default.removeItem(at: inbox.fileURL("image-0.jpg", in: payload.id))
        try imageData.write(to: inbox.fileURL("image-0.jpg", in: payload.id))

        XCTAssertEqual(importer.importAll(), 1)
        let item = try XCTUnwrap(store.item(captureID: payload.id))
        XCTAssertEqual(item.sources.map(\.kind), [.image])
        XCTAssertFalse(folderExists(inbox, payload.id))
    }

    func testStaleStagingFoldersAreRemovedAndFreshOnesKept() throws {
        let inbox = makeInbox()
        try inbox.write(textPayload(id: "complete"), files: [:])
        let stale = inbox.root.appendingPathComponent(".staging-old", isDirectory: true)
        let fresh = inbox.root.appendingPathComponent(".staging-new", isDirectory: true)
        try FileManager.default.createDirectory(at: stale, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: fresh, withIntermediateDirectories: true)
        let now = Date()
        try FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(-3600)], ofItemAtPath: stale.path)

        let removed = inbox.removeStaleStaging(olderThan: 600, now: now)

        XCTAssertEqual(removed, 1)
        XCTAssertEqual(TestFiles.fileNames(in: inbox.root), [".staging-new", "complete"])
    }

    @MainActor
    func testImportSchedulesNoReminder() throws {
        let (store, reminders) = try makeTestStore(authorization: .notDetermined)
        let inbox = makeInbox()
        try inbox.write(textPayload("להתקשר ב-14.3.2031 בשעה 10:00"), files: [:])

        InboxImporter(store: store, inbox: inbox).importAll()

        XCTAssertTrue(reminders.scheduled.isEmpty)
        XCTAssertEqual(reminders.requestCount, 0)
    }

    // MARK: Title rules

    @MainActor
    func testTitleIsFirstLineOfText() {
        let payload = CapturePayload(text: "\n  שורה ראשונה\nשורה שנייה", urlString: "https://example.com")
        XCTAssertEqual(InboxImporter.title(for: payload), "שורה ראשונה")
    }

    @MainActor
    func testTitleIsCutAtEightyCharacters() {
        let long = String(repeating: "א", count: 200)
        let title = InboxImporter.title(for: CapturePayload(text: long))
        XCTAssertEqual(title.count, 80)
        XCTAssertTrue(long.hasPrefix(title))
    }

    @MainActor
    func testShortTitleIsNotChanged() {
        XCTAssertEqual(InboxImporter.title(for: CapturePayload(text: "Buy filters ל-V60")), "Buy filters ל-V60")
    }

    @MainActor
    func testTitleFallsBackToLinkHost() {
        let payload = CapturePayload(text: "   ", urlString: "https://www.example.com/a/b?c=d")
        XCTAssertEqual(InboxImporter.title(for: payload), "www.example.com")
    }

    @MainActor
    func testTitleForImageOnlyAndForNothingAreGenericAndDifferent() {
        let image = CapturePayload(attachments: [.init(kind: .image, fileName: "image-0.jpg")])
        let nothing = CapturePayload()

        let imageTitle = InboxImporter.title(for: image)
        let genericTitle = InboxImporter.title(for: nothing)

        XCTAssertFalse(imageTitle.isEmpty)
        XCTAssertFalse(genericTitle.isEmpty)
        XCTAssertNotEqual(imageTitle, genericTitle)
    }
}

/// Runs inside the app on the simulator: the shared container the share extension writes to must exist.
final class AppGroupTests: XCTestCase {
    func testSharedContainerIsAvailableToTheApp() throws {
        let url = try XCTUnwrap(AppGroup.containerURL, "App Group container is nil: the entitlement is missing from this build")
        let probe = url.appendingPathComponent("probe-\(UUID().uuidString)")
        try Data("ok".utf8).write(to: probe, options: .atomic)
        XCTAssertEqual(try Data(contentsOf: probe), Data("ok".utf8))
        try FileManager.default.removeItem(at: probe)
    }
}
