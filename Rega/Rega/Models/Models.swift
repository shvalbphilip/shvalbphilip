import Foundation
import SwiftData

enum ItemStatus: String, CaseIterable {
    case active, waiting, done
}

enum SourceKind: String {
    case text, link, image, audio
}

enum NoteKind: String {
    /// Something the user decided ("החלטתי…").
    case decision
    /// A line the user left when stopping ("איפה עצרתי").
    case stoppedAt
    /// A next step that was completed; `text` holds the step as it was worded.
    case stepDone
    /// Free note attached later.
    case note
}

/// One thing the user wants to come back to. Enums are stored as raw strings so predicates can filter on them.
@Model
final class Item {
    @Attribute(.unique) var id: UUID
    /// Stable id of the capture that created this item (share extension). Used to import without duplicates.
    var captureID: String?
    var title: String
    var statusRaw: String
    /// Kept for reading only: never recommended, needs no next step.
    var isReference: Bool
    var isArchived: Bool
    /// Empty string means no next step is set.
    var nextStep: String
    /// Duration of the next step in minutes, only as the user set or confirmed it.
    var nextStepMinutes: Int?
    /// Start of the day the user pinned this item to.
    var pinnedDay: Date?
    /// A date the user confirmed. Never filled from a guess.
    var dueDate: Date?
    var waitingUntil: Date?
    /// Fire date of the scheduled local notification, if any.
    var reminderAt: Date?
    var createdAt: Date
    var updatedAt: Date
    var completedAt: Date?
    /// Sample content, shown with a label and removable in one action.
    var isDemo: Bool

    @Relationship(deleteRule: .cascade, inverse: \SourceEntry.item) var sources: [SourceEntry] = []
    @Relationship(deleteRule: .cascade, inverse: \ProgressNote.item) var notes: [ProgressNote] = []

    init(title: String, isReference: Bool = false, captureID: String? = nil, now: Date = .now) {
        self.id = UUID()
        self.captureID = captureID
        self.title = title
        self.statusRaw = ItemStatus.active.rawValue
        self.isReference = isReference
        self.isArchived = false
        self.nextStep = ""
        self.createdAt = now
        self.updatedAt = now
        self.isDemo = false
    }

    var status: ItemStatus {
        get { ItemStatus(rawValue: statusRaw) ?? .active }
        set { statusRaw = newValue.rawValue }
    }

    var hasNextStep: Bool { !nextStep.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Relationship arrays are unordered; always read through these.
    var sortedSources: [SourceEntry] { sources.sorted { $0.createdAt < $1.createdAt } }
    var sortedNotes: [ProgressNote] { notes.sorted { $0.createdAt > $1.createdAt } }

    /// The newest "decided" / "stopped at" line: what the detail screen shows under "איפה עצרתי".
    var latestMarker: ProgressNote? {
        sortedNotes.first { $0.kind == .decision || $0.kind == .stoppedAt }
    }

    /// The newest decision and the newest "stopped at" line are shown side by side, so one never hides the other.
    var latestDecision: ProgressNote? { sortedNotes.first { $0.kind == .decision } }
    var latestStop: ProgressNote? { sortedNotes.first { $0.kind == .stoppedAt } }

    var reminderIdentifier: String { "item-\(id.uuidString)" }
}

/// Original material exactly as the user gave it. Never rewritten by suggestions.
@Model
final class SourceEntry {
    @Attribute(.unique) var id: UUID
    var kindRaw: String
    /// Text source, or the user's caption for a link / image / recording.
    var text: String
    var urlString: String?
    /// File name inside `MediaStore.directory` for image and audio sources.
    var fileName: String?
    /// Text recognised in an image. Machine output, shown as such.
    var ocrText: String?
    /// Transcript of a recording. Machine output, shown as such and editable.
    var transcript: String?
    var durationSeconds: Double?
    var createdAt: Date
    var item: Item?

    init(kind: SourceKind, text: String = "", urlString: String? = nil, fileName: String? = nil, now: Date = .now) {
        self.id = UUID()
        self.kindRaw = kind.rawValue
        self.text = text
        self.urlString = urlString
        self.fileName = fileName
        self.createdAt = now
    }

    var kind: SourceKind { SourceKind(rawValue: kindRaw) ?? .text }
    var url: URL? { urlString.flatMap(URL.init(string:)) }
    var fileURL: URL? { fileName.map { MediaStore.url(for: $0) } }
}

@Model
final class ProgressNote {
    @Attribute(.unique) var id: UUID
    var kindRaw: String
    var text: String
    var createdAt: Date
    var item: Item?

    init(kind: NoteKind, text: String, now: Date = .now) {
        self.id = UUID()
        self.kindRaw = kind.rawValue
        self.text = text
        self.createdAt = now
    }

    var kind: NoteKind { NoteKind(rawValue: kindRaw) ?? .note }
}

enum RegaSchema {
    static let models: [any PersistentModel.Type] = [Item.self, SourceEntry.self, ProgressNote.self]

    static func container(inMemory: Bool = false) throws -> ModelContainer {
        // The database stays in the app's own sandbox. Without `.none` SwiftData would move it into the App Group
        // container as soon as the entitlement exists; the share extension hands over files and never opens the database.
        let config = ModelConfiguration("Rega", isStoredInMemoryOnly: inMemory, groupContainer: .none, cloudKitDatabase: .none)
        return try ModelContainer(for: Item.self, SourceEntry.self, ProgressNote.self, configurations: config)
    }
}
