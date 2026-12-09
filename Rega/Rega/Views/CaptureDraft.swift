import SwiftUI
import PhotosUI
import UIKit

/// Unsaved material being collected (new item, or new material for an existing item).
@MainActor
@Observable
final class CaptureDraft {
    struct Photo: Identifiable {
        let id = UUID()
        let data: Data
        let thumbnail: UIImage?
    }

    static let maxPhotos = 5

    var text = ""
    var photos: [Photo] = []
    var clip: RecordedClip?
    var pickerItems: [PhotosPickerItem] = []
    var isLoadingPhotos = false
    var photoLoadFailed = false
    let recorder = AudioRecorder()
    let player = AudioPlayer()

    var hasContent: Bool {
        !text.trimmed.isEmpty || !photos.isEmpty || clip != nil || recorder.state == .recording
    }

    var canAddPhotos: Bool { photos.count < Self.maxPhotos }

    /// Reads the picked images, scales them down and re-encodes as JPEG off the main thread.
    func loadPickedPhotos() async {
        let items = pickerItems
        guard !items.isEmpty else { return }
        pickerItems = []
        isLoadingPhotos = true
        photoLoadFailed = false
        for item in items where photos.count < Self.maxPhotos {
            guard let raw = try? await item.loadTransferable(type: Data.self) else {
                photoLoadFailed = true
                continue
            }
            let prepared = await Task.detached(priority: .userInitiated) {
                CaptureImageTools.prepare(raw)
            }.value
            if let prepared {
                photos.append(Photo(data: prepared.data, thumbnail: prepared.thumbnail))
            } else {
                photoLoadFailed = true
            }
        }
        isLoadingPhotos = false
    }

    /// If a recording is still running, close it so it is part of what gets saved.
    func finishRecordingIfNeeded() {
        // `.failed` still holds what was recorded before an interruption.
        guard recorder.state == .recording || recorder.state == .failed else { return }
        if let result = recorder.stop() {
            clip = RecordedClip(fileURL: result.fileURL, duration: result.duration)
        }
    }

    /// The store moves the audio file into place and removes it if the save fails. Saving from a copy keeps
    /// the user's recording available for another try.
    func stagedAudio() -> (url: URL, duration: Double, isCopy: Bool)? {
        guard let clip else { return nil }
        let ext = clip.fileURL.pathExtension.isEmpty ? "m4a" : clip.fileURL.pathExtension
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("staged-\(UUID().uuidString).\(ext)")
        if (try? FileManager.default.copyItem(at: clip.fileURL, to: copy)) != nil {
            return (copy, clip.duration, true)
        }
        return (clip.fileURL, clip.duration, false)
    }

    func audioWasSaved() {
        player.stop()
        if let clip { try? FileManager.default.removeItem(at: clip.fileURL) }
        clip = nil
    }

    func audioSaveFailed(staged: (url: URL, duration: Double, isCopy: Bool)?) {
        guard let staged else { return }
        if staged.isCopy { try? FileManager.default.removeItem(at: staged.url) }
        if let clip, !FileManager.default.fileExists(atPath: clip.fileURL.path) { self.clip = nil }
    }

    /// Cancel: stop recording and remove temporary files.
    func discard() {
        player.stop()
        recorder.cancel()
        if let clip { try? FileManager.default.removeItem(at: clip.fileURL) }
        clip = nil
        photos = []
        pickerItems = []
    }
}

enum CaptureImageTools {
    /// Max ~2000 px on the long side, JPEG. Returns nil if the data is not a readable image.
    static func prepare(_ data: Data) -> (data: Data, thumbnail: UIImage?)? {
        guard let full = SourceImageLoader.downsampled(data: data, maxPixel: 2000),
              let jpeg = full.jpegData(compressionQuality: 0.85) else { return nil }
        return (jpeg, SourceImageLoader.downsampled(data: jpeg, maxPixel: 300))
    }
}

/// Best-effort text recognition for images that were just saved. Never blocks saving.
enum SourceOCR {
    @MainActor
    static func recognizeLater(_ entries: [SourceEntry]) {
        for entry in entries where entry.kind == .image {
            guard let url = entry.fileURL else { continue }
            Task { @MainActor in
                let data = await Task.detached(priority: .utility) { try? Data(contentsOf: url) }.value
                guard let data, let found = await TextRecognizer.recognize(imageData: data),
                      !found.trimmed.isEmpty, !entry.isDeleted, let context = entry.modelContext else { return }
                entry.ocrText = found
                try? context.save()
            }
        }
    }
}

// MARK: Shared pieces of the capture UI

/// Duration chips: 5 / 10 / 25 / no duration. Nothing is preselected unless the user already chose it.
struct CaptureDurationChips: View {
    @Binding var minutes: Int?
    var identifier = "capture.minutes"

    private var options: [Int] {
        var base = [5, 10, 25]
        if let minutes, !base.contains(minutes) { base.append(minutes) }
        return base.sorted()
    }

    var body: some View {
        ItemFlowLayout(spacing: Theme.Space.s) {
            ForEach(options, id: \.self) { value in
                ChipButton(title: "\(value) דק׳", isSelected: minutes == value) { minutes = value }
                    .accessibilityIdentifier("\(identifier).\(value)")
            }
            ChipButton(title: "בלי משך", isSelected: minutes == nil) { minutes = nil }
                .accessibilityIdentifier("\(identifier).none")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }
}

/// Photo picker button. The system picker needs no photo-library permission.
struct CapturePhotoButton: View {
    @Bindable var draft: CaptureDraft

    var body: some View {
        PhotosPicker(selection: $draft.pickerItems,
                     maxSelectionCount: max(1, CaptureDraft.maxPhotos - draft.photos.count),
                     matching: .images) {
            Image(systemName: "photo")
                .font(.title3)
                .foregroundStyle(Theme.Colors.textPrimary)
                .frame(minWidth: Theme.minTap, minHeight: Theme.minTap)
                .background(Theme.Colors.surface, in: Circle())
                .overlay(Circle().strokeBorder(Theme.Colors.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(!draft.canAddPhotos)
        .opacity(draft.canAddPhotos ? 1 : 0.45)
        .accessibilityLabel(Text("הוספת תמונה"))
        .accessibilityIdentifier("capture.photo")
        .onChange(of: draft.pickerItems.count) { _, count in
            if count > 0 { Task { await draft.loadPickedPhotos() } }
        }
    }
}

/// Thumbnails of the picked photos, each with a remove button.
struct CapturePhotoStrip: View {
    let draft: CaptureDraft

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            if !draft.photos.isEmpty || draft.isLoadingPhotos {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Space.s) {
                        ForEach(draft.photos) { photo in
                            thumbnail(photo)
                        }
                        if draft.isLoadingPhotos {
                            ProgressView().frame(width: 72, height: 72)
                        }
                    }
                }
            }
            if draft.photoLoadFailed {
                Text("לא הצלחנו לטעון תמונה אחת או יותר. אפשר לנסות לבחור שוב.")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
    }

    private func thumbnail(_ photo: CaptureDraft.Photo) -> some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if let image = photo.thumbnail {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Theme.Colors.border
                }
            }
            .frame(width: 88, height: 88)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous))
            .accessibilityLabel(Text("תמונה"))
            Button {
                draft.photos.removeAll { $0.id == photo.id }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(Theme.Colors.textPrimary, Theme.Colors.surface)
                    .frame(width: 44, height: 44, alignment: .topTrailing)
                    .padding(Theme.Space.xs)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("הסרת התמונה"))
        }
    }
}
