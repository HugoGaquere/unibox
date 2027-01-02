import SwiftUI

private struct MediaLoaderKey: EnvironmentKey {
    static let defaultValue: MediaLoader? = nil
}

extension EnvironmentValues {
    var mediaLoader: MediaLoader? {
        get { self[MediaLoaderKey.self] }
        set { self[MediaLoaderKey.self] = newValue }
    }
}

/// A picture from the Matrix server. It is there at once when it was shown before.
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

/// A round picture, or initials when there is none.
struct Avatar: View {
    let name: String
    let media: Media?
    var tint: Color = Theme.secondary
    let size: CGFloat

    var body: some View {
        RemoteImage(media: media, size: 192) {
            Text(initials)
                .font(.system(size: size * 0.36, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(tint.opacity(0.15))
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }

    private var initials: String {
        String(name.split(separator: " ").prefix(2).compactMap(\.first)).uppercased()
    }
}
