import AVFoundation
import Foundation
import Observation

/// Recording and playback share one audio session. This keeps them from pulling it away from each other:
/// playback stops before a recording starts, and a player never reconfigures or releases the session
/// while a recording is running.
@MainActor
enum AudioSessionActivity {
    private(set) static var isRecording = false
    private static let players = NSHashTable<AudioPlayer>.weakObjects()

    static func register(_ player: AudioPlayer) { players.add(player) }

    static func recordingWillStart() {
        for player in players.allObjects { player.stop() }
    }

    static func setRecording(_ recording: Bool) { isRecording = recording }
}

/// Records one voice note to a temporary .m4a file. The caller moves the file into the media store.
/// Microphone permission is requested only inside `start()` (first use, in context).
@MainActor @Observable
final class AudioRecorder {
    enum State: Equatable { case idle, recording, denied, failed }

    private(set) var state: State = .idle
    private(set) var elapsed: TimeInterval = 0

    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var delegateProxy: RecorderDelegateProxy?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var interruptionObserver: NSObjectProtocol?
    /// File of the current (or just finalised) recording.
    @ObservationIgnored private var fileURL: URL?
    /// Length captured when the recorder was finalised.
    @ObservationIgnored private var finishedDuration: TimeInterval = 0
    @ObservationIgnored private var isStarting = false

    private static let minimumDuration: TimeInterval = 0.5

    init() {}

    /// Asks for microphone permission in context (first use). On refusal state = .denied.
    func start() async {
        guard state != .recording, !isStarting else { return }
        isStarting = true
        defer { isStarting = false }

        // A leftover file from a failed/interrupted attempt that was never collected.
        discardFile()
        // A recording that is playing elsewhere would otherwise take the session down when it ends.
        AudioSessionActivity.recordingWillStart()

        let granted = await AVAudioApplication.requestRecordPermission()
        guard granted else {
            state = .denied
            return
        }

        let session = AVAudioSession.sharedInstance()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("rega-recording-\(UUID().uuidString)")
            .appendingPathExtension("m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100.0,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
        ]

        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            let newRecorder = try AVAudioRecorder(url: url, settings: settings)
            let proxy = RecorderDelegateProxy { [weak self] in
                Task { @MainActor in self?.recorderFailed() }
            }
            newRecorder.delegate = proxy
            guard newRecorder.prepareToRecord(), newRecorder.record() else {
                throw RecorderError.couldNotStart
            }
            recorder = newRecorder
            delegateProxy = proxy
            fileURL = url
            finishedDuration = 0
            elapsed = 0
            state = .recording
            AudioSessionActivity.setRecording(true)
            startTimer()
            observeInterruptions()
        } catch {
            recorder = nil
            delegateProxy = nil
            try? FileManager.default.removeItem(at: url)
            deactivateSession()
            state = .failed
        }
    }

    /// Finalises the file. Returns nil if nothing usable was recorded.
    /// Also works after an interruption (state == .failed): what was recorded until then is returned.
    func stop() -> (fileURL: URL, duration: Double)? {
        finalise()
        state = .idle
        elapsed = 0
        guard let url = fileURL else { return nil }
        fileURL = nil

        var duration = finishedDuration
        finishedDuration = 0
        // The file itself knows best how long it is.
        if let player = try? AVAudioPlayer(contentsOf: url), player.duration > 0 {
            duration = player.duration
        }
        guard duration >= Self.minimumDuration, FileManager.default.fileExists(atPath: url.path) else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return (fileURL: url, duration: duration)
    }

    func cancel() {
        finalise()
        discardFile()
        state = .idle
        elapsed = 0
    }

    // MARK: Private

    private enum RecorderError: Error { case couldNotStart }

    /// Stops the recorder (if running), keeps the file, releases the audio session.
    private func finalise() {
        stopTimer()
        removeInterruptionObserver()
        guard let recorder else { return }
        finishedDuration = max(recorder.currentTime, elapsed)
        recorder.delegate = nil
        recorder.stop()
        self.recorder = nil
        delegateProxy = nil
        AudioSessionActivity.setRecording(false)
        deactivateSession()
    }

    private func discardFile() {
        if let url = fileURL { try? FileManager.default.removeItem(at: url) }
        fileURL = nil
        finishedDuration = 0
    }

    private func recorderFailed() {
        guard state == .recording else { return }
        finalise()
        state = .failed
    }

    private func deactivateSession() {
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    private func startTimer() {
        stopTimer()
        let newTimer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard state == .recording, let recorder else { return }
        elapsed = recorder.currentTime
    }

    private func observeInterruptions() {
        removeInterruptionObserver()
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let began = raw.flatMap { AVAudioSession.InterruptionType(rawValue: $0) } == .began
            guard began else { return }
            // A call or another app took the microphone: close the file with what we have.
            Task { @MainActor in self?.recorderFailed() }
        }
    }

    private func removeInterruptionObserver() {
        if let interruptionObserver { NotificationCenter.default.removeObserver(interruptionObserver) }
        interruptionObserver = nil
    }
}

