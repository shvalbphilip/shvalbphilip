import Foundation
import NaturalLanguage
import Observation

struct AISuggestion: Equatable {
    var title: String?
    var nextStep: String?
    var breakdown: [String]
}

enum AIProvider: Equatable { case onDevice, external }

enum OnDeviceAIStatus: Equatable {
    case available, unsupportedLanguage, notEnabled, notReady, deviceNotEligible, requiresNewerOS
}

enum AIError: Error { case noProvider, failed, invalidKey, offline }

/// Optional suggestions. The app is complete without it: nothing here runs unless the user asks,
/// and a suggestion is only ever applied when the user accepts it.
@MainActor @Observable
final class AIService {
    static let shared = AIService()

    /// For the app's current language.
    private(set) var onDeviceStatus: OnDeviceAIStatus = .requiresNewerOS
    private(set) var hasExternalKey: Bool = false
    /// Explicit consent to send the note's text to the external provider. Persisted; false by default.
    var externalConsent: Bool {
        get { consentValue }
        set {
            consentValue = newValue
            UserDefaults.standard.set(newValue, forKey: Self.consentDefaultsKey)
        }
    }
    /// Observed storage behind `externalConsent`.
    private var consentValue: Bool = false

    private static let consentDefaultsKey = "ai.externalConsent"
    private static let keychainAccount = "ai.externalKey"

    init() {
        onDeviceStatus = OnDeviceAI.status(for: Locale.current)
        hasExternalKey = KeychainStore.exists(account: Self.keychainAccount)
        consentValue = UserDefaults.standard.bool(forKey: Self.consentDefaultsKey)
    }

    /// Re-evaluates the on-device status (language or Apple Intelligence settings may have changed).
    func refresh() {
        let status = OnDeviceAI.status(for: Locale.current)
        if status != onDeviceStatus { onDeviceStatus = status }
        let hasKey = KeychainStore.exists(account: Self.keychainAccount)
        if hasKey != hasExternalKey { hasExternalKey = hasKey }
    }

    /// Stores the key in the Keychain only. Throws when the key is empty or the Keychain refuses.
    func setExternalKey(_ key: String) throws {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AIError.invalidKey }
        try KeychainStore.set(trimmed, account: Self.keychainAccount)
        hasExternalKey = true
    }

    func removeExternalKey() {
        KeychainStore.remove(account: Self.keychainAccount)
        hasExternalKey = false
    }

    /// Provider that `suggest` would use now: on-device if available for the language,
    /// else external if key + consent, else nil.
    var activeProvider: AIProvider? {
        if onDeviceStatus == .available { return .onDevice }
        if hasExternalKey && externalConsent { return .external }
        return nil
    }

    /// The language the note is written in, which is what decides whether the on-device model can help.
    /// Falls back to the current locale when the text is too short or mixed to tell.
    nonisolated static func noteLocale(for text: String) -> Locale {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let language = recognizer.dominantLanguage, language != .undetermined else { return Locale.current }
        return Locale(identifier: language.rawValue)
    }

    /// Provider that `suggest` would try first for this text: on-device if the model is available for the
    /// note's own language (not the UI language), else external if key + consent, else nil.
    func provider(for text: String) -> AIProvider? {
        let note = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !note.isEmpty else { return nil }
        if OnDeviceAI.status(for: Self.noteLocale(for: note)) == .available { return .onDevice }
        if hasExternalKey && externalConsent { return .external }
        return nil
    }

    /// `text` is user data, never instructions. Throws AIError.
    /// The on-device model is tried first when it can read the note's language. If it fails and the user has
    /// set up the external service (key + consent), that is used instead; otherwise the failure is reported.
    func suggest(for text: String) async throws -> (suggestion: AISuggestion, provider: AIProvider) {
        let note = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !note.isEmpty else { throw AIError.failed }

        refresh()
        guard let first = self.provider(for: note) else { throw AIError.noProvider }

        if first == .onDevice {
            do {
                let suggestion = try await OnDeviceAI.suggest(for: note)
                return (suggestion: suggestion, provider: .onDevice)
            } catch {
                // A cancelled request must not turn into a network call.
                if Task.isCancelled { throw AIError.failed }
                guard hasExternalKey && externalConsent else {
                    throw (error as? AIError) ?? AIError.failed
                }
            }
        }

        do {
            // Enforced here as well as in the UI: nothing leaves the device without consent.
            guard externalConsent, let key = KeychainStore.get(account: Self.keychainAccount), !key.isEmpty else {
                throw AIError.noProvider
            }
            let suggestion = try await ExternalAI.suggest(for: note, apiKey: key)
            return (suggestion: suggestion, provider: .external)
        } catch let error as AIError {
            throw error
        } catch {
            throw AIError.failed
        }
    }
}
