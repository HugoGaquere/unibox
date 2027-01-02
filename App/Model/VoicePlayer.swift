import AVFoundation
import Observation

/// Plays one voice message at a time.
@MainActor
@Observable
final class VoicePlayer: NSObject, AVAudioPlayerDelegate {
    private(set) var currentId: String?
    private(set) var isPlaying = false
    private(set) var isLoading = false
    /// 0 to 1.
    private(set) var progress = 0.0
    private(set) var elapsed: TimeInterval = 0

    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var ticker: Task<Void, Never>?

    /// Plays or pauses. `load` fetches the audio the first time.
    func toggle(_ id: String, load: () async throws -> URL) async throws {
        if currentId == id, let player {
            if player.isPlaying { pause() } else { resume() }
            return
        }
        stop()
        currentId = id
        isLoading = true
        defer { isLoading = false }
        do {
            let url = try await load()
            // Another message may have been tapped while this one was loading.
            guard currentId == id else { return }
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            try AVAudioSession.sharedInstance().setActive(true)
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            self.player = player
            resume()
        } catch {
            if currentId == id { stop() }
            throw error
        }
    }

    func seek(to fraction: Double) {
        guard let player else { return }
        player.currentTime = min(max(fraction, 0), 1) * player.duration
        update()
    }

    func stop() {
        player?.stop()
        player = nil
        ticker?.cancel()
        currentId = nil
        isPlaying = false
        progress = 0
        elapsed = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func pause() {
        player?.pause()
        isPlaying = false
        ticker?.cancel()
    }

    private func resume() {
        player?.play()
        isPlaying = true
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                self?.update()
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    private func update() {
        guard let player, player.duration > 0 else { return }
        elapsed = player.currentTime
        progress = player.currentTime / player.duration
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.stop() }
    }
}
