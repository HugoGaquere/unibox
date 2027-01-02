import Foundation
import Observation
import SwiftUI

/// The text of voice messages, made when you ask for it. It is kept in memory only, and search doesn't see it.
@MainActor
@Observable
final class Transcripts {
    enum State: Equatable {
        /// The system is about to ask. Pip first says what for.
        case needsPermission
        case working, denied, languageUnavailable, dictationOff, noSpeech, failed
        case text(String)
    }

    /// What to show with each voice message. Nothing when no transcript was asked for, or it is hidden.
    private(set) var states: [String: State] = [:]

    @ObservationIgnored private let service: SpeechService
    @ObservationIgnored private let settings: UserDefaults
    @ObservationIgnored private var texts: [String: String] = [:]
    @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var latest: Task<Void, Never>?

    init(service: SpeechService = .standard, settings: UserDefaults = .standard) {
        self.service = service
        self.settings = settings
    }

    /// `load` fetches the audio in a format the iPhone can read.
    func show(_ id: String, load: @escaping () async throws -> URL) {
        if let text = texts[id] { return set(id, .text(text)) }
        switch service.permission() {
        case .unknown: set(id, .needsPermission)
        case .denied: set(id, .denied)
        case .allowed: transcribe(id, load)
        }
    }

    /// The user has read why Pip asks.
    func askPermission(for id: String, load: @escaping () async throws -> URL) async {
        if await service.askPermission() == .allowed { transcribe(id, load) } else { set(id, .denied) }
    }

    /// A finished transcript comes back at once when it is shown again.
    func hide(_ id: String) {
        tasks.removeValue(forKey: id)?.cancel()
        set(id, nil)
    }

    /// Another language gives other words.
    func languageChanged() {
        texts = [:]
        for (id, state) in states where state != .working { set(id, nil) }
    }

    func clear() {
        tasks.values.forEach { $0.cancel() }
        tasks = [:]
        texts = [:]
        states = [:]
    }

    private func transcribe(_ id: String, _ load: @escaping () async throws -> URL) {
        guard tasks[id] == nil else { return }
        set(id, .working)
        // One at a time: the recogniser refuses more.
        let previous = latest
        let task = Task { [service, settings] in
            await previous?.value
            guard !Task.isCancelled else { return }
            var state = State.languageUnavailable
            if let language = SpeechService.language(settings: settings) {
                do {
                    let text = try await service.transcribe(load(), language)
                    state = text.isEmpty ? .noSpeech : .text(text)
                } catch let problem as SpeechService.Problem {
                    state = switch problem {
                    case .languageUnavailable: .languageUnavailable
                    case .noSpeech: .noSpeech
                    case .dictationOff: .dictationOff
                    case .failed: .failed
                    }
                } catch {
                    state = .failed
                }
            }
            guard !Task.isCancelled else { return }
            tasks[id] = nil
            if case .text(let text) = state {
                texts[id] = text
                AccessibilityNotification.Announcement("Transcript ready").post()
            }
            set(id, state)
        }
        tasks[id] = task
        latest = task
    }

    private func set(_ id: String, _ state: State?) {
        if states[id] != state { states[id] = state }
    }
}
