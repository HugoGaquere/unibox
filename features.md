# Unibox Feature Research & To-Do List

## How to read this file

This list covers what a personal unified iPhone messenger needs after the first version is stable. Unibox connects WhatsApp, Instagram, and Facebook Messenger through a self-hosted Matrix homeserver and mautrix bridges ([mautrix-whatsapp](https://github.com/mautrix/whatsapp/blob/main/pkg/connector/capabilities.go), [mautrix-meta](https://github.com/mautrix/meta/blob/main/pkg/connector/capabilities.go), [mautrix-instagram](https://github.com/mautrix/meta/blob/main/pkg/igconnector/capabilities.go)) using [matrix-rust-components-swift](https://github.com/element-hq/matrix-rust-components-swift) on iOS 17+.

Each item in **Later** has:
- **Value** (`high`, `medium`, `low`): payoff for one person using Unibox daily on one iPhone.
- **Effort** (`small`, `medium`, `large`): rough build effort.
- **Feasibility**: `yes`, `limited (...)`, `needs push`, `needs server work`, or `to check`. Remote push notifications (`aps-environment`) and App Groups (needed for Widgets, Share Extensions, and Notification Service Extensions) require a paid Apple Developer certificate and are marked explicitly. Local notifications (`UNCalendarNotificationTrigger`), on-device speech/translation, Face ID, and `AppIntents` work with a personal signing certificate.

Because mautrix bridges decrypt messages on your server to relay them, bridged chats are not end-to-end encrypted all the way to the recipient.

---

## First version

### Already built (`first-milestone`)
- Sign-in, live chat list, network filters, search by chat name.

### Already planned for v1
- Unread-first inbox; conversations with text, photos, video, files, voice messages, replies, reactions, edits, deletions, read receipts, and typing indicators.
- Favourites, mute, archive; unified search; starting a chat; chat details; network health; settings; light and dark mode; accessibility.

### Gaps in the v1 plan (worth addressing in design now)
- **GAP — Mark as unread:** An unread-first inbox breaks down the first time you open a chat to read it and cannot reply immediately. Needs a "Mark as unread" action on chat rows (and ideally swipe). Supported natively in `matrix-rust-sdk` via `Room::set_unread_flag` (`m.marked_unread`). Sources: [Beeper](https://help.beeper.com/en_US/ios/beeper-ios-managing-your-inbox), [WhatsApp](https://faq.whatsapp.com/1470216183498937), [matrix-rust-sdk](https://github.com/matrix-org/matrix-rust-sdk/blob/main/bindings/matrix-sdk-ffi/src/room/mod.rs).
- **GAP — Draft persistence and inbox draft indicator:** Leaving a half-typed message to check another chat should never lose your text, and the chat list row should show a `Draft:` preview so unfinished replies are not forgotten. Supported by `save_composer_draft` / `load_composer_draft` in `matrix-rust-sdk`. Sources: [Telegram](https://telegram.org/blog/drafts), [WhatsApp](https://me.mashable.com/tech/49034/whatsapp-launches-message-drafts-feature-to-save-incomplete-chats).
- **GAP — Message requests (Instagram and Messenger):** Messages from people you are not connected with arrive as Message Requests (or Matrix room invites) and require an Accept / Decline flow. Both `mautrix-meta` and `mautrix-instagram` expose `MessageRequest` with accept-button support; v1 needs a place in the inbox and a banner in the chat view for pending requests. Sources: [mautrix-meta](https://github.com/mautrix/meta/blob/main/pkg/connector/capabilities.go), [Apple Messages](https://support.apple.com/guide/iphone/report-spam-and-block-senders-iph3f94d910d/ios).
- **GAP — Per-network capability limits, fallback cards, and "Open in native app":** Bridges differ sharply (for example: Instagram web sessions reject generic files, drop media captions, and cap messages at 1,000 characters; WhatsApp caps edits at 15 minutes and deletions at 48 hours; Instagram Reels/Stories, view-once media, and missed calls cannot be handled natively). In [r/beeper discussions](https://www.reddit.com/r/beeper/comments/1jszqu9/things_that_are_stopping_me_from_moving_to_beeper/) and [feature requests](https://www.reddit.com/r/beeper/comments/1gzznwc/emergent_feature_requests/), unsupported media and silent send failures are a top reason people switch back to native apps. v1 should respect per-network limits in the composer, render clean fallback cards for unsupported items, and include a one-tap "Open in WhatsApp / Instagram / Messenger" escape hatch in Chat Details.
- **GAP — Offline send queue and failed-message retry states:** Spotty mobile connections and brief bridge hiccups cause "still sending" loops if the UI lacks explicit states. `matrix-rust-sdk` includes a built-in send queue (`enable_send_queue`, `retry_send`, `abort_send`); v1 message bubbles need clear sending, failed, and tap-to-retry states. Sources: [matrix-rust-sdk](https://github.com/matrix-org/matrix-rust-sdk/blob/main/bindings/matrix-sdk-ffi/src/timeline/mod.rs), [r/beeper bug reports](https://www.reddit.com/r/beeper/comments/1oc32bw/beeper_ios_bugs/).
- **GAP — In-chat unread divider and jump-to-unread / jump-to-bottom button:** Opening an active group chat with 30 new messages should show a divider where unread messages begin and let you jump straight to the first unread message or back to the latest message. Supported via `fully_read_event_id` in `matrix-rust-sdk`. Sources: [Element X](https://github.com/element-hq/element-x-ios/pull/6432), [Apple Messages](https://support.apple.com/guide/iphone/keep-track-of-messages-iphe9b48b89e/ios), [Beeper](https://help.beeper.com/en_US/beeper-plus/merge-chats-getting-started-guide).
- **GAP — `@Mentions` composer autocomplete and highlighting:** Typing `@` in a group chat should suggest members, send proper Matrix intentional mentions (`FmtUserLink` / `FmtAtRoomMention`, supported by all three bridges), and visually highlight messages that mention you—especially in muted chats. Sources: [WhatsApp](https://blog.whatsapp.com/never-miss-what-matters-in-your-group-chats), [mautrix-whatsapp](https://github.com/mautrix/whatsapp/blob/main/pkg/connector/capabilities.go).

---

## Later

### Catching up

- [ ] **Low Priority inbox** — Move noisy chats out of the main inbox so they stay hidden and quiet unless someone `@mentions` or replies to you, without new messages pulling them back in.
  Apps: [Beeper](https://help.beeper.com/en_US/ios/beeper-ios-managing-your-inbox), [Element X](https://github.com/matrix-org/matrix-rust-sdk/blob/main/bindings/matrix-sdk-ffi/src/room/mod.rs) · Value: high · Effort: small · Feasibility: yes (`m.lowpriority` room tag in `matrix-rust-sdk`).
- [ ] **Snooze a chat** — Temporarily hide and silence a chat until a chosen time (later today, tomorrow, next week, or custom), then resurface it at the top of the inbox.
  Apps: [Beeper](https://help.beeper.com/en_US/beeper-plus/how-do-i-snooze-a-chat) · Value: high · Effort: medium · Feasibility: limited (client state or Matrix account data plus local iOS `UNCalendarNotificationTrigger` works without push; resurfaced chats alert locally on-device rather than via remote push).
- [ ] **Message and chat reminders** — Attach a timed reminder to a specific message or conversation so it returns with a reminder badge when you are ready to answer.
  Apps: [Beeper](https://help.beeper.com/en_US/beeper-plus/chat-reminders-getting-started-guide), [Telegram](https://telegram.org/blog/scheduled-reminders-themes) · Value: high · Effort: medium · Feasibility: yes (local store or Matrix account data plus iOS local notifications, no push entitlement required).
- [ ] **Mentions and replies filter** — Filter the chat list to show only unread group conversations where someone `@mentioned` you or replied directly to one of your messages.
  Apps: [WhatsApp](https://blog.whatsapp.com/never-miss-what-matters-in-your-group-chats), [Element X](https://github.com/matrix-org/matrix-rust-sdk/blob/main/bindings/matrix-sdk-ffi/src/room/room_info.rs) · Value: medium · Effort: small · Feasibility: yes (`RoomInfo.num_unread_mentions` is exposed in `matrix-rust-sdk`).
- [ ] **Auto-archive read chats** — Automatically move read conversations into Archive after a set number of days to keep the main inbox close to zero.
  Apps: [Beeper](https://www.reddit.com/r/beeper/comments/1kdwepb/will_autoarchive_be_coming_back/) · Value: medium · Effort: small · Feasibility: yes (client-side rule applied on sync/launch).
- [ ] **Jump to next unread chat** — Tap one button (or press a shortcut on an external keyboard) inside a conversation to move directly to the next unread chat without bouncing back to the inbox.
  Apps: [Beeper](https://help.beeper.com/en_US/desktop/beeper-desktop-how-to-navigate-beeper-with-keyboard-shortcuts) · Value: medium · Effort: small · Feasibility: yes.
- [ ] **Threads view** — Read and reply inside threaded sub-conversations with an Unread Threads summary, useful once Slack or Discord are added later.
  Apps: [Beeper](https://help.beeper.com/en_US/quick-references/what-are-threads-in-beeper-and-how-do-i-use-them), [Element X](https://github.com/element-hq/element-x-ios/blob/develop/CHANGES.md) · Value: low · Effort: medium · Feasibility: limited (`matrix-rust-sdk` has full thread support, but today only WhatsApp community announcement groups and Messenger community groups bridge threads).

### Writing and replying

- [ ] **Swipe to reply** — Swipe right on any message bubble with one thumb to immediately quote and reply to it.
  Apps: [Apple Messages](https://support.apple.com/guide/iphone/send-and-reply-to-messages-iph82fb73ba3/ios), WhatsApp, Instagram, Messenger, Telegram, Signal · Value: high · Effort: small · Feasibility: yes.
- [ ] **Quick reaction bar and double-tap to react** — Double-tap a message to send a default reaction (such as ❤️ or 👍) or pick from a customizable quick-reaction strip before opening the full emoji picker.
  Apps: [Apple Messages](https://support.apple.com/guide/iphone/react-with-tapbacks-iph018d3c336/ios), [Telegram](https://telegram.org/blog/reactions-spoilers-translations), Instagram, Messenger · Value: high · Effort: small · Feasibility: yes (WhatsApp, Messenger, and Instagram allow one reaction per user per message).
- [ ] **Forward messages (single and multi-select)** — Select one or several messages or media items and forward them to one or more chats across any connected network.
  Apps: [Beeper](https://help.beeper.com/en_US/quick-references/how-to-forward-a-message-in-beeper), [Element X](https://github.com/element-hq/element-x-ios/pull/6383), WhatsApp, Telegram · Value: high · Effort: small · Feasibility: yes (re-sends content to target rooms; `mautrix-whatsapp` also supports MSC4553 forward metadata).
- [ ] **Send Later (scheduled messages)** — Compose a message now and schedule it to send automatically at a future date and time so you do not wake people up or forget a follow-up.
  Apps: [Beeper](https://help.beeper.com/en_US/beeper-plus/send-later-getting-started-guide), [Apple Messages](https://support.apple.com/guide/iphone/iph5ae9a7be6/ios), [Telegram](https://telegram.org/blog/scheduled-reminders-themes), [Instagram](https://about.instagram.com/blog/announcements/new-instagram-dm-update-2025) · Value: high · Effort: medium · Feasibility: needs server work (iOS cannot guarantee background sends when closed; requires Matrix delayed events [MSC4140](https://github.com/matrix-org/matrix-rust-sdk/blob/main/bindings/matrix-sdk-ffi/src/room/delayed_events.rs) on a supporting homeserver or a small self-hosted scheduler service).
- [ ] **Text formatting toolbar and Markdown** — Style text with bold, italic, strikethrough, inline code, code blocks, and blockquotes via Markdown or the text-selection menu.
  Apps: [Signal](https://support.signal.org/hc/en-us/articles/6325622209178-Text-Formatting), [Apple Messages](https://support.apple.com/guide/iphone/format-text-and-animate-messages-iphe5c5af4d4/ios), WhatsApp, Telegram · Value: medium · Effort: small · Feasibility: yes (`mautrix-whatsapp`, `mautrix-meta`, and `mautrix-instagram` all support these formats).
- [ ] **Reply with a voice message** — Record and send a voice note attached directly as a reply to a specific message.
  Apps: [Element X](https://github.com/element-hq/element-x-ios/pull/6307), WhatsApp, Telegram · Value: medium · Effort: small · Feasibility: yes.
- [ ] **Partial text quoting** — Highlight a single sentence inside a long message and quote only that excerpt in your reply.
  Apps: [Telegram](https://telegram.org/blog/reply-revolution) · Value: medium · Effort: small · Feasibility: limited (client can insert a Markdown blockquote inside a normal reply; bridges do not carry native partial-quote metadata).
- [ ] **Interactive polls** — Create and vote in polls directly inside group chats without switching to the native app.
  Apps: [WhatsApp](https://faq.whatsapp.com/796470361614974), [Apple Messages](https://support.apple.com/guide/iphone/poll-people-in-a-conversation-iphde1787df4/ios), [Element X](https://github.com/matrix-org/matrix-rust-sdk/blob/main/bindings/matrix-sdk-ffi/src/timeline/mod.rs), Signal · Value: medium · Effort: medium · Feasibility: limited (full in `mautrix-whatsapp`; partial and multiple-choice-only in unencrypted Messenger groups and Instagram native sessions; unsupported in encrypted Messenger).
- [ ] **Edit history viewer** — Tap the "edited" tag on any modified message to inspect its previous versions.
  Apps: [Element X](https://github.com/matrix-org/matrix-rust-sdk/blob/main/bindings/matrix-sdk-ffi/src/timeline/mod.rs) · Value: low · Effort: small · Feasibility: yes (`Timeline::edit_revisions` is exposed in `matrix-rust-sdk`).

### Finding things

- [ ] **Shared media, links, and files browser** — Open a tabbed gallery in Chat Details to browse every photo, video, document, and link shared in that conversation.
  Apps: [Beeper](https://help.beeper.com/en_US/quick-references/viewing-photo-and-video-galleries-in-beeper), [Element X](https://github.com/element-hq/element-x-ios/pull/6500), WhatsApp, Telegram · Value: high · Effort: medium · Feasibility: yes (`TimelineFilter::OnlyMessage` in `matrix-rust-sdk` filters images, videos, files, and audio; links can be extracted client-side).
- [ ] **In-chat search with jump-to-message** — Search keywords inside the current conversation and step through matching messages in context.
  Apps: [Beeper requests](https://www.reddit.com/r/beeper/comments/1gzznwc/emergent_feature_requests/), WhatsApp, Telegram, Apple Messages · Value: high · Effort: small · Feasibility: limited (fast over cached events via `matrix-rust-sdk` [SearchService](https://github.com/matrix-org/matrix-rust-sdk/blob/main/bindings/matrix-sdk-ffi/src/search_service.rs); older uncached history requires local backfill or server-side search).
- [ ] **Bookmarks / Starred messages** — Save important messages (addresses, confirmation numbers, links) from any network into one private Bookmarks view.
  Apps: [Beeper](https://help.beeper.com/en_US/quick-references/bookmarks), [Telegram](https://telegram.org/blog/new-saved-messages-and-9-more), WhatsApp · Value: high · Effort: small · Feasibility: yes (store room and event IDs in Matrix account data via `Client::set_account_data`; private to Unibox, not synced to WhatsApp Starred Messages).
- [ ] **Search filter chips (network, sender, media type, date)** — Narrow unified search results with quick filters such as network, sender, has-photo, has-file, or has-link.
  Apps: [Beeper](https://help.beeper.com/en_US/desktop/useful-desktop-search-filters), [WhatsApp](https://faq.whatsapp.com/1470216183498937), Telegram · Value: high · Effort: medium · Feasibility: limited (works well over locally indexed Matrix history; unindexed remote history is limited by homeserver search capabilities).
- [ ] **Jump to date (calendar picker)** — Pick a date on a calendar inside a chat to jump straight to that day's messages without endless scrolling.
  Apps: [Beeper](https://www.beeper.com/changelog/ios/4.0.17-12572), [Telegram](https://telegram.org/blog/shared-media-scrolling-calendar-join-requests-and-more) · Value: medium · Effort: medium · Feasibility: to check (verify whether `matrix-rust-components-swift` exposes Matrix's `/timestamp_to_event` endpoint or if it needs a direct HTTP call to the homeserver).
- [ ] **Pinned messages inside a chat** — Pin key messages (an address, gate code, or plan) to a collapsible banner at the top of a conversation.
  Apps: [WhatsApp](https://faq.whatsapp.com/294619079641794), [Instagram](https://about.instagram.com/blog/announcements/new-instagram-dm-update-2025), [Element X](https://github.com/matrix-org/matrix-rust-sdk/blob/main/bindings/matrix-sdk-ffi/src/timeline/mod.rs), Signal · Value: medium · Effort: small · Feasibility: limited (works inside Unibox via `Timeline::pin_event` and `TimelineFocus::PinnedEvents`, but `mautrix-whatsapp` and `mautrix-meta` do not currently advertise pin syncing with native apps).
- [ ] **Note to Self (personal scratchpad)** — Keep a pinned self-chat for jotting down links, photos, and quick thoughts, either via a private Matrix room or WhatsApp's bridged "Message Yourself" chat.
  Apps: [Beeper](https://help.beeper.com/en_US/quick-references/note-to-self-what-is-it), [Signal](https://support.signal.org/hc/en-us/articles/360043272451-Note-to-Self), [Telegram](https://telegram.org/blog/new-saved-messages-and-9-more), [WhatsApp](https://github.com/mautrix/whatsapp/blob/main/pkg/connector/capabilities.go) · Value: medium · Effort: small · Feasibility: yes.

### Organising

- [ ] **Custom labels / chat folders** — Group chats from any network into custom tabs (such as Family, Work, Travel, or Projects) instead of filtering only by network.
  Apps: [Beeper](https://help.beeper.com/en_US/quick-references/how-to-create-and-manage-labels), [WhatsApp](https://faq.whatsapp.com/1470216183498937), [Telegram](https://telegram.org/blog/folders), [Signal](https://support.signal.org/hc/en-us/articles/8323539335578-Chat-Folders) · Value: high · Effort: medium · Feasibility: yes (Matrix custom room tags `u.*`, Matrix Spaces, or account data).
- [ ] **Merged chats (same person across networks)** — Combine 1:1 chats with the same person on WhatsApp, Instagram, and Messenger into one unified timeline with a picker to choose which network sends your next message.
  Apps: [Beeper](https://help.beeper.com/en_US/beeper-plus/merge-chats-getting-started-guide) · Value: high · Effort: large · Feasibility: yes (client-side merge of multiple Matrix rooms stored in Matrix account data; complex timeline interleaving, pagination, and reply-routing UI).
- [ ] **Drafts filter** — View all conversations that currently have an unsent draft in one tap.
  Apps: [WhatsApp](https://me.mashable.com/tech/49034/whatsapp-launches-message-drafts-feature-to-save-incomplete-chats), [Telegram](https://telegram.org/blog/drafts) · Value: medium · Effort: small · Feasibility: yes (tracks rooms with non-empty `ComposerDraft`).
- [ ] **Pinned chats strip with drag-to-reorder** — Display favourite chats as compact avatar bubbles at the top of the inbox and drag them into your preferred order.
  Apps: [Beeper](https://help.beeper.com/en_US/ios/beeper-ios-managing-your-inbox), [Apple Messages](https://support.apple.com/guide/iphone/keep-track-of-messages-iphe9b48b89e/ios) · Value: medium · Effort: small · Feasibility: yes (`Room::set_is_favourite` in `matrix-rust-sdk` accepts a `tag_order` value).
- [ ] **Custom contact nicknames** — Override cryptic handles (especially Instagram usernames) with the person's real name locally across the inbox and search.
  Apps: [Instagram](https://about.fb.com/news/2024/11/new-ways-to-connect-through-dms/), [Beeper](https://help.beeper.com/en_US/quick-references/manage-contacts-beeper) · Value: medium · Effort: small · Feasibility: yes (local or Matrix account-data name overrides; does not rename the remote chat).
- [ ] **Group management in Chat Details** — Edit group title, photo, and description, add or remove members, and leave a group directly from Unibox.
  Apps: WhatsApp, Messenger, Instagram, [Element X](https://github.com/matrix-org/matrix-rust-sdk/blob/main/bindings/matrix-sdk-ffi/src/room/mod.rs) · Value: medium · Effort: medium · Feasibility: limited (`mautrix-whatsapp` and `mautrix-meta` support name, avatar, invite, kick, and leave in standard groups; encrypted Messenger does not support name/avatar changes, and Instagram admin roles are restricted).

### Media, voice, and rich content

- [ ] **Voice playback speed, waveform scrubbing, and Raise to Listen** — Play voice messages at 1x, 1.5x, or 2x speed, drag the waveform to scrub, keep listening while switching chats, and lift the iPhone to your ear to route audio to the earpiece.
  Apps: [WhatsApp](https://blog.whatsapp.com/making-voice-messages-better), [Beeper](https://help.beeper.com/en_US/ios/how-do-i-stop-voice-messages-playing-through-the-earpiece-on-iphone-raise-to-listen), [Telegram](https://telegram.org/blog/video-1000), Element X · Value: high · Effort: small · Feasibility: yes (`AVAudioPlayer` rate + iOS proximity sensor + `AVAudioSession`).
- [ ] **On-device voice message transcription** — Convert incoming voice notes into readable text directly under the audio bubble so you can read them in quiet or noisy places.
  Apps: [Beeper](https://help.beeper.com/en_US/beeper-plus/voice-transcriptions), [WhatsApp](https://faq.whatsapp.com/241617298315321), [Apple Messages](https://support.apple.com/guide/iphone/use-audio-messages-iph2e42d3117/ios), [Telegram](https://telegram.org/blog/topics-in-groups-collectible-usernames) · Value: high · Effort: medium · Feasibility: yes (Apple's on-device [SFSpeechRecognizer](https://developer.apple.com/documentation/speech/sfspeechrecognizer) with `requiresOnDeviceRecognition = true`, or a bundled on-device Whisper model; no server or paid entitlement needed).
- [ ] **Multi-photo album grouping and carousel viewer** — Group consecutive photos from the same sender into a tidy grid bubble, with a smooth full-screen swipe viewer and optional auto-save to Photos.
  Apps: [Messenger](https://about.fb.com/news/2024/04/hd-photos-shared-albums-and-more-on-messenger/), [Beeper](https://help.beeper.com/en_US/ios/beeper-ios-app-settings), WhatsApp, Telegram · Value: high · Effort: medium · Feasibility: yes (client-side grouping of adjacent media timeline items).
- [ ] **Lockable hands-free voice recording with pause and preview** — Slide up to lock recording without holding the button, pause and resume mid-recording, and play back your draft before sending.
  Apps: [WhatsApp](https://blog.whatsapp.com/making-voice-messages-better), Telegram, Signal, Element X · Value: medium · Effort: small · Feasibility: yes.
- [ ] **On-device message translation** — Long-press any foreign-language message to translate it locally without sending private chats to a cloud translation API.
  Apps: [Beeper](https://help.beeper.com/en_US/ios/how-to-translate-a-message-on-beeper-ios), [Instagram](https://about.instagram.com/blog/announcements/new-instagram-dm-update-2025), [Telegram](https://telegram.org/blog/reactions-spoilers-translations) · Value: medium · Effort: small · Feasibility: limited (Apple's on-device [Translation framework](https://developer.apple.com/documentation/translation) requires iOS 17.4+ for the system sheet and iOS 18+ for inline translation).
- [ ] **Rich link previews** — Show website title, summary, and thumbnail cards for shared URLs, with a privacy toggle to turn previews off.
  Apps: [Telegram](https://telegram.org/blog/reply-revolution), [Element X](https://github.com/element-hq/element-x-ios/pull/6526), WhatsApp, Messenger, Instagram · Value: medium · Effort: small · Feasibility: yes (local `LPMetadataProvider` or homeserver URL preview API; `mautrix-whatsapp` also handles previews).
- [ ] **HD / Original quality upload toggle and EXIF location stripping** — Choose between fast compressed photos/videos and full quality, and strip GPS location metadata from photos before uploading.
  Apps: [WhatsApp](https://faq.whatsapp.com/759301289012856), [Messenger](https://about.fb.com/news/2024/04/hd-photos-shared-albums-and-more-on-messenger/), [Element X](https://github.com/element-hq/element-x-ios/pull/6381) · Value: medium · Effort: small · Feasibility: yes (client-side compression and ImageIO metadata stripping; respect bridge file caps: 25 MB on Instagram/unencrypted Messenger, 100 MB on encrypted Messenger, 2 GB on WhatsApp).
- [ ] **Photo crop and markup before sending** — Crop, draw, highlight, or label an image inside the send preview before uploading it.
  Apps: [Element X](https://github.com/element-hq/element-x-ios/pull/6616), WhatsApp, Apple Messages, Signal, Telegram · Value: medium · Effort: small · Feasibility: yes (Apple `PencilKit` and native crop UI on iOS 17).
- [ ] **Static location sharing** — Share a map pin of your current or chosen location, and open received pins in Apple Maps or Google Maps.
  Apps: [Beeper](https://help.beeper.com/en_US/quick-references/how-do-i-share-my-location-in-a-chat), [Element X](https://github.com/matrix-org/matrix-rust-sdk/blob/main/bindings/matrix-sdk-ffi/src/timeline/mod.rs), WhatsApp · Value: medium · Effort: medium · Feasibility: limited (`mautrix-whatsapp` supports sending and receiving locations; `mautrix-meta` receives Messenger locations only and does not support sending locations to Messenger or Instagram).
- [ ] **Stickers and GIF picker** — Send imported network sticker packs and browse/search GIFs directly from the composer.
  Apps: [Element X](https://github.com/element-hq/element-x-ios/pull/6565), WhatsApp, Instagram, Messenger, Telegram · Value: medium · Effort: medium · Feasibility: limited (all three bridges support stickers, GIFs, and sticker pack imports; searching a third-party GIF library like GIPHY or Klipy needs an API key).
- [ ] **Document scanner in the attachment tray** — Use the iPhone camera to scan, deskew, and send paper documents as a PDF directly from the chat composer.
  Apps: [WhatsApp](https://blog.whatsapp.com/new-feature-roundup-updates-to-group-chats-events-calls-channels-and-more) · Value: medium · Effort: small · Feasibility: limited (`VNDocumentCameraViewController` works natively on iOS 17, but Instagram web sessions do not accept PDF file uploads).

### Privacy and security

- [ ] **Incognito mode (read without sending read receipts)** — Open and read messages without sending public read receipts (globally, per chat, or via a quick toggle), clearing your own unread dot privately.
  Apps: [Beeper](https://help.beeper.com/en_US/beeper-plus/incognito-mode-getting-started-guide) · Value: high · Effort: small · Feasibility: yes (`matrix-rust-sdk` supports `ReceiptType::ReadPrivate`, which clears unread state on Matrix without triggering bridge read receipts; note that sending a reply still triggers implicit read receipts on all three bridges).
- [ ] **Face ID / Passcode app lock and per-chat lock** — Lock the whole app behind Face ID or device passcode (with app-switcher blur), or hide and lock specific sensitive chats behind Face ID.
  Apps: [Beeper](https://help.beeper.com/en_US/quick-references/how-do-i-lock-my-beeper-app-or-chats-with-biometrics), [WhatsApp](https://blog.whatsapp.com/chat-lock-making-your-most-intimate-conversations-even-more-private), [Signal](https://support.signal.org/hc/en-us/articles/360007059572-Screen-Lock), [Element X](https://github.com/element-hq/element-x-ios/pull/6364) · Value: high · Effort: small · Feasibility: yes (Apple `LocalAuthentication` + `scenePhase` privacy blur; no paid entitlement needed).
- [ ] **Per-chat privacy toggles (typing indicators and read receipts)** — Disable outbound typing notices or public read receipts either globally or for individual chats.
  Apps: [Beeper](https://help.beeper.com/en_US/beeper-plus/incognito-mode-getting-started-guide), Signal, WhatsApp, Element X · Value: medium · Effort: small · Feasibility: yes (omit `typing_notice` calls and use `ReceiptType::ReadPrivate`).
- [ ] **Block user and spam controls** — Block a sender or hide/decline spam chats directly from Chat Details without opening the native app.
  Apps: [Beeper](https://help.beeper.com/en_US/quick-references/how-to-handle-spam-messages-in-beeper), [Apple Messages](https://support.apple.com/guide/iphone/report-spam-and-block-senders-iph3f94d910d/ios), WhatsApp · Value: medium · Effort: small · Feasibility: limited (`mautrix-whatsapp`, `mautrix-meta`, and `mautrix-instagram` advertise `BlockUser: true` on DMs and Matrix has `ignore_user`, but exact bridge block triggers should be verified per bridge).
- [ ] **Disappearing message timers** — View and change disappearing message timers inside supported chats from Chat Details.
  Apps: [WhatsApp](https://faq.whatsapp.com/673193694148537), [Signal](https://support.signal.org/hc/en-us/articles/360007320771-Set-and-manage-disappearing-messages), [Messenger](https://about.fb.com/news/2020/11/new-messaging-features-on-instagram-and-messenger/) · Value: low · Effort: small · Feasibility: limited (`mautrix-whatsapp` supports 24h/7d/90d and encrypted `mautrix-meta` supports 24h via `StateBeeperDisappearingTimer`; unencrypted Messenger and Instagram do not support it).

### Notifications and focus

- [ ] **Smart notification modes (Mentions-only, timed mute, keywords)** — Mute a chat for a fixed duration (1 hour, 8 hours, 1 week) or notify only on `@mentions`, replies, or chosen keywords.
  Apps: [Element X](https://github.com/matrix-org/matrix-rust-sdk/blob/main/bindings/matrix-sdk-ffi/src/notification_settings.rs), [Beeper](https://help.beeper.com/en_US/ios/beeper-ios-managing-your-inbox), WhatsApp, Telegram · Value: high · Effort: small · Feasibility: needs push (Matrix push rules work via `NotificationSettings` and control in-app unread highlights right away, but background banners require APNs).
- [ ] **iOS Focus Filters** — Tie iPhone Focus modes (Work, Personal, Sleep) to Unibox labels or networks so Work Focus shows only work chats and hides personal clutter.
  Apps: [Beeper](https://help.beeper.com/en_US/ios/beeper-ios-using-focus-modes-with-beeper), Apple Messages · Value: high · Effort: medium · Feasibility: yes (Apple [Focus Filters](https://developer.apple.com/documentation/appintents/focus) via `AppIntents` work without Push or App Groups; silencing background alerts additionally needs push).
- [ ] **Active Hours per label** — Put a recurring schedule on a label (for example, weekdays 9:00–18:00 for Work) so those chats automatically tuck away outside active hours.
  Apps: [Beeper](https://www.beeper.com/changelog) · Value: medium · Effort: medium · Feasibility: limited (hiding chats in the app UI works locally; muting background alerts on schedule needs push).
- [ ] **Rich notifications with inline reply, mark-as-read, and sender avatars** — Reply, mark read, and see the contact's photo directly on the Lock Screen and mirrored smartwatch notifications.
  Apps: [Beeper](https://www.reddit.com/r/beeper/comments/1oc32bw/beeper_ios_bugs/), WhatsApp, Apple Messages, Element X · Value: high · Effort: large · Feasibility: needs push (requires APNs, a Notification Service Extension with an App Group entitlement, and `INSendMessageIntent` Communication Notifications).
- [ ] **Per-chat / per-network notification sounds and reaction alert toggle** — Assign distinct sounds to WhatsApp, Instagram, Messenger, or VIP contacts, and stop emoji reactions from buzzing your phone.
  Apps: [Beeper](https://help.beeper.com/en_US/ios/how-do-i-set-a-notification-sound-for-a-chat-on-beeper-ios), WhatsApp, Telegram · Value: medium · Effort: small · Feasibility: needs push (requires APNs + Notification Service Extension + App Group entitlement to read per-chat sound settings).
- [ ] **Custom unread badge logic** — Choose whether the app icon badge counts unread chats, total unread messages, or only non-muted/mention items.
  Apps: [Beeper](https://help.beeper.com/en_US/desktop/how-does-the-badge-count-works), Telegram · Value: medium · Effort: small · Feasibility: limited (updates cleanly while the app runs via `UNUserNotificationCenter`; keeping the badge accurate in the background needs push).

### Personalising and iOS integration

- [ ] **Customizable inbox swipe gestures** — Configure Swipe Left and Swipe Right on inbox rows to trigger your preferred actions (Mark Read/Unread, Archive, Mute, Pin, Snooze, Low Priority, Remind Me).
  Apps: [Beeper](https://help.beeper.com/en_US/ios/beeper-ios-app-settings), Telegram · Value: high · Effort: small · Feasibility: yes.
- [ ] **iOS Share Extension (share into Unibox)** — Share links, photos, and files from Safari, Photos, or any app straight into one or several Unibox chats.
  Apps: [Element X](https://github.com/element-hq/element-x-ios/pull/6620), WhatsApp, Telegram, Beeper · Value: high · Effort: medium · Feasibility: limited (requires a Share Extension target and an App Group entitlement to share the Matrix session, which needs a paid Apple Developer account; free personal profiles strip App Groups).
- [ ] **Inbox density and composer preferences** — Switch between compact and detailed inbox rows, toggle colored network icons, disable GIF autoplay, and choose whether the Return key sends or inserts a newline.
  Apps: [Beeper](https://help.beeper.com/en_US/ios/beeper-ios-app-settings), [Beeper iOS v4.0.17](https://www.beeper.com/changelog/ios/4.0.17-12572) · Value: medium · Effort: small · Feasibility: yes.
- [ ] **Storage and media cache manager** — Inspect how much storage cached photos and videos use, set an automatic retention cap, and clear caches in one tap.
  Apps: [Beeper](https://help.beeper.com/en_US/quick-references/how-do-i-manage-storage-on-beeper-desktop), [Element X](https://github.com/matrix-org/matrix-rust-sdk/blob/main/bindings/matrix-sdk-ffi/src/client.rs), WhatsApp, Telegram · Value: medium · Effort: small · Feasibility: yes (`Client::set_media_retention_policy` and `Client::clear_caches` are built into `matrix-rust-sdk`).
- [ ] **Siri Shortcuts and Action Button (App Intents)** — Trigger quick actions like "Open Unread", "Message [contact]", or "Toggle Incognito" from Apple Shortcuts, Spotlight, or the iPhone Action Button.
  Apps: [Beeper](https://blog.beeper.com/2025/07/16/the-new-beeper/), WhatsApp, Apple Messages · Value: medium · Effort: small · Feasibility: yes (`AppIntents` runs inside the main app process on iOS 17 without App Groups or a paid developer account).
- [ ] **Home Screen and Lock Screen widgets** — Show unread counts or quick-launch shortcuts to pinned contacts right on the Home Screen or Lock Screen.
  Apps: WhatsApp, Apple Messages, Telegram · Value: medium · Effort: medium · Feasibility: limited (WidgetKit requires an App Group entitlement to share inbox data with the widget extension, which needs a paid Apple Developer account).
- [ ] **Custom app icons and accent colors** — Pick an alternate Home Screen icon and chat bubble accent color.
  Apps: [Beeper](https://blog.beeper.com/2025/07/16/the-new-beeper/), Telegram, Signal · Value: low · Effort: small · Feasibility: yes (`UIApplication.shared.setAlternateIconName` needs no special entitlements).

---

## Top ten

The ten features to add first once v1 is stable, ordered by daily payoff per unit of effort (all ten work even without APNs or a paid Apple certificate):

1. **Swipe to reply** — Tiny effort and constant daily use; matches muscle memory from every major messenger.
2. **Quick reaction bar and double-tap to react** — Small effort that removes friction from the most common low-effort response.
3. **Customizable inbox swipe gestures** — Turns the inbox into a fast one-thumb triage workflow for mark unread, archive, mute, and low priority.
4. **Low Priority inbox** — Small effort using Matrix's built-in `m.lowpriority` tag; permanently keeps noisy groups out of the main inbox while preserving `@mentions`.
5. **Voice playback speed, waveform scrubbing, and Raise to Listen** — Small client-only win that makes long WhatsApp and Instagram voice notes pleasant to handle.
6. **On-device voice message transcription** — High daily value in quiet places using Apple's local speech recognition, with no server or paid API.
7. **Incognito mode (read without sending read receipts)** — Small effort via `matrix-rust-sdk` private read receipts; lets you read calmly without triggering "Seen" until you reply.
8. **Forward messages (single and multi-select)** — Small effort and a real unified-inbox payoff: move a photo or link from WhatsApp directly to Messenger or Instagram.
9. **Shared media, links, and files browser** — Backed by `matrix-rust-sdk` timeline filtering; saves endless scrolling when hunting for a past photo, PDF, or link.
10. **Snooze a chat** — Delivers Beeper's signature inbox-zero workflow using local iOS notifications, no push entitlement required.

*(If you settle on a paid Apple Developer certificate, **iOS Share Extension** and **Smart notification modes / Rich notifications** jump straight to the top alongside these.)*

---

## Not worth it or not possible

- **Voice and video calls across bridged networks** — Neither `mautrix-whatsapp` nor `mautrix-meta` bridges live VoIP calls, and iOS CallKit + VoIP push requires paid entitlements and APNs. Open the native app for calls.
- **True end-to-end encryption to the remote recipient** — Not possible with server-side mautrix bridges because the server must decrypt messages to relay them. True E2EE requires direct on-device protocol connections (as in [Beeper On-Device](https://blog.beeper.com/2025/07/16/the-new-beeper/)), which replaces the Matrix bridge architecture entirely.
- **Sending or reliably opening WhatsApp "View Once" media** — WhatsApp restricts view-once photos, videos, and voice notes on linked companion devices by design ([WhatsApp FAQ](https://faq.whatsapp.com/1077018839582332)). Render a clear placeholder with "Open in WhatsApp" instead.
- **iMessage bridging** — Apple actively blocks third-party iMessage bridges and has flagged bridged numbers as spam; on an iPhone, Apple Messages is already native.
- **CarPlay messaging UI** — Requires an Apple-approved CarPlay messaging entitlement that personal sideloaded certificates cannot obtain.
- **Silent messages ("Send without sound")** — [Telegram-specific feature](https://telegram.org/blog/silent-messages-slow-mode); WhatsApp, Messenger, and Instagram bridges have no way to silence a recipient's phone.
- **Live location broadcasting** — Although `matrix-rust-sdk` includes live location APIs, neither `mautrix-whatsapp` nor `mautrix-meta` bridges live location streams ([mautrix-meta roadmap](https://github.com/mautrix/meta/blob/main/ROADMAP.md)). Static pins are enough.
- **Animated text effects, screen effects, and synced chat themes** — Proprietary to Apple Messages, Instagram, and Messenger; bridges do not sync them across networks.
- **Instagram Stories / Notes / WhatsApp Status creation and feeds** — Bridges only surface story replies or basic status updates; building social feeds works against Unibox's calm inbox goal.
- **Multi-account switching, shared team inboxes, and CRM pipelines** — Unibox is for one person on one iPhone; adding multi-account UI, team assignment, or client pipelines adds major complexity for no benefit.
- **Cloud AI assistant, auto-replies, or server-side message summaries** — Requires paid cloud LLM APIs or heavy server hardware and sends private chats to third parties; on-device transcription and translation cover the practical wins privately.
- **Standalone Apple Watch app** — High maintenance cost and paid-signing requirements; if push notifications are enabled later, iOS mirrors notifications to Apple Watch automatically.
