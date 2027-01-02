import SwiftUI
import UIKit

/// Play button, waveform and time for one voice message. While it plays, its speed and position can be changed, and it
/// can be read instead.
struct VoiceBubble: View {
    let source: VoicePlayer.Source
    let duration: TimeInterval
    let waveform: [Float]
    let color: Color
    let buttonColor: Color
    var waveformWidth: CGFloat = 130
    /// Opens the list of spoken languages. Nil for a recording that isn't sent yet, which has no transcript.
    var onChangeLanguage: (() -> Void)?
    let load: () async throws -> URL

    @Environment(VoicePlayer.self) private var player
    @Environment(Transcripts.self) private var transcripts

    private var isCurrent: Bool { player.currentId == source.id }
    private var hasText: Bool { if case .text = transcript { true } else { false } }
    private var isReady: Bool { isCurrent && !player.isLoading }
    private var transcript: Transcripts.State? { onChangeLanguage == nil ? nil : transcripts.states[source.id] }
    private var length: TimeInterval { isCurrent && player.duration > 0 ? player.duration : duration }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                playButton
                Waveform(values: waveform, progress: isCurrent ? player.progress : 0, color: color)
                    .frame(width: waveformWidth, height: 28)
                    .accessibilityHidden(true)
                    .frame(height: 44)
                    .overlay {
                        if isCurrent, !player.isLoading { position }
                    }
                Text((isCurrent && player.elapsed > 0 ? player.elapsed : duration).clock)
                    .font(.subheadline.monospacedDigit())
                    .fixedSize()
                    .accessibilityHidden(isCurrent)
            }
            .padding(.vertical, -4)
            if player.failedId == source.id { failure } else if isReady || transcript != nil { controls }
            if let transcript, let onChangeLanguage {
                TranscriptView(state: transcript, color: color, onChangeLanguage: onChangeLanguage) { transcripts.show(source.id, load: load) } onAllow: {
                    Task { await transcripts.askPermission(for: source.id, load: load) }
                }
            }
        }
    }

    private var playButton: some View {
        Button(action: play) {
            ZStack {
                Circle().fill(color)
                if isCurrent && player.isLoading {
                    ProgressView().tint(buttonColor)
                } else {
                    Image(systemName: isCurrent && player.isPlaying ? "pause.fill" : "play.fill").foregroundStyle(buttonColor)
                }
            }
            .frame(width: 36, height: 36)
            .contentShape(.rect.inset(by: -4))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isCurrent && player.isLoading ? "Loading voice message"
            : isCurrent && player.isPlaying ? "Pause" : "Play voice message")
    }

    private var position: some View {
        ScrubArea { player.seek(to: $0) }
            .accessibilityElement()
            .accessibilityLabel("Playback position")
            .accessibilityValue("\(Int(player.elapsed)) of \(Int(length.rounded())) seconds")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: player.skip(5)
                case .decrement: player.skip(-5)
                @unknown default: break
                }
            }
    }

    private var controls: some View {
        HStack {
            if isReady { speedButton }
            Spacer(minLength: 12)
            if onChangeLanguage != nil { transcriptButton }
        }
        // Without a text to read, the message stays as wide as its waveform.
        .frame(maxWidth: hasText ? .infinity : waveformWidth + 100)
    }

    private var transcriptButton: some View {
        let title = switch transcript {
        case nil: "Transcribe"
        case .text: "Hide transcript"
        case .working: "Cancel"
        default: "Hide"
        }
        return Button(title) { if transcript == nil { transcripts.show(source.id, load: load) } else { transcripts.hide(source.id) } }
            .buttonStyle(.plain)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(color)
            .frame(minHeight: 44)
            .contentShape(.rect)
            .padding(.vertical, -4)
    }

    private var speedButton: some View {
        Button { player.nextSpeed() } label: {
            Text(player.speed.speedText)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(buttonColor)
                .padding(.horizontal, 11)
                .frame(minWidth: 48, minHeight: 30)
                .background(color, in: .capsule)
                .contentShape(.rect.inset(by: -7))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Playback speed")
        .accessibilityValue(player.speed.speedText)
    }

    private var failure: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Can't play voice message").font(.subheadline.weight(.semibold))
            Text("Reconnect to download it again.").font(.footnote)
            Button("Try again", action: play)
                .buttonStyle(.plain)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
    }

    private func play() { Task { await player.toggle(source, load: load) } }
}

