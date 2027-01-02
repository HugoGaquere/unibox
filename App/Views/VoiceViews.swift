import SwiftUI

/// Play button, waveform and time for one voice message.
struct VoiceBubble: View {
    let id: String
    let duration: TimeInterval
    let waveform: [Float]
    let color: Color
    let buttonColor: Color
    let load: () async throws -> URL
    let onError: (Error) -> Void

    @Environment(VoicePlayer.self) private var player

    private var isCurrent: Bool { player.currentId == id }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                Task { do { try await player.toggle(id, load: load) } catch { onError(error) } }
            } label: {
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
            .accessibilityLabel(isCurrent && player.isPlaying ? "Pause" : "Play voice message")
            Waveform(values: waveform, progress: isCurrent ? player.progress : 0, color: color)
                .frame(width: 130, height: 28)
                .contentShape(.rect)
                .gesture(SpatialTapGesture().onEnded { if isCurrent { player.seek(to: $0.location.x / 130) } })
                .accessibilityHidden(true)
            Text((isCurrent && player.elapsed > 0 ? player.elapsed : duration).clock)
                .font(.subheadline.monospacedDigit())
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

/// Replaces the message box while recording and reviewing a voice message.
struct RecordingBar: View {
    let recorder: VoiceRecorder
    let canSend: Bool
    let onSend: () -> Void

    @Environment(VoicePlayer.self) private var player

    var body: some View {
        HStack(spacing: 12) {
            Button("Discard recording", systemImage: "trash") {
                player.stop()
                recorder.discard()
            }
            .labelStyle(.iconOnly)
            .foregroundStyle(Theme.destructive)
            .frame(width: 44, height: 44)

            if recorder.state == .recording {
                Circle().fill(Theme.destructive).frame(width: 10, height: 10).accessibilityHidden(true)
                Text(recorder.elapsed.clock).monospacedDigit()
                Waveform(values: Array(recorder.levels.suffix(32)), color: Theme.secondary).frame(height: 28)
                roundButton("Stop recording", symbol: "stop.fill", color: Theme.destructive, action: recorder.stop)
            } else if let url = recorder.previewURL {
                VoiceBubble(id: "recording", duration: recorder.elapsed, waveform: recorder.levels, color: Theme.action,
                            buttonColor: Theme.onAction, load: { url }, onError: { _ in })
                Spacer(minLength: 0)
                roundButton("Send voice message", symbol: "arrow.up", color: Theme.action) {
                    player.stop()
                    onSend()
                }
                .disabled(!canSend)
                .opacity(canSend ? 1 : 0.4)
            }
        }
        .frame(minHeight: 48)
    }

    private func roundButton(_ title: String, symbol: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.onAction)
                .frame(width: 48, height: 48)
                .background(color, in: .circle)
        }
        .accessibilityLabel(title)
    }
}
