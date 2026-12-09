import SwiftUI
import UIKit
import ImageIO

/// One piece of original material, shown exactly as the user gave it.
/// `compact` is the small preview used inside a card; the full form is used on the item screen.
struct SourceRow: View {
    let entry: SourceEntry
    let compact: Bool

    var body: some View {
        switch entry.kind {
        case .text:
            Text(entry.text)
                .font(Theme.Fonts.body)
                .foregroundStyle(Theme.Colors.textPrimary)
                .lineLimit(compact ? 3 : nil)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .link:
            LinkSourceView(entry: entry, compact: compact)
        case .image:
            ImageSourceView(entry: entry, compact: compact)
        case .audio:
            AudioSourceView(entry: entry, compact: compact)
        }
    }
}

enum SourceFormat {
    static func duration(_ seconds: Double) -> String {
        Duration.seconds(max(0, seconds.rounded())).formatted(.time(pattern: .minuteSecond))
    }
}

/// Image decoding helpers. Safe to call off the main thread.
enum SourceImageLoader {
    static func downsampled(url: URL, maxPixel: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return image(from: source, maxPixel: maxPixel)
    }

    static func downsampled(data: Data, maxPixel: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return image(from: source, maxPixel: maxPixel)
    }

    private static func image(from source: CGImageSource, maxPixel: Int) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

// MARK: Link

private struct LinkSourceView: View {
    let entry: SourceEntry
    let compact: Bool

    private var caption: String {
        let text = entry.text.trimmed
        if let url = entry.url, text == url.absoluteString { return "" }
        return text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            if let url = entry.url {
                if compact {
                    label(for: url)
                } else {
                    Link(destination: url) { label(for: url) }
                        .accessibilityHint(Text("נפתח בדפדפן"))
                }
            } else if let raw = entry.urlString, !raw.isEmpty {
                Text(raw)
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
            }
            if !caption.isEmpty {
                Text(caption)
                    .font(Theme.Fonts.body)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .lineLimit(compact ? 2 : nil)
                    .textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func label(for url: URL) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.s) {
            Image(systemName: "link")
                .foregroundStyle(Theme.Colors.action)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                if let host = url.host(), !host.isEmpty {
                    Text(host)
                        .font(Theme.Fonts.label)
                        .foregroundStyle(Theme.Colors.action)
                        .lineLimit(1)
                }
                Text(url.absoluteString)
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, minHeight: compact ? 0 : 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// MARK: Image

private struct ImageSourceView: View {
    let entry: SourceEntry
    let compact: Bool
    @State private var image: UIImage?
    @State private var isMissing = false
    @State private var showViewer = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            if let image {
                if compact {
                    thumbnail(image)
                } else {
                    Button { showViewer = true } label: { thumbnail(image) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("תמונה"))
                        .accessibilityHint(Text("הצגה במסך מלא"))
                }
            } else if isMissing {
                Label("התמונה לא נמצאה", systemImage: "photo")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            } else {
                RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
                    .fill(Theme.Colors.border.opacity(0.4))
                    .frame(height: compact ? 96 : 160)
                    .accessibilityHidden(true)
            }
            if !entry.text.trimmed.isEmpty {
                Text(entry.text)
                    .font(Theme.Fonts.body)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .lineLimit(compact ? 2 : nil)
            }
            if !compact, let recognized = entry.ocrText, !recognized.trimmed.isEmpty {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    SectionLabel(title: "טקסט שזוהה בתמונה (אוטומטי)", systemImage: "text.viewfinder")
                    Text(recognized)
                        .font(Theme.Fonts.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .textSelection(.enabled)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: entry.fileName) { await load() }
        .fullScreenCover(isPresented: $showViewer) {
            if let url = entry.fileURL { SourceImageViewer(url: url) }
        }
    }

    @ViewBuilder
    private func thumbnail(_ image: UIImage) -> some View {
        if compact {
            Color.clear
                .frame(height: 96)
                .frame(maxWidth: .infinity)
                .overlay(Image(uiImage: image).resizable().scaledToFill())
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous))
                .accessibilityLabel(Text("תמונה"))
        } else {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: 320)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous))
        }
    }

    private func load() async {
        guard let url = entry.fileURL else {
            isMissing = true
            return
        }
        let maxPixel = compact ? 480 : 1400
        let loaded = await Task.detached(priority: .userInitiated) {
            SourceImageLoader.downsampled(url: url, maxPixel: maxPixel)
        }.value
        image = loaded
        isMissing = loaded == nil
    }
}

/// Plain full-screen look at one image, with sharing. No zoom on purpose.
private struct SourceImageViewer: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.Colors.bg.ignoresSafeArea()
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .accessibilityLabel(Text("תמונה"))
                } else {
                    ProgressView()
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("סגירה") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: url) { Label("שיתוף", systemImage: "square.and.arrow.up") }
                }
            }
            .task {
                let fileURL = url
                image = await Task.detached(priority: .userInitiated) {
                    SourceImageLoader.downsampled(url: fileURL, maxPixel: 2600)
                }.value
            }
        }
    }
}

// MARK: Audio

private struct AudioSourceView: View {
    let entry: SourceEntry
    let compact: Bool
    /// One player per screen, injected by the parent with `.environment(player)`, so two rows never play together.
    @Environment(AudioPlayer.self) private var sharedPlayer: AudioPlayer?
    @State private var ownPlayer: AudioPlayer?
    @State private var capability: Transcriber.Capability?
    @State private var isTranscribing = false
    @State private var transcriptionFailed = false
    @State private var confirmSend = false
    @State private var isEditingTranscript = false
    @State private var transcriptDraft = ""

