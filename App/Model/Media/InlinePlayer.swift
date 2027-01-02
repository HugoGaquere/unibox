import AVFoundation
import Observation

/// Plays one video at a time inside its message, over and over, as Instagram does.
@MainActor
@Observable
final class InlinePlayer {
    /// The message whose video is loaded.
    private(set) var currentId: String?
    /// The message whose video couldn't be downloaded or played.
    private(set) var failedId: String?
    private(set) var isLoading = false
    private(set) var isPlaying = false
    /// 0 to 1.
    private(set) var progress = 0.0
    private(set) var player: AVQueuePlayer?

    @ObservationIgnored private var looper: AVPlayerLooper?
    @ObservationIgnored private var clock: Any?
    @ObservationIgnored private var status: NSKeyValueObservation?

    /// Plays or pauses. `load` fetches the video the first time. A tap while it loads gives up.
    func toggle(_ id: String, mimeType: String, load: () async throws -> URL) async {
        if currentId == id {
            if isLoading { stop() } else if isPlaying { pause() } else { play() }
            return
        }
        stop()
        currentId = id
        isLoading = true
        do {
            let url = try await load()
            // By the type it was sent as, because the name may not tell.
            let asset = AVURLAsset(url: url, options: [AVURLAssetOverrideMIMETypeKey: mimeType])
            guard try await asset.load(.isPlayable) else { throw ActionError("This video can't be played.") }
            // Another one may have been tapped while this one was loading.
            guard currentId == id, isLoading else { return }
            start(asset)
        } catch {
            guard currentId == id else { return }
            stop()
            failedId = id
        }
    }

    private func start(_ asset: AVURLAsset) {
        let player = AVQueuePlayer()
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(asset: asset))
        clock = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 10), queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.follow(time) }
        }
        // The system pauses it too, for a call or when the app goes to the background.
        status = player.observe(\.timeControlStatus) { [weak self] player, _ in
            let isPlaying = player.timeControlStatus != .paused
            Task { @MainActor in
                if let self, self.player === player, self.isPlaying != isPlaying { self.isPlaying = isPlaying }
            }
        }
        self.player = player
        isLoading = false
        play()
    }

    private func follow(_ time: CMTime) {
        guard let length = player?.currentItem?.duration.seconds, length.isFinite, length > 0 else { return }
        progress = min(max(time.seconds / length, 0), 1)
    }

    private func play() {
        guard let player else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
        isPlaying = true
    }

    /// Other apps may go on playing, unless the sound goes to something else in Pip.
    func pause(keepsSound: Bool = false) {
        guard let player, isPlaying else { return }
        player.pause()
        isPlaying = false
        if !keepsSound { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }

    /// Call when other messages are on screen.
    func pause(unlessIn visible: Set<String>) {
        if let currentId, !visible.contains(currentId) { pause() }
    }

    /// Call before letting go of the player.
    func stop() {
        pause()
        if let clock { player?.removeTimeObserver(clock) }
        clock = nil
        status = nil
        looper?.disableLooping()
        looper = nil
        player = nil
        currentId = nil
        failedId = nil
        isLoading = false
        progress = 0
    }
}
