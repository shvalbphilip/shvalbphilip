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