/// AVAudioRecorder calls its delegate off the main actor; this forwards only the failure signal.
private final class RecorderDelegateProxy: NSObject, AVAudioRecorderDelegate {
    private let onFailure: () -> Void

    init(onFailure: @escaping () -> Void) {
        self.onFailure = onFailure
    }

    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        if !flag { onFailure() }
    }

    func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        onFailure()
    }
}

// MARK: - Playback

/// Plays one saved recording at a time.
@MainActor @Observable
final class AudioPlayer {
    private(set) var isPlaying: Bool = false
    private(set) var progress: Double = 0        // 0...1
    private(set) var playingURL: URL?

    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var delegateProxy: PlayerDelegateProxy?
    @ObservationIgnored private var timer: Timer?

    init() {
        AudioSessionActivity.register(self)
    }

    /// Play/pause this file; switching file stops the previous one.
    /// Does nothing while a recording is running: changing the session's category would break the recording.
    func toggle(_ url: URL) {
        guard !AudioSessionActivity.isRecording else { return }
        if let player, playingURL == url {
            if player.isPlaying {
                player.pause()
                isPlaying = false
                stopTimer()
            } else if player.play() {
                isPlaying = true
                startTimer()
            } else {
                stop()
            }
            return
        }

        stop()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
            let newPlayer = try AVAudioPlayer(contentsOf: url)
            let proxy = PlayerDelegateProxy { [weak self] finished in
                Task { @MainActor in self?.playerEnded(finished) }
            }
            newPlayer.delegate = proxy
            guard newPlayer.prepareToPlay(), newPlayer.play() else {
                if !AudioSessionActivity.isRecording {
                    try? session.setActive(false, options: [.notifyOthersOnDeactivation])
                }
                return
            }
            player = newPlayer
            delegateProxy = proxy
            playingURL = url
            progress = 0
            isPlaying = true
            startTimer()
        } catch {
            stop()
        }
    }

    func stop() {
        stopTimer()
        let hadPlayer = player != nil
        player?.delegate = nil
        player?.stop()
        player = nil
        delegateProxy = nil
        isPlaying = false
        progress = 0
        playingURL = nil
        if hadPlayer, !AudioSessionActivity.isRecording {
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        }
    }

    // MARK: Private

    private func playerEnded(_ finished: ObjectIdentifier) {
        // Ignore a late callback from a player that was already replaced.
        guard let player, ObjectIdentifier(player) == finished else { return }
        stop()
    }

    private func startTimer() {
        stopTimer()
        let newTimer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard let player, isPlaying, player.duration > 0 else { return }
        progress = min(1, max(0, player.currentTime / player.duration))
    }
}

private final class PlayerDelegateProxy: NSObject, AVAudioPlayerDelegate {
    private let onEnd: (ObjectIdentifier) -> Void

    init(onEnd: @escaping (ObjectIdentifier) -> Void) {
        self.onEnd = onEnd
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        onEnd(ObjectIdentifier(player))
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        onEnd(ObjectIdentifier(player))
    }
}
