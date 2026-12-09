import Foundation
import Speech

/// Speech-to-text for a saved recording. Runs only when the user asks for it.
enum Transcriber {
    struct Capability: Equatable {
        var isSupported: Bool
        var onDevice: Bool
    }

    /// For the given locale (use Locale(identifier: "he-IL") for Hebrew UI, "en-US" otherwise).
    static func capability(for locale: Locale) -> Capability {
        guard let recognizer = SFSpeechRecognizer(locale: locale) else {
            return Capability(isSupported: false, onDevice: false)
        }
        return Capability(isSupported: true, onDevice: recognizer.supportsOnDeviceRecognition)
    }

    /// The language to transcribe in when the caller has nothing better to go on. Hebrew whenever the person
    /// uses Hebrew at all (one of the device's preferred languages, or the app's language), because a Hebrew
    /// speaker with an English phone still records in Hebrew; otherwise the current locale.
    static func preferredLocale() -> Locale {
        let hebrew = Locale(identifier: "he-IL")
        let usesHebrew = Locale.preferredLanguages.contains { isHebrew($0) }
            || isHebrew(Bundle.main.preferredLocalizations.first ?? "")
        return usesHebrew ? hebrew : Locale.current
    }

    /// "he", "he-IL", "he_IL" and the legacy code "iw".
    static func isHebrew(_ identifier: String) -> Bool {
        let lower = identifier.lowercased()
        return lower == "he" || lower.hasPrefix("he-") || lower.hasPrefix("he_")
            || lower == "iw" || lower.hasPrefix("iw-") || lower.hasPrefix("iw_")
    }

    enum Failure: Error { case notAuthorized, unavailable, failed }

    /// Requests speech authorization in context. If capability.onDevice is false the audio goes to Apple's
    /// servers: the UI must say so BEFORE calling this.
    static func transcribe(fileURL: URL, locale: Locale) async throws -> String {
        let status = await requestAuthorization()
        guard status == .authorized else { throw Failure.notAuthorized }

        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            throw Failure.unavailable
        }

        let request = SFSpeechURLRecognitionRequest(url: fileURL)
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        let job = RecognitionJob(recognizer: recognizer)
        let text: String = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
                job.start(request: request, continuation: continuation)
            }
        } onCancel: {
            job.cancel()
        }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw Failure.failed }
        return trimmed
    }

    private static func requestAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }
}

/// Keeps the recognizer and task alive and guarantees the continuation is resumed exactly once,
/// whatever order the callbacks and a cancellation arrive in.
private final class RecognitionJob: @unchecked Sendable {
    private let recognizer: SFSpeechRecognizer
    private let lock = NSLock()
    private var continuation: CheckedContinuation<String, Error>?
    private var task: SFSpeechRecognitionTask?
    private var isCancelled = false

    init(recognizer: SFSpeechRecognizer) {
        self.recognizer = recognizer
    }

    func start(request: SFSpeechURLRecognitionRequest, continuation: CheckedContinuation<String, Error>) {
        lock.lock()
        if isCancelled {
            lock.unlock()
            continuation.resume(throwing: Transcriber.Failure.failed)
            return
        }
        self.continuation = continuation
        lock.unlock()

        let newTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            if let result, result.isFinal {
                self.finish(.success(result.bestTranscription.formattedString))
            } else if error != nil {
                self.finish(.failure(Transcriber.Failure.failed))
            }
        }

        lock.lock()
        task = newTask
        let cancelNow = isCancelled
        lock.unlock()
        if cancelNow { newTask.cancel() }
    }

    func cancel() {
        lock.lock()
        isCancelled = true
        let current = task
        lock.unlock()
        current?.cancel()
        finish(.failure(Transcriber.Failure.failed))
    }

    private func finish(_ result: Result<String, Error>) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(with: result)
    }
}
