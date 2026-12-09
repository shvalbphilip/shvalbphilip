import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

/// One shared image, already downsampled (the extension has a tight memory limit).
struct SharedImage: Identifiable {
    let id = UUID()
    /// JPEG data that is written to the shared container.
    let jpeg: Data
    /// Small preview for the sheet.
    let thumbnail: UIImage?
}

/// What the host app handed over.
struct SharedContent {
    var text: String = ""
    var url: URL?
    var images: [SharedImage] = []
}

/// Reads the extension's input items. No network: only what the host app provides.
enum ShareLoader {
    static let maxImages = 5
    private static let maxPixelSize: CGFloat = 2000
    private static let thumbnailPixelSize: CGFloat = 320

    static func load(from items: [NSExtensionItem]) async -> SharedContent {
        var content = SharedContent()
        var textParts: [String] = []

        func addText(_ candidate: String?) {
            guard let candidate else { return }
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !textParts.contains(trimmed) else { return }
            textParts.append(trimmed)
        }

        for item in items {
            addText(item.attributedContentText?.string)

            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                    // One at a time, so only a single full-size image is ever being decoded.
                    guard content.images.count < maxImages else { continue }
                    if let jpeg = await loadImage(from: provider) {
                        content.images.append(SharedImage(jpeg: jpeg, thumbnail: thumbnail(from: jpeg)))
                    }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    guard content.url == nil else { continue }
                    if let url = await loadURL(from: provider), !url.isFileURL {
                        content.url = url
                    }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                    addText(await loadText(from: provider))
                }
            }
        }

        // The link is kept in its own field; do not repeat it as the note.
        if let link = content.url?.absoluteString {
            textParts.removeAll { $0 == link }
        }
        content.text = textParts.joined(separator: "\n")
        return content
    }

    // MARK: Text and links

    private static func loadURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { (continuation: CheckedContinuation<URL?, Never>) in
            provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                var result: URL?
                if let url = item as? URL {
                    result = url
                } else if let data = item as? Data {
                    result = URL(dataRepresentation: data, relativeTo: nil)
                } else if let string = item as? String {
                    result = URL(string: string.trimmingCharacters(in: .whitespacesAndNewlines))
                }
                continuation.resume(returning: result)
            }
        }
    }

    private static func loadText(from provider: NSItemProvider) async -> String? {
        await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, _ in
                var result: String?
                if let string = item as? String {
                    result = string
                } else if let attributed = item as? NSAttributedString {
                    result = attributed.string
                } else if let data = item as? Data {
                    result = String(data: data, encoding: .utf8)
                } else if let url = item as? URL, url.isFileURL {
                    result = try? String(contentsOf: url, encoding: .utf8)
                }
                continuation.resume(returning: result)
            }
        }
    }

    // MARK: Images

    /// Downsampled JPEG. Prefers a file representation (never loads the original into memory);
    /// the temporary file only exists inside the completion handler, so the work happens there.
    private static func loadImage(from provider: NSItemProvider) async -> Data? {
        await withCheckedContinuation { (continuation: CheckedContinuation<Data?, Never>) in
            _ = provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, _ in
                if let url, let jpeg = downsampledJPEG(fileURL: url) {
                    continuation.resume(returning: jpeg)
                    return
                }
                _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    let jpeg = data.flatMap { downsampledJPEG(data: $0) }
                    continuation.resume(returning: jpeg)
                }
            }
        }
    }

    private static var sourceOptions: CFDictionary {
        [kCGImageSourceShouldCache: false] as CFDictionary
    }

    private static func downsampledJPEG(fileURL: URL) -> Data? {
        guard let source = CGImageSourceCreateWithURL(fileURL as CFURL, sourceOptions) else { return nil }
        return jpeg(from: source, maxPixelSize: maxPixelSize)
    }

    private static func downsampledJPEG(data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        return jpeg(from: source, maxPixelSize: maxPixelSize)
    }

    private static func downsampledImage(from source: CGImageSource, maxPixelSize: CGFloat) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func jpeg(from source: CGImageSource, maxPixelSize: CGFloat) -> Data? {
        guard let image = downsampledImage(from: source, maxPixelSize: maxPixelSize) else { return nil }
        return UIImage(cgImage: image).jpegData(compressionQuality: 0.82)
    }

    private static func thumbnail(from jpeg: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(jpeg as CFData, sourceOptions),
              let image = downsampledImage(from: source, maxPixelSize: thumbnailPixelSize) else { return nil }
        return UIImage(cgImage: image)
    }
}
