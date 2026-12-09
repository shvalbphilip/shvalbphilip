import Foundation
import SwiftData

/// Media files live on disk next to the database; the database stores only file names.
enum MediaStore {
    /// Overridable so tests can point at a temporary folder.
    static var directory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Media", isDirectory: true)
    }()

    static func url(for fileName: String) -> URL { directory.appendingPathComponent(fileName) }

    /// Writes atomically and returns the stored file name.
    @discardableResult
    static func save(_ data: Data, fileName: String) throws -> String {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url(for: fileName), options: .atomic)
        return fileName
    }

    /// Moves a finished file (e.g. a recording) into the media folder.
    @discardableResult
    static func adopt(fileAt source: URL, fileName: String) throws -> String {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let target = url(for: fileName)
        if FileManager.default.fileExists(atPath: target.path) { try FileManager.default.removeItem(at: target) }
        try FileManager.default.moveItem(at: source, to: target)
        return fileName
    }

    static func delete(_ fileName: String) { try? FileManager.default.removeItem(at: url(for: fileName)) }
}

/// New material on its way into an item. Binary data is written to disk before the database row is saved.
enum NewSource {
    case text(String)
    case link(URL, caption: String)
    case image(Data, fileExtension: String, caption: String)
    /// A recording already finished on disk at `fileURL`; it is moved into the media folder.
    case audio(fileURL: URL, duration: Double, caption: String)
}

enum ReminderOutcome: Equatable {
    case scheduled
    /// The user has not allowed notifications. Nothing was stored.
    case denied
    case failed
}

/// Something that can be undone from the toast shown after a reversible action.
struct UndoableAction {
    let message: String
    let undo: @MainActor () -> Void
}

/// Every change to the user's data goes through here, so state transitions,
/// timestamps and notification upkeep stay in one place.
@MainActor
final class ItemStore {
    let context: ModelContext
    let reminders: ReminderScheduling
    var now: () -> Date = { .now }
    var calendar: Calendar = .current

    init(context: ModelContext, reminders: ReminderScheduling) {
        self.context = context
        self.reminders = reminders
    }

    // MARK: Create

    /// Saves a new item. Returns only after the database write succeeded; throws otherwise,
    /// so callers must not show "saved" before this returns.
    @discardableResult
    func create(title: String, sources: [NewSource], nextStep: String = "", minutes: Int? = nil,
                decision: String = "", isReference: Bool = false, captureID: String? = nil,
                createdAt: Date? = nil) throws -> Item {
        let stamp = createdAt ?? now()
        let item = Item(title: title.trimmed, isReference: isReference, captureID: captureID, now: stamp)
        context.insert(item)
        var writtenFiles: [String] = []
        var adopted: [AdoptedFile] = []
        do {
            for source in sources {
                let entry = try makeEntry(source, stamp: stamp, adopted: &adopted)
                if let name = entry.fileName { writtenFiles.append(name) }
                entry.item = item
                context.insert(entry)
            }
            if !decision.trimmed.isEmpty {
                let note = ProgressNote(kind: .decision, text: decision.trimmed, now: stamp)
                note.item = item
                context.insert(note)
            }
            if !isReference {
                item.nextStep = nextStep.trimmed
                item.nextStepMinutes = item.hasNextStep ? minutes : nil
            }
            try context.save()
            return item
        } catch {
            context.rollback()
            discardFiles(writtenFiles, adopted: adopted)
            throw error
        }
    }

    /// Adds material to an existing item. If the save fails nothing stays behind: the new row is rolled back,
    /// a written image is removed and a recording is put back where it came from, so a retry cannot duplicate.
    @discardableResult
    func addSource(_ source: NewSource, to item: Item) throws -> SourceEntry {
        var adopted: [AdoptedFile] = []
        let entry = try makeEntry(source, stamp: now(), adopted: &adopted)
        // Read now: after a rollback the unsaved row must not be touched any more.
        let writtenFiles: [String] = entry.fileName.map { [$0] } ?? []
        entry.item = item
        context.insert(entry)
        do {
            try touchAndSave(item)
        } catch {
            discardFiles(writtenFiles, adopted: adopted)
            throw error
        }
        return entry
    }

