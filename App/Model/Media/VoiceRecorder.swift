import AVFoundation
import Observation

/// Records a voice message, in the format the chat's network expects.
@MainActor
@Observable
final class VoiceRecorder {
    enum Format {
        /// WhatsApp's own voice format.
        case oggOpus
        case m4a
    }

    enum State: Equatable { case idle, recording, review }

    struct Recording {
        var url: URL
        var mimeType: String
        var duration: TimeInterval
        /// 0 to 1.
        var waveform: [Float]
    }

    private(set) var state = State.idle
    private(set) var elapsed: TimeInterval = 0
    private(set) var levels: [Float] = []
    /// What was recorded, playable on this iPhone.
    private(set) var previewURL: URL?

    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var format = Format.m4a
    @ObservationIgnored private var ticker: Task<Void, Never>?

    func start(_ format: Format) async throws {
        guard state == .idle else { return }
        guard await AVAudioApplication.requestRecordPermission() else {
            throw AccessError.microphone
        }
        self.format = format
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
        try session.setActive(true)
        try FileManager.default.createDirectory(at: Self.recordings, withIntermediateDirectories: true)
        let url = Self.recordings.appending(path: "voice-\(UUID().uuidString).\(format == .oggOpus ? "caf" : "m4a")")
        let recorder = try AVAudioRecorder(url: url, settings: Self.settings(format))
        recorder.isMeteringEnabled = true
        guard recorder.record() else { throw ActionError("Recording couldn't start.") }
        self.recorder = recorder
        previewURL = url
        levels = []
        elapsed = 0
        state = .recording
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                self?.measure()
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    nonisolated static let recordings = URL.temporaryDirectory.appending(path: "recordings")

    private static func converted(_ url: URL) -> URL { url.deletingPathExtension().appendingPathExtension("ogg") }

    nonisolated static func settings(_ format: Format) -> [String: Any] {
        [AVFormatIDKey: format == .oggOpus ? kAudioFormatOpus : kAudioFormatMPEG4AAC,
         AVSampleRateKey: 48000, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 32000]
    }

    func stop() {
        guard state == .recording else { return }
        elapsed = recorder?.currentTime ?? elapsed
        recorder?.stop()
        ticker?.cancel()
        // Too short to be meant.
        if elapsed < 0.5 { discard() } else { state = .review }
    }

    func discard() {
        recorder?.stop()
        ticker?.cancel()
        if let previewURL {
            for url in [previewURL, Self.converted(previewURL)] { try? FileManager.default.removeItem(at: url) }
        }
        recorder = nil
        previewURL = nil
        levels = []
        elapsed = 0
        state = .idle
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// The finished recording, ready to send.
    func finish() throws -> Recording {
        guard let url = previewURL else { throw ActionError("There is no recording to send.") }
        let waveform = Self.resample(levels, to: 60)
        guard format == .oggOpus else {
            return Recording(url: url, mimeType: "audio/mp4", duration: elapsed, waveform: waveform)
        }
        let ogg = Self.converted(url)
        try OggOpus.ogg(fromCAF: url).write(to: ogg)
        return Recording(url: ogg, mimeType: "audio/ogg; codecs=opus", duration: elapsed, waveform: waveform)
    }

    private func measure() {
        guard let recorder, recorder.isRecording else { return }
        recorder.updateMeters()
        elapsed = recorder.currentTime
        // -50 dB is close to silence.
        levels.append(min(max((recorder.averagePower(forChannel: 0) + 50) / 50, 0), 1))
    }

    nonisolated static func resample(_ values: [Float], to count: Int) -> [Float] {
        guard !values.isEmpty else { return [] }
        return (0..<count).map { values[$0 * values.count / count] }
    }
}
