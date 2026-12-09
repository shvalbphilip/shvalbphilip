import Foundation
import Vision

/// On-device text recognition for a saved image. The image is always kept; this only adds searchable text.
enum TextRecognizer {
    /// Runtime query of Vision's supported languages (no hardcoded answer).
    static func supportsHebrew() -> Bool { hebrewLanguageIdentifier() != nil }

    /// Vision's own identifier for Hebrew on this system, if it reads Hebrew at all.
    static func hebrewLanguageIdentifier() -> String? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        guard let languages = try? request.supportedRecognitionLanguages() else { return nil }
        return languages.first { identifier in
            let lower = identifier.lowercased()
            return lower == "he" || lower.hasPrefix("he-") || lower.hasPrefix("he_")
        }
    }

    /// Below this, a line is more likely a misreading than text. Used only when Hebrew is not supported:
    /// Hebrew letters are then "read" as Latin look-alikes, with low confidence.
    static let minimumConfidenceWithoutHebrew: Float = 0.5

    /// Keeps what can be trusted. With Hebrew support everything recognised is kept. Without it,
    /// low-confidence lines are dropped, and if the image as a whole reads poorly nothing is returned,
    /// so junk never ends up shown, searched or sent anywhere as "the text of the image".
    static func trustedText(from lines: [(text: String, confidence: Float)], hebrewSupported: Bool) -> String? {
        var kept = lines
        if !hebrewSupported {
            guard !lines.isEmpty else { return nil }
            let mean = lines.reduce(Float(0)) { $0 + $1.confidence } / Float(lines.count)
            guard mean >= minimumConfidenceWithoutHebrew else { return nil }
            kept = lines.filter { $0.confidence >= minimumConfidenceWithoutHebrew }
        }
        let text = kept.map { $0.text }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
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
                let hebrew = hebrewLanguageIdentifier()
                if let hebrew {
                    // Hebrew first, English as the second script that commonly shares a screenshot.
                    request.recognitionLanguages = [hebrew, "en-US"]
                }

                let handler = VNImageRequestHandler(data: imageData, options: [:])
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(returning: nil)
                    return
                }

                let observations: [VNRecognizedTextObservation] = request.results ?? []
                let lines: [(text: String, confidence: Float)] = observations.compactMap { observation in
                    guard let best = observation.topCandidates(1).first else { return nil }
                    return (text: best.string, confidence: best.confidence)
                }
                continuation.resume(returning: trustedText(from: lines, hebrewSupported: hebrew != nil))
            }
        }
    }
}
