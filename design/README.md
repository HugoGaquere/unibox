# Pip for iPhone

[Feature atlas](FEATURES.md) · [iOS 27 and Liquid Glass](GLASS.md) · [Keyboard layouts](FEATURES.md#message-box-above-the-keyboard) · [First version](FEATURES.md#first-version) · [Top ten](FEATURES.md#top-ten)

**Build direction A with one change.** Unread sits above Recent. Keep the clean white list, blue actions and bubbles, horizontal network filters and small letter badges. A person checking in between other tasks should immediately see who needs a reply, which account will send it and whether any messages have stopped arriving.

<img src="mockups/light/inbox.png" width="31%" alt="Inbox with three unread conversations"> <img src="mockups/light/chat.png" width="31%" alt="WhatsApp conversation showing a photo, reaction and voice message"> <img src="mockups/dark/inbox.png" width="31%" alt="Inbox in dark mode">

Use the [light](mockups/light) and [dark](mockups/dark) boards as references at 402 × 874 pt, exported at 2×. [Editable sources and export instructions](mockups/source/README.md) · [App icon](icon/pip.png) · [Icon source](icon/pip.svg). The earlier [studies](mockups/directions) record the decision only.

## App identity

<img src="icon/pip.png" width="96" alt="Pip, a black bird with a cream wing and an orange beak on yellow">

Use **Pip** as the Home Screen name and in all app copy. Use [the four original layers](GLASS.md#app-icon) in Icon Composer for the Home Screen. Retain the [opaque 1024 × 1024 PNG](icon/pip.png) as the reference and fallback. Let iOS mask the corners. The original bird faces right. Keep the yellow gradient, white wing and clear space around it. Use a 94 pt rounded version on [sign-in](mockups/light/sign-in.png) and [first sync](mockups/light/sync.png). Keep the existing blue controls and outgoing bubbles.

## One inbox, one stack

- [Sign in](mockups/light/sign-in.png) → [First sync](mockups/light/sync.png) → **Inbox** → **Conversation** → [Chat details](mockups/light/details.png) → [Shared media](mockups/light/shared.png). Push for depth. Present media full screen.
- Search transforms the inbox in place. Compose and the profile photo present **New chat** and **Settings** as large sheets with their own navigation stacks. Dismiss returns to the same filter and scroll position. There is only one daily destination, so omit tabs.
- Use SwiftUI navigation, List, toolbar, searchable, sheets, Forms, menus, alerts and native back gestures. On iOS 27 and 26 let the system own Liquid Glass, bottom search and scroll edges. Separate Filter and Settings. Place one prominent New chat button beside Search. On 17–18 use system materials, search under the title and Compose in the trailing toolbar. Let the OS choose exact placements and insets. Keep glass off content.
- Use a custom horizontal row of buttons for variable-length network names that outgrow a segmented control. Custom avatar overlays and bubbles keep network and sender legible. Use a bottom safe-area bar on iOS 26+ and a safe-area inset on 17–18. [Platform guide](GLASS.md) covers the exact APIs, app changes and fallbacks.

## Inbox

**Scope first.** Start on All. Show configured networks in stable order, including disconnected ones. [Selecting a network](mockups/light/filtered.png) filters both sections. Scroll chips horizontally as needed, reveal selection, keep it through navigation. The [filter menu](mockups/light/filters.png) switches Inbox ↔ [Favourites](mockups/light/favourites.png) or pushes [Archived](mockups/light/archived.png). Favourites keeps the same sorting. A star never changes rank.

**Each chat appears once.** Exclude archived and management rooms. Within each section sort by latest message descending, breaking ties by room ID. Unread contains unmuted chats with unread messages plus explicit Mark as unread reminders. Show four at most, then [See all N unread chats](mockups/light/many.png) pushes the entire scoped set. Count chats here and messages on rows. Recent excludes the full unread set. Omit empty sections. Muted arrivals stay in Recent with a grey dot. Manual reminders use a blue dot when there is no count. Keep the visible row anchored during sync and defer moves during gestures. Apply read moves on return.

**Row anatomy.** At default size allow 85 pt, 20 pt margins, a 54 pt circular photo or initials, then 15 pt to text. Inset hairlines to text. Name and optional star or muted bell precede a trailing local time. Below, truncate the preview before the 21 pt minimum count capsule (99+). Prefer a saved draft, then active typing, then the latest message with group sender, “You” or media type and duration. Preserve the last message time during typing.

**Network.** Place WA, IG or Msg on the avatar’s lower trailing edge, 18 pt fill with 5 pt horizontal padding and a 2 pt canvas ring. Use plain letters and independent colours, no logos. Expand names in conversation headers, details, search, pickers and VoiceOver. Use confirmed bridge metadata. Reserve MX for confirmed native rooms and use “Unknown network” in details when unresolved.

**Actions.** Swipe right to toggle read. [Swipe left](mockups/light/swipe.png) for Mute and Archive, or Unarchive. [Long press](mockups/light/chat-actions.png) also offers Favourite. Offer Undo for Archive. Map Archive to low priority and keep new arrivals there. Explain these settings affect Pip, with no promise of changes in the source app. Keep actions per chat for v1. Show pending invites in a counted Invitations row above Unread. Review the sender and network before Accept or Decline.

## Conversation

- Open at the first unread with a labelled divider, otherwise at latest. Advance read state only through visible messages in the foreground. Preserve position when reading history. Show **Latest** above the composer when the bottom is offscreen, adding a new-message count as needed. Tap the title for details. The ellipsis offers Search in chat, Mute and Details.
- Incoming bubbles lead, outgoing trail. Use 17 pt page margins, 80% screen width maximum, 15 × 10 pt inner padding, 21 pt radius, 3 pt gaps within a run and 12 pt between speakers. In [groups](mockups/light/group.png), reserve 40 pt for incoming authors, name above the first bubble and 32 pt photo beside the last. Start a new run after five minutes, a sender change or a divider.
- [Message box above the keyboard](FEATURES.md#message-box-above-the-keyboard) uses three separate controls on a transparent bar. Attach and Mic flank a 48 pt field that grows to six lines then scrolls. Leave 16 pt on each side, 8 pt between controls and 12 pt above the docked keyboard. Return adds a line. Nonblank content replaces Mic with Send. Persist drafts per room including reply context. Swipe a message right to reply. Keep the author, excerpt and Cancel inside the same rounded field above the draft. Tap a quoted reply to locate its source.
- [Long press](mockups/light/message-actions.png) shows reactions and contextual Reply, Copy, Edit and Delete. Tap your reaction to remove it, another to replace it where limited to one. Tap a count for people. Edit in place with Save and Cancel. Confirm deletion with its scope. Keep Edited and Message deleted visible.
- Plus opens supported Photos, Camera, Files, Stickers or Poll options. Use system pickers, preview and explicit Send. Show file name, size and download progress. Use the [viewer](mockups/light/media.png) for zoom, play, share and swipe down to dismiss. Tap Mic to [record](mockups/light/recording.png), Stop to review, then play, discard or send. Voice rows have play/pause, adjustable position and duration. Play one at a time.
- [Send states](mockups/light/sending.png) appear below the bubble. Sending… → Sent to server → Read only with a real receipt. Server acceptance says nothing about delivery across the bridge. Show Retry and Delete on confirmed local failure. A later relay failure gets a separate amber service notice with bridge details. Avoid resending when the outcome is uncertain.

**One capability rule.** Read `com.beeper.room_features` per room and intersect with permissions and message age. Hide unsupported actions. Offer only the supported subset for partial support. With unknown capabilities allow plain text where writable and local actions. Revalidate before sending. Keep the draft and explain the exact limit if validation fails. Never discard a caption silently. Show remaining characters for the last 100 of an advertised limit. Derive time limits, reactions, captions and polls from the room. [WhatsApp](https://github.com/mautrix/whatsapp/blob/main/pkg/connector/capabilities.go) and [Meta](https://github.com/mautrix/meta/blob/main/pkg/connector/capabilities.go) differ and change over time.

## Finding and starting conversations

[Search](mockups/light/search.png) inherits the network scope and searches across folders, including archived chats. Group results into Chats, People and Messages. Match names and handles locally, then search the encrypted on-device index. Keep identities separate by network. Label partial coverage during indexing and when older history is unavailable. Empty copy says “No matches in saved messages” with a way to clear filters. [Open a hit](mockups/light/search-hit.png) centred on its event, briefly highlight it and preserve the unread boundary. Back restores query, scope and scroll. If unavailable, explain and offer Open latest.

[New chat](mockups/light/new-chat.png) starts with a network choice. Preselect a specific active filter. [Confirm the account](mockups/light/lookup.png) by handle and network before opening an existing room or creating one. Submit remote lookup explicitly. Ask the network’s bridge bot for a phone number match on WhatsApp or a name or username on Instagram and Messenger. Preserve input through [loading](mockups/light/lookup-loading.png), [no match](mockups/light/lookup-empty.png), retry and [reconnection](mockups/light/lookup-disconnected.png).

## Trust, recovery and preferences

- Sign in with server, username and secure password using AutoFill. Validate inline, keep nonsecret fields after failure and prevent duplicate submits. Show indeterminate progress until the first usable sync. Render cached chats immediately on subsequent launches. Refresh on foreground and pull. Use [empty](mockups/light/empty.png) only after success, offer Clear filters for an empty scope and show [Try again](mockups/light/error.png) if no cache can load.
- [Offline](mockups/light/offline.png) and [reconnecting](mockups/light/reconnecting.png) show last sync time above cached chats. Allow reading, local search and drafting. Keep Send unavailable with a reason until online. Never send a draft automatically.
- A [lost bridge login](mockups/light/disconnected.png) affects just that network. Keep the warning visible across filters until confirmed recovery. Combine multiple failures into “2 networks need attention” linking to Settings. In the [affected chat](mockups/light/paused-chat.png) keep history and draft available. Other networks continue normally.
- [Settings](mockups/light/settings.png) shows last known status. Use trusted bridge notices and describe the issue in [Network](mockups/light/network.png). Default to “No problems reported”. A server outage overrides individual warnings until sync resumes. Keep management conversations out of search and Inbox. Open bridge chat from Network.
- [Reconnect](mockups/light/reconnect.png) explains the configured flow. For [WhatsApp](https://docs.mau.fi/bridges/go/whatsapp/authentication.html) display the QR on another screen and scan from Linked Devices. Offer phone linking only if supported. Follow the configured [Meta login flow](https://docs.mau.fi/bridges/go/meta/authentication.html) for Instagram and Messenger. Wait for a bridge notice on return.
- Explain server-side decryption in Network. Never put a lock or end-to-end claim on bridged or uncertain rooms. Reserve encryption and verification statements for confirmed native Matrix rooms with corresponding evidence.
- Details offers Favourite, Mute until turned off, Network and media. Groups add Members and See all. For one person show their identifier instead. [Appearance](mockups/light/appearance.png) defaults to System. [Storage](mockups/light/storage.png) confirms clearing downloaded media separately from messages and drafts. [Account](mockups/light/account.png) identifies server and version. [Sign out](mockups/light/sign-out.png) warns about local data and encrypted history recovery before destructive confirmation. Offer notification permission in Settings only once push works.

## Visual system

Use [regular Liquid Glass](https://developer.apple.com/design/human-interface-guidelines/materials) for floating controls over scrolling content. Let the OS handle lighting, diffusion, tint preferences and accessibility. Keep the network chips, list rows, message bubbles and inline fields solid. Colours below describe content and action roles. Never set alpha values or blur radii from the boards on system materials.

| Role | Light | Dark |
| --- | --- | --- |
| List / chat / grouped canvas | #FFFFFF / #FFFFFF / #F2F2F7 | #000000 / #070708 / #000000 |
| Group surface / incoming bubble | #FFFFFF / #EEEEF2 | #1C1C1E / #2C2C2E |
| Label / secondary / rule | #101115 / #65676E / #DEDEE3 | #FAFAFA / #B5B5BC / #3C3C40 |
| Action and outgoing / on action | #1062DE / #FFFFFF | #70B9FF / #081B31 |
| WA / IG / Msg | #08754C / #AF3066 / #3859C4 | #70DCAB / #FF99C3 / #A9BCFF |
| Badge lettering / destructive | #FFFFFF / #BD2339 | #0B1520 / #FF8E97 |
| Warning text / fill | #884400 / #FFF0D9 | #FFD092 / #432F20 |
| Search match text / fill | #402610 / #FFE5A0 | #402610 / #FFE5A0 |

**Type and spacing.** Use system SF Pro and Dynamic Type. Large Title bold for roots, Title 2 bold for heroes, Title 3 bold for sections, Headline for names, Body for messages and forms, Subheadline for previews, Footnote for times and counts, Caption 1 for receipts and Caption 2 bold for badges. Use a 4 pt grid, 16 pt form insets, 24 pt section gaps, 54 pt form rows and 52 pt capsule buttons. System grouped corners. Filter fills are 34 pt capsules, selected in label colour with inverted text.

**SF Symbols.** Use regular weight at 20–22 pt. Filter `line.3.horizontal.decrease`, compose `square.and.pencil`, search `magnifyingglass`, favourite `star.fill`, muted `bell.slash`, archive `archivebox`, reply `arrowshape.turn.up.left`, add `plus`, voice `mic`, send `arrow.up`, latest `chevron.down`, warning `exclamationmark.triangle`. Use standard navigation icons.

**Access and feedback.** Provide 44 × 44 pt minimum targets, including small reaction and badge-adjacent controls. At [accessibility sizes](mockups/light/unread-large.png) replace chips with a menu, wrap names and previews and put full network and time below. Allow content to grow. Aim for 4.5:1 text and 3:1 control contrast. Respect Bold Text, Increase Contrast, Reduce Transparency and RTL. VoiceOver reads one row as name, network, unread count, mute, preview and time. Expose swipe and long-press actions as accessibility actions. Announce failed sends and connection loss once.

Use native transitions and menu feedback. Crossfade filter changes over 180 ms, instant with Reduce Motion. Use light feedback on recording start/stop and error feedback on failed send. Keep background sync silent. Write short English sentences with the affected network, consequence and next action. Use local date formats and plural forms.

## Build in usable steps

1. Sign in, sync, cached inbox, network identity, health warning, bridge chat access and safe sign-out. Verify an expired login leaves other networks usable.
2. Open and reply with text. Include drafts, read boundaries, offline recovery, send failures and capability checks.
3. Add favourites, mute, archive, invites, chat details, local search and result navigation. Test a hundred chats and a large unread backlog.
4. Add network-specific chat creation, replies, reactions, editing, attachments, playback and recording as each bridge permits.
5. Finish media management and appearance. Verify every slice on narrow screens, in dark mode, with VoiceOver and large text, on iOS 17–18, 26 and 27. Add push independently if signing permits.

Pattern references include [Apple’s SwiftUI navigation and search guidance](https://developer.apple.com/videos/play/wwdc2025/323/), [Messages search](https://support.apple.com/en-gb/guide/iphone/iph17c111fb6/26/ios/26) and [Signal’s chat organisation](https://support.signal.org/hc/en-us/articles/8323539335578-Chat-Folders). The static boards use Inter and original symbol approximations. Validate native rendering on device.