    private var player: AudioPlayer? { sharedPlayer ?? ownPlayer }
    private var fileURL: URL? {
        guard let url = entry.fileURL, FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }
    private var isCurrent: Bool { fileURL != nil && player?.playingURL == fileURL }
    private var isPlaying: Bool { isCurrent && (player?.isPlaying ?? false) }
    private var transcript: String { (entry.transcript ?? "").trimmed }
    private var durationText: String? { entry.durationSeconds.map(SourceFormat.duration) }

    private static var locale: Locale {
        let isHebrew = Bundle.main.preferredLocalizations.first?.hasPrefix("he") ?? true
        return Locale(identifier: isHebrew ? "he-IL" : "en-US")
    }

    var body: some View {
        if compact { compactBody } else { fullBody }
    }

    private var compactBody: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "waveform")
                    .foregroundStyle(Theme.Colors.action)
                    .accessibilityHidden(true)
                Text("הקלטה")
                    .font(Theme.Fonts.label)
                    .foregroundStyle(Theme.Colors.textPrimary)
                if let durationText {
                    Text(durationText)
                        .font(Theme.Fonts.caption.monospacedDigit())
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }
            .accessibilityElement(children: .combine)
            if !entry.text.trimmed.isEmpty {
                Text(entry.text).font(Theme.Fonts.body).foregroundStyle(Theme.Colors.textPrimary).lineLimit(2)
            }
            if !transcript.isEmpty {
                Text(transcript).font(Theme.Fonts.caption).foregroundStyle(Theme.Colors.textSecondary).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var fullBody: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if let url = fileURL {
                HStack(spacing: Theme.Space.m) {
                    Button { play(url) } label: {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.title3)
                            .foregroundStyle(Theme.Colors.onAction)
                            .frame(minWidth: Theme.minTap, minHeight: Theme.minTap)
                            .background(Theme.Colors.action, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isPlaying ? Text("השהיה") : Text("השמעת ההקלטה"))
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        ProgressView(value: min(1, max(0, isCurrent ? (player?.progress ?? 0) : 0)))
                            .tint(Theme.Colors.action)
                            .accessibilityHidden(true)
                        HStack {
                            Text("הקלטה")
                            if let durationText { Text(durationText).monospacedDigit() }
                        }
                        .font(Theme.Fonts.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .accessibilityElement(children: .combine)
                    }
                }
            } else {
                Label("ההקלטה לא נמצאה", systemImage: "waveform")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            if !entry.text.trimmed.isEmpty {
                Text(entry.text).font(Theme.Fonts.body).foregroundStyle(Theme.Colors.textPrimary)
            }
            transcriptArea
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task { capability = Transcriber.capability(for: Self.locale) }
        .alert("ההקלטה תישלח ל־Apple לצורך תמלול", isPresented: $confirmSend) {
            Button("לשלוח ולתמלל") { transcribe() }
            Button("ביטול", role: .cancel) {}
        } message: {
            Text("במכשיר הזה אין תמלול מקומי לשפה הזאת. ההקלטה עצמה נשארת שמורה אצלך.")
        }
    }

    @ViewBuilder
    private var transcriptArea: some View {
        if isEditingTranscript {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                SectionLabel(title: "תמלול אוטומטי", systemImage: "text.quote")
                TextField("תמלול", text: $transcriptDraft, axis: .vertical)
                    .lineLimit(2...)
                    .regaField()
                HStack(spacing: Theme.Space.s) {
                    Button("שמירת התמלול") {
                        entry.transcript = transcriptDraft.trimmed.isEmpty ? nil : transcriptDraft.trimmed
                        try? entry.modelContext?.save()
                        isEditingTranscript = false
                    }
                    .buttonStyle(QuietButtonStyle())
                    Button("ביטול") { isEditingTranscript = false }
                        .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
                }
            }
        } else if !transcript.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                SectionLabel(title: "תמלול אוטומטי", systemImage: "text.quote")
                Text(transcript)
                    .font(Theme.Fonts.body)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .textSelection(.enabled)
                Button("עריכת התמלול") {
                    transcriptDraft = transcript
                    isEditingTranscript = true
                }
                .font(Theme.Fonts.label)
                .frame(minHeight: 44)
            }
        } else if isTranscribing {
            HStack(spacing: Theme.Space.s) {
                ProgressView()
                Text("מתמלל…").font(Theme.Fonts.caption).foregroundStyle(Theme.Colors.textSecondary)
            }
        } else if fileURL != nil {
            if transcriptionFailed {
                Text("התמלול לא הצליח. ההקלטה שמורה ואפשר להשמיע אותה או להוסיף טקסט.")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            if let capability, capability.isSupported {
                Button(transcriptionFailed ? "לנסות שוב לתמלל" : "תמלול") {
                    if capability.onDevice { transcribe() } else { confirmSend = true }
                }
                .buttonStyle(QuietButtonStyle(tint: Theme.Colors.lilac))
            }
        }
    }

    private func play(_ url: URL) {
        if let player {
            player.toggle(url)
        } else {
            let fresh = AudioPlayer()
            ownPlayer = fresh
            fresh.toggle(url)
        }
    }

    private func transcribe() {
        guard let url = fileURL, !isTranscribing else { return }
        isTranscribing = true
        transcriptionFailed = false
        let locale = Self.locale
        Task {
            do {
                let text = try await Transcriber.transcribe(fileURL: url, locale: locale)
                if text.trimmed.isEmpty {
                    transcriptionFailed = true
                } else if entry.modelContext != nil {
                    entry.transcript = text.trimmed
                    try? entry.modelContext?.save()
                }
            } catch {
                transcriptionFailed = true
            }
            isTranscribing = false
        }
    }
}