    /// The media file is removed only after the deletion is durable.
    func deleteSource(_ entry: SourceEntry) throws {
        let item = entry.item
        let fileName = entry.fileName
        context.delete(entry)
        if let item { try touchAndSave(item) } else { try saveOrRollback() }
        if let fileName { MediaStore.delete(fileName) }
    }

    /// A recording that was moved into the media folder, and where it came from.
    private struct AdoptedFile {
        let fileName: String
        let source: URL
    }

    /// Cleans up after a failed save: recordings go back to their original place (the user's only copy),
    /// files this store wrote itself are removed.
    private func discardFiles(_ writtenFiles: [String], adopted: [AdoptedFile]) {
        var restored: Set<String> = []
        for file in adopted {
            let stored = MediaStore.url(for: file.fileName)
            if (try? FileManager.default.moveItem(at: stored, to: file.source)) != nil {
                restored.insert(file.fileName)
            }
        }
        for name in writtenFiles where !restored.contains(name) {
            // A recording that could not be moved back is kept on disk rather than destroyed.
            if adopted.contains(where: { $0.fileName == name }) { continue }
            MediaStore.delete(name)
        }
    }

    private func makeEntry(_ source: NewSource, stamp: Date, adopted: inout [AdoptedFile]) throws -> SourceEntry {
        switch source {
        case .text(let text):
            return SourceEntry(kind: .text, text: text, now: stamp)
        case .link(let url, let caption):
            return SourceEntry(kind: .link, text: caption, urlString: url.absoluteString, now: stamp)
        case .image(let data, let ext, let caption):
            let name = try MediaStore.save(data, fileName: "\(UUID().uuidString).\(ext)")
            return SourceEntry(kind: .image, text: caption, fileName: name, now: stamp)
        case .audio(let fileURL, let duration, let caption):
            let ext = fileURL.pathExtension.isEmpty ? "m4a" : fileURL.pathExtension
            let name = try MediaStore.adopt(fileAt: fileURL, fileName: "\(UUID().uuidString).\(ext)")
            adopted.append(AdoptedFile(fileName: name, source: fileURL))
            let entry = SourceEntry(kind: .audio, text: caption, fileName: name, now: stamp)
            entry.durationSeconds = duration
            return entry
        }
    }

    // MARK: Edit

    func rename(_ item: Item, to title: String) throws {
        item.title = title.trimmed
        try touchAndSave(item)
    }

    /// Sets, edits or clears (empty text) the single next step.
    func setNextStep(_ item: Item, text: String, minutes: Int?) throws {
        item.nextStep = text.trimmed
        item.nextStepMinutes = item.hasNextStep ? minutes : nil
        if item.hasNextStep { item.isReference = false }
        try touchAndSave(item)
    }

    func setReference(_ item: Item, _ isReference: Bool) throws {
        item.isReference = isReference
        try touchAndSave(item)
    }

    @discardableResult
    func addNote(_ kind: NoteKind, text: String, to item: Item) throws -> ProgressNote? {
        guard !text.trimmed.isEmpty else { return nil }
        let note = ProgressNote(kind: kind, text: text.trimmed, now: now())
        note.item = item
        context.insert(note)
        try touchAndSave(item)
        return note
    }

    func deleteNote(_ note: ProgressNote) throws {
        let item = note.item
        context.delete(note)
        if let item { try touchAndSave(item) } else { try saveOrRollback() }
    }

    func setDueDate(_ item: Item, _ date: Date?) throws {
        item.dueDate = date
        try touchAndSave(item)
    }

    func setPinnedToday(_ item: Item, _ pinned: Bool) throws {
        item.pinnedDay = pinned ? calendar.startOfDay(for: now()) : nil
        try touchAndSave(item)
    }

