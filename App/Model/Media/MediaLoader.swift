import CryptoKit
import MatrixRustSDK
import ImageIO
import os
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

/// Loads pictures and link previews, and keeps recent ones in memory. The SDK keeps its own copy of pictures on disk.
final class MediaLoader: @unchecked Sendable {
    private let client: Client
    private let cache = NSCache<NSString, UIImage>()
    private let loading = OSAllocatedUnfairLock<[String: Task<UIImage?, Never>]>(initialState: [:])
    /// Nil for pages without one.
    private let previews = OSAllocatedUnfairLock<[URL: LinkPreview?]>(initialState: [:])

    init(client: Client) {
        self.client = client
        cache.totalCostLimit = 64 * 1024 * 1024
    }

    func cached(_ media: Media, size: Int?) -> UIImage? {
        cache.object(forKey: key(media, size) as NSString)
    }

    /// `size` is the longest side in pixels; nil loads the original.
    func image(_ media: Media, size: Int?) async -> UIImage? {
        if let image = cached(media, size: size) { return image }
        // The same picture is often wanted several times at once, for example next to each message of one person.
        let id = key(media, size)
        let task = loading.withLock { loading in
            if let task = loading[id] { return task }
            let task = Task { await self.load(media, size: size) }
            loading[id] = task
            return task
        }
        let image = await task.value
        loading.withLock { $0[id] = nil }
        return image
    }

    private func load(_ media: Media, size: Int?) async -> UIImage? {
        guard let source = try? media.source() else { return nil }
        var data: Data?
        if let size {
            data = try? await client.getMediaThumbnail(mediaSource: source, width: UInt64(size), height: UInt64(size), animated: false)
        }
        // Servers can't make thumbnails of encrypted files.
        if data == nil { data = try? await client.getMediaContent(mediaSource: source, progressWatcher: nil) }
        guard let data, let image = Self.decoded(data, size: size) else { return nil }
        cache.setObject(image, forKey: key(media, size) as NSString, cost: Int(image.size.width * image.size.height * 4))
        return image
    }

    /// Ready to show, so that the screen doesn't have to decode it while scrolling. A picture much larger than asked for
    /// is made smaller: a photo from a camera would take 50 MB of memory.
    static func decoded(_ data: Data, size: Int?) -> UIImage? {
        guard let size, let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return UIImage(data: data)?.preparingForDisplay()
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: size * 2,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }

    func cachedPreview(of link: URL) -> LinkPreview? { previews.withLock { $0[link] ?? nil } }

    /// What the server finds on a page. It fetches the page itself, and remembers it for a while.
    func preview(of link: URL) async -> LinkPreview? {
        if let known = previews.withLock({ $0[link] }) { return known }
        // An error may be a lost connection, so another time may work.
        guard let answer = try? await client.getUrlPreview(url: link.absoluteString, ts: nil) else { return nil }
        let preview = LinkPreview(json: answer)
        previews.withLock { $0[link] = .some(preview) }
        return preview
    }

    /// Downloads a file, once, and returns where it is on this iPhone.
    func download(_ file: RemoteFile) async throws -> URL {
        let target = Self.location(of: file)
        let folder = target.deletingLastPathComponent()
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

    /// A folder for each file, named after all that identifies it. The name comes from the sender.
    static func location(of file: RemoteFile) -> URL {
        let id = SHA256.hash(data: Data("\(file.media.url)\n\(file.media.json ?? "")".utf8)).map { String(format: "%02x", $0) }.joined()
        let name = file.name.replacing("/", with: "-")
        return downloads.appending(path: id).appending(path: ["", ".", ".."].contains(name) ? "file" : name)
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

    private func key(_ media: Media, _ size: Int?) -> String { "\(media.url)#\(size ?? 0)" }
}
