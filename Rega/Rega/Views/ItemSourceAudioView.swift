import SwiftUI
import UIKit

// MARK: Audio

struct AudioSourceView: View {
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
    @State private var transcriptSaveFailed = false
    /// Speech recognition is switched off for the app; a retry cannot help until it is allowed in Settings.
    @State private var speechNotAllowed = false
    @Environment(\.openURL) private var openURL

    private var player: AudioPlayer? { sharedPlayer ?? ownPlayer }
    private var fileURL: URL? {
        guard let url = entry.fileURL, FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }
    private var isCurrent: Bool { fileURL != nil && player?.playingURL == fileURL }
    private var isPlaying: Bool { isCurrent && (player?.isPlaying ?? false) }
    private var transcript: String { (entry.transcript ?? "").trimmed }
    private var durationText: String? { entry.durationSeconds.map(SourceFormat.duration) }

    private static var locale: Locale { Transcriber.preferredLocale() }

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
                TextField("transcript.placeholder", text: $transcriptDraft, axis: .vertical)
                    .lineLimit(2...)
                    .regaField()
                ItemInlineError(isVisible: transcriptSaveFailed)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Theme.Space.s) { transcriptEditButtons }
                    VStack(alignment: .leading, spacing: Theme.Space.s) { transcriptEditButtons }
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
                    transcriptSaveFailed = false
                    isEditingTranscript = true
                }
                .buttonStyle(TextButtonStyle())
            }
        } else if isTranscribing {
            HStack(spacing: Theme.Space.s) {
                ProgressView()
                Text("מתמלל…").font(Theme.Fonts.caption).foregroundStyle(Theme.Colors.textSecondary)
            }
        } else if fileURL != nil {
            if speechNotAllowed {
                Text("אין הרשאה לזיהוי דיבור, ולכן אי אפשר לתמלל כרגע. ההקלטה שמורה. אפשר לאפשר זיהוי דיבור בהגדרות המכשיר.")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
                Button("פתיחת הגדרות המכשיר") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(TextButtonStyle())
            } else if transcriptionFailed {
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

    @ViewBuilder
    private var transcriptEditButtons: some View {
        Button("שמירת התמלול") { saveTranscript() }
            .buttonStyle(QuietButtonStyle())
        Button("ביטול") { isEditingTranscript = false }
            .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
    }

    /// The editor closes only after the save went through; on failure the typed text stays.
    private func saveTranscript() {
        let previous = entry.transcript
        let edited = transcriptDraft.trimmed
        entry.transcript = edited.isEmpty ? nil : edited
        do {
            try entry.modelContext?.save()
            transcriptSaveFailed = false
            isEditingTranscript = false
        } catch {
            entry.transcript = previous
            transcriptSaveFailed = true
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
        speechNotAllowed = false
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
            } catch Transcriber.Failure.notAuthorized {
                speechNotAllowed = true
            } catch {
                transcriptionFailed = true
            }
            isTranscribing = false
        }
    }
}