    func isPinnedToday(_ item: Item) -> Bool {
        guard let day = item.pinnedDay else { return false }
        return calendar.isDate(day, inSameDayAs: now())
    }

    // MARK: Step and item lifecycle

    /// Marks the current next step as done: it moves into the progress history and the step slot empties.
    /// The item itself stays open; the caller then offers "new step" or "finish".
    @discardableResult
    func completeStep(_ item: Item) throws -> UndoableAction? {
        guard item.hasNextStep else { return nil }
        let step = item.nextStep
        let minutes = item.nextStepMinutes
        let note = ProgressNote(kind: .stepDone, text: step, now: now())
        note.item = item
        context.insert(note)
        item.nextStep = ""
        item.nextStepMinutes = nil
        try touchAndSave(item)
        let itemID = item.id
        let noteID = note.id
        return UndoableAction(message: String(localized: "הצעד סומן כבוצע")) { [weak self] in
            // The item may have been deleted, or given a new step, while the toast was still showing.
            guard let self, let live = self.item(id: itemID), !live.hasNextStep else { return }
            if let done = self.note(id: noteID) { self.context.delete(done) }
            live.nextStep = step
            live.nextStepMinutes = minutes
            try? self.touchAndSave(live)
        }
    }

    /// Finishes the whole item. Its reminder is cancelled; undo restores both.
    @discardableResult
    func finish(_ item: Item) throws -> UndoableAction {
        let before = Snapshot(item)
        let itemID = item.id
        item.status = .done
        item.completedAt = now()
        item.waitingUntil = nil
        item.pinnedDay = nil
        dropReminder(item)
        try touchAndSave(item)
        return UndoableAction(message: String(localized: "הפריט הושלם")) { [weak self] in
            self?.restore(before, toItemWithID: itemID)
        }
    }

    func reopen(_ item: Item) throws {
        item.status = .active
        item.completedAt = nil
        item.isArchived = false
        try touchAndSave(item)
    }

    @discardableResult
    func archive(_ item: Item) throws -> UndoableAction {
        let before = Snapshot(item)
        let itemID = item.id
        item.isArchived = true
        item.pinnedDay = nil
        dropReminder(item)
        try touchAndSave(item)
        return UndoableAction(message: String(localized: "הועבר לארכיון")) { [weak self] in
            self?.restore(before, toItemWithID: itemID)
        }
    }

    func unarchive(_ item: Item) throws {
        item.isArchived = false
        try touchAndSave(item)
    }

    /// "Waiting": parked until `until` (or with no return date). Not recommended before that date.
    func setWaiting(_ item: Item, until: Date?) throws {
        item.status = .waiting
        item.waitingUntil = until
        item.pinnedDay = nil
        try touchAndSave(item)
    }

    func clearWaiting(_ item: Item) throws {
        item.status = .active
        item.waitingUntil = nil
        try touchAndSave(item)
    }

    /// Permanent. Removes media files and the scheduled notification as well.
    func delete(_ item: Item) throws {
        let reminderID = item.reminderIdentifier
        let files = item.sources.compactMap(\.fileName)
        context.delete(item)
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        // Clean up only after the deletion is durable, so a failed save never leaves an item without its media.
        reminders.cancel(id: reminderID)
        files.forEach(MediaStore.delete)
    }

    // MARK: Reminders

    /// Schedules (or moves) the item's single reminder. Asks for permission the first time, in context.
    func setReminder(_ item: Item, at date: Date) async -> ReminderOutcome {
        // Read before the first suspension: the item can be deleted while the system prompt is up.
        let itemID = item.id
        let identifier = item.reminderIdentifier
        var state = await reminders.authorizationState()
        if state == .notDetermined {
            state = await reminders.requestAuthorization() ? .authorized : .denied
        }
        guard state == .authorized else { return .denied }
        guard self.item(id: itemID) != nil else { return .failed }
        do {
            // Same identifier replaces the pending request, so moving a reminder never leaves a stale one.
            try await reminders.schedule(id: identifier, title: item.title,
                                         body: item.hasNextStep ? item.nextStep : "", at: date, itemID: itemID)
            guard self.item(id: itemID) != nil else {
                reminders.cancel(id: identifier)
                return .failed
            }
            item.reminderAt = date
            do {
                try touchAndSave(item)
            } catch {
                // The failed save was rolled back, so the stored date is the old one again.
                // Keep the notification and the stored date in agreement.
                reminders.cancel(id: identifier)
                return .failed
            }
            return .scheduled
        } catch {
            return .failed
        }
    }