/// The text of a voice message, or why there is none.
private struct TranscriptView: View {
    let state: Transcripts.State
    let color: Color
    let onChangeLanguage: () -> Void
    let onRetry: () -> Void
    let onAllow: () -> Void

    @Environment(\.openURL) private var openURL

    var body: some View {
        switch state {
        case .text(let text):
            Text(text)
        case .working:
            HStack(spacing: 10) {
                ProgressView().tint(color)
                Text("Transcribing…")
            }
            .font(.subheadline)
            .frame(minHeight: 32)
            .accessibilityElement(children: .combine)
        case .needsPermission:
            panel("Transcribe locally", "Allow speech recognition.", "Continue", onAllow)
        case .denied:
            panel("Speech recognition is off", "Allow access in Settings.", "Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
        case .dictationOff:
            panel("Dictation is off", "Turn it on in Settings, under General and Keyboard.", "Try again", onRetry)
        case .languageUnavailable:
            panel("Language unavailable", "Choose a language available offline.", "Change language", onChangeLanguage)
        case .noSpeech:
            panel("No speech detected", "You can still play this message.", "Try again", onRetry)
        case .failed:
            panel("Can't transcribe this message", "You can still play it.", "Try again", onRetry)
        }
    }

    private func panel(_ title: String, _ detail: String, _ button: String, _ action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline.weight(.semibold))
            Text(detail).font(.footnote)
            Button(button, action: action)
                .buttonStyle(.plain)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
    }
}

/// Follows a finger along the waveform. A plain control, because the list's own sideways gestures (reply, back) would
/// win from a SwiftUI gesture.
private struct ScrubArea: UIViewRepresentable {
    let onMove: (Double) -> Void

    func makeUIView(context: Context) -> Area { Area() }
    func updateUIView(_ area: Area, context: Context) { area.onMove = onMove }

    final class Area: UIControl {
        var onMove: (Double) -> Void = { _ in }

        override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool { true }

        override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            move(to: touch)
            return true
        }

        override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
            if let touch { move(to: touch) }
        }

        private func move(to touch: UITouch) {
            guard bounds.width > 0 else { return }
            let share = touch.location(in: self).x / bounds.width
            onMove(effectiveUserInterfaceLayoutDirection == .rightToLeft ? 1 - share : share)
        }

        /// Sideways drags that start here belong to the waveform. Up and down still scrolls the chat.
        override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return super.gestureRecognizerShouldBegin(recognizer) }
            let velocity = pan.velocity(in: self)
            return abs(velocity.y) > abs(velocity.x)
        }
    }
}

/// What is playing, in the inbox: its title leads back to the message.
struct MiniPlayer: View {
    let onOpen: (Route) -> Void
    @Environment(VoicePlayer.self) private var player
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let source = player.source, let route = source.route {
            HStack(spacing: 4) {
                Button { player.togglePlayback() } label: {
                    Group {
                        if player.isLoading { ProgressView() } else { Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title2) }
                    }
                    .frame(width: 48, height: 48)
                    .contentShape(.rect)
                }
                .disabled(player.isLoading)
                .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
                Button { onOpen(route) } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(source.title).font(.headline)
                        Text("Voice message · \(max(0, player.duration - player.elapsed).clock) left")
                            .font(.subheadline).foregroundStyle(Theme.secondary)
                    }
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .accessibilityHint("Opens the message")
                Button { player.nextSpeed() } label: {
                    Text(player.speed.speedText).font(.body.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.action)
                        .frame(minWidth: 48, minHeight: 48)
                        .contentShape(.rect)
                }
                .accessibilityLabel("Playback speed")
                .accessibilityValue(player.speed.speedText)
                Button { player.stop() } label: {
                    Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 44, height: 48).contentShape(.rect)
                }
                .accessibilityLabel("Stop")
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.label)
            .padding(.horizontal, 10)
            .frame(minHeight: 60)
            .background(Theme.incoming, in: .rect(cornerRadius: 20))
        }
    }
}

struct Waveform: View {
    let values: [Float]
    var progress = 1.0
    let color: Color

    private static let barCount = 32

    var body: some View {
        HStack(spacing: 2) {
            let bars = values.isEmpty ? [Float](repeating: 0.25, count: Self.barCount) : VoiceRecorder.resample(values, to: Self.barCount)
            ForEach(Array(bars.enumerated()), id: \.offset) { index, value in
                Capsule()
                    .fill(color.opacity(Double(index) / Double(Self.barCount) < progress ? 1 : 0.45))
                    .frame(height: 4 + 24 * CGFloat(value))
            }
        }
    }
}
