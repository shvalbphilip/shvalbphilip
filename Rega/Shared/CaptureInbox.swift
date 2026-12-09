import Foundation

/// Compiled into both the app and the share extension.
enum AppGroup {
    static let identifier = "group.app.rega.Rega"

    /// Shared container. Nil when the App Group entitlement is missing (e.g. a build without signing).
    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
    }

    static var inboxURL: URL? { containerURL?.appendingPathComponent("Inbox", isDirectory: true) }
}

/// What the share extension hands to the app. One capture = one folder named by `id`.
struct CapturePayload: Codable, Equatable {
    struct Attachment: Codable, Equatable {
        enum Kind: String, Codable { case image }
        var kind: Kind
        /// File name inside the capture folder.
        var fileName: String
    }

    /// Stable id, created once by the extension. The app refuses to import the same id twice.
    var id: String
    var createdAt: Date
    var text: String
    var urlString: String?
    /// Optional next step typed in the extension.
    var nextStep: String
    var attachments: [Attachment]

    init(id: String = UUID().uuidString, createdAt: Date = .now, text: String = "", urlString: String? = nil,
         nextStep: String = "", attachments: [Attachment] = []) {
        self.id = id
        self.createdAt = createdAt
        self.text = text
        self.urlString = urlString
        self.nextStep = nextStep
        self.attachments = attachments
    }
}

enum CaptureInboxError: Error {
    case noSharedContainer
    case nothingToSave
}

/// File-based hand-off. No network, no model, no database shared across processes:
/// the extension writes a folder, the app reads it later.
struct CaptureInbox {
    static let payloadFileName = "payload.json"
    let root: URL
    private let fm = FileManager.default

    init(root: URL) { self.root = root }

    /// The real inbox in the App Group container.
    static func shared() throws -> CaptureInbox {
        guard let url = AppGroup.inboxURL else { throw CaptureInboxError.noSharedContainer }
        return CaptureInbox(root: url)
    }

    /// Writes the capture atomically: everything goes into a hidden staging folder which is then renamed.
    /// A reader therefore sees either the complete capture or nothing. Throws if anything fails,
    /// so the caller can say "saved" only after this returns.
    func write(_ payload: CapturePayload, files: [String: Data]) throws {
        let hasContent = !payload.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || payload.urlString != nil || !payload.attachments.isEmpty
        guard hasContent else { throw CaptureInboxError.nothingToSave }
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let staging = root.appendingPathComponent(Self.stagingPrefix + payload.id, isDirectory: true)
        let final = folder(for: payload.id)
        try? fm.removeItem(at: staging)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        do {
            for (name, data) in files {
                try data.write(to: staging.appendingPathComponent(name), options: .atomic)
            }
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(payload).write(to: staging.appendingPathComponent(Self.payloadFileName), options: .atomic)
            if fm.fileExists(atPath: final.path) { try fm.removeItem(at: final) }
            try fm.moveItem(at: staging, to: final)
        } catch {
            try? fm.removeItem(at: staging)
            throw error
        }
    }

    /// Complete captures waiting for import, oldest first. Staging folders and unreadable folders are skipped.
    func pending() -> [CapturePayload] {
        guard let names = try? fm.contentsOfDirectory(atPath: root.path) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return names
            .filter { !$0.hasPrefix(".") }
            .compactMap { name -> CapturePayload? in
                let file = root.appendingPathComponent(name).appendingPathComponent(Self.payloadFileName)
                guard let data = try? Data(contentsOf: file) else { return nil }
                return try? decoder.decode(CapturePayload.self, from: data)
            }
            .sorted { $0.createdAt < $1.createdAt }
    }

    static let stagingPrefix = ".staging-"

    /// Removes staging folders left behind by a write that never finished (the extension was killed).
    /// Only folders older than `age` go, so a write in progress is never touched. Returns how many were removed.
    @discardableResult
    func removeStaleStaging(olderThan age: TimeInterval = 600, now: Date = Date()) -> Int {
        guard let names = try? fm.contentsOfDirectory(atPath: root.path) else { return 0 }
        var removed = 0
        for name in names where name.hasPrefix(Self.stagingPrefix) {
            let url = root.appendingPathComponent(name, isDirectory: true)
            guard let attributes = try? fm.attributesOfItem(atPath: url.path),
                  let modified = attributes[.modificationDate] as? Date,
                  now.timeIntervalSince(modified) > age else { continue }
            if (try? fm.removeItem(at: url)) != nil { removed += 1 }
        }
        return removed
    }

    func folder(for id: String) -> URL { root.appendingPathComponent(id, isDirectory: true) }

    func fileURL(_ fileName: String, in id: String) -> URL { folder(for: id).appendingPathComponent(fileName) }

    func remove(_ id: String) { try? fm.removeItem(at: folder(for: id)) }
}
