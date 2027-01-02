import AVFoundation
import Observation
import UIKit

/// Plays one voice message at a time, also after you leave its chat.
@MainActor
@Observable
final class VoicePlayer: NSObject, AVAudioPlayerDelegate {
    /// What is playing, for the small player in the inbox.
    struct Source: Equatable {
        var id: String
        var title: String
        /// Nil for a recording that isn't sent yet.
        var route: Route?
    }

    static let speeds: [Double] = [1, 1.5, 2]
    static let speedKey = "playbackSpeed"
    static let raiseToListenKey = "raiseToListen"

    private(set) var source: Source?
    private(set) var isPlaying = false
    private(set) var isLoading = false
    /// The message that couldn't be downloaded or played.
    private(set) var failedId: String?
    private(set) var elapsed: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var speed: Double

    var currentId: String? { source?.id }
    /// 0 to 1.
    var progress: Double { duration > 0 ? elapsed / duration : 0 }

    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private let settings: UserDefaults

    init(settings: UserDefaults = .standard) {
        self.settings = settings
        settings.register(defaults: [Self.raiseToListenKey: true])
        let saved = settings.double(forKey: Self.speedKey)
        speed = Self.speeds.contains(saved) ? saved : 1
        super.init()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(proximityChanged), name: UIDevice.proximityStateDidChangeNotification, object: nil)
        // Both arrive on a thread of the system's choosing.
        center.addObserver(self, selector: #selector(routeChanged), name: AVAudioSession.routeChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(interrupted), name: AVAudioSession.interruptionNotification, object: nil)
    }

    /// Plays or pauses. `load` fetches the audio the first time.
    func toggle(_ source: Source, load: () async throws -> URL) async {
        if self.source?.id == source.id, player != nil { return togglePlayback() }
        stop()
        self.source = source
        isLoading = true
        do {
            let url = try await load()
            // Another message may have been tapped while this one was loading.
            guard self.source?.id == source.id else { return }
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            try AVAudioSession.sharedInstance().setActive(true)
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.enableRate = true
            player.rate = Float(speed)
            self.player = player
            duration = player.duration
            isLoading = false
            resume()
        } catch {
            guard self.source?.id == source.id else { return }
            stop()
            failedId = source.id
        }
    }

    func togglePlayback() {
        if isPlaying { pause() } else { resume() }
    }

    func seek(to fraction: Double) {
        guard let player else { return }
        player.currentTime = min(max(fraction, 0), 1) * player.duration
        update()
    }

    func skip(_ seconds: TimeInterval) {
        guard let player, player.duration > 0 else { return }
        seek(to: (player.currentTime + seconds) / player.duration)
    }

    func setSpeed(_ speed: Double) {
        self.speed = speed
        settings.set(speed, forKey: Self.speedKey)
        player?.rate = Float(speed)
    }

    func nextSpeed() {
        let index = Self.speeds.firstIndex(of: speed) ?? 0
        setSpeed(Self.speeds[(index + 1) % Self.speeds.count])
    }

    func stop() {
        player?.stop()
        player = nil
        ticker?.cancel()
        let wasActive = source != nil
        source = nil
        failedId = nil
        isPlaying = false
        isLoading = false
        elapsed = 0
        duration = 0
        guard wasActive else { return }
        UIDevice.current.isProximityMonitoringEnabled = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func pause() {
        player?.pause()
        isPlaying = false
        ticker?.cancel()
    }

    private func resume() {
        guard let player else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
        isPlaying = true
        if settings.bool(forKey: Self.raiseToListenKey) { UIDevice.current.isProximityMonitoringEnabled = true }
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                self?.update()
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    private func update() {
        if let player { elapsed = player.currentTime }
    }

    // MARK: - Raise to Listen, headphones and calls

    /// At the ear the voice moves to the earpiece. Lowering the phone pauses. Headphones stay in charge.
    @objc private func proximityChanged() {
        guard player != nil else { return }
        let session = AVAudioSession.sharedInstance()
        if UIDevice.current.proximityState {
            guard isPlaying, session.currentRoute.outputs.allSatisfy({ $0.portType == .builtInSpeaker }) else { return }
            try? session.setCategory(.playAndRecord, mode: .spokenAudio)
        } else if session.category == .playAndRecord {
            pause()
            try? session.setCategory(.playback, mode: .spokenAudio)
        }
    }

    @objc nonisolated private func routeChanged(_ notification: Notification) {
        let reason = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
        // Unplugging headphones shouldn't play to the whole room.
        guard reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
        Task { @MainActor in self.pause() }
    }

    @objc nonisolated private func interrupted(_ notification: Notification) {
        let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
        guard type == AVAudioSession.InterruptionType.began.rawValue else { return }
        Task { @MainActor in self.pause() }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let finished = ObjectIdentifier(player)
        Task { @MainActor in
            // Another message may have started in the meantime.
            if let player = self.player, ObjectIdentifier(player) == finished { self.stop() }
        }
    }
}

extension Double {
    /// "1.5×"
    var speedText: String { "\(formatted(.number.precision(.fractionLength(0...1))))×" }
}
