import SwiftUI
import UIKit

/// A finished recording that is still a temporary file (not yet part of an item).
struct RecordedClip: Equatable {
    var fileURL: URL
    var duration: Double
}

/// The round microphone / stop button. Permission is asked only when the user taps it.
struct RecordingTrigger: View {
    let recorder: AudioRecorder
    @Binding var clip: RecordedClip?

    private var isRecording: Bool { recorder.state == .recording }

    var body: some View {
        Button {
            if isRecording {
                if let result = recorder.stop() {
                    clip = RecordedClip(fileURL: result.fileURL, duration: result.duration)
                }
            } else {
                Task { await recorder.start() }
            }
        } label: {
            Image(systemName: isRecording ? "stop.fill" : "mic")
                .font(.title3)
                .foregroundStyle(isRecording ? Theme.Colors.danger : Theme.Colors.textPrimary)
                .frame(minWidth: Theme.minTap, minHeight: Theme.minTap)
                .background(isRecording ? Theme.Colors.peach : Theme.Colors.surface, in: Circle())
                .overlay(Circle().strokeBorder(Theme.Colors.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(clip != nil && !isRecording)
        .opacity(clip != nil && !isRecording ? 0.45 : 1)
        .accessibilityLabel(isRecording ? Text("עצירת ההקלטה") : Text("record.label"))
        .accessibilityIdentifier("capture.record")
    }
}

/// Recording status: elapsed time with a clear stop while recording, the finished clip with play and remove,
/// or a calm message when the microphone is not allowed. Renders nothing while idle with no clip.
struct RecordingControl: View {
    let recorder: AudioRecorder
    let player: AudioPlayer
    @Binding var clip: RecordedClip?
    /// What happened to a recording that stopped on its own (a call, another app, an error).
    @State private var interruption: Interruption?

    private enum Interruption { case keptPartial, nothingKept }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            switch recorder.state {
            case .recording:
                recordingRow
            case .denied:
                deniedMessage
            case .failed, .idle:
                EmptyView()
            }
            if recorder.state != .recording, let interruption {
                if interruption == .nothingKept {
                    Text("ההקלטה לא הצליחה. אפשר לנסות שוב או להמשיך לכתוב.")
                        .font(Theme.Fonts.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                } else if clip != nil {
                    Text("ההקלטה נעצרה; מה שהוקלט נשמר")
                        .font(Theme.Fonts.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }
            if let clip, recorder.state != .recording {
                clipChip(clip)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: recorder.state) { _, state in
            switch state {
            case .failed:
                // Collect what was recorded until the interruption, so the next tap on the microphone
                // cannot throw it away.
                if let result = recorder.stop() {
                    clip = RecordedClip(fileURL: result.fileURL, duration: result.duration)
                    interruption = .keptPartial
                } else {
                    interruption = .nothingKept
                }
            case .recording:
                interruption = nil
            case .idle, .denied:
                break
            }
        }
    }

    private var recordingRow: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: "waveform")
                .foregroundStyle(Theme.Colors.danger)
                .accessibilityHidden(true)
            Text("מקליט \(SourceFormat.duration(recorder.elapsed))")
                .font(Theme.Fonts.label.monospacedDigit())
                .foregroundStyle(Theme.Colors.textPrimary)
            Spacer(minLength: Theme.Space.s)
            Button("עצירה") {
                if let result = recorder.stop() {
                    clip = RecordedClip(fileURL: result.fileURL, duration: result.duration)
                }
            }
            .buttonStyle(QuietButtonStyle(tint: Theme.Colors.peach))
        }
        .padding(.horizontal, Theme.Space.m)
        .padding(.vertical, Theme.Space.xs)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
    }

    private var deniedMessage: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text("אין גישה למיקרופון. אפשר להמשיך לכתוב, או לאפשר גישה בהגדרות.")
                .font(Theme.Fonts.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
            Button("פתיחת הגדרות המכשיר") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(TextButtonStyle())
        }
    }

    private func clipChip(_ clip: RecordedClip) -> some View {
        let isPlaying = player.playingURL == clip.fileURL && player.isPlaying
        return HStack(spacing: Theme.Space.s) {
            Button { player.toggle(clip.fileURL) } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .foregroundStyle(Theme.Colors.action)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPlaying ? Text("השהיה") : Text("השמעת ההקלטה"))
            Text("הקלטה \(SourceFormat.duration(clip.duration))")
                .font(Theme.Fonts.label.monospacedDigit())
                .foregroundStyle(Theme.Colors.textPrimary)
            Spacer(minLength: Theme.Space.s)
            Button {
                player.stop()
                try? FileManager.default.removeItem(at: clip.fileURL)
                self.clip = nil
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("הסרת ההקלטה"))
        }
        .padding(.horizontal, Theme.Space.s)
        .background(Theme.Colors.sage, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
    }
}
