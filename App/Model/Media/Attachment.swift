import AVFoundation
import CoreTransferable
import Foundation
import MatrixRustSDK
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// A photo, video or file chosen to be sent.
struct Attachment: Identifiable {
    enum Kind { case image, video, file }

    let id = UUID()
    var kind: Kind
    var url: URL
    var mimeType: String
    var size: Int
    var pixelSize = CGSize.zero
    var duration: TimeInterval?
    var preview: UIImage?

    var name: String { url.lastPathComponent }

    /// How bridges name this kind of message.
    var messageType: String {
        switch kind {
        case .image: "m.image"
        case .video: "m.video"
        case .file: "m.file"
        }
    }

    // MARK: - Preparing

    static func load(_ item: PhotosPickerItem) async throws -> Attachment {
        if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
            guard let movie = try await item.loadTransferable(type: PickedMovie.self) else { throw unreadable }
            defer { try? FileManager.default.removeItem(at: movie.url.deletingLastPathComponent()) }
            return try await video(movie.url)
        }
        guard let data = try await item.loadTransferable(type: Data.self) else { throw unreadable }
        return try image(data)
    }

    /// Photos go out as JPEG at a sensible size: not every network accepts the iPhone's own format.
    static func image(_ data: Data) throws -> Attachment {
        guard let original = UIImage(data: data) else { throw unreadable }
        // An animation would lose its frames.
        if data.starts(with: Array("GIF8".utf8)) {
            let url = try temporaryFile("animation.gif", data)
            return Attachment(kind: .image, url: url, mimeType: "image/gif", size: data.count,
                              pixelSize: original.size, preview: original)
        }
        let scale = min(1, 2560 / max(original.size.width * original.scale, original.size.height * original.scale))
        let size = CGSize(width: (original.size.width * original.scale * scale).rounded(),
                          height: (original.size.height * original.scale * scale).rounded())
        let options = UIGraphicsImageRendererFormat()
        options.scale = 1
        options.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: options).image { _ in original.draw(in: CGRect(origin: .zero, size: size)) }
        guard let jpeg = image.jpegData(compressionQuality: 0.85) else { throw unreadable }
        return Attachment(kind: .image, url: try temporaryFile("photo.jpg", jpeg), mimeType: "image/jpeg", size: jpeg.count,
                          pixelSize: size, preview: image)
    }

    /// Videos go out as 720p MP4, which every network accepts.
    static func video(_ source: URL) async throws -> Attachment {
        let asset = AVURLAsset(url: source)
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPreset1280x720) else { throw unreadable }
        let output = try temporaryFolder().appending(path: "video.mp4")
        export.outputURL = output
        export.outputFileType = .mp4
        export.shouldOptimizeForNetworkUse = true
        // Leaves out where the video was taken. Photos lose it when they are drawn again.
        export.metadataItemFilter = .forSharing()
        await export.export()
        guard export.status == .completed else { throw export.error ?? unreadable }

        let result = AVURLAsset(url: output)
        let generator = AVAssetImageGenerator(asset: result)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 800, height: 800)
        let frame = try? await generator.image(at: .zero).image
        var size = CGSize.zero
        if let track = try await result.loadTracks(withMediaType: .video).first {
            let (natural, transform) = try await track.load(.naturalSize, .preferredTransform)
            size = CGRect(origin: .zero, size: natural).applying(transform).size
        }
        return Attachment(kind: .video, url: output, mimeType: "video/mp4", size: fileSize(output),
                          pixelSize: CGSize(width: abs(size.width), height: abs(size.height)),
                          duration: try await result.load(.duration).seconds, preview: frame.map(UIImage.init(cgImage:)))
    }

    /// Copies a file chosen in the Files app, which is only readable for a moment.
    static func file(_ source: URL) throws -> Attachment {
        let hasAccess = source.startAccessingSecurityScopedResource()
        defer { if hasAccess { source.stopAccessingSecurityScopedResource() } }
        let copy = try temporaryFolder().appending(path: source.lastPathComponent)
        try FileManager.default.copyItem(at: source, to: copy)
        let type = UTType(filenameExtension: source.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        return Attachment(kind: .file, url: copy, mimeType: type, size: fileSize(copy))
    }

    /// Call when it won't be sent after all.
    func delete() { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    /// Deletes what was prepared and never sent, for example because Pip was closed.
    static func deleteLeftovers() {
        for folder in [outgoing, picked, VoiceRecorder.recordings] { try? FileManager.default.removeItem(at: folder) }
    }

    private static let outgoing = URL.temporaryDirectory.appending(path: "outgoing")
    fileprivate static let picked = URL.temporaryDirectory.appending(path: "picked")

    private static let unreadable = ActionError("This item can't be read.")

    private static func temporaryFolder() throws -> URL {
        let folder = outgoing.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static func temporaryFile(_ name: String, _ data: Data) throws -> URL {
        let url = try temporaryFolder().appending(path: name)
        try data.write(to: url)
        return url
    }

    private static func fileSize(_ url: URL) -> Int {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
    }
}

private struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            // The received file disappears when this returns.
            let folder = Attachment.picked.appending(path: UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let copy = folder.appending(path: received.file.lastPathComponent)
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PickedMovie(url: copy)
        }
    }
}
