import MatrixRustSDK
import SwiftUI

/// Everything sent in a chat, by kind, newest first.
struct SharedMediaScreen: View {
    enum Kind: String, CaseIterable, Identifiable {
        case photos = "Photos", files = "Files", links = "Links"
        var id: String { rawValue }

        var types: [RoomMessageEventMessageType] {
            switch self {
            case .photos: [.image, .video]
            case .files: [.file, .audio] // Voice messages are audio.
            case .links: [.text]
            }
        }
    }

    let inbox: Inbox
    let chatId: String

    @State private var kind = Kind.photos

    var body: some View {
        Group {
            if let chat = inbox.chat(chatId) {
                SharedMessages(inbox: inbox, chat: chat, kind: kind).id(kind)
            }
        }
        .modifier(EdgeBar(edge: .top, background: Color(.systemGroupedBackground)) {
            Picker("Kind", selection: $kind) { ForEach(Kind.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
        })
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Shared media")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SharedMessages: View {
    let inbox: Inbox
    let chat: Chat
    let kind: SharedMediaScreen.Kind

    @Environment(\.mediaLoader) private var loader
    @Environment(\.openURL) private var openURL
    @Environment(Router.self) private var router
    @State private var source: Conversation?
    @State private var hasFailed = false
    @State private var openedPhoto: OpenedPhoto?
    @State private var openedFile: URL?
    @State private var loadingId: String?
    @State private var errorMessage: String?

    private var messages: [Message] {
        guard let source else { return [] }
        return source.messages.reversed().filter { message in
            switch message.content {
            case .image, .video: kind == .photos
            case .file, .voice: kind == .files
            case .text: kind == .links && !message.links.isEmpty
            default: false
            }
        }
    }

    var body: some View {
        let messages = messages
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(MediaGroup.groups(of: messages)) { group in
                    Text(group.title).font(.title3.bold()).padding(.horizontal, 4).padding(.top, 10).accessibilityAddTraits(.isHeader)
                    if kind == .photos {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 3), spacing: 3) {
                            ForEach(group.messages) { message in tile(message).contextMenu { showInChat(message) } }
                        }
                        .clipShape(.rect(cornerRadius: 20))
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(group.messages) { message in row(message).contextMenu { showInChat(message) } }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 26))
                    }
                }
                if let source, !source.hasAllHistory, !hasFailed {
                    // Appears again each time the end of the list comes into view.
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .task(id: messages.count) { await loadMore(source) }
                }
            }
            .padding(.horizontal, 16)
        }
        .overlay {
            if hasFailed {
                ContentUnavailableView {
                    Label("Couldn't load shared media", systemImage: "exclamationmark.triangle")
                } actions: {
                    Button("Try again") { Task { await open() } }
                }
            } else if messages.isEmpty, source?.hasAllHistory == true {
                switch kind {
                case .photos: ContentUnavailableView("No shared photos", systemImage: "photo", description: Text("Photos and videos shared here will appear in this tab."))
                case .files: ContentUnavailableView("No shared files", systemImage: "doc", description: Text("Files shared here will appear in this tab."))
                case .links: ContentUnavailableView("No shared links", systemImage: "link", description: Text("Links shared here will appear in this tab."))
                }
            }
        }
        .task { if source == nil { await open() } }
        .onDisappear { source?.stop() }
        .fullScreenCover(item: $openedPhoto) { ImageViewer(photo: $0) }
        .quickLookPreview($openedFile)
        .alert("That didn't work", isPresented: isPresent($errorMessage)) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func open() async {
        hasFailed = false
        do { source = try await inbox.openMessages(of: kind.types, in: chat) } catch { hasFailed = true }
    }

    /// Goes back until something new turns up, since most messages are of another kind.
    private func loadMore(_ source: Conversation) async {
        let count = messages.count
        while !Task.isCancelled, !source.hasAllHistory, messages.count == count {
            await source.loadHistory()
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    @ViewBuilder private func tile(_ message: Message) -> some View {
        switch message.content {
        case .image(let media, _, _):
            Button { openedPhoto = OpenedPhoto(message) } label: { square(media) }
                .buttonStyle(.plain)
                .accessibilityLabel("Photo, \(message.senderName), \(message.date.formatted(date: .abbreviated, time: .omitted))")
        case .video(let file, let thumbnail, _, let duration, _):
            Button { open(file, id: message.id) } label: {
                square(thumbnail)
                    .overlay { if loadingId == message.id { ProgressView() } else { PlaySymbol() } }
                    .overlay(alignment: .bottomTrailing) {
                        if let duration, duration > 0 {
                            Text(duration.clock).font(.caption2.monospacedDigit()).foregroundStyle(.white)
                                .padding(.horizontal, 5).padding(.vertical, 2)
                                .background(.black.opacity(0.55), in: .capsule).padding(5)
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Video, \(message.senderName), \(message.date.formatted(date: .abbreviated, time: .omitted))")
        default:
            EmptyView()
        }
    }

    private func square(_ media: Media?) -> some View {
        Theme.incoming
            .aspectRatio(1, contentMode: .fit)
            .overlay { RemoteImage(media: media, size: 400) { Image(systemName: "photo").foregroundStyle(Theme.secondary) } }
            .clipped()
            .contentShape(.rect)
    }

    @ViewBuilder private func row(_ message: Message) -> some View {
        let date = message.date.formatted(date: .abbreviated, time: .omitted)
        switch message.content {
        case .file(let file, let size, _):
            let details = [size?.formatted(.byteCount(style: .file)), message.senderName, date].compactMap { $0 }
            line(symbol: "doc", title: file.name, detail: details.joined(separator: " · "), isBusy: loadingId == message.id) {
                open(file, id: message.id)
            }
        case .voice(let file, let duration, _):
            line(symbol: "waveform", title: "Voice message", detail: [duration.clock, message.senderName, date].joined(separator: " · "),
                 isBusy: loadingId == message.id) { open(file, id: message.id) }
        case .text:
            ForEach(Array(message.links.enumerated()), id: \.offset) { _, link in
                line(symbol: "link", title: link.host() ?? link.absoluteString, detail: link.absoluteString, isBusy: false) { openURL(link) }
            }
        default:
            EmptyView()
        }
    }

    private func line(symbol: String, title: String, detail: String, isBusy: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Group { if isBusy { ProgressView() } else { Image(systemName: symbol).font(.title3).foregroundStyle(Theme.action) } }
                    .frame(width: 42, height: 42)
                    .background(Theme.incoming, in: .rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundStyle(Theme.label)
                    Text(detail).font(.footnote).foregroundStyle(Theme.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 58)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func showInChat(_ message: Message) -> some View {
        if let eventId = message.eventId {
            Button("Show in chat", systemImage: "text.bubble") { router.open(.message(chatId: chat.id, eventId: eventId)) }
        }
        if let link = message.links.first, kind == .links { ShareLink(item: link) }
    }

    private func open(_ file: RemoteFile, id: String) {
        guard loadingId == nil, let loader else { return }
        loadingId = id
        Task {
            // Voice messages from WhatsApp need converting first.
            do { openedFile = try await file.mimeType.hasPrefix("audio/") ? loader.playable(file) : loader.download(file) } catch { errorMessage = friendlyMessage(for: error) }
            loadingId = nil
        }
    }
}

/// Messages from the same week or month.
struct MediaGroup: Identifiable {
    let title: String
    var messages: [Message]
    var id: String { title }

    /// Expects the newest message first.
    static func groups(of messages: [Message]) -> [MediaGroup] {
        var groups: [MediaGroup] = []
        for message in messages {
            let period = title(for: message.date)
            if groups.last?.title == period { groups[groups.count - 1].messages.append(message) } else {
                groups.append(MediaGroup(title: period, messages: [message]))
            }
        }
        return groups
    }

    static func title(for date: Date, calendar: Calendar = .current, now: Date = .now) -> String {
        if calendar.isDate(date, equalTo: now, toGranularity: .weekOfYear) { return "This week" }
        if calendar.isDate(date, equalTo: now, toGranularity: .month) { return "This month" }
        let isThisYear = calendar.isDate(date, equalTo: now, toGranularity: .year)
        return date.formatted(isThisYear ? .dateTime.month(.wide) : .dateTime.month(.wide).year())
    }
}
