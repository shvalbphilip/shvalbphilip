import SwiftUI
import PhotosUI

/// Adds more original material (text, link, photos, a recording) to an existing item.
struct AddSourceSheet: View {
    let item: Item
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft = CaptureDraft()
    @State private var failed = false
    @State private var didFinish = false
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var bound = draft
        ItemSheetScaffold(title: "להוסיף חומר", closeTitle: "ביטול", hasUnsavedInput: draft.hasContent) {
            TextField("טקסט או קישור", text: $bound.text, axis: .vertical)
                .lineLimit(3...)
                .focused($focused)
                .regaField()
                .accessibilityIdentifier("addSource.text")
            CapturePhotoStrip(draft: draft)
        } bottomBar: {
            RecordingControl(recorder: draft.recorder, player: draft.player, clip: $bound.clip)
            ItemInlineError(isVisible: failed)
            HStack(spacing: Theme.Space.m) {
                CapturePhotoButton(draft: draft)
                RecordingTrigger(recorder: draft.recorder, clip: $bound.clip)
                Button("הוספה") { save() }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!draft.hasContent || draft.isLoadingPhotos)
                    .accessibilityIdentifier("addSource.save")
            }
        }
        .onAppear { focused = true }
        .onChange(of: draft.hasContent) { _, hasContent in model.hasOpenDraft = hasContent }
        .onDisappear {
            if !didFinish { draft.discard() }
            model.hasOpenDraft = false
            model.routePendingOpen()
        }
    }

    private func add(_ source: NewSource, into added: inout [SourceEntry]) throws {
        let entry = try model.store.addSource(source, to: item)
        added.append(entry)
    }

    /// Adds piece by piece and removes each piece from the draft once it is stored,
    /// so a retry after a failure never duplicates what already went in.
    private func save() {
        draft.finishRecordingIfNeeded()
        guard draft.hasContent else { return }
        var added: [SourceEntry] = []
        var stagedAudio: (url: URL, duration: Double, isCopy: Bool)?
        do {
            let text = draft.text
            if !text.trimmed.isEmpty {
                if let url = TextHintParser.parse(text).firstURL {
                    try add(.link(url, caption: text), into: &added)
                } else {
                    try add(.text(text), into: &added)
                }
                draft.text = ""
            }
            while let photo = draft.photos.first {
                try add(.image(photo.data, fileExtension: "jpg", caption: ""), into: &added)
                draft.photos.removeFirst()
            }
            stagedAudio = draft.stagedAudio()
            if let staged = stagedAudio {
                try add(.audio(fileURL: staged.url, duration: staged.duration, caption: ""), into: &added)
                draft.audioWasSaved()
            }
            didFinish = true
            SourceOCR.recognizeLater(added)
            model.hapticSuccess()
            model.say(String(localized: "נוסף לפריט"))
            dismiss()
        } catch {
            draft.audioSaveFailed(staged: stagedAudio)
            SourceOCR.recognizeLater(added)
            failed = true
        }
    }
}
