import MatrixRustSDK
import SwiftUI
import UIKit

/// A picture on the Matrix server. `json` also carries the key when the file is encrypted.
struct Media: Hashable {
    let url: String
    let json: String?

    init(avatarUrl: String) {
        url = avatarUrl
        json = nil
    }

    init(_ source: MediaSource) {
        url = source.url()
        json = source.toJson()
    }

    fileprivate func source() throws -> MediaSource {
        if let json { try MediaSource.fromJson(json: json) } else { try MediaSource.fromUrl(url: url) }
    }
}

/// Loads pictures and keeps recent ones in memory. The SDK keeps its own copy on disk.
final class MediaLoader: @unchecked Sendable {
    private let client: Client
    private let cache = NSCache<NSString, UIImage>()

    init(client: Client) {
        self.client = client
        cache.totalCostLimit = 64 * 1024 * 1024
    }

    func cached(_ media: Media, size: Int?) -> UIImage? {
        cache.object(forKey: key(media, size))
    }

    /// `size` is the longest side in pixels; nil loads the original.
    func image(_ media: Media, size: Int?) async -> UIImage? {
        if let image = cached(media, size: size) { return image }
        guard let source = try? media.source() else { return nil }
        var data: Data?
        if let size {
            data = try? await client.getMediaThumbnail(mediaSource: source, width: UInt64(size), height: UInt64(size), animated: false)
        }
        // Servers can't make thumbnails of encrypted files.
        if data == nil { data = try? await client.getMediaContent(mediaSource: source, progressWatcher: nil) }
        guard let data, let image = await UIImage(data: data)?.byPreparingForDisplay() else { return nil }
        cache.setObject(image, forKey: key(media, size), cost: Int(image.size.width * image.size.height * 4))
        return image
    }

    private func key(_ media: Media, _ size: Int?) -> NSString { "\(media.url)#\(size ?? 0)" as NSString }
}

private struct MediaLoaderKey: EnvironmentKey {
    static let defaultValue: MediaLoader? = nil
}

extension EnvironmentValues {
    var mediaLoader: MediaLoader? {
        get { self[MediaLoaderKey.self] }
        set { self[MediaLoaderKey.self] = newValue }
    }
}

struct RemoteImage<Placeholder: View>: View {
    let media: Media?
    let size: Int?
    var contentMode: ContentMode = .fill
    @ViewBuilder let placeholder: Placeholder

    @Environment(\.mediaLoader) private var loader
    @State private var loaded: (media: Media, image: UIImage)?

    var body: some View {
        if let image = current {
            Image(uiImage: image).resizable().aspectRatio(contentMode: contentMode)
        } else {
            placeholder.task(id: media) {
                guard let media, let image = await loader?.image(media, size: size) else { return }
                loaded = (media, image)
            }
        }
    }

    private var current: UIImage? {
        guard let media else { return nil }
        if let loaded, loaded.media == media { return loaded.image }
        return loader?.cached(media, size: size)
    }
}
