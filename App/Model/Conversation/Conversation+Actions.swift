import Foundation
import MatrixRustSDK

/// Writing, and everything you can do with a message.
extension Conversation {
    // MARK: - Writing

    /// Characters left, or nil when the network announces no limit.
    var remainingCharacters: Int? { rules.maxTextLength.map { $0 - draft.text.count } }

    var canSend: Bool {
        !draft.isBlank && (remainingCharacters ?? 0) >= 0 && !isReplyTargetDeleted
    }

    func send() async {
        guard canSend else { return }
        let content = draft.take()
        do {
            let message = try Self.message(content.text, mentions: content.mentions)
            switch content.mode {
            case .new:
                _ = try await timeline.send(msg: message)
            case .reply(let original):
                guard let eventId = original.eventId else { throw ActionError("This message can't be replied to yet.") }
                _ = try await timeline.sendReply(msg: message, eventId: eventId)
            case .edit(let original):
                guard rules.canEdit(sentAt: original.date) else {
                    draft.putBack(content)
                    isEditTooLate = true
                    return
                }
                try await timeline.edit(eventOrTransactionId: original.reference, newContent: .roomMessage(content: message))
            }
            await saveDraft()
            if isRequest { Task { await waitForAcceptance() } }
        } catch {
            draft.putBack(content)
            errorMessage = friendlyMessage(for: error)
        }
    }

    private static func message(_ text: String, mentions: [Mention]) throws -> RoomMessageEventContentWithoutRelation {
        let used = Mention.ranges(of: mentions, in: text).map(\.mention)
        guard !used.isEmpty else {
            return try messageEventContentNew(msgtype: .text(content: TextMessageContent(body: text, formatted: nil)))
        }
        return messageEventContentFromHtml(body: text, htmlBody: Mention.html(text, mentions: used))
            .withMentions(mentions: Mentions(userIds: Array(Set(used.map(\.userId))), room: false))
    }

    /// Sends a command to a bridge's bot, in its own chat, and waits for an answer that fits. Nil when there was none.
    func ask(_ command: String, seconds: Double = 20, accepting fits: (BotReply) -> Bool) async throws -> BotReply? {
        let ownUserId = room.ownUserId()
        let known = Set(messages.compactMap(\.eventId))
        _ = try await timeline.send(msg: Self.message(command, mentions: []))
        let deadline = Date.now.addingTimeInterval(seconds)
        while Date.now < deadline {
            try await Task.sleep(for: .milliseconds(150))
            for message in messages where Network.isBridgeBot(message.senderId, for: ownUserId) {
                guard let eventId = message.eventId, !known.contains(eventId),
                      let reply = BotReply(text: message.plainText, html: message.html), fits(reply) else { continue }
                return reply
            }
        }
        return nil
    }

    // MARK: - Attachments

    /// Sends files in order. The caption goes with the first one.
    func send(_ attachments: [Attachment], caption: String) async {
        let caption = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        await attempt {
            for (index, attachment) in attachments.enumerated() {
                if let problem = self.rules.problem(messageType: attachment.messageType, mimeType: attachment.mimeType,
                                                    size: attachment.size, network: self.chat.network) {
                    throw ActionError(problem)
                }
                let parameters = self.upload(attachment.url, caption: index == 0 && !caption.isEmpty ? caption : nil)
                let (width, height) = (UInt64(attachment.pixelSize.width), UInt64(attachment.pixelSize.height))
                let handle: SendAttachmentJoinHandle
                switch attachment.kind {
                case .image:
                    handle = try self.timeline.sendImage(params: parameters, thumbnailSource: nil, imageInfo: ImageInfo(
                        height: height, width: width, mimetype: attachment.mimeType, size: UInt64(attachment.size),
                        thumbnailInfo: nil, thumbnailSource: nil, blurhash: nil, isAnimated: attachment.mimeType == "image/gif"))
                case .video:
                    let thumbnail = attachment.preview?.jpegData(compressionQuality: 0.7)
                    let size = attachment.preview?.size ?? .zero
                    handle = try self.timeline.sendVideo(
                        params: parameters, thumbnailSource: thumbnail.map { .data(bytes: $0, filename: "thumbnail.jpg") },
                        videoInfo: VideoInfo(
                            duration: attachment.duration, height: height, width: width, mimetype: attachment.mimeType,
                            size: UInt64(attachment.size),
                            thumbnailInfo: thumbnail.map { ThumbnailInfo(height: UInt64(size.height), width: UInt64(size.width),
                                                                         mimetype: "image/jpeg", size: UInt64($0.count)) },
                            thumbnailSource: nil, blurhash: nil))
                case .file:
                    handle = try self.timeline.sendFile(params: parameters, fileInfo: FileInfo(
                        mimetype: attachment.mimeType, size: UInt64(attachment.size), thumbnailInfo: nil, thumbnailSource: nil))
                }
                self.draft.finishReply()
                await self.saveDraft()
                try await handle.join()
                // The SDK keeps its own copy until the upload succeeds.
                attachment.delete()
            }
        }
    }

