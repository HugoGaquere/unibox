import AVFoundation
import MatrixRustSDK
import SwiftUI
import UIKit
import XCTest
@testable import Unibox

final class UnitTests: XCTestCase {
    func testDetectsNetworkFromBridgedContactsAndBots() {
        XCTAssertEqual(Network.detect(userIds: ["@me:example.org", "@whatsapp_123:example.org"], for: "@me:example.org"), .whatsapp)
        XCTAssertEqual(Network.detect(userIds: ["@instagrambot:example.org"], for: "@me:example.org"), .instagram)
        XCTAssertEqual(Network.detect(userIds: ["@messenger_42:example.org"], for: "@me:example.org"), .messenger)
        XCTAssertTrue(Network.isBridgeBot("@whatsappbot:example.org", for: "@me:example.org"))
        XCTAssertFalse(Network.isBridgeBot("@whatsapp_123:example.org", for: "@me:example.org"))
    }

    func testOrdinaryUsersAreNotMistakenForBridges() {
        XCTAssertEqual(Network.detect(userIds: [], for: "@me:example.org"), .matrix)
        XCTAssertEqual(Network.detect(userIds: ["@signalman:example.org", "@bob:whatsapp_.org"], for: "@me:example.org"), .matrix)
    }

    func testAccountsOnOtherServersAreNotBridges() {
        XCTAssertEqual(Network.detect(userIds: ["@whatsappbot:evil.org", "@whatsapp_123:evil.org"], for: "@me:example.org"), .matrix)
        XCTAssertFalse(Network.isBridgeBot("@whatsappbot:evil.org", for: "@me:example.org"))
        XCTAssertFalse(Network.isBridgeBot("@whatsappbot:example.org", for: "@me:example.org:8448"))
        XCTAssertTrue(Network.isBridgeBot("@whatsappbot:example.org:8448", for: "@me:example.org:8448"))
    }

    func testPasswordsOnlyGoOverSecureConnections() {
        XCTAssertTrue(MatrixAccount.isInsecure("http://matrix.example.org"))
        XCTAssertTrue(MatrixAccount.isInsecure("HTTP://192.168.1.2:8008"))
        XCTAssertTrue(MatrixAccount.isInsecure("http://localhost.example.org"))
        for server in ["example.org", "https://matrix.example.org", "http://localhost:8008"] { XCTAssertFalse(MatrixAccount.isInsecure(server)) }
    }

    func testDownloadsDontMixUpFiles() {
        func location(_ url: String, _ name: String) -> URL {
            MediaLoader.location(of: RemoteFile(media: Media(avatarUrl: url), name: name, mimeType: "text/plain"))
        }
        XCTAssertEqual(location("mxc://a.org/1", "note.txt"), location("mxc://a.org/1", "note.txt"))
        XCTAssertNotEqual(location("mxc://a.org/1", "note.txt"), location("mxc://b.org/1", "note.txt"))
        XCTAssertEqual(location("mxc://a.org/1", "..").lastPathComponent, "file")
        XCTAssertEqual(location("mxc://a.org/1", "../../note.txt").lastPathComponent, "..-..-note.txt")
    }

    func testListChanges() {
        var list = [1, 2, 3]
        let steps: [(ListChange<Int>, [Int])] = [
            (.append([4, 5]), [1, 2, 3, 4, 5]),
            (.pushFront(0), [0, 1, 2, 3, 4, 5]),
            (.set(1, 9), [0, 9, 2, 3, 4, 5]),
            (.remove(0), [9, 2, 3, 4, 5]),
            (.insert(5, 6), [9, 2, 3, 4, 5, 6]),
            (.truncate(3), [9, 2, 3]),
            (.popFront, [2, 3]),
            (.popBack, [2]),
            (.pushBack(7), [2, 7]),
            (.remove(5), [2, 7]),
            (.reset([8]), [8]),
            (.clear, []),
            (.popFront, []),
        ]
        for (change, expected) in steps {
            list.apply(change)
            XCTAssertEqual(list, expected)
        }
    }

    // MARK: - Inbox

    private func chat(_ id: String, _ network: Network = .whatsapp, unread: Int = 0) -> Chat {
        Chat(id: id, name: id, network: network, previewText: "", date: nil, unreadCount: unread)
    }

    func testInboxShowsEachChatOnceWithUnreadFirst() {
        var muted = chat("muted", unread: 5); muted.isMuted = true
        var reminder = chat("reminder"); reminder.isMarkedUnread = true
        var archived = chat("archived", unread: 1); archived.isArchived = true
        var invite = chat("invite", unread: 1); invite.isInvite = true
        var bot = chat("bot", unread: 1); bot.isBridgeChat = true
        var star = chat("star", .instagram); star.isFavourite = true
        let chats = [chat("read"), muted, chat("new", unread: 2), reminder, archived, invite, bot, star]

        let inbox = InboxSections(chats: chats)
        XCTAssertEqual(inbox.unread.map(\.id), ["new", "reminder"])
        XCTAssertEqual(inbox.recent.map(\.id), ["read", "muted", "star"])
        XCTAssertEqual(InboxSections(chats: chats, network: .instagram).recent.map(\.id), ["star"])
        XCTAssertEqual(InboxSections(chats: chats, folder: .favourites).recent.map(\.id), ["star"])
        XCTAssertEqual(InboxSections(chats: chats, folder: .archived).unread.map(\.id), ["archived"])
    }

    func testLowPriorityOnlyShowsWhenSomeoneNeedsYou() {
        var quiet = chat("quiet", unread: 3); quiet.isLowPriority = true
        var named = chat("named", unread: 1); named.isLowPriority = true; named.mentionsMe = true; named.isMuted = true
        var read = chat("read"); read.isLowPriority = true; read.mentionsMe = true
        var archived = chat("archived"); archived.isLowPriority = true; archived.isArchived = true
        let chats = [chat("new", unread: 1), quiet, named, read, archived]

        XCTAssertEqual(InboxSections(chats: chats).unread.map(\.id), ["new", "named"])
        XCTAssertEqual(InboxSections(chats: chats).recent, [])
        XCTAssertEqual(InboxSections(chats: chats, folder: .lowPriority).recent.map(\.id), ["quiet", "named", "read"])
        XCTAssertEqual(InboxSections(chats: chats, folder: .lowPriority).unread, [])
        XCTAssertEqual(InboxSections(chats: chats, folder: .archived).recent.map(\.id), ["archived"])
    }

