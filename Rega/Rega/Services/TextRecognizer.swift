import Foundation
import Vision

/// On-device text recognition for a saved image. The image is always kept; this only adds searchable text.
enum TextRecognizer {
    /// Runtime query of Vision's supported languages (no hardcoded answer).
    static func supportsHebrew() -> Bool {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        guard let languages = try? request.supportedRecognitionLanguages() else { return false }
        return languages.contains { identifier in
            let lower = identifier.lowercased()
            return lower == "he" || lower.hasPrefix("he-") || lower.hasPrefix("he_")
        }
    }

    /// nil when nothing was found or it failed. Never throws.
    static func recognize(imageData: Data) async -> String? {
        guard !imageData.isEmpty else { return nil }
        return await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                request.automaticallyDetectsLanguage = true

                let handler = VNImageRequestHandler(data: imageData, options: [:])
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(returning: nil)
                    return
                }

                let observations: [VNRecognizedTextObservation] = request.results ?? []
                let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                continuation.resume(returning: text.isEmpty ? nil : text)
            }
        }
    }
}
