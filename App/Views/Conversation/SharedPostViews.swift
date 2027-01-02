import AVFoundation
import SwiftUI
import UIKit

/// A Reel that plays in its own message. A tap plays or pauses it.
struct ReelBubble: View {
    let id: String
    let post: SharedPost
    let file: RemoteFile
    let thumbnail: Media?
    let aspectRatio: Double
    let player: InlinePlayer
    /// Opens it over the whole screen.
    let onFullScreen: () -> Void
    let load: () async throws -> URL

    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var name: String { post.kind.title.lowercased() }
    private var isCurrent: Bool { player.currentId == id }
    private var isPlaying: Bool { isCurrent && player.isPlaying }
    private var isLoading: Bool { isCurrent && player.isLoading }

    var body: some View {
        Button(action: toggle) {
            Theme.incoming
                .aspectRatio(min(max(aspectRatio, 9.0 / 16), 1.8), contentMode: .fit)
                .overlay { RemoteImage(media: thumbnail, size: 900) { Color.clear } }
                .overlay { if isCurrent, let video = player.player { VideoLayer(player: video).allowsHitTesting(false) } }
                .overlay {
                    if isLoading { ProgressView().tint(.white).frame(width: 54, height: 54).background(.black.opacity(0.55), in: .circle) }
                    else if !isPlaying, player.failedId != id { PlaySymbol() }
                }
                .overlay(alignment: .bottom) { if isCurrent, player.player != nil { progress } }
                .clipShape(.rect(cornerRadius: 21))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: isPlaying)
        .accessibilityLabel(isLoading ? "Loading \(name)" : isPlaying ? "Pause \(name)" : "Play \(name)")
        .overlay(alignment: .topLeading) { PostTag(kind: post.kind).padding(10).allowsHitTesting(false) }
        .overlay(alignment: .topTrailing) { fullScreenButton }
        .overlay { if player.failedId == id { failure } }
        .frame(maxWidth: aspectRatio < 1 ? 230 : 280)
    }

    private func toggle() { Task { await player.toggle(id, mimeType: file.mimeType, load: load) } }

    private var progress: some View {
        GeometryReader { area in
            Capsule().fill(.white.opacity(0.35))
                .overlay(alignment: .leading) { Capsule().fill(.white).frame(width: area.size.width * player.progress) }
        }
        .frame(height: 3)
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .accessibilityHidden(true)
    }

    private var fullScreenButton: some View {
        Button(action: onFullScreen) {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(.black.opacity(0.55), in: .circle)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(3)
        .accessibilityLabel("Full screen")
    }

    private var failure: some View {
        VStack(spacing: 4) {
            Text("Can't play this \(name)").font(.subheadline.weight(.semibold))
            Button("Try again", action: toggle).frame(minHeight: 44)
            Button("Open in \(post.appName)") { openURL(post.url) }.frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.65), in: .rect(cornerRadius: 21))
    }
}

/// Something shared from Instagram or Facebook that only their own app can show in full.
struct SharedPostCard: View {
    let post: SharedPost
    var picture: Media?
    var aspectRatio = 1.0
    /// Opens the picture. Without it, a tap opens the post.
    var onPicture: (() -> Void)?

    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let picture {
                Button { if let onPicture { onPicture() } else { openURL(post.url) } } label: {
                    Theme.rule
                        .aspectRatio(min(max(aspectRatio, 0.7), 1.8), contentMode: .fit)
                        .overlay { RemoteImage(media: picture, size: 900) { Image(systemName: post.kind.symbol).foregroundStyle(Theme.secondary) } }
                        .clipped()
                        .overlay(alignment: .topLeading) { PostTag(kind: post.kind).padding(10) }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(onPicture == nil ? "\(post.kind.title) preview" : "Photo")
            }
            VStack(alignment: .leading, spacing: 4) {
                if picture == nil { Label(post.kind.title, systemImage: post.kind.symbol).font(.headline) }
                if let caption = post.caption { Text(caption).font(.subheadline).lineLimit(4) }
                Button("Open in \(post.appName)") { openURL(post.url) }
                    .buttonStyle(.plain)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.action)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .foregroundStyle(Theme.label)
            .padding(.horizontal, 15)
            .padding(.top, post.caption == nil && picture != nil ? 2 : 12)
            .padding(.bottom, 2)
        }
        .frame(maxWidth: picture == nil ? nil : aspectRatio < 1 ? 230 : 280, alignment: .leading)
        .background(Theme.incoming)
        .clipShape(.rect(cornerRadius: 21))
    }
}

/// Names what is shared, on its picture.
private struct PostTag: View {
    let kind: SharedPost.Kind

    var body: some View {
        Label(kind.title, systemImage: kind.symbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(.black.opacity(0.55), in: .capsule)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityHidden(true)
    }
}

/// The picture of a player, without controls. Until the first frame is there it is see-through.
private struct VideoLayer: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> Surface { Surface() }

    func updateUIView(_ view: Surface, context: Context) {
        view.video?.videoGravity = .resizeAspectFill
        if view.video?.player !== player { view.video?.player = player }
    }

    static func dismantleUIView(_ view: Surface, coordinator: ()) { view.video?.player = nil }

    final class Surface: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var video: AVPlayerLayer? { layer as? AVPlayerLayer }
    }
}
