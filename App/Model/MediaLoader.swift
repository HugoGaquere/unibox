import MatrixRustSDK
import ImageIO
import SwiftUI
import UIKit
import UniformTypeIdentifiers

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

/// A file on the Matrix server that can be downloaded and opened.
struct RemoteFile: Hashable {
    let media: Media
    let name: String
    let mimeType: String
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

    /// Downloads a file, once, and returns where it is on this iPhone.
    func download(_ file: RemoteFile) async throws -> URL {
        let id = file.media.url.split(separator: "/").last.map(String.init) ?? UUID().uuidString
        let folder = Self.downloads.appending(path: id)
        let name = file.name.replacingOccurrences(of: "/", with: "-")
        let target = folder.appending(path: name.isEmpty ? "file" : name)
        if FileManager.default.fileExists(atPath: target.path) { return target }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let handle = try await client.getMediaFile(mediaSource: file.media.source(), filename: file.name, mimeType: file.mimeType,
                                                   useCache: true, tempDir: nil, progressWatcher: nil)
        guard try handle.persist(path: target.path) else { throw ActionError("The file couldn't be saved.") }
        return target
    }

    /// A photo with the file name its format asks for, to share or save.
    func photoFile(_ media: Media) async throws -> URL {
        let url = try await download(RemoteFile(media: media, name: "photo", mimeType: "image/jpeg"))
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let type = CGImageSourceGetType(source),
              let suffix = UTType(type as String)?.preferredFilenameExtension else { throw ActionError("This isn't a photo.") }
        let named = url.deletingLastPathComponent().appending(path: "Photo.\(suffix)")
        if !FileManager.default.fileExists(atPath: named.path) { try FileManager.default.copyItem(at: url, to: named) }
        return named
    }

    /// A voice message in a format the iPhone can play.
    func playable(_ file: RemoteFile) async throws -> URL {
        let url = try await download(file)
        guard let start = try FileHandle(forReadingFrom: url).read(upToCount: 4), start.elementsEqual("OggS".utf8) else { return url }
        let converted = url.deletingLastPathComponent().appending(path: "voice.caf")
        if !FileManager.default.fileExists(atPath: converted.path) {
            try OggOpus.cafFile(fromOgg: Data(contentsOf: url), to: converted)
        }
        return converted
    }

    private static let downloads = URL.cachesDirectory.appending(path: "Downloads")

    static func clearDownloads() {
        try? FileManager.default.removeItem(at: downloads)
    }

    /// Bytes taken by files that were opened or played.
    static func downloadsSize() -> Int {
        let files = FileManager.default.enumerator(at: downloads, includingPropertiesForKeys: [.fileSizeKey])?.allObjects ?? []
        return files.compactMap { ($0 as? URL).flatMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize } }.reduce(0, +)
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
