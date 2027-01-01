import SwiftUI

/// Play button, waveform and time for one voice message.
struct VoiceBubble: View {
    let id: String
    let duration: TimeInterval
    let waveform: [Float]
    let color: Color
    let buttonColor: Color
    var waveformWidth: CGFloat = 130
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
                .frame(width: waveformWidth, height: 28)
                .contentShape(.rect)
                .gesture(SpatialTapGesture().onEnded { if isCurrent { player.seek(to: $0.location.x / waveformWidth) } })
                .accessibilityHidden(true)
            Text((isCurrent && player.elapsed > 0 ? player.elapsed : duration).clock)
                .font(.subheadline.monospacedDigit())
                .fixedSize()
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