    /// Forgets reminders whose time has passed (the notification already fired), so no screen shows a stale bell.
    /// Does not count as an edit: `updatedAt` stays as it was. Returns how many were cleared.
    @discardableResult
    func sweepFiredReminders() -> Int {
        let descriptor = FetchDescriptor<Item>(predicate: #Predicate { $0.reminderAt != nil })
        guard let candidates = try? context.fetch(descriptor) else { return 0 }
        let moment = now()
        var cleared = 0
        for item in candidates {
            guard let at = item.reminderAt, at <= moment else { continue }
            item.reminderAt = nil
            cleared += 1
        }
        guard cleared > 0 else { return 0 }
        do {
            try saveOrRollback()
        } catch {
            return 0
        }
        return cleared
    }

    func clearReminder(_ item: Item) throws {
        dropReminder(item)
        try touchAndSave(item)
    }

    /// Re-issues the pending notification so its text follows an edited title or step.
    func refreshReminderText(_ item: Item) async {
        guard let date = item.reminderAt, date > now() else { return }
        try? await reminders.schedule(id: item.reminderIdentifier, title: item.title,
                                      body: item.hasNextStep ? item.nextStep : "", at: date, itemID: item.id)
    }

    private func dropReminder(_ item: Item) {
        reminders.cancel(id: item.reminderIdentifier)
        item.reminderAt = nil
    }

    // MARK: Lookup

    func item(id: UUID) -> Item? {
        var descriptor = FetchDescriptor<Item>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    func item(captureID: String) -> Item? {
        var descriptor = FetchDescriptor<Item>(predicate: #Predicate { $0.captureID == captureID })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    private func note(id: UUID) -> ProgressNote? {
        var descriptor = FetchDescriptor<ProgressNote>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    func deleteDemoItems() throws {
        let demos = try context.fetch(FetchDescriptor<Item>(predicate: #Predicate { $0.isDemo }))
        for item in demos { try delete(item) }
    }

    // MARK: Private

    /// A failed save is rolled back, so what the screen shows and what is stored never drift apart
    /// (and autosave cannot quietly commit a change the user was told had failed).
    private func touchAndSave(_ item: Item) throws {
        item.updatedAt = now()
        try saveOrRollback()
    }

    private func saveOrRollback() throws {
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private struct Snapshot {
        let statusRaw: String
        let isArchived: Bool
        let completedAt: Date?
        let waitingUntil: Date?
        let pinnedDay: Date?
        let reminderAt: Date?

        init(_ item: Item) {
            statusRaw = item.statusRaw
            isArchived = item.isArchived
            completedAt = item.completedAt
            waitingUntil = item.waitingUntil
            pinnedDay = item.pinnedDay
            reminderAt = item.reminderAt
        }
    }

    private func restore(_ snapshot: Snapshot, toItemWithID itemID: UUID) {
        // Undo can be tapped after the item was deleted elsewhere; then there is nothing to restore.
        guard let item = self.item(id: itemID) else { return }
        item.statusRaw = snapshot.statusRaw
        item.isArchived = snapshot.isArchived
        item.completedAt = snapshot.completedAt
        item.waitingUntil = snapshot.waitingUntil
        item.pinnedDay = snapshot.pinnedDay
        try? touchAndSave(item)
        // The reminder was cancelled by the action being undone; put it back if it is still in the future.
        if let date = snapshot.reminderAt, date > now() {
            Task { _ = await self.setReminder(item, at: date) }
        }
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
