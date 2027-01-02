import SwiftUI

/// A message, and below it a card for the page it links to. The card appears once the page's details are known.
struct WithLinkPreview<Content: View>: View {
    let link: URL
    let attached: LinkPreview?
    let alignment: HorizontalAlignment
    /// Whether the server may look at the page now.
    let mayLoad: () async -> Bool
    @ViewBuilder let content: Content

    @Environment(\.mediaLoader) private var loader
    @AppStorage(LinkPreview.key) private var isOn = true
    @State private var loaded: (link: URL, preview: LinkPreview)?

    private var preview: LinkPreview? {
        guard isOn else { return nil }
        if let loaded, loaded.link == link { return loaded.preview }
        return attached ?? loader?.cachedPreview(of: link)
    }

    var body: some View {
        VStack(alignment: alignment, spacing: 5) {
            content
            if let preview { LinkPreviewCard(link: link, preview: preview) }
        }
        .task(id: isOn ? link : nil) {
            guard isOn, preview == nil, let loader, await mayLoad(), let found = await loader.preview(of: link) else { return }
            loaded = (link, found)
        }
    }
}

private struct LinkPreviewCard: View {
    let link: URL
    let preview: LinkPreview
    @Environment(\.openURL) private var openURL

    /// Where the link really leads, whatever the page calls itself.
    private var host: String { link.host()?.replacing(#/^www\./#, with: "") ?? link.absoluteString }

    var body: some View {
        Button { openURL(link) } label: {
            VStack(alignment: .leading, spacing: 0) {
                if let picture = preview.picture {
                    Theme.rule
                        .aspectRatio(min(max(preview.aspectRatio, 1), 2.2), contentMode: .fit)
                        .overlay { RemoteImage(media: picture, size: 900) { Image(systemName: "link").foregroundStyle(Theme.secondary) } }
                        .clipped()
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(host).font(.footnote).foregroundStyle(Theme.secondary).lineLimit(1)
                    if let title = preview.title { Text(title).font(.headline).foregroundStyle(Theme.label).lineLimit(2) }
                    if let summary = preview.summary { Text(summary).font(.subheadline).foregroundStyle(Theme.secondary).lineLimit(3) }
                }
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 15)
                .padding(.vertical, 12)
            }
            .frame(maxWidth: 280, alignment: .leading)
            .background(Theme.incoming)
            .clipShape(.rect(cornerRadius: 21))
            .contentShape(.rect(cornerRadius: 21))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(["Open \(host)", preview.title].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits([.isButton, .isLink])
    }
}
