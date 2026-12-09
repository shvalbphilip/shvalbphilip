import Foundation

/// Turns captures written by the share extension into items.
/// Idempotent: a capture id that already has an item is never imported again, and the capture folder
/// is removed only after the item was saved. A crash between the two steps therefore costs nothing:
/// the next run sees the existing item and just cleans up the folder.
@MainActor
struct InboxImporter {
    let store: ItemStore
    let inbox: CaptureInbox

    /// Returns how many new items were created.
    @discardableResult
    func importAll() -> Int {
        inbox.removeStaleStaging()
        var created = 0
        for payload in inbox.pending() {
            if store.item(captureID: payload.id) != nil {
                inbox.remove(payload.id)
                continue
            }
            do {
                let didCreate = try importOne(payload)
                inbox.remove(payload.id)
                if didCreate { created += 1 }
            } catch {
                // Leave the capture in place; it is retried on the next launch or foreground.
                continue
            }
        }
        return created
    }

    /// Returns false when the capture held nothing that could become an item (it is then dropped).
    private func importOne(_ payload: CapturePayload) throws -> Bool {
        var sources: [NewSource] = []
        let text = payload.text.trimmed
        let link = payload.urlString.flatMap(URL.init(string:))
        if let link {
            sources.append(.link(link, caption: text))
        } else if !text.isEmpty, payload.attachments.isEmpty {
            sources.append(.text(text))
        }
        for (index, attachment) in payload.attachments.enumerated() {
            let fileURL = inbox.fileURL(attachment.fileName, in: payload.id)
            // A missing file must not block the rest of the capture forever.
            guard FileManager.default.fileExists(atPath: fileURL.path) else { continue }
            // A file that is there but cannot be read right now: keep the whole capture and try again later,
            // instead of creating the item without it and deleting the only copy.
            let data = try Data(contentsOf: fileURL)
            let ext = fileURL.pathExtension.isEmpty ? "jpg" : fileURL.pathExtension
            sources.append(.image(data, fileExtension: ext, caption: index == 0 && link == nil ? text : ""))
        }
        if sources.isEmpty, !text.isEmpty { sources.append(.text(text)) }
        guard !sources.isEmpty else {
            // Nothing readable is left (text-less capture whose files are gone): drop it instead of retrying forever.
            return false
        }
        try store.create(title: Self.title(for: payload), sources: sources, nextStep: payload.nextStep,
                         captureID: payload.id, createdAt: payload.createdAt)
        return true
    }

    /// A plain title from what was shared. No guessing: first line of the text, else the link's host, else a generic label.
    static func title(for payload: CapturePayload) -> String {
        let firstLine = payload.text.trimmed.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        if !firstLine.isEmpty { return String(firstLine.prefix(80)) }
        if let host = payload.urlString.flatMap(URL.init(string:))?.host() { return host }
        return payload.attachments.isEmpty ? String(localized: "פריט ששותף") : String(localized: "תמונה ששותפה")
    }
}