    func testSnoozedChatsStayAwayThenComeFirst() {
        var away = chat("away", unread: 9); away.snoozedUntil = .distantFuture; away.isFavourite = true
        var early = chat("early"); early.snoozeEnded = Date(timeIntervalSince1970: 10); early.isArchived = true
        var late = chat("late"); late.snoozeEnded = Date(timeIntervalSince1970: 20)
        let chats = [chat("new", unread: 1), early, away, late]

        XCTAssertEqual(InboxSections(chats: chats).unread.map(\.id), ["late", "early", "new"])
        for folder in [InboxSections.Folder.favourites, .archived, .lowPriority] { XCTAssertTrue(InboxSections(chats: chats, folder: folder).isEmpty) }
    }

    func testSnoozeTimes() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Brussels"))
        func presets(_ day: Int, _ hour: Int) throws -> [String] {
            // 1 January 2027 is a Friday.
            let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 1, day: day, hour: hour, minute: 30)))
            return SnoozePreset.all(now: now, calendar: calendar).map { preset in
                let parts = calendar.dateComponents([.day, .hour], from: preset.date)
                return "\(preset.title) \(parts.day ?? 0) \(parts.hour ?? 0)"
            }
        }
        XCTAssertEqual(try presets(1, 9), ["Later today 1 18", "Tomorrow 2 9", "Next Monday 4 9"])
        XCTAssertEqual(try presets(1, 18), ["Tomorrow 2 9", "Next Monday 4 9"])
        // Tomorrow is Monday, so it isn't offered twice. On a Monday, the next one is a week away.
        XCTAssertEqual(try presets(3, 8), ["Later today 3 18", "Tomorrow 4 9"])
        XCTAssertEqual(try presets(4, 8), ["Later today 4 18", "Tomorrow 5 9", "Next Monday 11 9"])
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 9, minute: 30)))
        XCTAssertEqual(calendar.dateComponents([.hour, .minute], from: SnoozePreset.custom(now: now, calendar: calendar)), DateComponents(hour: 11, minute: 0))
    }

    func testChatSettingsSurviveWhatTheyDontKnow() throws {
        var settings = SavedChatSettings()
        settings.lowPriority = ["!a:example.org"]
        settings.snoozed["!b:example.org"] = .init(until: Date(timeIntervalSince1970: 1_800_000_000), alerts: true)
        settings.isIncognito = true
        settings.incognito["!c:example.org"] = false
        let data = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(SavedChatSettings.self, from: data), settings)
        // Matrix refuses numbers with decimals.
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("1800000000000"))
        let other = #"{"snoozed": "never", "isIncognito": true, "colour": 3}"#
        let read = try JSONDecoder().decode(SavedChatSettings.self, from: Data(other.utf8))
        XCTAssertTrue(read.isIncognito)
        XCTAssertTrue(read.snoozed.isEmpty)
    }

    @MainActor
    func testAChangeTheServerRefusesIsTakenBack() async throws {
        let session = #"{"accessToken": "", "userId": "@a:b", "deviceId": "", "homeserverUrl": "http://localhost:1", "usesStableSync": true, "storeId": "", "storeKey": ""}"#
        let settings = ChatSettings(account: try JSONDecoder().decode(StoredSession.self, from: Data(session.utf8)), cache: nil)
        // As long as the choice isn't known, nobody is told.
        let isPrivate = await settings.readsPrivately("!a:b")
        XCTAssertTrue(isPrivate)
        XCTAssertFalse(settings.isIncognito)
        let change = Task { await settings.setLowPriority("!a:b", true) }
        let isSaved = await change.value
        XCTAssertFalse(isSaved)
        XCTAssertFalse(settings.marked(chat("!a:b")).isLowPriority)
    }

    // MARK: - Shared posts

    func testSharedPostsAreRecognised() {
        let reel = SharedPost(captionHTML: #"<p><a href="https://www.instagram.com/reel/Abc/?id=1&amp;x=2">https://www.instagram.com/reel/Abc/</a></p>"#)
        XCTAssertEqual(reel?.kind, .reel)
        XCTAssertEqual(reel?.url.absoluteString, "https://www.instagram.com/reel/Abc/?id=1&x=2")
        XCTAssertNil(reel?.caption)
        XCTAssertEqual(reel?.appName, "Instagram")

        let post = SharedPost(captionHTML: #"<strong>studio &amp; co</strong><br>New <em>work</em><p><a href="https://instagram.com/p/Xyz">instagram.com/p/Xyz</a></p>"#)
        XCTAssertEqual(post?.kind, .post)
        XCTAssertEqual(post?.caption, "studio & co\nNew work")
        let messenger = SharedPost(captionHTML: #"<a href="https://www.facebook.com/share/r/Abc/">Look at this</a><br><br>https://www.facebook.com/share/r/Abc/"#)
        XCTAssertEqual(messenger?.kind, .reel)
        XCTAssertEqual(messenger?.caption, "Look at this")
        XCTAssertEqual(messenger?.appName, "Facebook")
        XCTAssertEqual(SharedPost(captionHTML: #"<a href="https://www.instagram.com/stories/nina/123">Story</a>"#)?.kind, .story)
        XCTAssertEqual(SharedPost(captionHTML: #"<a href="https://www.instagram.com/nina/reel/123/">a</a>"#)?.kind, .reel)
    }

    func testOtherLinksAreNotSharedPosts() {
        for html in [#"<a href="https://www.instagram.com/nina/">Nina</a>"#, #"<a href="https://instagram.com.example.org/reel/1">a</a>"#,
                     #"<a href="https://notinstagram.com/reel/1">a</a>"#, #"<a href="javascript:instagram.com/reel/1">a</a>"#,
                     "https://www.instagram.com/reel/Abc/"] {
            XCTAssertNil(SharedPost(captionHTML: html), html)
        }
        XCTAssertNil(SharedPost(captionHTML: nil))
        XCTAssertEqual(SharedPost(text: " https://www.instagram.com/reel/Abc/ ")?.kind, .reel)
        XCTAssertNil(SharedPost(text: "Look: https://www.instagram.com/reel/Abc/"))
        XCTAssertNil(SharedPost(text: "https://example.org/reel/Abc/"))
    }

    // MARK: - Transcripts

    func testTranscriptsKeepEverySentence() {
        // Starts over after a pause, with or without saying so.
        var new = TranscriptBuilder()
        new.add("Let's", endsUtterance: false)
        new.add("Let's take the early train", endsUtterance: false)
        new.add("Let's take the early train.", endsUtterance: true)
        new.add("We", endsUtterance: false)
        new.add("We can meet at the station", endsUtterance: false)
        new.add("Bring", endsUtterance: false)
        new.add("Bring coffee.", endsUtterance: true)
        new.add("Bring coffee.", endsUtterance: true)
        XCTAssertEqual(new.text, "Let's take the early train. We can meet at the station Bring coffee.")

        // Repeats everything so far.
        var old = TranscriptBuilder()
        old.add("Let's take the early train", endsUtterance: true)
        old.add("Let's take the early train. We can meet", endsUtterance: true)
        XCTAssertEqual(old.text, "Let's take the early train. We can meet")
        XCTAssertEqual(TranscriptBuilder().text, "")
    }

    func testSpokenLanguageFollowsTheIPhone() {
        let languages = ["en_AU", "en_GB", "fr_CA", "fr_FR"].map(Locale.init(identifier:))
        XCTAssertEqual(SpeechService.best(of: languages, for: ["en-GB"])?.identifier, "en_GB")
        XCTAssertEqual(SpeechService.best(of: languages, for: ["fr-BE", "en-GB"])?.identifier, "fr_FR")
        XCTAssertEqual(SpeechService.best(of: languages, for: ["eo", "en-GB"])?.identifier, "en_GB")
        XCTAssertNil(SpeechService.best(of: languages, for: ["eo"]))
    }

    @MainActor
    func testTranscriptStates() async throws {
        let settings = try XCTUnwrap(UserDefaults(suiteName: "transcripts"))
        settings.set("en_GB", forKey: SpeechService.languageKey)
        defer { settings.removePersistentDomain(forName: "transcripts") }
        var runs = 0
        let service = SpeechService(permission: { .unknown }, askPermission: { .allowed }) { url, _ in
            runs += 1
            switch url.lastPathComponent {
            case "silent": throw SpeechService.Problem.noSpeech
            case "slow": try await Task.sleep(for: .seconds(60))
            default: break
            }
            return "Hello"
        }
        let transcripts = Transcripts(service: service, settings: settings)
        func finish(_ id: String) async throws -> Transcripts.State? {
            for _ in 0..<50 where transcripts.states[id] == .working { try await Task.sleep(for: .milliseconds(20)) }
            return transcripts.states[id]
        }
        let load = { (name: String) in { URL(filePath: "/\(name)") } }

        transcripts.show("a", load: load("a"))
        XCTAssertEqual(transcripts.states["a"], .needsPermission)
        await transcripts.askPermission(for: "a", load: load("a"))
        XCTAssertEqual(transcripts.states["a"], .working)
        var state = try await finish("a")
        XCTAssertEqual(state, .text("Hello"))
        transcripts.hide("a")
        XCTAssertNil(transcripts.states["a"])
        transcripts.show("a", load: load("a"))
        XCTAssertEqual(transcripts.states["a"], .text("Hello"))
        XCTAssertEqual(runs, 1)

        // Giving up on one lets the next start.
        await transcripts.askPermission(for: "b", load: load("slow"))
        try await Task.sleep(for: .milliseconds(50))
        transcripts.hide("b")
        await transcripts.askPermission(for: "c", load: load("silent"))
        state = try await finish("c")
        XCTAssertEqual(state, .noSpeech)
        XCTAssertNil(transcripts.states["b"])
    }

    // MARK: - What each network allows

    func testRulesFollowWhatTheBridgeAnnounces() throws {
        let json = #"{"reply":2,"reaction":1,"edit":2,"edit_max_age":900,"delete":-1,"max_text_length":1000,"file":{"m.image":{}}}"#
        let features = try JSONDecoder().decode(RoomFeatures.self, from: Data(json.utf8))
        let rules = ChatRules(isBridged: true, features: features)
        let now = Date.now
        XCTAssertTrue(rules.canReply)
        XCTAssertTrue(rules.canReact)
        XCTAssertTrue(rules.canEdit(sentAt: now.addingTimeInterval(-60), now: now))
        XCTAssertFalse(rules.canEdit(sentAt: now.addingTimeInterval(-901), now: now))
        XCTAssertFalse(rules.canDelete(sentAt: now, now: now))
        XCTAssertEqual(rules.maxTextLength, 1000)
    }

    func testRulesForFiles() throws {
        let json = #"{"file":{"m.image":{"caption":-1,"max_size":100,"mime_types":{"image/jpeg":2,"image/gif":0}},"m.file":{"mime_types":{"*/*":1}},"org.matrix.msc3245.voice":{"mime_types":{"audio/mp4":2,"audio/ogg":1}}}}"#
        let features = try JSONDecoder().decode(RoomFeatures.self, from: Data(json.utf8))
        var rules = ChatRules(isBridged: true, features: features)
        func problem(_ type: String, _ mimeType: String, _ size: Int) -> String? {
            rules.problem(messageType: type, mimeType: mimeType, size: size, network: .instagram)
        }
        XCTAssertNil(problem("m.image", "image/jpeg", 100))
        XCTAssertNotNil(problem("m.image", "image/jpeg", 101))
        XCTAssertNotNil(problem("m.image", "image/gif", 1))
        XCTAssertNotNil(problem("m.video", "video/mp4", 1))
        XCTAssertNil(problem("m.file", "application/zip", 1))
        XCTAssertFalse(rules.canCaption("m.image"))
        XCTAssertFalse(rules.canSend("m.video"))
        XCTAssertEqual(rules.voiceFormat, .m4a)
        rules.features = nil
        XCTAssertFalse(rules.canSend("m.image") || rules.canSend(ChatRules.voice))
        rules.isBridged = false
        XCTAssertTrue(rules.canSend("m.image") && rules.canCaption("m.image"))
        XCTAssertNil(problem("m.image", "image/gif", 1000))
    }

    // MARK: - Quick reactions

    func testQuickReactions() {
        var reactions = QuickReactions.standard
        XCTAssertEqual(QuickReactions(rawValue: reactions.rawValue), reactions)
        reactions.replace(at: 1, with: "🎉")
        XCTAssertEqual(reactions.favourites, ["❤️", "🎉", "😂", "😮", "😢"])
        // An emoji never appears twice.
        reactions.replace(at: 0, with: "😢")
        XCTAssertEqual(reactions.favourites, ["😢", "🎉", "😂", "😮", "❤️"])
        reactions.move("❤️", to: 1)
        XCTAssertEqual(reactions.favourites, ["😢", "❤️", "🎉", "😂", "😮"])
        XCTAssertNil(QuickReactions(rawValue: "a b c d e f"))
        XCTAssertNil(QuickReactions(rawValue: ""))
    }

    func testEmojiAreRecognised() {
        for emoji in ["❤️", "👍🏽", "✌️", "✌🏽", "👨‍👩‍👧", "🏳️‍🌈", "🇫🇷", "1️⃣"] { XCTAssertTrue(emoji.isOneEmoji, emoji) }
        for text in ["", "a", "1", "#", "👍👍", "ok 👍"] { XCTAssertFalse(text.isOneEmoji, text) }
    }

    @MainActor
    func testPlaybackSpeedIsRemembered() throws {
        let name = "test-\(UUID().uuidString)"
        let settings = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { settings.removePersistentDomain(forName: name) }
        let player = VoicePlayer(settings: settings)
        XCTAssertEqual(player.speed, 1)
        player.nextSpeed()
        XCTAssertEqual(player.speed, 1.5)
        XCTAssertEqual(VoicePlayer(settings: settings).speed, 1.5)
        player.nextSpeed()
        player.nextSpeed()
        XCTAssertEqual(player.speed, 1)
    }

    // MARK: - Voice messages and attachments

    private func temporaryFile(_ name: String) -> URL { URL.temporaryDirectory.appending(path: "\(UUID().uuidString)-\(name)") }

    func testWhatsAppVoiceMessagesPlay() throws {
        let ogg = try Data(contentsOf: XCTUnwrap(Bundle(for: UnitTests.self).url(forResource: "voice", withExtension: "ogg")))
        let stream = try OggOpus.parse(ogg)
        XCTAssertEqual(stream.channels, 1)
        XCTAssertEqual(stream.packets.count, 201)
        XCTAssertEqual(try OggOpus.parse(OggOpus.write(stream)), stream)

        let caf = temporaryFile("voice.caf")
        try OggOpus.cafFile(fromOgg: ogg, to: caf)
        let player = try AVAudioPlayer(contentsOf: caf)
        XCTAssertTrue(player.prepareToPlay())
        XCTAssertEqual(player.duration, 4, accuracy: 0.1)

        XCTAssertNoThrow(try OggOpus.parse(ogg.prefix(ogg.count / 2)))
        XCTAssertThrowsError(try OggOpus.parse(Data("not a voice message, but long enough".utf8)))
    }

    func testRecordingsBecomeOggOpus() throws {
        let caf = temporaryFile("recording.caf")
        try writeTone(to: caf, settings: VoiceRecorder.settings(.oggOpus))
        let stream = try OggOpus.parse(OggOpus.ogg(fromCAF: caf))
        XCTAssertEqual(stream.channels, 1)
        let samples = stream.packets.reduce(0) { $0 + OggOpus.frames(in: $1) }
        XCTAssertEqual(Double(samples) / 48000, 2, accuracy: 0.1)
    }

    /// Two seconds of sound, through the same encoder as the microphone.
    private func writeTone(to url: URL, settings: [String: Any]) throws {
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 96000))
        buffer.frameLength = 96000
        let samples = try XCTUnwrap(buffer.floatChannelData)[0]
        for index in 0..<96000 { samples[index] = sin(Float(index) * 0.05) * 0.5 }
        try file.write(from: buffer)
    }

    func testPhotosAreMadeSmallerAndVideosBecomeMP4() async throws {
        let options = UIGraphicsImageRendererFormat()
        options.scale = 1
        let large = UIGraphicsImageRenderer(size: CGSize(width: 4000, height: 3000), format: options).pngData {
            UIColor.red.setFill()
            $0.fill(CGRect(x: 0, y: 0, width: 4000, height: 3000))
        }
        let photo = try Attachment.image(large)
        XCTAssertEqual(photo.pixelSize, CGSize(width: 2560, height: 1920))
        XCTAssertEqual(photo.mimeType, "image/jpeg")
        XCTAssertEqual(try Data(contentsOf: photo.url).count, photo.size)

        let source = try XCTUnwrap(Bundle(for: UnitTests.self).url(forResource: "video", withExtension: "mp4"))
        let video = try await Attachment.video(source)
        XCTAssertEqual(video.pixelSize.width / video.pixelSize.height, 640.0 / 360, accuracy: 0.02)
        XCTAssertEqual(try XCTUnwrap(video.duration), 3, accuracy: 0.2)
        XCTAssertNotNil(video.preview)
        XCTAssertGreaterThan(video.size, 0)
    }

    func testVideosDontSayWhereTheyWereTaken() async throws {
        func locations(in url: URL) async throws -> [AVMetadataItem] {
            try await AVURLAsset(url: url).load(.metadata).filter { $0.identifier?.rawValue.localizedCaseInsensitiveContains("location") == true
                || $0.commonKey == .commonKeyLocation }
        }
        let source = try XCTUnwrap(Bundle(for: UnitTests.self).url(forResource: "video", withExtension: "mp4"))
        let place = AVMutableMetadataItem()
        place.identifier = .quickTimeMetadataLocationISO6709
        place.dataType = kCMMetadataDataType_QuickTimeMetadataLocation_ISO6709 as String
        place.value = "+48.8577+002.2950/" as NSString
        let export = try XCTUnwrap(AVAssetExportSession(asset: AVURLAsset(url: source), presetName: AVAssetExportPresetPassthrough))
        let located = temporaryFile("located.mov")
        export.outputURL = located
        export.outputFileType = .mov
        export.metadata = [place]
        await export.export()
        let before = try await locations(in: located)
        XCTAssertFalse(before.isEmpty)
        let after = try await locations(in: Attachment.video(located).url)
        XCTAssertTrue(after.isEmpty)
    }

    /// Each bridge files its announcement under its own name.
    func testFeaturesAreFoundWhateverTheBridgeIsCalled() throws {
        let json = #"""
            {"pos": "1/s2", "lists": {}, "rooms": {
              "!a:x": {"required_state": [{"type": "com.beeper.room_features", "state_key": "x/whatsapp", "content": {"reply": 2}}]},
              "!b:x": {"required_state": [{"type": "com.beeper.room_features", "state_key": "x/meta", "content": {"reply": "odd"}},
                                          {"type": "m.room.name", "state_key": "", "content": {}}]},
              "!c:x": {"bump_stamp": 4}}}
            """#
        let changes = try JSONDecoder().decode(BridgeInfo.Changes.self, from: Data(json.utf8))
        XCTAssertEqual(changes.pos, "1/s2")
        XCTAssertEqual(changes.rooms?["!a:x"]?.requiredState?.first?.features?.reply, 2)
        XCTAssertEqual(changes.rooms?["!b:x"]?.requiredState?.compactMap(\.features).count, 0)
    }

    func testMessageRequestsAreRecognised() throws {
        let json = #"""
            {"pos": "1", "rooms": {"!a:x": {"required_state": [
              {"type": "m.bridge", "state_key": "x/instagram", "content": {"channel": {"id": "1", "com.beeper.message_request": true}}},
              {"type": "m.bridge", "state_key": "x/instagram", "content": {"channel": {"id": "1"}}}]}}}
            """#
        let changes = try JSONDecoder().decode(BridgeInfo.Changes.self, from: Data(json.utf8))
        XCTAssertEqual(changes.rooms?["!a:x"]?.requiredState?.map(\.isRequest), [true, false])
    }

    // MARK: - Finding people

    /// The texts come from running mautrix's own formatting code.
    func testRepliesFromBridgeBots() {
        let june = #"<code>17841400000000001</code> / <a href="https://matrix.to/#/@instagram_1:example.org">June_Park &amp; co [x]</a>"#
        let search = BotReply(text: "Search results:\n\n* `17841400000000001` / June_Park & co [x]", html: """
            <p>Search results:</p>
            <ul>
            <li>\(june) - DM portal: <a href="https://matrix.to/#/%21abcDEF_-12:example.org">June Park</a></li>
            <li><code>lid-123</code> / <a href="https://matrix.to/#/@whatsapp_lid-123:example.org">June &lt;3 Palmer (WA)</a></li>
            </ul>
            """)
        XCTAssertEqual(search, .people([
            FoundPerson(id: "@instagram_1:example.org", name: "June_Park & co [x]", chatId: "!abcDEF_-12:example.org"),
            FoundPerson(id: "@whatsapp_lid-123:example.org", name: "June <3 Palmer (WA)"),
        ]))
        XCTAssertEqual(BotReply(text: "Search results:", html: nil), .people([]))
        XCTAssertEqual(BotReply(text: "Found `17841400000000001` / June", html: "Found \(june)"),
                       .people([FoundPerson(id: "@instagram_1:example.org", name: "June_Park & co [x]")]))
        let room = #"<a href="https://matrix.to/#/%2131hneApxJ_1o-63DmFrpeqnkFfWppnzWso1JvH3ogLM">June</a>"#
        for text in ["Created chat with `1` / June: June", "You already have a direct chat with `1` / June at June"] {
            XCTAssertEqual(BotReply(text: text, html: "… \(june) … \(room)"), .chat(id: "!31hneApxJ_1o-63DmFrpeqnkFfWppnzWso1JvH3ogLM",
                                                                                               person: FoundPerson(id: "@instagram_1:example.org", name: "June_Park & co [x]")))
        }
        XCTAssertEqual(BotReply(text: "Failed to resolve identifier: the server said +1202 is not on WhatsApp", html: nil), .people([]))
        XCTAssertEqual(BotReply(text: "Failed to search for users: timeout", html: nil), .failed("Failed to search for users: timeout"))
        XCTAssertEqual(BotReply(text: "You're not logged in", html: nil), .signedOut)
        XCTAssertNil(BotReply(text: "State update for demo: `CONNECTED`", html: nil))
    }

    func testLateAnswersAreNotMistakenForThisOne() {
        let june = FoundPerson(id: "@whatsapp_1:example.org", name: "June")
        let chat = BotReply.chat(id: "!1:example.org", person: june)
        XCTAssertTrue(chat.answersStart(with: june))
        XCTAssertTrue(chat.answersStart(with: FoundPerson(id: "@whatsapp_lid-1:example.org", name: "June")))
        XCTAssertFalse(chat.answersStart(with: FoundPerson(id: "@whatsapp_2:example.org", name: "Tom")))
        XCTAssertFalse(BotReply.people([june]).answersStart(with: june))
        XCTAssertFalse(chat.answersSearch)
        XCTAssertTrue(BotReply.people([]).answersSearch)
    }

    func testPhoneNumbers() {
        XCTAssertEqual(PersonSearch.phoneNumber("+1 (202) 555-0143"), "+12025550143")
        XCTAssertEqual(PersonSearch.phoneNumber("0041 22 555 01 43"), "+41225550143")
        XCTAssertNil(PersonSearch.phoneNumber("202 555 0143"))
        XCTAssertNil(PersonSearch.phoneNumber("+1 202 call me"))
        XCTAssertEqual(Network.phoneNumber(of: "@whatsapp_12025550143:x"), "+12025550143")
        XCTAssertNil(Network.phoneNumber(of: "@whatsapp_lid-123456789:x"))
        XCTAssertNil(Network.phoneNumber(of: "@instagram_12025550143:x"))
        XCTAssertEqual(Network.whatsapp.appURL(contactId: "@whatsapp_12025550143:x")?.absoluteString, "whatsapp://send?phone=12025550143")
        XCTAssertEqual(Network.whatsapp.appURL(contactId: "@whatsapp_lid-1:x")?.absoluteString, "whatsapp://")
        XCTAssertNil(Network.matrix.appURL())
    }

    // MARK: - Mentions

    func testMentionsBecomeLinks() {
        let ann = Mention(userId: "@1:x", name: "Ann"), anna = Mention(userId: "@2:x", name: "Anna Bo")
        let text = "@Anna Bo & @Ann: <ok> @Annette\n@Ann"
        XCTAssertEqual(Mention.ranges(of: [ann, anna], in: text).map(\.mention), [anna, ann, ann])
        let html = Mention.html(text, mentions: [ann, anna])
        XCTAssertEqual(html, #"<a href="https://matrix.to/#/@2:x">Anna Bo</a> &amp; <a href="https://matrix.to/#/@1:x">Ann</a>: "#
            + #"&lt;ok&gt; @Annette<br><a href="https://matrix.to/#/@1:x">Ann</a>"#)
        XCTAssertEqual(MatrixLink.all(in: html).map(\.id), ["@2:x", "@1:x", "@1:x"])

        let links = Message.linked("Hi @Ann, see example.org", mentions: [ann]).runs.compactMap(\.link?.absoluteString)
        XCTAssertEqual(links, ["pip-person:%401%3Ax", "http://example.org"])
    }

    func testNoticesThatNeedTheNativeApp() {
        for text in ["Unsupported message. Use the Instagram app to view.", "Unknown message type, please view it on the WhatsApp app",
                     "You sent a view once message from another device.", "Decrypting message failed, waiting for sender to re-send..."] {
            XCTAssertTrue(Message.needsNativeApp(text), text)
        }
        XCTAssertFalse(Message.needsNativeApp("Nina named the group Sunday Club"))
    }

    func testPreviewsNameTheAuthor() {
        var chat = Chat(id: "a", name: "a", network: .messenger, previewText: "Photo", unreadCount: 0)
        XCTAssertEqual(chat.preview, "Photo")
        chat.previewAuthor = "Nina"
        XCTAssertEqual(chat.preview, "Nina: Photo")
    }

    func testUnsupportedMessagesGetAShortTitle() {
        XCTAssertEqual(Message.unsupportedTitle("Unsupported message. Use the Instagram app to view."), "Unsupported message")
        XCTAssertEqual(Message.unsupportedTitle("Missed call"), "Missed call")
        XCTAssertEqual(Message.unsupportedTitle("See https://example.org/a.b for help"), "See https://example.org/a.b for help")
    }

    func testSharedMediaIsGroupedByPeriod() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        func day(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
            try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)))
        }
        let now = try day(2026, 6, 24)
        XCTAssertEqual(MediaGroup.title(for: try day(2026, 6, 23), calendar: calendar, now: now), "This week")
        XCTAssertEqual(MediaGroup.title(for: try day(2026, 6, 2), calendar: calendar, now: now), "This month")
        XCTAssertEqual(MediaGroup.title(for: try day(2026, 3, 2), calendar: calendar, now: now), "March")
        XCTAssertEqual(MediaGroup.title(for: try day(2025, 3, 2), calendar: calendar, now: now), "March 2025")
    }

    @MainActor
    func testOpeningAScreenAgainGoesBackToIt() {
        let router = Router()
        router.open(.chat("a"))
        router.open(.details(chatId: "a"))
        router.open(.chat("b"))
        router.open(.details(chatId: "a"))
        XCTAssertEqual(router.path, [.chat("a"), .details(chatId: "a")])
        router.close(.chat("a"))
        XCTAssertEqual(router.path, [])
    }

    @MainActor
    func testAScreenWaitsForItsContentButNotForLong() async throws {
        let router = Router()
        router.prepare = { _ in try? await Task.sleep(for: .milliseconds(50)) }
        router.open(.chat("quick"))
        router.open(.chat("tapped again"))
        XCTAssertEqual(router.path, [])
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(router.path, [.chat("quick")])
        router.prepare = { _ in try? await Task.sleep(for: .seconds(5)) }
        router.open(.chat("slow"))
        try await Task.sleep(for: .milliseconds(1000))
        XCTAssertEqual(router.path, [.chat("quick"), .chat("slow")])
    }

    func testUnknownBridgesGetPlainTextAndMatrixGetsEverything() {
        let unknown = ChatRules(isBridged: true, features: nil)
        XCTAssertFalse(unknown.canReply || unknown.canReact || unknown.canEdit(sentAt: .now) || unknown.canDelete(sentAt: .now))
        let matrix = ChatRules(isBridged: false, features: nil)
        XCTAssertTrue(matrix.canReply && matrix.canReact && matrix.canEdit(sentAt: .distantPast) && matrix.canDelete(sentAt: .distantPast))
    }

    // MARK: - Network health and search

    func testBridgeReports() {
        func kind(_ text: String) -> NetworkProblem.Kind?? { NetworkProblem.parse(text, date: .now).map { $0?.kind } }
        XCTAssertEqual(kind("State update for +123: `BAD_CREDENTIALS` (`wa-logged-out`): Signed out"), .some(.signedOut))
        XCTAssertEqual(kind("State update for demo: TRANSIENT_DISCONNECT not resolved after waiting 3 minutes"), .some(.interrupted))
        XCTAssertEqual(kind("State update for a: b: `UNKNOWN_ERROR`"), .some(.unknown))
        XCTAssertEqual(kind("State update for demo: `CONNECTED`"), .some(nil))
        XCTAssertEqual(kind("You're logged in"), nil)
        XCTAssertEqual(kind("He said: State update for demo: `BAD_CREDENTIALS`"), nil)
    }

    func testSearchNeedsEveryWordAndIgnoresPunctuation() {
        XCTAssertEqual(MessageSearch.query("Number 17"), "+body:[number TO number\u{2FA1D}] +body:[17 TO 17\u{2FA1D}]")
        XCTAssertEqual(MessageSearch.words(in: " Don't: \"Café\" a/b 👍 "), ["don", "t", "café", "a", "b"])
        XCTAssertEqual(MessageSearch.query("?!"), "")
    }

    func testSearchHighlights() {
        let text = highlighted("Café, cafe", "cafe")
        XCTAssertEqual(text.runs.filter { $0.backgroundColor != nil }.map { String(text[$0.range].characters) }, ["Café", "cafe"])
        XCTAssertEqual(excerpt("short hiking club", around: "club"), "short hiking club")
        XCTAssertEqual(highlighted("Near the lake", "lak near").runs.filter { $0.backgroundColor != nil }.count, 2)
        let long = String(repeating: "word ", count: 40) + "needle at the end"
        XCTAssertTrue(excerpt(long, around: "needle").hasPrefix("…"))
        XCTAssertTrue(excerpt(long, around: "needle").hasSuffix("needle at the end"))
    }

    // MARK: - Conversation rows

    private func message(_ id: String, from sender: String, at seconds: TimeInterval, isOwn: Bool = false) -> ConversationRow.Item {
        .message(sample(id, from: sender, at: seconds, isOwn: isOwn))
    }

    private func sample(_ id: String, from sender: String, at seconds: TimeInterval = 0, isOwn: Bool = false) -> Message {
        Message(id: id, reference: .eventId(eventId: id), senderId: sender, senderName: sender, isOwn: isOwn,
                date: Date(timeIntervalSince1970: seconds), content: .text(AttributedString(id)), plainText: id)
    }

    func testRowsGroupMessagesAndCountNewOnes() {
        let rows = ConversationRow.rows(from: [
            .day(id: "empty day", date: .now), .hidden,
            .day(id: "day", date: .now),
            message("1", from: "a", at: 0), .hidden, message("2", from: "a", at: 10),
            message("3", from: "a", at: 1000),
            .unread(id: "marker"),
            message("4", from: "a", at: 1001), message("5", from: "me", at: 1002, isOwn: true),
        ])
        XCTAssertEqual(rows.map(\.id), ["day", "1", "2", "3", "marker", "4", "5"])
        let runs = rows.compactMap { row -> String? in
            guard case .message(_, let starts, let ends) = row else { return nil }
            return (starts ? "s" : "-") + (ends ? "e" : "-")
        }
        XCTAssertEqual(runs, ["s-", "-e", "se", "se", "se"])
        XCTAssertEqual(rows[4], .unread(id: "marker", count: 1))
    }

    // MARK: - Who has read a message

    func testReadersOfAMessage() {
        func read(_ id: String, from sender: String, by readers: [String], isOwn: Bool = false) -> Message {
            var message = sample(id, from: sender, isOwn: isOwn)
            message.readers = readers.map { Message.Reader(id: $0, date: Date(timeIntervalSince1970: 60)) }
            return message
        }
        let messages = [read("1", from: "me", by: ["a"], isOwn: true), read("2", from: "b", by: []), read("3", from: "me", by: ["c", "b"], isOwn: true)]
        XCTAssertEqual(messages[0].readAt, Date(timeIntervalSince1970: 60))
        // Whoever wrote or read something later has read this too, at a time nobody knows.
        let readers = Conversation.readers(ofFirst: messages[...])
        XCTAssertEqual(readers.map(\.id), ["a", "b", "c"])
        XCTAssertEqual(readers.map { $0.date != nil }, [true, false, false])
        // Not its own author.
        XCTAssertEqual(Conversation.readers(ofFirst: messages[1...]).map(\.id), ["c"])

        XCTAssertEqual(ReaderPhotos.spoken(["Chloe", "Marc"], more: 0), "Read by \(["Chloe", "Marc"].formatted(.list(type: .and)))")
        XCTAssertTrue(ReaderPhotos.spoken(["Chloe"], more: 138).hasSuffix("138 others"))
    }

    // MARK: - Touch

    func testALateLongPressIsNoTap() {
        XCTAssertTrue(TouchObserver.isLate((duration: 1.2, noticedAt: 100), now: 100.01))
        XCTAssertFalse(TouchObserver.isLate((duration: 0.1, noticedAt: 100), now: 100.01))
        // VoiceOver, a while after a long press.
        XCTAssertFalse(TouchObserver.isLate((duration: 1.2, noticedAt: 100), now: 104))
    }

    @MainActor
    func testHowFarASwipedMessageGoes() {
        let swipe = RowSwipe()
        swipe.move(to: 30)
        XCTAssertEqual(swipe.offset, 0)
        swipe.begin("row")
        swipe.move(to: 30)
        XCTAssertEqual(swipe.offset, 30)
        XCTAssertFalse(swipe.isFarEnough)
        swipe.move(to: 66)
        XCTAssertEqual(swipe.offset, 58, accuracy: 0.01)
        XCTAssertTrue(swipe.isFarEnough)
        swipe.move(to: 500)
        XCTAssertEqual(swipe.offset, 80)
        swipe.move(to: -20)
        XCTAssertEqual(swipe.offset, 0)
        swipe.move(to: 66)
        swipe.end()
        XCTAssertEqual(swipe.offset, 0)
    }

    // MARK: - Quotes

    /// Small text needs a contrast of 4.5, and the box has to differ from its bubble.
    func testQuotesAreReadable() {
        func luminance(_ color: Color, _ style: UIUserInterfaceStyle) -> Double {
            var parts: [CGFloat] = [0, 0, 0]
            UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style)).getRed(&parts[0], green: &parts[1], blue: &parts[2], alpha: nil)
            let linear = parts.map { $0 <= 0.04045 ? Double($0) / 12.92 : pow((Double($0) + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        }
        for style in [UIUserInterfaceStyle.light, .dark] {
            func contrast(_ a: Color, _ b: Color) -> Double {
                let (x, y) = (luminance(a, style), luminance(b, style))
                return (max(x, y) + 0.05) / (min(x, y) + 0.05)
            }
            XCTAssertGreaterThan(contrast(Theme.onAction, Theme.actionQuote), 4.5)
            XCTAssertGreaterThan(contrast(Theme.label, Theme.incomingQuote), 4.5)
            XCTAssertGreaterThan(contrast(Theme.quotedName, Theme.incomingQuote), 4.5)
            XCTAssertGreaterThan(contrast(Theme.action, Theme.actionQuote), 1.3)
            XCTAssertGreaterThan(contrast(Theme.incoming, Theme.incomingQuote), 1.15)
            // Deeper, not lighter.
            XCTAssertLessThan(luminance(Theme.actionQuote, style), luminance(Theme.action, style))
            XCTAssertLessThan(luminance(Theme.incomingQuote, style), luminance(Theme.incoming, style))
        }
    }

    // MARK: - Link previews

    func testLinkPreviewsFromTheServerAndTheBridge() throws {
        let preview = try XCTUnwrap(LinkPreview(json: #"{"og:title": "Six walks\n near the lake", "og:description": null, "og:image": "mxc://x/1", "og:image:width": 860, "og:image:height": "430"}"#))
        XCTAssertEqual(preview.title, "Six walks near the lake")
        XCTAssertNil(preview.summary)
        XCTAssertEqual(preview.picture, Media(avatarUrl: "mxc://x/1"))
        XCTAssertEqual(preview.aspectRatio, 2)
        // An icon is no picture, and a description alone says too little.
        XCTAssertNil(LinkPreview(json: #"{"og:title": "Icon", "og:image": "mxc://x/2", "og:image:width": 32, "og:image:height": 32}"#)?.picture)
        XCTAssertNil(LinkPreview(json: #"{"og:description": "Only this"}"#))
        XCTAssertNil(LinkPreview(json: "{}"))

        let event = #"{"content": {"body": "Look: https://example.org/a", "com.beeper.linkpreviews": [{"matched_url": "https://example.org/a", "og:title": "A", "og:image": "mxc://x/3", "beeper:image:encryption": {"k": 1}}, {"og:title": "No address"}]}}"#
        let attached = LinkPreview.attached(to: event)
        XCTAssertEqual(attached.keys.sorted(), ["https://example.org/a"])
        XCTAssertEqual(attached["https://example.org/a"]?.title, "A")
        XCTAssertNil(attached["https://example.org/a"]?.picture)
        XCTAssertTrue(LinkPreview.attached(to: nil).isEmpty)
        XCTAssertTrue(LinkPreview.attached(to: #"{"content": {"body": "com.beeper.linkpreviews"}}"#).isEmpty)
    }

    func testOnlyTheFirstOrdinaryLinkIsPreviewed() {
        var message = sample("m", from: "a")
        XCTAssertNil(message.previewedLink)
        message.content = .text(Message.linked("First example.org/a, then https://example.org/b"))
        XCTAssertEqual(message.previewedLink?.host(), "example.org")
        XCTAssertEqual(message.previewedLink?.path(), "/a")
        message.post = SharedPost(text: "https://www.instagram.com/reel/Abc/")
        XCTAssertNil(message.previewedLink)
    }

    // MARK: - Drafts

    @MainActor
    func testADraftRemembersWhatItAnswers() {
        let draft = MessageDraft()
        XCTAssertNil(draft.replyToSave)
        draft.reply(to: .unloaded("question", text: "Loading message…"))
        XCTAssertEqual(draft.replyToSave, "question")
        let target = draft.mode.target
        // Another message doesn't belong to this reply. The right one fills it in, and it's still the same reply.
        draft.fillReply(with: sample("other", from: "a"))
        XCTAssertEqual(draft.mode, .reply(.unloaded("question", text: "Loading message…")))
        draft.fillReply(with: sample("question", from: "a"))
        XCTAssertEqual(draft.mode, .reply(sample("question", from: "a")))
        XCTAssertEqual(draft.mode.target, target)

        // An edit in between doesn't end the reply.
        draft.text = "Well"
        draft.edit(sample("sent", from: "me", isOwn: true))
        XCTAssertEqual(draft.replyToSave, "question")
        _ = draft.take()
        XCTAssertEqual(draft.text, "Well")
        XCTAssertEqual(draft.replyToSave, "question")
        draft.cancelMode()
        XCTAssertEqual(draft.mode, .new)
        XCTAssertEqual(draft.text, "Well")
        draft.fillReply(with: sample("question", from: "a"))
        XCTAssertEqual(draft.mode, .new)
    }

    func testWhatTheInboxSaysAboutADraft() {
        func text(_ text: String, _ type: ComposerDraftType) -> String? {
            Chat.text(of: ComposerDraft(plainText: text, htmlText: nil, draftType: type, attachments: []))
        }
        XCTAssertEqual(text("Hello", .newMessage), "Hello")
        XCTAssertEqual(text("Hello", .reply(eventId: "$1")), "Hello")
        XCTAssertEqual(text("", .reply(eventId: "$1")), "Reply")
        XCTAssertNil(text("", .newMessage))
    }

    @MainActor
    func testAnEditGivesTheDraftBack() {
        let draft = MessageDraft()
        draft.text = "Hi @an"
        draft.insertMention(Member(id: "@anna:x", name: "Anna"))
        draft.text += "how are you?"
        draft.edit(sample("sent", from: "me", isOwn: true))
        XCTAssertEqual(draft.text, "sent")
        XCTAssertEqual(draft.textToSave, "Hi @Anna how are you?")
        draft.text = "changed"
        let edit = draft.take()
        XCTAssertEqual(edit.text, "changed")
        XCTAssertTrue(edit.mode.isEdit)
        XCTAssertEqual(draft.text, "Hi @Anna how are you?")
        XCTAssertEqual(draft.mentions.map(\.name), ["Anna"])
        XCTAssertEqual(draft.mode, .new)
    }

    @MainActor
    func testWhatCouldNotBeSentComesBack() {
        let draft = MessageDraft()
        let original = sample("question", from: "a")
        draft.reply(to: original)
        draft.text = "  answer "
        let content = draft.take()
        XCTAssertEqual(content.text, "answer")
        XCTAssertTrue(draft.isBlank)
        XCTAssertEqual(draft.mode, .new)
        draft.putBack(content)
        XCTAssertEqual(draft.text, "answer")
        XCTAssertEqual(draft.mode, .reply(original))
    }

    @MainActor
    func testDeletingTheEndOfANameDeletesTheName() {
        let draft = MessageDraft()
        draft.text = "Hi @"
        draft.insertMention(Member(id: "@anna:x", name: "Anna"))
        draft.text = "Hi @Anna"
        draft.removeBrokenMentions(before: "Hi @Anna ")
        XCTAssertEqual(draft.text, "Hi @Anna")
        draft.text = "Hi @Ann"
        draft.removeBrokenMentions(before: "Hi @Anna")
        XCTAssertEqual(draft.text, "Hi ")
        XCTAssertTrue(draft.mentions.isEmpty)
    }

    // MARK: - Swipes

    func testSwipeActionsAreRemembered() {
        var swipes = SwipeActions.standard
        XCTAssertEqual(SwipeActions(rawValue: swipes.rawValue), swipes)
        swipes.left.set(.first, to: nil)
        XCTAssertEqual(swipes.left.actions, [.mute])
        swipes.left.set(.second, to: .favourite)
        swipes.left.allowsFullSwipe = true
        XCTAssertEqual(swipes.left.actions, [.mute, .favourite])
        XCTAssertEqual(SwipeActions(rawValue: swipes.rawValue), swipes)
        // From a newer version, or damaged.
        XCTAssertEqual(SwipeActions(rawValue: "later,read,full;none,none,button")?.right.actions, [.read])
        XCTAssertNil(SwipeActions(rawValue: "read"))
    }

    // MARK: - Pictures

    func testLargePicturesAreMadeSmaller() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 3000, height: 2000), format: format).pngData { _ in }
        XCTAssertEqual(MediaLoader.decoded(photo, size: 900)?.size, CGSize(width: 1800, height: 1200))
        XCTAssertEqual(MediaLoader.decoded(photo, size: nil)?.size, CGSize(width: 3000, height: 2000))
        let small = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100), format: format).pngData { _ in }
        XCTAssertEqual(MediaLoader.decoded(small, size: 900)?.size, CGSize(width: 100, height: 100))
    }

    func testNothingNewMeansNoDivider() {
        let rows = ConversationRow.rows(from: [message("1", from: "a", at: 0), .unread(id: "marker"),
                                               message("2", from: "me", at: 1, isOwn: true)])
        XCTAssertEqual(rows.map(\.id), ["1", "2"])
    }

    func testLinksAreTappable() {
        let text = Message.linked("See https://example.org/a and 👍 more")
        XCTAssertEqual(text.runs.compactMap(\.link), [URL(string: "https://example.org/a")!])
        XCTAssertEqual(String(text.characters), "See https://example.org/a and 👍 more")
    }
}