    /// Returns false when the recording wasn't accepted, so that it isn't thrown away.
    func send(_ recording: VoiceRecorder.Recording) async -> Bool {
        await attempt {
            let size = (try? recording.url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if let problem = self.rules.problem(messageType: ChatRules.voice, mimeType: recording.mimeType, size: size,
                                                network: self.chat.network) { throw ActionError(problem) }
            let handle = try self.timeline.sendVoiceMessage(
                params: self.upload(recording.url, caption: nil),
                audioInfo: AudioInfo(duration: recording.duration, size: UInt64(size), mimetype: recording.mimeType),
                waveform: recording.waveform)
            self.draft.finishReply()
            await self.saveDraft()
            try await handle.join()
        }
    }

    private func upload(_ url: URL, caption: String?) -> UploadParameters {
        var replyTo: String?
        if case .reply(let message) = draft.mode { replyTo = message.eventId }
        return UploadParameters(source: .file(filename: url.path), caption: caption, formattedCaption: nil, mentions: nil,
                                inReplyTo: replyTo)
    }

    // MARK: - Message actions

    func canReply(to message: Message) -> Bool {
        (!isRequest || requestAnswer == .reply) && rules.canReply && message.canBeRepliedTo && message.eventId != nil
    }
    func canReact(to message: Message) -> Bool {
        !isRequest && rules.canReact && message.eventId != nil && message.content != .deleted
    }
    func canDelete(_ message: Message) -> Bool {
        message.isOwn && message.eventId != nil && message.content != .deleted && rules.canDelete(sentAt: message.date)
    }
    func canEdit(_ message: Message) -> Bool {
        guard case .text = message.content else { return false }
        return message.isOwn && message.isEditable && message.eventId != nil && rules.canEdit(sentAt: message.date)
    }

    /// True once the message you are replying to is gone.
    var isReplyTargetDeleted: Bool {
        guard case .reply(let target) = draft.mode else { return false }
        return target.content == .deleted || messages.contains { $0.eventId == target.eventId && $0.content == .deleted }
    }

    func toggleReaction(_ key: String, on message: Message) async {
        await attempt { _ = try await self.timeline.toggleReaction(itemId: message.reference, key: key) }
    }

    func delete(_ message: Message) async {
        await attempt { try await self.timeline.redactEvent(eventOrTransactionId: message.reference, reason: nil) }
    }

    func retry(_ message: Message) async {
        await attempt { _ = try await self.timeline.retrySend(itemId: message.reference, target: .event) }
    }

    func discard(_ message: Message) async {
        await attempt { _ = try await self.timeline.abortSend(itemId: message.reference, target: .event) }
    }

    @discardableResult
    private func attempt(_ action: () async throws -> Void) async -> Bool {
        do {
            try await action()
            return true
        } catch {
            errorMessage = friendlyMessage(for: error)
            return false
        }
    }

    // MARK: - Forwarding

    /// Oldest first.
    var selectedMessages: [Message] { messages.filter { selection?.contains($0.id) == true } }

    /// The messages as they can be sent again. Files stay on the server, so nothing is uploaded twice.
    func copies(of messages: [Message]) async throws -> [RoomMessageEventContentWithoutRelation] {
        var copies: [RoomMessageEventContentWithoutRelation] = []
        for message in messages {
            guard let eventId = message.eventId else { continue }
            let event = try await timeline.getEventTimelineItemByEventId(eventId: eventId)
            guard case .msgLike(let content) = event.content, case .message(let original) = content.kind else {
                throw ActionError("This message can't be forwarded.")
            }
            if case .text = message.content {
                // What was on screen, without anything Pip doesn't show: the message may have been edited since, its
                // hidden formatting may say something else, and the people it names aren't in the other chat.
                copies.append(try messageEventContentNew(msgtype: .text(content: TextMessageContent(body: message.plainText, formatted: nil))))
            } else {
                copies.append(try messageEventContentNew(msgtype: original.msgType))
            }
        }
        return copies
    }

    /// Sends and waits until the server has it.
    func deliver(_ content: RoomMessageEventContentWithoutRelation) async -> Forwarding.Progress {
        for _ in 0..<100 where revision == 0 { try? await Task.sleep(for: .milliseconds(50)) }
        let latest = messages.last?.id
        do { _ = try await timeline.send(msg: content) } catch { return .failed }
        let deadline = Date.now.addingTimeInterval(30)
        while Date.now < deadline {
            let start = messages.lastIndex { $0.id == latest }.map { $0 + 1 } ?? 0
            if let sent = messages[start...].last(where: \.isOwn) {
                if sent.sendState == .sent, sent.eventId != nil { return .sent }
                if sent.sendState == .failed {
                    await discard(sent)
                    return .failed
                }
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return .unconfirmed
    }
}
