# Pip feature atlas

[Core layout and components](README.md) · [Editable sources](mockups/source/README.md)

Choose a feature below. Tap any thumbnail for the full-size board. Later features are proposals, visible only when the corresponding capability ships. The [core boards](mockups/light) show reused screens. [Flow boards](mockups/flows) add new screens and alternatives. **Uppercase captions on state sheets are annotations.** Show only the matching variant in the same slot. A sheet of alternatives is never an extra page in the app. Copy is literal except for interpolated data. See [Message box above the keyboard](#message-box-above-the-keyboard) for focused layouts. Other boards leave the keyboard hidden to show more context.

## Contents

| Section | Features |
| --- | --- |
| [Core screens](#core-screens) | [Sign-in and first sync](#pip-sign-in) · [Inbox and filters](#pip-inbox) · [Invitations](#pip-invitations) · [Conversation and groups](#pip-conversation) · [Attachments and voice](#pip-attachments) · [Settings and account](#pip-settings) |
| [First version](#first-version) | [Search inside messages](#pip-1) · [Start a new chat](#pip-2) · [Chat details](#pip-3) · [Network health, with a warning when a network stops working](#pip-4) · [Typing indicators](#pip-5) · [Message requests (Instagram and Messenger)](#pip-7) · [Per-network capability limits, fallback cards, and "Open in native app"](#pip-8) · [@Mentions composer autocomplete and highlighting](#pip-9) · [Notifications (on hold)](#pip-6) |
| [Top ten](#top-ten) | [Swipe to reply](#pip-17) · [Quick reaction bar and double-tap to react](#pip-18) · [Customizable inbox swipe gestures](#pip-61) · [Low Priority inbox](#pip-10) · [Voice playback speed, waveform scrubbing, and Raise to Listen](#pip-39) · [On-device voice message transcription](#pip-40) · [Incognito mode (read without sending read receipts)](#pip-50) · [Forward messages (single and multi-select)](#pip-19) · [Shared media, links, and files browser](#pip-26) · [Snooze a chat](#pip-11) |
| [Catching up](#catching-up) | [Message and chat reminders](#pip-12) · [Mentions and replies filter](#pip-13) · [Auto-archive read chats](#pip-14) · [Jump to next unread chat](#pip-15) · [Threads view](#pip-16) |
| [Writing and replying](#writing-and-replying) | [Send Later (scheduled messages)](#pip-20) · [Text formatting toolbar and Markdown](#pip-21) · [Reply with a voice message](#pip-22) · [Partial text quoting](#pip-23) · [Interactive polls](#pip-24) · [Edit history viewer](#pip-25) |
| [Finding things](#finding-things) | [In-chat search with jump-to-message](#pip-27) · [Bookmarks / Starred messages](#pip-28) · [Search filter chips (network, sender, media type, date)](#pip-29) · [Jump to date (calendar picker)](#pip-30) · [Pinned messages inside a chat](#pip-31) · [Note to Self (personal scratchpad)](#pip-32) |
| [Organising](#organising) | [Custom labels / chat folders](#pip-33) · [Merged chats (same person across networks)](#pip-34) · [Drafts filter](#pip-35) · [Pinned chats strip with drag-to-reorder](#pip-36) · [Custom contact nicknames](#pip-37) · [Group management in Chat Details](#pip-38) |
| [Media and voice](#media-and-voice) | [Multi-photo album grouping and carousel viewer](#pip-41) · [Lockable hands-free voice recording with pause and preview](#pip-42) · [On-device message translation](#pip-43) · [Rich link previews](#pip-44) · [HD / Original quality upload toggle and EXIF location stripping](#pip-45) · [Photo crop and markup before sending](#pip-46) · [Static location sharing](#pip-47) · [Stickers and GIF picker](#pip-48) · [Document scanner in the attachment tray](#pip-49) |
| [Privacy and security](#privacy-and-security) | [Face ID / Passcode app lock and per-chat lock](#pip-51) · [Per-chat privacy toggles (typing indicators and read receipts)](#pip-52) · [Block user and spam controls](#pip-53) · [Disappearing message timers](#pip-54) |
| [Notifications and focus](#notifications-and-focus) | [Smart notification modes (Mentions-only, timed mute, keywords)](#pip-55) · [iOS Focus Filters](#pip-56) · [Active Hours per label](#pip-57) · [Rich notifications with inline reply, mark-as-read, and sender avatars](#pip-58) · [Per-chat / per-network notification sounds and reaction alert toggle](#pip-59) · [Custom unread badge logic](#pip-60) |
| [Personalising and iOS integration](#personalising-and-ios-integration) | [iOS Share Extension (share into Pip)](#pip-62) · [Inbox density and composer preferences](#pip-63) · [Storage and media cache manager](#pip-64) · [Siri Shortcuts and Action Button (App Intents)](#pip-65) · [Home Screen and Lock Screen widgets](#pip-66) · [Custom app icons and accent colors](#pip-67) |

### Shared interaction contract

- Target iPhone portrait. Inherit [type, colour and access rules](README.md#visual-system). Use 52 pt minimum settings rows, 66 pt people, 44 pt action targets, 16 pt insets, 12 pt vertical gaps, 20 pt panel radius. At accessibility sizes stack values under names and move the action strip into a scrolling sheet if it leaves less than two visible rows. Keep focus on the initiating control on dismiss.
- Use native pushes for chevrons, Menu for short choices, and sheets with their own back stack for tasks. Back preserves position. Close and Cancel discard pending changes, retain the underlying draft and send nothing. A tick commits one choice immediately unless Save is shown. Switches commit immediately. For failed saves restore the prior value and show “Couldn’t save changes. Try again.” Use the [rollback example](mockups/flows/detail-states.png). Undo lasts five seconds, then the inverse action stays available.
- For all lists preserve cached rows and place progress or retry in the first unavailable section. Use [these variants](mockups/flows/jump-states.png) when navigating to any historic event. Retry repeats only the failed read with the same input. Disable double submissions. On lost write acknowledgements reconcile before allowing a repeat. Across networks “Sent to server” is the maximum send confirmation. A separately received Read receipt is independent.
- VoiceOver (VO) uses visible button titles, current values, selected states and network names in full. Announce loading once, then result count or failure. Expose every gesture in Actions. Read a message as author, time, content, status. Read “More actions”, “New chat”, “Settings”, “Attachments”, “Close” and “Clear search” for icon-only controls. Quoted VO additions below supply context.
- Unless called out, behaviour is identical on WhatsApp (WA), Instagram (IG) and Messenger (Msg). “Meta” means IG and Msg. Respect the current room’s published features, available bridge commands and permissions. Hide unavailable entry points. For a changed capability after selection, keep input and use the [limit panel](mockups/flows/limited.png). For unsupported content use the [native app fallback](mockups/flows/unsupported.png). Check [WA](https://github.com/mautrix/whatsapp/blob/main/pkg/connector/capabilities.go), [IG](https://github.com/mautrix/meta/blob/main/pkg/igconnector/capabilities.go) and [Msg](https://github.com/mautrix/meta/blob/main/pkg/connector/capabilities.go) against deployed versions.
- Start with the core screens. As features become available, expand the [filter menu](mockups/flows/all-filters.png), [row actions](mockups/flows/triage.png), [settings](mockups/flows/preferences.png) and details for [people](mockups/flows/extended-dm.png) or [groups](mockups/flows/extended-group.png). Keep bridge warnings above optional status strips. Prefer a single active strip with a More menu when space is tight. Never obscure unread counts.
- System permission prompts, keyboards, camera capture, media pickers and extension frames follow iOS. Use native sizing and wording for those surfaces. Before push is available keep local Focus, keyword and badge controls in Inbox. Only offer notification-specific options when their requirements are met.

## Core screens

<a id="pip-sign-in"></a>

### Sign-in and first sync

Use AutoFill, submit once and retain server and username on failure. Show “Check your username and password” inline for rejected credentials. Load recent chats first. Retry keeps the account.

<table>
<tr>
<td align="center"><a href="mockups/light/sign-in.png"><img src="mockups/light/sign-in.png" width="144" alt="Sign-in and first sync · Sign in"></a><br>Sign in</td>
<td align="center"><a href="mockups/light/sync.png"><img src="mockups/light/sync.png" width="144" alt="Sign-in and first sync · Sync"></a><br>Sync</td>
<td align="center"><a href="mockups/light/error.png"><img src="mockups/light/error.png" width="144" alt="Sign-in and first sync · Error"></a><br>Error</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-inbox"></a>

### Inbox and filters

All → network scope, filter menu for folders, tap a row to open it. Four unread chats before See all. No duplicates in Recent. Swipes are also available on long press. See the [row specification](README.md#inbox).

<table>
<tr>
<td align="center"><a href="mockups/light/inbox.png"><img src="mockups/light/inbox.png" width="144" alt="Inbox and filters · Inbox"></a><br>Inbox</td>
<td align="center"><a href="mockups/dark/inbox.png"><img src="mockups/dark/inbox.png" width="144" alt="Inbox and filters · Dark · Inbox"></a><br>Dark · Inbox</td>
<td align="center"><a href="mockups/light/unread-large.png"><img src="mockups/light/unread-large.png" width="144" alt="Inbox and filters · Larger text"></a><br>Larger text</td>
<td align="center"><a href="mockups/light/many.png"><img src="mockups/light/many.png" width="144" alt="Inbox and filters · Unread overflow"></a><br>Unread overflow</td>
</tr>
<tr>
<td align="center"><a href="mockups/light/filtered.png"><img src="mockups/light/filtered.png" width="144" alt="Inbox and filters · Filtered"></a><br>Filtered</td>
<td align="center"><a href="mockups/light/filters.png"><img src="mockups/light/filters.png" width="144" alt="Inbox and filters · Folders"></a><br>Folders</td>
<td align="center"><a href="mockups/light/favourites.png"><img src="mockups/light/favourites.png" width="144" alt="Inbox and filters · Favourites"></a><br>Favourites</td>
<td align="center"><a href="mockups/light/archived.png"><img src="mockups/light/archived.png" width="144" alt="Inbox and filters · Archived"></a><br>Archived</td>
</tr>
<tr>
<td align="center"><a href="mockups/light/swipe.png"><img src="mockups/light/swipe.png" width="144" alt="Inbox and filters · Swipe"></a><br>Swipe</td>
<td align="center"><a href="mockups/light/chat-actions.png"><img src="mockups/light/chat-actions.png" width="144" alt="Inbox and filters · Long press"></a><br>Long press</td>
<td align="center"><a href="mockups/light/empty.png"><img src="mockups/light/empty.png" width="144" alt="Inbox and filters · Empty"></a><br>Empty</td>
<td align="center"><a href="mockups/light/offline.png"><img src="mockups/light/offline.png" width="144" alt="Inbox and filters · Offline"></a><br>Offline</td>
</tr>
<tr>
<td align="center"><a href="mockups/light/reconnecting.png"><img src="mockups/light/reconnecting.png" width="144" alt="Inbox and filters · Reconnecting"></a><br>Reconnecting</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-invitations"></a>

### Invitations

Open Invitations above Unread. Accept joins and opens the room. Decline requires confirmation. Hide the inbox row at zero. VO “Invitation to Sunday Club from Nina Hayes on Messenger”.

<table>
<tr>
<td align="center"><a href="mockups/flows/requests-entry.png"><img src="mockups/flows/requests-entry.png" width="144" alt="Invitations · Inbox"></a><br>Inbox</td>
<td align="center"><a href="mockups/flows/invitations.png"><img src="mockups/flows/invitations.png" width="144" alt="Invitations · Invitations"></a><br>Invitations</td>
<td align="center"><a href="mockups/flows/invitation.png"><img src="mockups/flows/invitation.png" width="144" alt="Invitations · Invitation"></a><br>Invitation</td>
<td align="center"><a href="mockups/flows/invitation-states.png"><img src="mockups/flows/invitation-states.png" width="144" alt="Invitations · Invitation states"></a><br>Invitation states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-conversation"></a>

### Conversation and groups

Tap the title for Chat details. The reply excerpt sits inside the field, above the draft. Long press opens available message actions. Explicit Retry only on confirmed failure. Preserve drafts and the first unread boundary.

<table>
<tr>
<td align="center"><a href="mockups/light/chat.png"><img src="mockups/light/chat.png" width="144" alt="Conversation and groups · One to one"></a><br>One to one</td>
<td align="center"><a href="mockups/dark/chat.png"><img src="mockups/dark/chat.png" width="144" alt="Conversation and groups · Dark · One to one"></a><br>Dark · One to one</td>
<td align="center"><a href="mockups/light/group.png"><img src="mockups/light/group.png" width="144" alt="Conversation and groups · Group reply"></a><br>Group reply</td>
</tr>
<tr>
<td align="center"><a href="mockups/dark/group.png"><img src="mockups/dark/group.png" width="144" alt="Conversation and groups · Dark · Group reply"></a><br>Dark · Group reply</td>
<td align="center"><a href="mockups/light/message-actions.png"><img src="mockups/light/message-actions.png" width="144" alt="Conversation and groups · Message actions"></a><br>Message actions</td>
<td align="center"><a href="mockups/light/sending.png"><img src="mockups/light/sending.png" width="144" alt="Conversation and groups · Send states"></a><br>Send states</td>
</tr>
</table>

#### Message box above the keyboard

Attach, the field and the trailing action float separately, 16 pt from each side with 8 pt gaps. The bottom of the controls follows the keyboard with a 12 pt gap. The reply or edit preview expands the field upward. At rest leave the last message clear. During scrolling, soften content under both bars. Recording dismisses the keyboard. The last pair combines Reduce Transparency and Increase Contrast.

[Implementation, motion, accessibility and iOS 17–18 fallbacks](GLASS.md#message-box-above-the-keyboard)

<table>
<tr>
<td align="center"><a href="mockups/flows/keyboard-empty.png"><img src="mockups/flows/keyboard-empty.png" width="144" alt="Message box · Empty · Light"></a><br>Empty · Light</td>
<td align="center"><a href="mockups/flows/keyboard-empty-dark.png"><img src="mockups/flows/keyboard-empty-dark.png" width="144" alt="Message box · Empty · Dark"></a><br>Empty · Dark</td>
<td align="center"><a href="mockups/flows/keyboard-text.png"><img src="mockups/flows/keyboard-text.png" width="144" alt="Message box · Typing · Light"></a><br>Typing · Light</td>
<td align="center"><a href="mockups/flows/keyboard-text-dark.png"><img src="mockups/flows/keyboard-text-dark.png" width="144" alt="Message box · Typing · Dark"></a><br>Typing · Dark</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/keyboard-six.png"><img src="mockups/flows/keyboard-six.png" width="144" alt="Message box · Six lines · Light"></a><br>Six lines · Light</td>
<td align="center"><a href="mockups/flows/keyboard-six-dark.png"><img src="mockups/flows/keyboard-six-dark.png" width="144" alt="Message box · Six lines · Dark"></a><br>Six lines · Dark</td>
<td align="center"><a href="mockups/flows/keyboard-reply.png"><img src="mockups/flows/keyboard-reply.png" width="144" alt="Message box · Reply · Light"></a><br>Reply · Light</td>
<td align="center"><a href="mockups/flows/keyboard-reply-dark.png"><img src="mockups/flows/keyboard-reply-dark.png" width="144" alt="Message box · Reply · Dark"></a><br>Reply · Dark</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/keyboard-edit.png"><img src="mockups/flows/keyboard-edit.png" width="144" alt="Message box · Edit · Light"></a><br>Edit · Light</td>
<td align="center"><a href="mockups/flows/keyboard-edit-dark.png"><img src="mockups/flows/keyboard-edit-dark.png" width="144" alt="Message box · Edit · Dark"></a><br>Edit · Dark</td>
<td align="center"><a href="mockups/flows/keyboard-mention.png"><img src="mockups/flows/keyboard-mention.png" width="144" alt="Message box · Mentions · Light"></a><br>Mentions · Light</td>
<td align="center"><a href="mockups/flows/keyboard-mention-dark.png"><img src="mockups/flows/keyboard-mention-dark.png" width="144" alt="Message box · Mentions · Dark"></a><br>Mentions · Dark</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/keyboard-recording.png"><img src="mockups/flows/keyboard-recording.png" width="144" alt="Message box · Recording · Light"></a><br>Recording · Light</td>
<td align="center"><a href="mockups/flows/keyboard-recording-dark.png"><img src="mockups/flows/keyboard-recording-dark.png" width="144" alt="Message box · Recording · Dark"></a><br>Recording · Dark</td>
<td align="center"><a href="mockups/flows/keyboard-scroll.png"><img src="mockups/flows/keyboard-scroll.png" width="144" alt="Message box · Scrolling · Light"></a><br>Scrolling · Light</td>
<td align="center"><a href="mockups/flows/keyboard-scroll-dark.png"><img src="mockups/flows/keyboard-scroll-dark.png" width="144" alt="Message box · Scrolling · Dark"></a><br>Scrolling · Dark</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/keyboard-ax.png"><img src="mockups/flows/keyboard-ax.png" width="144" alt="Message box · Large text · Light"></a><br>Large text · Light</td>
<td align="center"><a href="mockups/flows/keyboard-ax-dark.png"><img src="mockups/flows/keyboard-ax-dark.png" width="144" alt="Message box · Large text · Dark"></a><br>Large text · Dark</td>
<td align="center"><a href="mockups/flows/keyboard-opaque.png"><img src="mockups/flows/keyboard-opaque.png" width="144" alt="Message box · Reduced transparency · Light"></a><br>Reduced transparency · Light</td>
<td align="center"><a href="mockups/flows/keyboard-opaque-dark.png"><img src="mockups/flows/keyboard-opaque-dark.png" width="144" alt="Message box · Reduced transparency · Dark"></a><br>Reduced transparency · Dark</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-attachments"></a>

### Attachments and voice

Plus → system photo picker, camera or file picker. Review size, permitted caption and destination, then Send. Tap media for viewer or Quick Look. Mic → Stop → play, discard or send. Use the same access error for Microphone as for Camera.

<table>
<tr>
<td align="center"><a href="mockups/flows/attachments.png"><img src="mockups/flows/attachments.png" width="144" alt="Attachments and voice · Attachments"></a><br>Attachments</td>
<td align="center"><a href="mockups/flows/review-media.png"><img src="mockups/flows/review-media.png" width="144" alt="Attachments and voice · Photo preview"></a><br>Photo preview</td>
<td align="center"><a href="mockups/flows/upload.png"><img src="mockups/flows/upload.png" width="144" alt="Attachments and voice · Upload"></a><br>Upload</td>
</tr>
<tr>
<td align="center"><a href="mockups/light/media.png"><img src="mockups/light/media.png" width="144" alt="Attachments and voice · Viewer"></a><br>Viewer</td>
<td align="center"><a href="mockups/light/recording.png"><img src="mockups/light/recording.png" width="144" alt="Attachments and voice · Recording"></a><br>Recording</td>
<td align="center"><a href="mockups/flows/record-preview.png"><img src="mockups/flows/record-preview.png" width="144" alt="Attachments and voice · Record preview"></a><br>Record preview</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-settings"></a>

### Settings and account

Tap your profile photo for Settings. Select a network for its private bridge chat, your profile for Account, or a preference to inspect it. Use system appearance by default. Confirm local data loss on Sign out.

<table>
<tr>
<td align="center"><a href="mockups/light/settings.png"><img src="mockups/light/settings.png" width="144" alt="Settings and account · Settings"></a><br>Settings</td>
<td align="center"><a href="mockups/dark/settings.png"><img src="mockups/dark/settings.png" width="144" alt="Settings and account · Dark · Settings"></a><br>Dark · Settings</td>
<td align="center"><a href="mockups/light/account.png"><img src="mockups/light/account.png" width="144" alt="Settings and account · Account"></a><br>Account</td>
</tr>
<tr>
<td align="center"><a href="mockups/light/appearance.png"><img src="mockups/light/appearance.png" width="144" alt="Settings and account · Appearance"></a><br>Appearance</td>
<td align="center"><a href="mockups/light/storage.png"><img src="mockups/light/storage.png" width="144" alt="Settings and account · Storage"></a><br>Storage</td>
<td align="center"><a href="mockups/light/sign-out.png"><img src="mockups/light/sign-out.png" width="144" alt="Settings and account · Sign out"></a><br>Sign out</td>
</tr>
</table>

[Contents](#contents)

## First version

<a id="pip-1"></a>

### Search inside messages

Tap Search. Inherit network, filter local names immediately and message text after 200 ms. Keep matches visible while indexing. Clear empties the query. Cancel leaves search. Tap a hit to centre the highlighted event without advancing unread state. VO “Maya Bell, WhatsApp, yesterday, [excerpt]. Open message.”

<table>
<tr>
<td align="center"><a href="mockups/light/inbox.png"><img src="mockups/light/inbox.png" width="144" alt="Search inside messages · Inbox"></a><br>Inbox</td>
<td align="center"><a href="mockups/flows/search-start.png"><img src="mockups/flows/search-start.png" width="144" alt="Search inside messages · Search start"></a><br>Search start</td>
<td align="center"><a href="mockups/flows/preparing.png"><img src="mockups/flows/preparing.png" width="144" alt="Search inside messages · Preparing"></a><br>Preparing</td>
<td align="center"><a href="mockups/light/search.png"><img src="mockups/light/search.png" width="144" alt="Search inside messages · Search"></a><br>Search</td>
</tr>
<tr>
<td align="center"><a href="mockups/dark/search.png"><img src="mockups/dark/search.png" width="144" alt="Search inside messages · Dark · Search"></a><br>Dark · Search</td>
<td align="center"><a href="mockups/flows/no-match.png"><img src="mockups/flows/no-match.png" width="144" alt="Search inside messages · No match"></a><br>No match</td>
<td align="center"><a href="mockups/flows/search-error.png"><img src="mockups/flows/search-error.png" width="144" alt="Search inside messages · Search error"></a><br>Search error</td>
<td align="center"><a href="mockups/light/search-hit.png"><img src="mockups/light/search-hit.png" width="144" alt="Search inside messages · Jump to match"></a><br>Jump to match</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/jump-states.png"><img src="mockups/flows/jump-states.png" width="144" alt="Search inside messages · Jump states"></a><br>Jump states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-2"></a>

### Start a new chat

Compose → one network → phone with country code (WA) or name/username (Meta). Use phone pad with + or plain text, no autocorrect. Search only on submit via the private bot. After 20 s without an answer offer retry. Ignore stale results after changing network. Tap result to review identity, Start chat or Open existing chat. If already created, push directly. On ambiguous creation Check inbox first. VO “June Park, @june.park, Instagram, open chat”.

<table>
<tr>
<td align="center"><a href="mockups/light/inbox.png"><img src="mockups/light/inbox.png" width="144" alt="Start a new chat · Inbox"></a><br>Inbox</td>
<td align="center"><a href="mockups/light/new-chat.png"><img src="mockups/light/new-chat.png" width="144" alt="Start a new chat · New chat"></a><br>New chat</td>
<td align="center"><a href="mockups/flows/find-number.png"><img src="mockups/flows/find-number.png" width="144" alt="Start a new chat · WhatsApp lookup"></a><br>WhatsApp lookup</td>
<td align="center"><a href="mockups/flows/find-person.png"><img src="mockups/flows/find-person.png" width="144" alt="Start a new chat · Meta lookup"></a><br>Meta lookup</td>
</tr>
<tr>
<td align="center"><a href="mockups/light/lookup-loading.png"><img src="mockups/light/lookup-loading.png" width="144" alt="Start a new chat · Lookup loading"></a><br>Lookup loading</td>
<td align="center"><a href="mockups/light/lookup.png"><img src="mockups/light/lookup.png" width="144" alt="Start a new chat · One match"></a><br>One match</td>
<td align="center"><a href="mockups/flows/matches.png"><img src="mockups/flows/matches.png" width="144" alt="Start a new chat · Matches"></a><br>Matches</td>
<td align="center"><a href="mockups/light/lookup-empty.png"><img src="mockups/light/lookup-empty.png" width="144" alt="Start a new chat · Lookup empty"></a><br>Lookup empty</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/no-answer.png"><img src="mockups/flows/no-answer.png" width="144" alt="Start a new chat · No answer"></a><br>No answer</td>
<td align="center"><a href="mockups/light/lookup-disconnected.png"><img src="mockups/light/lookup-disconnected.png" width="144" alt="Start a new chat · Lookup disconnected"></a><br>Lookup disconnected</td>
<td align="center"><a href="mockups/flows/create-states.png"><img src="mockups/flows/create-states.png" width="144" alt="Start a new chat · Create states"></a><br>Create states</td>
<td align="center"><a href="mockups/flows/new-room.png"><img src="mockups/flows/new-room.png" width="144" alt="Start a new chat · Empty chat"></a><br>Empty chat</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-3"></a>

### Chat details

Tap header or More → Chat details. Favourite toggles. Mute pushes choices. Shared media opens Photos. Network opens bridge status. See all opens local member search. Tap a person for their profile, Message for same-network DM, self for Account. Hide Message without a route. VO “Sunday Club, 6 members, Messenger, chat details”.

<table>
<tr>
<td align="center"><a href="mockups/flows/chat-menu.png"><img src="mockups/flows/chat-menu.png" width="144" alt="Chat details · Chat menu"></a><br>Chat menu</td>
<td align="center"><a href="mockups/flows/direct-details.png"><img src="mockups/flows/direct-details.png" width="144" alt="Chat details · One to one"></a><br>One to one</td>
<td align="center"><a href="mockups/light/details.png"><img src="mockups/light/details.png" width="144" alt="Chat details · Details"></a><br>Details</td>
<td align="center"><a href="mockups/flows/members.png"><img src="mockups/flows/members.png" width="144" alt="Chat details · Members"></a><br>Members</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/member.png"><img src="mockups/flows/member.png" width="144" alt="Chat details · Member"></a><br>Member</td>
<td align="center"><a href="mockups/flows/mute.png"><img src="mockups/flows/mute.png" width="144" alt="Chat details · Mute"></a><br>Mute</td>
<td align="center"><a href="mockups/light/shared.png"><img src="mockups/light/shared.png" width="144" alt="Chat details · Shared"></a><br>Shared</td>
<td align="center"><a href="mockups/flows/detail-states.png"><img src="mockups/flows/detail-states.png" width="144" alt="Chat details · Edge cases"></a><br>Edge cases</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-4"></a>

### Network health, with a warning when a network stops working

One persistent banner opens network detail, several open Settings. Use only trusted bot events. Short drops are invisible. Server failure replaces network warnings with one retry. Long interruption or unknown error links to bridge chat. Sign-in adds guidance, with a second display for WA QR. Open bridge chat always routes to that bot. Clear on a recovery notice, announce “WhatsApp reconnected” once. VO “WhatsApp needs attention. Messages have stopped. Reconnect”.

<table>
<tr>
<td align="center"><a href="mockups/light/settings.png"><img src="mockups/light/settings.png" width="144" alt="Network health, with a warning when a network stops working · Settings"></a><br>Settings</td>
<td align="center"><a href="mockups/light/disconnected.png"><img src="mockups/light/disconnected.png" width="144" alt="Network health, with a warning when a network stops working · Disconnected"></a><br>Disconnected</td>
<td align="center"><a href="mockups/dark/disconnected.png"><img src="mockups/dark/disconnected.png" width="144" alt="Network health, with a warning when a network stops working · Dark · Disconnected"></a><br>Dark · Disconnected</td>
<td align="center"><a href="mockups/flows/outages.png"><img src="mockups/flows/outages.png" width="144" alt="Network health, with a warning when a network stops working · Outages"></a><br>Outages</td>
</tr>
<tr>
<td align="center"><a href="mockups/light/paused-chat.png"><img src="mockups/light/paused-chat.png" width="144" alt="Network health, with a warning when a network stops working · Paused chat"></a><br>Paused chat</td>
<td align="center"><a href="mockups/flows/reports.png"><img src="mockups/flows/reports.png" width="144" alt="Network health, with a warning when a network stops working · Reports"></a><br>Reports</td>
<td align="center"><a href="mockups/light/network.png"><img src="mockups/light/network.png" width="144" alt="Network health, with a warning when a network stops working · Network"></a><br>Network</td>
<td align="center"><a href="mockups/light/reconnect.png"><img src="mockups/light/reconnect.png" width="144" alt="Network health, with a warning when a network stops working · Reconnect"></a><br>Reconnect</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/meta-repair.png"><img src="mockups/flows/meta-repair.png" width="144" alt="Network health, with a warning when a network stops working · Meta sign in"></a><br>Meta sign in</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-5"></a>

### Typing indicators

Replace preview below saved drafts, preserving time and order. Above composer use a 52 pt status row with 8 pt gap. Only while received. Stop on message, stop signal or expiry. Name up to two, then “Several people are typing…”. VO “Nina is typing”, once on focus. Static dots with Reduce Motion. No placeholder on unsupported rooms.

<table>
<tr>
<td align="center"><a href="mockups/flows/requests-entry.png"><img src="mockups/flows/requests-entry.png" width="144" alt="Typing indicators · Inbox"></a><br>Inbox</td>
<td align="center"><a href="mockups/flows/typing.png"><img src="mockups/flows/typing.png" width="144" alt="Typing indicators · Typing"></a><br>Typing</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-7"></a>

### Message requests (Instagram and Messenger)

Only flagged Meta rooms. Keep room invites separate. Tap to preview without receipts or automatic media fetch. Prefer Accept, otherwise use reply only when advertised. Confirm success before restoring normal composer. Show saved-reply copy only for a draft. Hide in Pip retains the remote request. Show the route while hidden items exist, omit its zero count. Undo or Move back restores. VO “Message request from Alex Reed on Instagram. Pending”.

<table>
<tr>
<td align="center"><a href="mockups/flows/requests-entry.png"><img src="mockups/flows/requests-entry.png" width="144" alt="Message requests (Instagram and Messenger) · Inbox"></a><br>Inbox</td>
<td align="center"><a href="mockups/flows/requests.png"><img src="mockups/flows/requests.png" width="144" alt="Message requests (Instagram and Messenger) · Request list"></a><br>Request list</td>
<td align="center"><a href="mockups/flows/request.png"><img src="mockups/flows/request.png" width="144" alt="Message requests (Instagram and Messenger) · Request"></a><br>Request</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/by-reply.png"><img src="mockups/flows/by-reply.png" width="144" alt="Message requests (Instagram and Messenger) · Accept by reply"></a><br>Accept by reply</td>
<td align="center"><a href="mockups/flows/hidden.png"><img src="mockups/flows/hidden.png" width="144" alt="Message requests (Instagram and Messenger) · Hidden"></a><br>Hidden</td>
<td align="center"><a href="mockups/flows/request-states.png"><img src="mockups/flows/request-states.png" width="144" alt="Message requests (Instagram and Messenger) · Request states"></a><br>Request states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-8"></a>

### Per-network capability limits, fallback cards, and "Open in native app"

Use the native app button on the fallback and Details. Prefer a validated phone or username route, else open the app. OK stays in Pip. No view-once download. IG web may reject files and captions. Count the last 100 characters and announce “12 characters over limit” once on crossing. Disable Send until valid. WA edit/delete examples are 15 minutes/48 hours. Remove expired options. Copy changes preserves unsent edits.

<table>
<tr>
<td align="center"><a href="mockups/light/details.png"><img src="mockups/light/details.png" width="144" alt="Per-network capability limits, fallback cards, and &quot;Open in native app&quot; · Details"></a><br>Details</td>
<td align="center"><a href="mockups/flows/fallback.png"><img src="mockups/flows/fallback.png" width="144" alt="Per-network capability limits, fallback cards, and &quot;Open in native app&quot; · Fallback"></a><br>Fallback</td>
<td align="center"><a href="mockups/flows/unsupported.png"><img src="mockups/flows/unsupported.png" width="144" alt="Per-network capability limits, fallback cards, and &quot;Open in native app&quot; · Unsupported"></a><br>Unsupported</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/too-long.png"><img src="mockups/flows/too-long.png" width="144" alt="Per-network capability limits, fallback cards, and &quot;Open in native app&quot; · Too long"></a><br>Too long</td>
<td align="center"><a href="mockups/flows/limited.png"><img src="mockups/flows/limited.png" width="144" alt="Per-network capability limits, fallback cards, and &quot;Open in native app&quot; · Send limits"></a><br>Send limits</td>
<td align="center"><a href="mockups/light/sending.png"><img src="mockups/light/sending.png" width="144" alt="Per-network capability limits, fallback cards, and &quot;Open in native app&quot; · Send states"></a><br>Send states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-9"></a>

### `@Mentions` composer autocomplete and highlighting

Group @ at a word boundary opens up to three 66 pt rows above input, scroll for more. Filter locally. Tap inserts a linked member plus a space, Backspace removes the token. Use explicit member IDs only. Never infer everyone from text. Underline mentions, including “@ You” in muted Recent. Tap for Member. VO “Mention Nina Hayes” and “Nina mentioned you”.

<table>
<tr>
<td align="center"><a href="mockups/flows/mention.png"><img src="mockups/flows/mention.png" width="144" alt="`@Mentions` composer autocomplete and highlighting · Mention"></a><br>Mention</td>
<td align="center"><a href="mockups/flows/mentioned.png"><img src="mockups/flows/mentioned.png" width="144" alt="`@Mentions` composer autocomplete and highlighting · Mentioned"></a><br>Mentioned</td>
<td align="center"><a href="mockups/flows/mentioned-dark.png"><img src="mockups/flows/mentioned-dark.png" width="144" alt="`@Mentions` composer autocomplete and highlighting · Dark mention"></a><br>Dark mention</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/mention-ax.png"><img src="mockups/flows/mention-ax.png" width="144" alt="`@Mentions` composer autocomplete and highlighting · Large text"></a><br>Large text</td>
<td align="center"><a href="mockups/flows/mention-states.png"><img src="mockups/flows/mention-states.png" width="144" alt="`@Mentions` composer autocomplete and highlighting · Mention states"></a><br>Mention states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-6"></a>

### Notifications (on hold)

Future only. Suppress the Settings row and permission request until push works. Continue requests system permission. Denial routes to Settings. Show previews opens Always, When unlocked (default), Never, constrained by iOS. Use “New message” when private. Switches describe Pip preferences, respect stricter OS choices. VO “Message alerts, off”.

<table>
<tr>
<td align="center"><a href="mockups/flows/notify-entry.png"><img src="mockups/flows/notify-entry.png" width="144" alt="Notifications (on hold) · Notify entry"></a><br>Notify entry</td>
<td align="center"><a href="mockups/flows/notify-states.png"><img src="mockups/flows/notify-states.png" width="144" alt="Notifications (on hold) · Setup and errors"></a><br>Setup and errors</td>
<td align="center"><a href="mockups/flows/notifications.png"><img src="mockups/flows/notifications.png" width="144" alt="Notifications (on hold) · Notifications"></a><br>Notifications</td>
</tr>
</table>

[Contents](#contents)

## Top ten

<a id="pip-17"></a>

### Swipe to reply

Drag towards trailing edge 56 pt, the message follows the finger, reveal arrowshape.turn.up.left, give one light haptic, release to focus a quote. Reverse to cancel. Let edge Back win. VO “Reply to Nina”. Hide if replies are unavailable. Remove reply preserves text.

<table>
<tr>
<td align="center"><a href="mockups/flows/reply-slide.png"><img src="mockups/flows/reply-slide.png" width="144" alt="Swipe to reply · Swipe in progress"></a><br>Swipe in progress</td>
<td align="center"><a href="mockups/light/group.png"><img src="mockups/light/group.png" width="144" alt="Swipe to reply · Group reply"></a><br>Group reply</td>
<td align="center"><a href="mockups/flows/reaction-states.png"><img src="mockups/flows/reaction-states.png" width="144" alt="Swipe to reply · Reaction states"></a><br>Reaction states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-18"></a>

### Quick reaction bar and double-tap to react

Double-tap text to toggle the default, initially heart. Preserve media zoom. Long press for five 44 pt reactions and Plus → emoji keyboard. Tap a count for people. Each network allows one own reaction, replace or remove it. Settings → Writing → Quick reactions. Tap a slot or Default reaction then choose. Drag or VO “Move earlier”. Restore defaults offers Undo.

<table>
<tr>
<td align="center"><a href="mockups/flows/actions-more.png"><img src="mockups/flows/actions-more.png" width="144" alt="Quick reaction bar and double-tap to react · Message menu"></a><br>Message menu</td>
<td align="center"><a href="mockups/flows/reactions.png"><img src="mockups/flows/reactions.png" width="144" alt="Quick reaction bar and double-tap to react · Reactions"></a><br>Reactions</td>
<td align="center"><a href="mockups/flows/reaction-states.png"><img src="mockups/flows/reaction-states.png" width="144" alt="Quick reaction bar and double-tap to react · Reaction states"></a><br>Reaction states</td>
<td align="center"><a href="mockups/flows/writing.png"><img src="mockups/flows/writing.png" width="144" alt="Quick reaction bar and double-tap to react · Writing"></a><br>Writing</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-61"></a>

### Customizable inbox swipe gestures

Settings → Inbox → Swipe actions. Each side has two slots. None compacts the pair, no duplicates per side. Full swipe runs First. Restore defaults restores both sides with Undo. Show available actions only. VO “Swipe left, first action, Archive”.

<table>
<tr>
<td align="center"><a href="mockups/flows/preferences.png"><img src="mockups/flows/preferences.png" width="144" alt="Customizable inbox swipe gestures · Preferences"></a><br>Preferences</td>
<td align="center"><a href="mockups/flows/inbox-prefs.png"><img src="mockups/flows/inbox-prefs.png" width="144" alt="Customizable inbox swipe gestures · Inbox settings"></a><br>Inbox settings</td>
<td align="center"><a href="mockups/flows/swipes.png"><img src="mockups/flows/swipes.png" width="144" alt="Customizable inbox swipe gestures · Swipe actions"></a><br>Swipe actions</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/swipe-picker.png"><img src="mockups/flows/swipe-picker.png" width="144" alt="Customizable inbox swipe gestures · Choose action"></a><br>Choose action</td>
<td align="center"><a href="mockups/light/swipe.png"><img src="mockups/light/swipe.png" width="144" alt="Customizable inbox swipe gestures · Swipe"></a><br>Swipe</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-10"></a>

### Low Priority inbox

Long press → Low Priority. Keep Archive on m.lowpriority. Add a separate room flag to distinguish Low Priority, hide these rooms from Archived. Only unread mentions/direct replies surface once in Unread. Reading removes the exception. Preserve prior mute on return. VO “Sunday Club, low priority, mentioned you”.

<table>
<tr>
<td align="center"><a href="mockups/flows/triage.png"><img src="mockups/flows/triage.png" width="144" alt="Low Priority inbox · Row menu"></a><br>Row menu</td>
<td align="center"><a href="mockups/flows/folders.png"><img src="mockups/flows/folders.png" width="144" alt="Low Priority inbox · Folders"></a><br>Folders</td>
<td align="center"><a href="mockups/flows/quiet-list.png"><img src="mockups/flows/quiet-list.png" width="144" alt="Low Priority inbox · Low Priority"></a><br>Low Priority</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/quiet-hit.png"><img src="mockups/flows/quiet-hit.png" width="144" alt="Low Priority inbox · Mention exception"></a><br>Mention exception</td>
<td align="center"><a href="mockups/flows/quiet-states.png"><img src="mockups/flows/quiet-states.png" width="144" alt="Low Priority inbox · Quiet states"></a><br>Quiet states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-39"></a>

### Voice playback speed, waveform scrubbing, and Raise to Listen

Tap speed to cycle 1×, 1.5×, 2× and remember. Scrub on the 44 pt waveform. VO “Playback position, 5 of 12 seconds”, adjust by 5 s. One active player. Tap its title to return, × stops. Raise switches to earpiece during playback, lower pauses. Respect headphones.

<table>
<tr>
<td align="center"><a href="mockups/flows/voice-prefs.png"><img src="mockups/flows/voice-prefs.png" width="144" alt="Voice playback speed, waveform scrubbing, and Raise to Listen · Voice settings"></a><br>Voice settings</td>
<td align="center"><a href="mockups/flows/play.png"><img src="mockups/flows/play.png" width="144" alt="Voice playback speed, waveform scrubbing, and Raise to Listen · Play"></a><br>Play</td>
<td align="center"><a href="mockups/flows/playing.png"><img src="mockups/flows/playing.png" width="144" alt="Voice playback speed, waveform scrubbing, and Raise to Listen · Mini player"></a><br>Mini player</td>
<td align="center"><a href="mockups/flows/audio-states.png"><img src="mockups/flows/audio-states.png" width="144" alt="Voice playback speed, waveform scrubbing, and Raise to Listen · Audio states"></a><br>Audio states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-40"></a>

### On-device voice message transcription

Tap Transcribe then Continue for native permission. Use only a supported local recognizer. Language opens supported language list. Keep playback independent. Hide transcript collapses in place. VO “Transcript ready”, read after audio. Never upload audio or index transcript text automatically.

<table>
<tr>
<td align="center"><a href="mockups/flows/play.png"><img src="mockups/flows/play.png" width="144" alt="On-device voice message transcription · Play"></a><br>Play</td>
<td align="center"><a href="mockups/flows/transcript.png"><img src="mockups/flows/transcript.png" width="144" alt="On-device voice message transcription · Transcript"></a><br>Transcript</td>
<td align="center"><a href="mockups/flows/transcript-ax.png"><img src="mockups/flows/transcript-ax.png" width="144" alt="On-device voice message transcription · Large text"></a><br>Large text</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/speech-states.png"><img src="mockups/flows/speech-states.png" width="144" alt="On-device voice message transcription · Speech states"></a><br>Speech states</td>
<td align="center"><a href="mockups/flows/voice-prefs.png"><img src="mockups/flows/voice-prefs.png" width="144" alt="On-device voice message transcription · Voice settings"></a><br>Voice settings</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-50"></a>

### Incognito mode (read without sending read receipts)

Settings → Privacy sets the default. More toggles this chat only. Long press a chat → Open in Incognito makes only that visit private. Change opens overrides. Use private receipts to clear unread, including manual Mark read. Replying may imply a read on every network. VO “Incognito on for Maya. Replying can mark messages as read.”

<table>
<tr>
<td align="center"><a href="mockups/flows/preferences.png"><img src="mockups/flows/preferences.png" width="144" alt="Incognito mode (read without sending read receipts) · Preferences"></a><br>Preferences</td>
<td align="center"><a href="mockups/flows/receipts.png"><img src="mockups/flows/receipts.png" width="144" alt="Incognito mode (read without sending read receipts) · Receipts"></a><br>Receipts</td>
<td align="center"><a href="mockups/flows/incognito-menu.png"><img src="mockups/flows/incognito-menu.png" width="144" alt="Incognito mode (read without sending read receipts) · Incognito menu"></a><br>Incognito menu</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/private-reading.png"><img src="mockups/flows/private-reading.png" width="144" alt="Incognito mode (read without sending read receipts) · Incognito"></a><br>Incognito</td>
<td align="center"><a href="mockups/flows/read-choice.png"><img src="mockups/flows/read-choice.png" width="144" alt="Incognito mode (read without sending read receipts) · Read choice"></a><br>Read choice</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-19"></a>

### Forward messages (single and multi-select)

Forward skips selection for one item. Select messages → toggle rows → Forward → choose eligible destinations → Review. Tap a destination on review to revise selection. Final button re-sends in chronological order. Exclude view-once, expired or deleted items. No attribution guarantee, WA metadata only when supported. VO “2 messages to 2 chats”. Retry only confirmed failures.

<table>
<tr>
<td align="center"><a href="mockups/flows/actions-more.png"><img src="mockups/flows/actions-more.png" width="144" alt="Forward messages (single and multi-select) · Message menu"></a><br>Message menu</td>
<td align="center"><a href="mockups/flows/select-messages.png"><img src="mockups/flows/select-messages.png" width="144" alt="Forward messages (single and multi-select) · Select messages"></a><br>Select messages</td>
<td align="center"><a href="mockups/flows/forward.png"><img src="mockups/flows/forward.png" width="144" alt="Forward messages (single and multi-select) · Forward"></a><br>Forward</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/forward-review.png"><img src="mockups/flows/forward-review.png" width="144" alt="Forward messages (single and multi-select) · Forward review"></a><br>Forward review</td>
<td align="center"><a href="mockups/flows/forward-states.png"><img src="mockups/flows/forward-states.png" width="144" alt="Forward messages (single and multi-select) · Partial failure"></a><br>Partial failure</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-26"></a>

### Shared media, links, and files browser

Details → Shared media. Photos includes videos with durations. Three columns, 3 pt gaps. Files includes voice. Links open in the system browser. Long press or VO “Show in chat” locates the source, Share opens the share sheet. Per-tab scroll position. Load earlier extends the local scan.

<table>
<tr>
<td align="center"><a href="mockups/light/details.png"><img src="mockups/light/details.png" width="144" alt="Shared media, links, and files browser · Details"></a><br>Details</td>
<td align="center"><a href="mockups/light/shared.png"><img src="mockups/light/shared.png" width="144" alt="Shared media, links, and files browser · Shared"></a><br>Shared</td>
<td align="center"><a href="mockups/flows/shared-files.png"><img src="mockups/flows/shared-files.png" width="144" alt="Shared media, links, and files browser · Shared files"></a><br>Shared files</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/shared-links.png"><img src="mockups/flows/shared-links.png" width="144" alt="Shared media, links, and files browser · Shared links"></a><br>Shared links</td>
<td align="center"><a href="mockups/flows/gallery-states.png"><img src="mockups/flows/gallery-states.png" width="144" alt="Shared media, links, and files browser · Gallery states"></a><br>Gallery states</td>
<td align="center"><a href="mockups/light/media.png"><img src="mockups/light/media.png" width="144" alt="Shared media, links, and files browser · Viewer"></a><br>Viewer</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-11"></a>

### Snooze a chat

Snooze temporarily overrides existing folders and highlights. Preset opens prefilled date and time. Omit past presets. Save stores an instant and optionally asks for a local alert. At expiry show once above Unread until opened, then restore prior folder. Tap Snoozed row to change or end. VO “Sunday Club snoozed until 6 PM”. No guaranteed background silencing without push.

<table>
<tr>
<td align="center"><a href="mockups/flows/triage.png"><img src="mockups/flows/triage.png" width="144" alt="Snooze a chat · Row menu"></a><br>Row menu</td>
<td align="center"><a href="mockups/flows/snooze.png"><img src="mockups/flows/snooze.png" width="144" alt="Snooze a chat · Snooze"></a><br>Snooze</td>
<td align="center"><a href="mockups/flows/snooze-date.png"><img src="mockups/flows/snooze-date.png" width="144" alt="Snooze a chat · Snooze date"></a><br>Snooze date</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/folders.png"><img src="mockups/flows/folders.png" width="144" alt="Snooze a chat · Folders"></a><br>Folders</td>
<td align="center"><a href="mockups/flows/snoozed.png"><img src="mockups/flows/snoozed.png" width="144" alt="Snooze a chat · Snoozed"></a><br>Snoozed</td>
<td align="center"><a href="mockups/flows/wake.png"><img src="mockups/flows/wake.png" width="144" alt="Snooze a chat · Returning"></a><br>Returning</td>
</tr>
</table>

[Contents](#contents)

## Catching up

<a id="pip-12"></a>

### Message and chat reminders

Hold row → Organise or message → More → Remind me. Chat reminders omit the excerpt. Save a future date and time locally. Alert me uses local permission, with a generic alert “Reminder from Pip”. Due reminders come before Unread. Tap to open the source. Done clears only the reminder. VO “Reminder due, Sunday Club, open message”.

<table>
<tr>
<td align="center"><a href="mockups/flows/organise.png"><img src="mockups/flows/organise.png" width="144" alt="Message and chat reminders · Organise"></a><br>Organise</td>
<td align="center"><a href="mockups/flows/message-extras.png"><img src="mockups/flows/message-extras.png" width="144" alt="Message and chat reminders · Message extras"></a><br>Message extras</td>
<td align="center"><a href="mockups/flows/remind.png"><img src="mockups/flows/remind.png" width="144" alt="Message and chat reminders · Remind"></a><br>Remind</td>
<td align="center"><a href="mockups/flows/saved-list.png"><img src="mockups/flows/saved-list.png" width="144" alt="Message and chat reminders · Saved and scheduled"></a><br>Saved and scheduled</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/reminders.png"><img src="mockups/flows/reminders.png" width="144" alt="Message and chat reminders · Reminders"></a><br>Reminders</td>
<td align="center"><a href="mockups/flows/due.png"><img src="mockups/flows/due.png" width="144" alt="Message and chat reminders · Due reminder"></a><br>Due reminder</td>
<td align="center"><a href="mockups/flows/reminder-states.png"><img src="mockups/flows/reminder-states.png" width="144" alt="Message and chat reminders · Reminder states"></a><br>Reminder states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-13"></a>

### Mentions and replies filter

Filter → Mentions and replies. Include only unread group mentions and direct replies with a verified relation, including muted chats. Tap to jump to the earliest matching event. Apply read changes on return. VO “The Flat, one unread reply”.

<table>
<tr>
<td align="center"><a href="mockups/flows/all-filters.png"><img src="mockups/flows/all-filters.png" width="144" alt="Mentions and replies filter · All filters"></a><br>All filters</td>
<td align="center"><a href="mockups/flows/attention.png"><img src="mockups/flows/attention.png" width="144" alt="Mentions and replies filter · Matching chats"></a><br>Matching chats</td>
<td align="center"><a href="mockups/flows/catch-up.png"><img src="mockups/flows/catch-up.png" width="144" alt="Mentions and replies filter · Inbox states"></a><br>Inbox states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-14"></a>

### Auto-archive read chats

Settings → Inbox. Default Off. Count inactivity since the later of last message or read. Review before enabling, exclude deselections until new activity. Recheck on foreground sync. Skip pending, snoozed and locked rooms. Undo restores and excludes that batch. VO “Archive 2 and turn on”.

<table>
<tr>
<td align="center"><a href="mockups/flows/inbox-prefs.png"><img src="mockups/flows/inbox-prefs.png" width="144" alt="Auto-archive read chats · Inbox settings"></a><br>Inbox settings</td>
<td align="center"><a href="mockups/flows/auto-archive.png"><img src="mockups/flows/auto-archive.png" width="144" alt="Auto-archive read chats · Auto archive"></a><br>Auto archive</td>
<td align="center"><a href="mockups/flows/review-archive.png"><img src="mockups/flows/review-archive.png" width="144" alt="Auto-archive read chats · Review archive"></a><br>Review archive</td>
<td align="center"><a href="mockups/flows/catch-up.png"><img src="mockups/flows/catch-up.png" width="144" alt="Auto-archive read chats · Inbox states"></a><br>Inbox states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-15"></a>

### Jump to next unread chat

Next or ⌘] replaces the current chat in the stack. Snapshot scoped unread order on entry, skip removed and read rooms, preserve drafts. Show the 48 pt bar only at latest with keyboard hidden. VO “Next unread chat, Eli Brooks, Instagram”. Inbox returns to the previous scroll position.

<table>
<tr>
<td align="center"><a href="mockups/flows/chat-tools.png"><img src="mockups/flows/chat-tools.png" width="144" alt="Jump to next unread chat · Chat tools"></a><br>Chat tools</td>
<td align="center"><a href="mockups/flows/next-chat.png"><img src="mockups/flows/next-chat.png" width="144" alt="Jump to next unread chat · Next chat"></a><br>Next chat</td>
<td align="center"><a href="mockups/flows/catch-up.png"><img src="mockups/flows/catch-up.png" width="144" alt="Jump to next unread chat · Inbox states"></a><br>Inbox states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-16"></a>

### Threads view

Only advertised WA announcement or Msg community threads. Hide on IG. Tap summary or Reply in thread to push the root, unread boundary and threaded composer. Tap root for original context. Never turn a failed thread send into a main chat post. VO “Club announcements, 3 unread thread replies”.

<table>
<tr>
<td align="center"><a href="mockups/flows/all-filters.png"><img src="mockups/flows/all-filters.png" width="144" alt="Threads view · All filters"></a><br>All filters</td>
<td align="center"><a href="mockups/flows/threads.png"><img src="mockups/flows/threads.png" width="144" alt="Threads view · Threads"></a><br>Threads</td>
<td align="center"><a href="mockups/flows/message-extras.png"><img src="mockups/flows/message-extras.png" width="144" alt="Threads view · Message extras"></a><br>Message extras</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/thread.png"><img src="mockups/flows/thread.png" width="144" alt="Threads view · Thread"></a><br>Thread</td>
<td align="center"><a href="mockups/flows/thread-states.png"><img src="mockups/flows/thread-states.png" width="144" alt="Threads view · Thread states"></a><br>Thread states</td>
</tr>
</table>

[Contents](#contents)

## Writing and replying

<a id="pip-20"></a>

### Send Later (scheduled messages)

Requires confirmed server scheduling. Hide until available. Hold Send or VO “Send later” → select future date/time → Schedule. Show the route and zone before submission. Clear draft only on acknowledgement. Tap scheduled item for supported actions. Edit in the same form. Send now must prevent a second scheduled send. Cancel only after confirmation.

<table>
<tr>
<td align="center"><a href="mockups/flows/schedule-entry.png"><img src="mockups/flows/schedule-entry.png" width="144" alt="Send Later (scheduled messages) · Schedule entry"></a><br>Schedule entry</td>
<td align="center"><a href="mockups/flows/send-options.png"><img src="mockups/flows/send-options.png" width="144" alt="Send Later (scheduled messages) · Send options"></a><br>Send options</td>
<td align="center"><a href="mockups/flows/schedule.png"><img src="mockups/flows/schedule.png" width="144" alt="Send Later (scheduled messages) · Schedule"></a><br>Schedule</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/saved-list.png"><img src="mockups/flows/saved-list.png" width="144" alt="Send Later (scheduled messages) · Saved and scheduled"></a><br>Saved and scheduled</td>
<td align="center"><a href="mockups/flows/queue.png"><img src="mockups/flows/queue.png" width="144" alt="Send Later (scheduled messages) · Scheduled item"></a><br>Scheduled item</td>
<td align="center"><a href="mockups/flows/queue-states.png"><img src="mockups/flows/queue-states.png" width="144" alt="Send Later (scheduled messages) · Queue states"></a><br>Queue states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-21"></a>

### Text formatting toolbar and Markdown

Select draft text or enable Markdown under Writing. Toolbar order and VO labels are Bold, Italic, Strikethrough, Inline code, Code block, Quote. Use a horizontal scrolling strip of 44 pt controls and system Format menu. Tap again to remove. Offer only room-supported formats. Confirm plain text fallback before sending.

<table>
<tr>
<td align="center"><a href="mockups/flows/writing.png"><img src="mockups/flows/writing.png" width="144" alt="Text formatting toolbar and Markdown · Writing"></a><br>Writing</td>
<td align="center"><a href="mockups/flows/format.png"><img src="mockups/flows/format.png" width="144" alt="Text formatting toolbar and Markdown · Format"></a><br>Format</td>
<td align="center"><a href="mockups/flows/quote-states.png"><img src="mockups/flows/quote-states.png" width="144" alt="Text formatting toolbar and Markdown · Quote states"></a><br>Quote states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-22"></a>

### Reply with a voice message

Reply → Mic. Keep quote above controls through recording and review. Tap Play, Discard to return to the reply, or Send once. VO “Voice reply to Nina, 12 seconds”. Require both audio and reply support.

<table>
<tr>
<td align="center"><a href="mockups/light/group.png"><img src="mockups/light/group.png" width="144" alt="Reply with a voice message · Group reply"></a><br>Group reply</td>
<td align="center"><a href="mockups/light/recording.png"><img src="mockups/light/recording.png" width="144" alt="Reply with a voice message · Recording"></a><br>Recording</td>
<td align="center"><a href="mockups/flows/voice-reply.png"><img src="mockups/flows/voice-reply.png" width="144" alt="Reply with a voice message · Review reply"></a><br>Review reply</td>
<td align="center"><a href="mockups/flows/quote-states.png"><img src="mockups/flows/quote-states.png" width="144" alt="Reply with a voice message · Quote states"></a><br>Quote states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-23"></a>

### Partial text quoting

Select text → adjust native handles → Quote selection. Send a normal reply plus a visible blockquote, with no partial-quote metadata. Include the excerpt in length validation. Remove with Cancel reply. VO “Quoted excerpt from Maya”. No quote for protected content.

<table>
<tr>
<td align="center"><a href="mockups/flows/message-extras.png"><img src="mockups/flows/message-extras.png" width="144" alt="Partial text quoting · Message extras"></a><br>Message extras</td>
<td align="center"><a href="mockups/flows/quote-states.png"><img src="mockups/flows/quote-states.png" width="144" alt="Partial text quoting · Quote states"></a><br>Quote states</td>
<td align="center"><a href="mockups/flows/excerpt.png"><img src="mockups/flows/excerpt.png" width="144" alt="Partial text quoting · Excerpt"></a><br>Excerpt</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-24"></a>

### Interactive polls

Plus → Poll. Add one option per tap, swipe to remove. WA follows live limits. For IG native or unencrypted Msg groups offering partial support, force multiple answers and omit Close poll. Hide on encrypted Msg and IG web. Submit vote once, refresh counts. VO “Saturday, selected, 3 votes”. Reveal results only when provided.

<table>
<tr>
<td align="center"><a href="mockups/flows/full-tray.png"><img src="mockups/flows/full-tray.png" width="144" alt="Interactive polls · Attachments"></a><br>Attachments</td>
<td align="center"><a href="mockups/flows/poll.png"><img src="mockups/flows/poll.png" width="144" alt="Interactive polls · Poll"></a><br>Poll</td>
<td align="center"><a href="mockups/flows/vote.png"><img src="mockups/flows/vote.png" width="144" alt="Interactive polls · Vote"></a><br>Vote</td>
<td align="center"><a href="mockups/flows/poll-states.png"><img src="mockups/flows/poll-states.png" width="144" alt="Interactive polls · Poll states"></a><br>Poll states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-25"></a>

### Edit history viewer

Tap Edited, 44 pt target, to show accessible versions newest first. Show no inferred originals. Remove the sheet contents after redaction. VO “Edited, view earlier versions”.

<table>
<tr>
<td align="center"><a href="mockups/light/sending.png"><img src="mockups/light/sending.png" width="144" alt="Edit history viewer · Send states"></a><br>Send states</td>
<td align="center"><a href="mockups/flows/revisions.png"><img src="mockups/flows/revisions.png" width="144" alt="Edit history viewer · Revisions"></a><br>Revisions</td>
<td align="center"><a href="mockups/flows/revision-states.png"><img src="mockups/flows/revision-states.png" width="144" alt="Edit history viewer · Revision states"></a><br>Revision states</td>
</tr>
</table>

[Contents](#contents)

## Finding things

<a id="pip-27"></a>

### In-chat search with jump-to-message

More → Search in chat. Centre the newest local match, highlight the phrase and outline the active bubble. Earlier and Later step one result without wrapping. Disable at each end. Done keeps the centred event. Back restores the start position. VO “Match 2 of 3, Maya Bell”. Load earlier messages extends local coverage and repeats the query.

<table>
<tr>
<td align="center"><a href="mockups/flows/chat-tools.png"><img src="mockups/flows/chat-tools.png" width="144" alt="In-chat search with jump-to-message · Chat tools"></a><br>Chat tools</td>
<td align="center"><a href="mockups/flows/inside-search.png"><img src="mockups/flows/inside-search.png" width="144" alt="In-chat search with jump-to-message · Results"></a><br>Results</td>
<td align="center"><a href="mockups/flows/find-states.png"><img src="mockups/flows/find-states.png" width="144" alt="In-chat search with jump-to-message · Find states"></a><br>Find states</td>
<td align="center"><a href="mockups/flows/jump-states.png"><img src="mockups/flows/jump-states.png" width="144" alt="In-chat search with jump-to-message · Jump states"></a><br>Jump states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-28"></a>

### Bookmarks / Starred messages

Hold a message → More → Bookmark. Toggle to Remove bookmark. Filters → Saved and scheduled → Bookmarks shows private, newest-first pointers. Search within saved items. Tap to jump, swipe left to remove with Undo. VO “Bookmarked, Maya Bell, WhatsApp”. Redacted or inaccessible content loses its preview.

<table>
<tr>
<td align="center"><a href="mockups/flows/saved-list.png"><img src="mockups/flows/saved-list.png" width="144" alt="Bookmarks / Starred messages · Saved and scheduled"></a><br>Saved and scheduled</td>
<td align="center"><a href="mockups/flows/message-extras.png"><img src="mockups/flows/message-extras.png" width="144" alt="Bookmarks / Starred messages · Message extras"></a><br>Message extras</td>
<td align="center"><a href="mockups/flows/bookmarks.png"><img src="mockups/flows/bookmarks.png" width="144" alt="Bookmarks / Starred messages · Bookmarks"></a><br>Bookmarks</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/saved-states.png"><img src="mockups/flows/saved-states.png" width="144" alt="Bookmarks / Starred messages · Saved states"></a><br>Saved states</td>
<td align="center"><a href="mockups/flows/jump-states.png"><img src="mockups/flows/jump-states.png" width="144" alt="Bookmarks / Starred messages · Jump states"></a><br>Jump states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-29"></a>

### Search filter chips (network, sender, media type, date)

Search → Filters. Tap Sender for the people picker scoped to the network. Content is single choice. Date offers Today, This week, Custom range with two calendar endpoints. Apply intersects criteria. Each removable chip has a 44 pt hit area and VO “Remove Photos filter”. Clear filters keeps query text. Show saved message coverage.

<table>
<tr>
<td align="center"><a href="mockups/flows/criteria.png"><img src="mockups/flows/criteria.png" width="144" alt="Search filter chips (network, sender, media type, date) · Active filters"></a><br>Active filters</td>
<td align="center"><a href="mockups/flows/search-options.png"><img src="mockups/flows/search-options.png" width="144" alt="Search filter chips (network, sender, media type, date) · Search options"></a><br>Search options</td>
<td align="center"><a href="mockups/flows/calendar.png"><img src="mockups/flows/calendar.png" width="144" alt="Search filter chips (network, sender, media type, date) · Calendar"></a><br>Calendar</td>
<td align="center"><a href="mockups/flows/find-states.png"><img src="mockups/flows/find-states.png" width="144" alt="Search filter chips (network, sender, media type, date) · Find states"></a><br>Find states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-30"></a>

### Jump to date (calendar picker)

More → Jump to date. Native graphical date picker, local zone, 44 pt month controls. Go centres the first message that day. VO “June 15, selected”. Disable future days. Until timestamp lookup is verified, limit to loaded history, offer paging and never infer an empty day from a gap.

<table>
<tr>
<td align="center"><a href="mockups/flows/chat-tools.png"><img src="mockups/flows/chat-tools.png" width="144" alt="Jump to date (calendar picker) · Chat tools"></a><br>Chat tools</td>
<td align="center"><a href="mockups/flows/calendar.png"><img src="mockups/flows/calendar.png" width="144" alt="Jump to date (calendar picker) · Calendar"></a><br>Calendar</td>
<td align="center"><a href="mockups/flows/day-states.png"><img src="mockups/flows/day-states.png" width="144" alt="Jump to date (calendar picker) · Day states"></a><br>Day states</td>
<td align="center"><a href="mockups/flows/jump-states.png"><img src="mockups/flows/jump-states.png" width="144" alt="Jump to date (calendar picker) · Jump states"></a><br>Jump states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-31"></a>

### Pinned messages inside a chat

Hold → More → Pin in chat. Confirm using the actual network name. A 60 pt banner previews the latest pin. Tap text to jump. Chevron opens all pins with swipe to unpin. Long press → Collapse leaves a 44 pt count. VO “2 pinned messages, show all”. Check Matrix room permissions. No native pin sync promised.

<table>
<tr>
<td align="center"><a href="mockups/flows/message-extras.png"><img src="mockups/flows/message-extras.png" width="144" alt="Pinned messages inside a chat · Message extras"></a><br>Message extras</td>
<td align="center"><a href="mockups/flows/pinned-message.png"><img src="mockups/flows/pinned-message.png" width="144" alt="Pinned messages inside a chat · Pinned message"></a><br>Pinned message</td>
<td align="center"><a href="mockups/flows/pins.png"><img src="mockups/flows/pins.png" width="144" alt="Pinned messages inside a chat · Pins"></a><br>Pins</td>
<td align="center"><a href="mockups/flows/pin-states.png"><img src="mockups/flows/pin-states.png" width="144" alt="Pinned messages inside a chat · Pin states"></a><br>Pin states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-32"></a>

### Note to Self (personal scratchpad)

Filters → Saved and scheduled → Note to Self opens or creates a private Matrix room once. Check membership before opening. Pin on creation. Reuse attachments and drafts. No external network or read receipts. VO “Note to Self, private Matrix room”. Retry checks for an existing room first.

<table>
<tr>
<td align="center"><a href="mockups/flows/saved-list.png"><img src="mockups/flows/saved-list.png" width="144" alt="Note to Self (personal scratchpad) · Saved and scheduled"></a><br>Saved and scheduled</td>
<td align="center"><a href="mockups/flows/notes.png"><img src="mockups/flows/notes.png" width="144" alt="Note to Self (personal scratchpad) · Notes"></a><br>Notes</td>
<td align="center"><a href="mockups/flows/note-states.png"><img src="mockups/flows/note-states.png" width="144" alt="Note to Self (personal scratchpad) · Note states"></a><br>Note states</td>
<td align="center"><a href="mockups/flows/pin-strip.png"><img src="mockups/flows/pin-strip.png" width="144" alt="Note to Self (personal scratchpad) · Pin strip"></a><br>Pin strip</td>
</tr>
</table>

[Contents](#contents)

## Organising

<a id="pip-33"></a>

### Custom labels / chat folders

Filters → Labels → tap a label to open its network-filterable inbox. Manage labels → name opens Edit label. New label uses a blank form. Save updates membership and name. Hold a row → Organise → Add to label for quick multi-select. VO “Travel, selected, 2 chats”. Trim names and reject blank or duplicate labels. Delete removes only the label and schedule.

<table>
<tr>
<td align="center"><a href="mockups/flows/all-filters.png"><img src="mockups/flows/all-filters.png" width="144" alt="Custom labels / chat folders · All filters"></a><br>All filters</td>
<td align="center"><a href="mockups/flows/organise.png"><img src="mockups/flows/organise.png" width="144" alt="Custom labels / chat folders · Organise"></a><br>Organise</td>
<td align="center"><a href="mockups/flows/labels.png"><img src="mockups/flows/labels.png" width="144" alt="Custom labels / chat folders · Labels"></a><br>Labels</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/edit-label.png"><img src="mockups/flows/edit-label.png" width="144" alt="Custom labels / chat folders · Edit label"></a><br>Edit label</td>
<td align="center"><a href="mockups/flows/label-result.png"><img src="mockups/flows/label-result.png" width="144" alt="Custom labels / chat folders · Filtered inbox"></a><br>Filtered inbox</td>
<td align="center"><a href="mockups/flows/label-states.png"><img src="mockups/flows/label-states.png" width="144" alt="Custom labels / chat folders · Label states"></a><br>Label states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-34"></a>

### Merged chats (same person across networks)

Direct chat details → Merge chats. Manually choose one DM per network. Review identities, choose a default and confirm. Interleave by time with a 3 pt rule and network name at each change. Keep read state, drafts, pagination and actions per room. Tap the 44 pt route above the composer to swap drafts. Replies use their source. Never reroute on failure. VO “Send with Instagram, change network” and prefix events with network. More → Separate chats restores individual rows.

<table>
<tr>
<td align="center"><a href="mockups/flows/extended-dm.png"><img src="mockups/flows/extended-dm.png" width="144" alt="Merged chats (same person across networks) · Direct chat"></a><br>Direct chat</td>
<td align="center"><a href="mockups/flows/merge.png"><img src="mockups/flows/merge.png" width="144" alt="Merged chats (same person across networks) · Merge"></a><br>Merge</td>
<td align="center"><a href="mockups/flows/merge-review.png"><img src="mockups/flows/merge-review.png" width="144" alt="Merged chats (same person across networks) · Merge review"></a><br>Merge review</td>
<td align="center"><a href="mockups/flows/merge-check.png"><img src="mockups/flows/merge-check.png" width="144" alt="Merged chats (same person across networks) · Merge check"></a><br>Merge check</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/merged.png"><img src="mockups/flows/merged.png" width="144" alt="Merged chats (same person across networks) · Merged"></a><br>Merged</td>
<td align="center"><a href="mockups/flows/merged-dark.png"><img src="mockups/flows/merged-dark.png" width="144" alt="Merged chats (same person across networks) · Dark mode"></a><br>Dark mode</td>
<td align="center"><a href="mockups/flows/merged-ax.png"><img src="mockups/flows/merged-ax.png" width="144" alt="Merged chats (same person across networks) · Large text"></a><br>Large text</td>
<td align="center"><a href="mockups/flows/merge-states.png"><img src="mockups/flows/merge-states.png" width="144" alt="Merged chats (same person across networks) · Merge states"></a><br>Merge states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-35"></a>

### Drafts filter

Filters → Drafts, newest edit first. Tap to restore draft, selection and original chat. Swipe left → Discard → confirm. Hide after send or clearing whitespace-only text. VO “Draft, Maya Bell, WhatsApp” before preview.

<table>
<tr>
<td align="center"><a href="mockups/flows/all-filters.png"><img src="mockups/flows/all-filters.png" width="144" alt="Drafts filter · All filters"></a><br>All filters</td>
<td align="center"><a href="mockups/flows/drafts.png"><img src="mockups/flows/drafts.png" width="144" alt="Drafts filter · Drafts"></a><br>Drafts</td>
<td align="center"><a href="mockups/flows/organise-states.png"><img src="mockups/flows/organise-states.png" width="144" alt="Drafts filter · Organise states"></a><br>Organise states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-36"></a>

### Pinned chats strip with drag-to-reorder

Settings → Inbox → Pinned chats. Choose favourites opens the multi-picker. Hold a chat → Organise → Pin chat or Unpin chat to change favourite status. Optional 54 pt avatar shortcuts keep the normal row in place. Drag across the strip or reorder via handles in settings. VO “Maya Bell, WhatsApp, 1 of 3”, Move up and Move down. Hide an empty strip.

<table>
<tr>
<td align="center"><a href="mockups/flows/inbox-prefs.png"><img src="mockups/flows/inbox-prefs.png" width="144" alt="Pinned chats strip with drag-to-reorder · Inbox settings"></a><br>Inbox settings</td>
<td align="center"><a href="mockups/flows/organise.png"><img src="mockups/flows/organise.png" width="144" alt="Pinned chats strip with drag-to-reorder · Organise"></a><br>Organise</td>
<td align="center"><a href="mockups/flows/pin-strip.png"><img src="mockups/flows/pin-strip.png" width="144" alt="Pinned chats strip with drag-to-reorder · Pin strip"></a><br>Pin strip</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/pin-order.png"><img src="mockups/flows/pin-order.png" width="144" alt="Pinned chats strip with drag-to-reorder · Pin order"></a><br>Pin order</td>
<td align="center"><a href="mockups/flows/organise-states.png"><img src="mockups/flows/organise-states.png" width="144" alt="Pinned chats strip with drag-to-reorder · Organise states"></a><br>Organise states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-37"></a>

### Custom contact nicknames

Direct chat details → Nickname. Save a private per-contact override, 1–40 characters after trimming. Remove nickname restores the original with Undo. Search both names. Keep the network identity visible in Details and the recipient picker. VO “Eli from pottery, @eli.club, Instagram”.

<table>
<tr>
<td align="center"><a href="mockups/flows/extended-dm.png"><img src="mockups/flows/extended-dm.png" width="144" alt="Custom contact nicknames · Direct chat"></a><br>Direct chat</td>
<td align="center"><a href="mockups/flows/nickname.png"><img src="mockups/flows/nickname.png" width="144" alt="Custom contact nicknames · Nickname"></a><br>Nickname</td>
<td align="center"><a href="mockups/flows/organise-states.png"><img src="mockups/flows/organise-states.png" width="144" alt="Custom contact nicknames · Organise states"></a><br>Organise states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-38"></a>

### Group management in Chat Details

Chat details → Manage group. Change photo opens Photos. Save submits only editable fields. Hide description unless explicitly supported. Omit name and photo changes on encrypted Msg. Check IG admin rights per action. Add members uses the same network lookup as New chat. Invite shows failures per person. Members → person → Remove or Leave group requires confirmation. VO “Remove Nina Hayes from Sunday Club”. Return to inbox after confirmed exit.

<table>
<tr>
<td align="center"><a href="mockups/flows/extended-group.png"><img src="mockups/flows/extended-group.png" width="144" alt="Group management in Chat Details · Group details"></a><br>Group details</td>
<td align="center"><a href="mockups/flows/manage.png"><img src="mockups/flows/manage.png" width="144" alt="Group management in Chat Details · Manage"></a><br>Manage</td>
<td align="center"><a href="mockups/flows/edit-group.png"><img src="mockups/flows/edit-group.png" width="144" alt="Group management in Chat Details · Edit group"></a><br>Edit group</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/invite.png"><img src="mockups/flows/invite.png" width="144" alt="Group management in Chat Details · Invite"></a><br>Invite</td>
<td align="center"><a href="mockups/flows/group-states.png"><img src="mockups/flows/group-states.png" width="144" alt="Group management in Chat Details · Group states"></a><br>Group states</td>
</tr>
</table>

[Contents](#contents)

## Media and voice

<a id="pip-41"></a>

### Multi-photo album grouping and carousel viewer

Group adjacent photos from one sender and network within 60 seconds, split at unread boundaries, replies or captions. Use up to four tiles in 292 pt with 2 pt gutters. VO “6 photos from Maya, photo 1 of 6”. Tap a tile to page from it. Swipe horizontally, pinch, tap a thumbnail, or swipe down to close. Save and Share act on current item. More → Save all. Automatic saving defaults off. Skip locked, disappearing and request content.

<table>
<tr>
<td align="center"><a href="mockups/flows/album.png"><img src="mockups/flows/album.png" width="144" alt="Multi-photo album grouping and carousel viewer · Album"></a><br>Album</td>
<td align="center"><a href="mockups/flows/carousel.png"><img src="mockups/flows/carousel.png" width="144" alt="Multi-photo album grouping and carousel viewer · Carousel"></a><br>Carousel</td>
<td align="center"><a href="mockups/flows/voice-prefs.png"><img src="mockups/flows/voice-prefs.png" width="144" alt="Multi-photo album grouping and carousel viewer · Voice settings"></a><br>Voice settings</td>
<td align="center"><a href="mockups/flows/album-states.png"><img src="mockups/flows/album-states.png" width="144" alt="Multi-photo album grouping and carousel viewer · Album states"></a><br>Album states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-42"></a>

### Lockable hands-free voice recording with pause and preview

Hold mic, move up 60 pt to continue hands-free or left 80 pt to cancel. Haptic at the first threshold crossed. Releasing normally pauses for review. Tap mic or VO “Record hands-free” to skip holding. Pause retains audio, Resume appends, Preview pauses and plays. Interruptions pause. Only Send submits. Confirm Discard for retained drafts.

<table>
<tr>
<td align="center"><a href="mockups/flows/hold-record.png"><img src="mockups/flows/hold-record.png" width="144" alt="Lockable hands-free voice recording with pause and preview · Hold to record"></a><br>Hold to record</td>
<td align="center"><a href="mockups/flows/hands-free.png"><img src="mockups/flows/hands-free.png" width="144" alt="Lockable hands-free voice recording with pause and preview · Hands free"></a><br>Hands free</td>
<td align="center"><a href="mockups/flows/paused.png"><img src="mockups/flows/paused.png" width="144" alt="Lockable hands-free voice recording with pause and preview · Paused"></a><br>Paused</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/record-states.png"><img src="mockups/flows/record-states.png" width="144" alt="Lockable hands-free voice recording with pause and preview · Record states"></a><br>Record states</td>
<td align="center"><a href="mockups/flows/record-ax.png"><img src="mockups/flows/record-ax.png" width="144" alt="Lockable hands-free voice recording with pause and preview · Large text"></a><br>Large text</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-43"></a>

### On-device message translation

Hold text → Translate. Use Apple’s sheet on iOS 17.4–17.x, inline on 18+, hide earlier. Keep original above translation. Language opens supported targets. Continue starts the system language download flow. Hide translation removes the local result. VO “Translated from French to English”. No online fallback.

<table>
<tr>
<td align="center"><a href="mockups/flows/translate-entry.png"><img src="mockups/flows/translate-entry.png" width="144" alt="On-device message translation · Translate entry"></a><br>Translate entry</td>
<td align="center"><a href="mockups/flows/translation.png"><img src="mockups/flows/translation.png" width="144" alt="On-device message translation · Translation"></a><br>Translation</td>
<td align="center"><a href="mockups/flows/languages.png"><img src="mockups/flows/languages.png" width="144" alt="On-device message translation · Languages"></a><br>Languages</td>
<td align="center"><a href="mockups/flows/translation-states.png"><img src="mockups/flows/translation-states.png" width="144" alt="On-device message translation · Translation states"></a><br>Translation states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-44"></a>

### Rich link previews

Writing → Link previews starts on: the Matrix server fetches the metadata, so the website never sees the iPhone. Never fetch for requests, locked chats or in Incognito. Prefer attached metadata. The switch hides every preview. Close removes the draft card and keeps the URL. Failure leaves plain text. Display actual destination host, confirm before external navigation. VO “Open example.org, link”.

<table>
<tr>
<td align="center"><a href="mockups/flows/writing.png"><img src="mockups/flows/writing.png" width="144" alt="Rich link previews · Writing"></a><br>Writing</td>
<td align="center"><a href="mockups/flows/link-compose.png"><img src="mockups/flows/link-compose.png" width="144" alt="Rich link previews · Link compose"></a><br>Link compose</td>
<td align="center"><a href="mockups/flows/links.png"><img src="mockups/flows/links.png" width="144" alt="Rich link previews · Links"></a><br>Links</td>
<td align="center"><a href="mockups/flows/link-states.png"><img src="mockups/flows/link-states.png" width="144" alt="Rich link previews · Link states"></a><br>Link states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-45"></a>

### HD / Original quality upload toggle and EXIF location stripping

Preview → Quality opens per-upload choices with estimated size. Default Standard. Remove location starts on for photos and survives quality changes. Confirm disabling it. Fail closed if GPS removal fails. VO “HD, 1.4 megabytes, selected”. Recheck actual export against the lower of server and live bridge caps. Reference ceilings are 25 MB for IG and plain Msg, 100 MB for encrypted Msg and 2 GB for WA.

<table>
<tr>
<td align="center"><a href="mockups/flows/quality.png"><img src="mockups/flows/quality.png" width="144" alt="HD / Original quality upload toggle and EXIF location stripping · Quality"></a><br>Quality</td>
<td align="center"><a href="mockups/flows/choose-quality.png"><img src="mockups/flows/choose-quality.png" width="144" alt="HD / Original quality upload toggle and EXIF location stripping · Choose quality"></a><br>Choose quality</td>
<td align="center"><a href="mockups/flows/quality-states.png"><img src="mockups/flows/quality-states.png" width="144" alt="HD / Original quality upload toggle and EXIF location stripping · Quality states"></a><br>Quality states</td>
<td align="center"><a href="mockups/flows/upload.png"><img src="mockups/flows/upload.png" width="144" alt="HD / Original quality upload toggle and EXIF location stripping · Upload"></a><br>Upload</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-46"></a>

### Photo crop and markup before sending

Edit opens a dark canvas. Drag crop corners with 44 pt hit areas, use aspect presets, rotate by 90°, or Reset. Markup uses native drawing tools. Text → Add text places a draggable label. VO “Top crop edge, adjustable”, “Move label”. Done flattens a separate draft and recalculates size. Cancel confirms discarding edits.

<table>
<tr>
<td align="center"><a href="mockups/flows/quality.png"><img src="mockups/flows/quality.png" width="144" alt="Photo crop and markup before sending · Quality"></a><br>Quality</td>
<td align="center"><a href="mockups/flows/crop.png"><img src="mockups/flows/crop.png" width="144" alt="Photo crop and markup before sending · Crop"></a><br>Crop</td>
<td align="center"><a href="mockups/flows/markup.png"><img src="mockups/flows/markup.png" width="144" alt="Photo crop and markup before sending · Markup"></a><br>Markup</td>
<td align="center"><a href="mockups/flows/edit-states.png"><img src="mockups/flows/edit-states.png" width="144" alt="Photo crop and markup before sending · Edit states"></a><br>Edit states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-47"></a>

### Static location sharing

WA only for sending. Location → search or pan under a fixed pin. Use current location requests one fix. Only Send this location shares coordinates. Read cards on WA and Msg. Hide on IG. Open map offers installed handlers only. VO “West footbridge, shared location, open map”. Search results are accessible alternatives to dragging. Map here is schematic.

<table>
<tr>
<td align="center"><a href="mockups/flows/full-tray.png"><img src="mockups/flows/full-tray.png" width="144" alt="Static location sharing · Attachments"></a><br>Attachments</td>
<td align="center"><a href="mockups/flows/location-pin.png"><img src="mockups/flows/location-pin.png" width="144" alt="Static location sharing · Location pin"></a><br>Location pin</td>
<td align="center"><a href="mockups/flows/pin-card.png"><img src="mockups/flows/pin-card.png" width="144" alt="Static location sharing · Received pin"></a><br>Received pin</td>
<td align="center"><a href="mockups/flows/location-states.png"><img src="mockups/flows/location-states.png" width="144" alt="Static location sharing · Location states"></a><br>Location states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-48"></a>

### Stickers and GIF picker

Plus → Stickers and GIFs. Tap the pack row to switch. Import pack offers supported network imports and Files. Search saved GIFs locally by filename and tags until a provider is configured. Three columns drop to two at large text. Tap a tile to preview. VO “Sleeping cat, GIF, preview”. Send once on the selected network. Respect Reduce Motion.

<table>
<tr>
<td align="center"><a href="mockups/flows/full-tray.png"><img src="mockups/flows/full-tray.png" width="144" alt="Stickers and GIF picker · Attachments"></a><br>Attachments</td>
<td align="center"><a href="mockups/flows/stickers.png"><img src="mockups/flows/stickers.png" width="144" alt="Stickers and GIF picker · Stickers"></a><br>Stickers</td>
<td align="center"><a href="mockups/flows/packs.png"><img src="mockups/flows/packs.png" width="144" alt="Stickers and GIF picker · Packs"></a><br>Packs</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/gifs.png"><img src="mockups/flows/gifs.png" width="144" alt="Stickers and GIF picker · Saved GIFs"></a><br>Saved GIFs</td>
<td align="center"><a href="mockups/flows/pack-states.png"><img src="mockups/flows/pack-states.png" width="144" alt="Stickers and GIF picker · Pack states"></a><br>Pack states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-49"></a>

### Document scanner in the attachment tray

Scan document opens the system scanner for capture, corner correction and page review. Save returns a PDF draft. Tap thumbnail for Quick Look, edit base name, or Scan again to replace after successful capture. VO “Walk.pdf, 2 pages, 820 kilobytes”. Check limits before Send PDF. Omit for IG web and any route without file upload.

<table>
<tr>
<td align="center"><a href="mockups/flows/full-tray.png"><img src="mockups/flows/full-tray.png" width="144" alt="Document scanner in the attachment tray · Attachments"></a><br>Attachments</td>
<td align="center"><a href="mockups/flows/scan.png"><img src="mockups/flows/scan.png" width="144" alt="Document scanner in the attachment tray · Scan"></a><br>Scan</td>
<td align="center"><a href="mockups/flows/scan-states.png"><img src="mockups/flows/scan-states.png" width="144" alt="Document scanner in the attachment tray · Scan states"></a><br>Scan states</td>
<td align="center"><a href="mockups/flows/upload.png"><img src="mockups/flows/upload.png" width="144" alt="Document scanner in the attachment tray · Upload"></a><br>Upload</td>
</tr>
</table>

[Contents](#contents)

## Privacy and security

<a id="pip-51"></a>

### Face ID / Passcode app lock and per-chat lock

Privacy → App lock. Authenticate with system Face ID, Touch ID or passcode before enabling, weakening or removing protection. Start the timeout on background. Cover immediately on inactivity, hide content from VO. On return authenticate once if due. Chat privacy → Lock this chat hides it on this device. Authenticate before showing Locked chats. Add chat reuses the picker. Suppress previews, suggestions, search, sharing, badges and widgets for protected rooms. VO “Pip is locked, Unlock Pip”. Never indicate message encryption.

<table>
<tr>
<td align="center"><a href="mockups/flows/receipts.png"><img src="mockups/flows/receipts.png" width="144" alt="Face ID / Passcode app lock and per-chat lock · Receipts"></a><br>Receipts</td>
<td align="center"><a href="mockups/flows/lock-options.png"><img src="mockups/flows/lock-options.png" width="144" alt="Face ID / Passcode app lock and per-chat lock · Lock options"></a><br>Lock options</td>
<td align="center"><a href="mockups/flows/unlock.png"><img src="mockups/flows/unlock.png" width="144" alt="Face ID / Passcode app lock and per-chat lock · Unlock"></a><br>Unlock</td>
<td align="center"><a href="mockups/flows/cover.png"><img src="mockups/flows/cover.png" width="144" alt="Face ID / Passcode app lock and per-chat lock · App switcher"></a><br>App switcher</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/room-privacy.png"><img src="mockups/flows/room-privacy.png" width="144" alt="Face ID / Passcode app lock and per-chat lock · Room privacy"></a><br>Room privacy</td>
<td align="center"><a href="mockups/flows/locked-rooms.png"><img src="mockups/flows/locked-rooms.png" width="144" alt="Face ID / Passcode app lock and per-chat lock · Locked rooms"></a><br>Locked rooms</td>
<td align="center"><a href="mockups/flows/lock-states.png"><img src="mockups/flows/lock-states.png" width="144" alt="Face ID / Passcode app lock and per-chat lock · Lock states"></a><br>Lock states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-52"></a>

### Per-chat privacy toggles (typing indicators and read receipts)

Chat details → Chat privacy overrides each app default independently. Never transmit a typing notice when off. Use private receipts for Incognito, including the notification action. Confirm before resuming public receipts. Never fall back to a public receipt after a failed private one. VO “Typing indicator, off for Maya Bell”. Replying can imply a read on every bridge.

<table>
<tr>
<td align="center"><a href="mockups/flows/extended-dm.png"><img src="mockups/flows/extended-dm.png" width="144" alt="Per-chat privacy toggles (typing indicators and read receipts) · Direct chat"></a><br>Direct chat</td>
<td align="center"><a href="mockups/flows/receipts.png"><img src="mockups/flows/receipts.png" width="144" alt="Per-chat privacy toggles (typing indicators and read receipts) · Receipts"></a><br>Receipts</td>
<td align="center"><a href="mockups/flows/room-privacy.png"><img src="mockups/flows/room-privacy.png" width="144" alt="Per-chat privacy toggles (typing indicators and read receipts) · Room privacy"></a><br>Room privacy</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/typing-choice.png"><img src="mockups/flows/typing-choice.png" width="144" alt="Per-chat privacy toggles (typing indicators and read receipts) · Typing choice"></a><br>Typing choice</td>
<td align="center"><a href="mockups/flows/read-choice.png"><img src="mockups/flows/read-choice.png" width="144" alt="Per-chat privacy toggles (typing indicators and read receipts) · Read choice"></a><br>Read choice</td>
<td align="center"><a href="mockups/flows/privacy-states.png"><img src="mockups/flows/privacy-states.png" width="144" alt="Per-chat privacy toggles (typing indicators and read receipts) · Privacy states"></a><br>Privacy states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-53"></a>

### Block user and spam controls

DM or request → Hide in Pip is always local. Offer Block on [network] only after verifying the block trigger and its result on that specific bridge. Otherwise link to the native app. Never substitute Matrix ignore. Privacy → Hidden and blocked → Restore or confirm “Unblock Maya Bell?” on the same network. VO “Block Maya Bell on WhatsApp”. Keep uncertain changes pending.

<table>
<tr>
<td align="center"><a href="mockups/flows/room-privacy.png"><img src="mockups/flows/room-privacy.png" width="144" alt="Block user and spam controls · Room privacy"></a><br>Room privacy</td>
<td align="center"><a href="mockups/flows/privacy-states.png"><img src="mockups/flows/privacy-states.png" width="144" alt="Block user and spam controls · Privacy states"></a><br>Privacy states</td>
<td align="center"><a href="mockups/flows/block-states.png"><img src="mockups/flows/block-states.png" width="144" alt="Block user and spam controls · Block states"></a><br>Block states</td>
<td align="center"><a href="mockups/flows/blocked.png"><img src="mockups/flows/blocked.png" width="144" alt="Block user and spam controls · Blocked"></a><br>Blocked</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-54"></a>

### Disappearing message timers

Chat privacy → Disappearing messages. WA offers Off, 24 hours, 7 days and 90 days. Encrypted Msg offers Off and 24 hours. Hide on IG and plain Msg. Show read-only value without permission. Confirm before writing and wait for room state. VO “Disappearing messages, 7 days”. Reflect incoming timer changes in chat. Remove expired local previews and saved excerpts.

<table>
<tr>
<td align="center"><a href="mockups/flows/room-privacy.png"><img src="mockups/flows/room-privacy.png" width="144" alt="Disappearing message timers · Room privacy"></a><br>Room privacy</td>
<td align="center"><a href="mockups/flows/expiry.png"><img src="mockups/flows/expiry.png" width="144" alt="Disappearing message timers · Timer options"></a><br>Timer options</td>
<td align="center"><a href="mockups/flows/expiry-states.png"><img src="mockups/flows/expiry-states.png" width="144" alt="Disappearing message timers · Expiry states"></a><br>Expiry states</td>
<td align="center"><a href="mockups/flows/expiry-event.png"><img src="mockups/flows/expiry-event.png" width="144" alt="Disappearing message timers · Expiry event"></a><br>Expiry event</td>
</tr>
</table>

[Contents](#contents)

## Notifications and focus

<a id="pip-55"></a>

### Smart notification modes (Mentions-only, timed mute, keywords)

Chat details → Chat alerts. Single choice, timed Mute temporarily takes priority. Expiry restores previous mode. Show end date and time. Keywords opens the shared list. Add trims one word, rejects duplicates, swipe to delete. Confirm highlights only where message text is available. VO “Muted until today at 17:41”. Without push show in-app highlights only, omit delivery, sounds and reaction controls.

<table>
<tr>
<td align="center"><a href="mockups/flows/alert-controls.png"><img src="mockups/flows/alert-controls.png" width="144" alt="Smart notification modes (Mentions-only, timed mute, keywords) · Alert controls"></a><br>Alert controls</td>
<td align="center"><a href="mockups/flows/chat-alerts.png"><img src="mockups/flows/chat-alerts.png" width="144" alt="Smart notification modes (Mentions-only, timed mute, keywords) · Chat alerts"></a><br>Chat alerts</td>
<td align="center"><a href="mockups/flows/timed-mute.png"><img src="mockups/flows/timed-mute.png" width="144" alt="Smart notification modes (Mentions-only, timed mute, keywords) · Timed mute"></a><br>Timed mute</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/keywords.png"><img src="mockups/flows/keywords.png" width="144" alt="Smart notification modes (Mentions-only, timed mute, keywords) · Keywords"></a><br>Keywords</td>
<td align="center"><a href="mockups/flows/alert-states.png"><img src="mockups/flows/alert-states.png" width="144" alt="Smart notification modes (Mentions-only, timed mute, keywords) · Alert states"></a><br>Alert states</td>
<td align="center"><a href="mockups/flows/alert-ax.png"><img src="mockups/flows/alert-ax.png" width="144" alt="Smart notification modes (Mentions-only, timed mute, keywords) · Large text"></a><br>Large text</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-56"></a>

### iOS Focus Filters

Add a Pip filter in system Focus settings. Choose Label or Network and one value. Intersect with inbox scope. Show all pauses filtering through this Focus session, Resume restores. Restore prior inbox on exit. VO “Work Focus, Work label, Show all”. No push needed to filter. This does not silence background alerts.

<table>
<tr>
<td align="center"><a href="mockups/flows/focus-guide.png"><img src="mockups/flows/focus-guide.png" width="144" alt="iOS Focus Filters · Focus guide"></a><br>Focus guide</td>
<td align="center"><a href="mockups/flows/focus-states.png"><img src="mockups/flows/focus-states.png" width="144" alt="iOS Focus Filters · Focus states"></a><br>Focus states</td>
<td align="center"><a href="mockups/flows/focus-inbox.png"><img src="mockups/flows/focus-inbox.png" width="144" alt="iOS Focus Filters · Focus inbox"></a><br>Focus inbox</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-57"></a>

### Active Hours per label

Edit label → Active hours. Pick days, use native time pickers and Save. Crossing midnight belongs to the start day. Hide a room only when all its scheduled labels are inactive. View opens the label. Show until temporarily restores its chats. Re-evaluate on foreground and zone change. VO “Work hidden until 09:00, View”. Local visibility only without push.

<table>
<tr>
<td align="center"><a href="mockups/flows/edit-label.png"><img src="mockups/flows/edit-label.png" width="144" alt="Active Hours per label · Edit label"></a><br>Edit label</td>
<td align="center"><a href="mockups/flows/hours.png"><img src="mockups/flows/hours.png" width="144" alt="Active Hours per label · Hours"></a><br>Hours</td>
<td align="center"><a href="mockups/flows/weekdays.png"><img src="mockups/flows/weekdays.png" width="144" alt="Active Hours per label · Weekdays"></a><br>Weekdays</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/after-hours.png"><img src="mockups/flows/after-hours.png" width="144" alt="Active Hours per label · After hours"></a><br>After hours</td>
<td align="center"><a href="mockups/flows/hours-states.png"><img src="mockups/flows/hours-states.png" width="144" alt="Active Hours per label · Hours states"></a><br>Hours states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-58"></a>

### Rich notifications with inline reply, mark-as-read, and sender avatars

Conditional on APNs, a service extension, App Group and communication notifications. These are content examples for system layouts including mirrored alerts. Tap to open event. Expand → Reply sends once to that room. Mark as read advances through this event using current privacy rules. Hidden previews omit identity, media and actions. Decryption failure falls back to “Pip / New message”. VO “Reply to Maya Bell on WhatsApp”.

<table>
<tr>
<td align="center"><a href="mockups/flows/alert-controls.png"><img src="mockups/flows/alert-controls.png" width="144" alt="Rich notifications with inline reply, mark-as-read, and sender avatars · Alert controls"></a><br>Alert controls</td>
<td align="center"><a href="mockups/flows/rich-alert.png"><img src="mockups/flows/rich-alert.png" width="144" alt="Rich notifications with inline reply, mark-as-read, and sender avatars · Rich alert"></a><br>Rich alert</td>
<td align="center"><a href="mockups/flows/alert-errors.png"><img src="mockups/flows/alert-errors.png" width="144" alt="Rich notifications with inline reply, mark-as-read, and sender avatars · Alert errors"></a><br>Alert errors</td>
<td align="center"><a href="mockups/flows/notify-states.png"><img src="mockups/flows/notify-states.png" width="144" alt="Rich notifications with inline reply, mark-as-read, and sender avatars · Setup and errors"></a><br>Setup and errors</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-59"></a>

### Per-chat / per-network notification sounds and reaction alert toggle

Only with APNs, service extension and App Group. Sounds → default or network. A specific chat wins over its network, then app default. Silent suppresses sound only. Tap to preview and select. VO “Ripple, selected”. Reaction alerts Off suppresses the event alert. Use Default to inherit. Show only packaged tones.

<table>
<tr>
<td align="center"><a href="mockups/flows/alert-controls.png"><img src="mockups/flows/alert-controls.png" width="144" alt="Per-chat / per-network notification sounds and reaction alert toggle · Alert controls"></a><br>Alert controls</td>
<td align="center"><a href="mockups/flows/sounds.png"><img src="mockups/flows/sounds.png" width="144" alt="Per-chat / per-network notification sounds and reaction alert toggle · Sounds"></a><br>Sounds</td>
<td align="center"><a href="mockups/flows/chat-alerts.png"><img src="mockups/flows/chat-alerts.png" width="144" alt="Per-chat / per-network notification sounds and reaction alert toggle · Chat alerts"></a><br>Chat alerts</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/sound-picker.png"><img src="mockups/flows/sound-picker.png" width="144" alt="Per-chat / per-network notification sounds and reaction alert toggle · Sound picker"></a><br>Sound picker</td>
<td align="center"><a href="mockups/flows/sound-states.png"><img src="mockups/flows/sound-states.png" width="144" alt="Per-chat / per-network notification sounds and reaction alert toggle · Sound states"></a><br>Sound states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-60"></a>

### Custom unread badge logic

Request badge permission on enable. Recalculate on foreground sync, reads and rule changes. Zero clears the badge. Count chats once per inbox row, messages by event, or matching mentions and replies once each. Skip hidden, locked and snoozed chats. Include muted is independent. VO “Unread chats, excluding muted”. Background freshness requires push.

<table>
<tr>
<td align="center"><a href="mockups/flows/alert-controls.png"><img src="mockups/flows/alert-controls.png" width="144" alt="Custom unread badge logic · Alert controls"></a><br>Alert controls</td>
<td align="center"><a href="mockups/flows/badges.png"><img src="mockups/flows/badges.png" width="144" alt="Custom unread badge logic · Badges"></a><br>Badges</td>
<td align="center"><a href="mockups/flows/badge-states.png"><img src="mockups/flows/badge-states.png" width="144" alt="Custom unread badge logic · Badge states"></a><br>Badge states</td>
</tr>
</table>

[Contents](#contents)

## Personalising and iOS integration

<a id="pip-62"></a>

### iOS Share Extension (share into Pip)

Requires the Share Extension and an entitled App Group. Hide without shared session access. System Share → Pip. Validate all items per destination, hide locked rooms, filter by network or name, and review explicit routes. At large text move network filters into Search. Tap a recipient on Review to revise. VO “Send to 2 chats”. Report individual failures. Done closes the extension.

<table>
<tr>
<td align="center"><a href="mockups/flows/share-to.png"><img src="mockups/flows/share-to.png" width="144" alt="iOS Share Extension (share into Pip) · Choose chats"></a><br>Choose chats</td>
<td align="center"><a href="mockups/flows/share-ax.png"><img src="mockups/flows/share-ax.png" width="144" alt="iOS Share Extension (share into Pip) · Large text"></a><br>Large text</td>
<td align="center"><a href="mockups/flows/share-review.png"><img src="mockups/flows/share-review.png" width="144" alt="iOS Share Extension (share into Pip) · Share review"></a><br>Share review</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/share-states.png"><img src="mockups/flows/share-states.png" width="144" alt="iOS Share Extension (share into Pip) · Share states"></a><br>Share states</td>
<td align="center"><a href="mockups/flows/forward-states.png"><img src="mockups/flows/forward-states.png" width="144" alt="iOS Share Extension (share into Pip) · Partial failure"></a><br>Partial failure</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-63"></a>

### Inbox density and composer preferences

Inbox → Row size. Choose to update preview and list immediately. Compact 66 pt with 42 pt avatars, Standard 85 pt, Detailed 102 pt with two preview lines. Accessibility sizes override heights. Colour off keeps letter badges. Writing → Return key defaults to New line. When Send is on, offer Insert line break in the text menu. Never send while composing marked text. Voice and media → Autoplay GIFs defaults off. VO “Compact, selected”.

<table>
<tr>
<td align="center"><a href="mockups/flows/inbox-prefs.png"><img src="mockups/flows/inbox-prefs.png" width="144" alt="Inbox density and composer preferences · Inbox settings"></a><br>Inbox settings</td>
<td align="center"><a href="mockups/flows/density.png"><img src="mockups/flows/density.png" width="144" alt="Inbox density and composer preferences · Density"></a><br>Density</td>
<td align="center"><a href="mockups/flows/compact-list.png"><img src="mockups/flows/compact-list.png" width="144" alt="Inbox density and composer preferences · Compact list"></a><br>Compact list</td>
<td align="center"><a href="mockups/flows/detailed-list.png"><img src="mockups/flows/detailed-list.png" width="144" alt="Inbox density and composer preferences · Detailed list"></a><br>Detailed list</td>
</tr>
<tr>
<td align="center"><a href="mockups/light/unread-large.png"><img src="mockups/light/unread-large.png" width="144" alt="Inbox density and composer preferences · Larger text"></a><br>Larger text</td>
<td align="center"><a href="mockups/flows/writing.png"><img src="mockups/flows/writing.png" width="144" alt="Inbox density and composer preferences · Writing"></a><br>Writing</td>
<td align="center"><a href="mockups/flows/return-key.png"><img src="mockups/flows/return-key.png" width="144" alt="Inbox density and composer preferences · Return key"></a><br>Return key</td>
<td align="center"><a href="mockups/flows/voice-prefs.png"><img src="mockups/flows/voice-prefs.png" width="144" alt="Inbox density and composer preferences · Voice settings"></a><br>Voice settings</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-64"></a>

### Storage and media cache manager

Settings → Storage. Each retention row opens Media cache at its corresponding group. Honour whichever limit is reached first. Show categories only if measured. Confirm before clearing local media or reducing limits that would evict it. Keep drafts, keys, messages and pending uploads. Verify clearing scope in the SDK first. Recalculate after completion. VO “Downloaded media, 1.2 gigabytes”.

<table>
<tr>
<td align="center"><a href="mockups/flows/cache.png"><img src="mockups/flows/cache.png" width="144" alt="Storage and media cache manager · Cache"></a><br>Cache</td>
<td align="center"><a href="mockups/flows/retention.png"><img src="mockups/flows/retention.png" width="144" alt="Storage and media cache manager · Retention"></a><br>Retention</td>
<td align="center"><a href="mockups/flows/cache-states.png"><img src="mockups/flows/cache-states.png" width="144" alt="Storage and media cache manager · Cache states"></a><br>Cache states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-65"></a>

### Siri Shortcuts and Action Button (App Intents)

**No new Pip mockup needed.** System Shortcuts owns setup, Siri prompts and Action Button assignment. Open Unread opens the unread list. Message [contact] resolves a chat and focuses an unsent draft. Ask for the network if ambiguous. Toggle Incognito changes the app default, with the same confirmation before resuming receipts. Require unlock, respect chat overrides and exclude locked names. Announce “Incognito on” or “Incognito off”.

<table>
<tr>
<td align="center"><a href="mockups/light/unread-large.png"><img src="mockups/light/unread-large.png" width="144" alt="Siri Shortcuts and Action Button (App Intents) · Open Unread"></a><br>Open Unread</td>
<td align="center"><a href="mockups/light/new-chat.png"><img src="mockups/light/new-chat.png" width="144" alt="Siri Shortcuts and Action Button (App Intents) · Choose a network"></a><br>Choose a network</td>
<td align="center"><a href="mockups/flows/private-reading.png"><img src="mockups/flows/private-reading.png" width="144" alt="Siri Shortcuts and Action Button (App Intents) · Incognito"></a><br>Incognito</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-66"></a>

### Home Screen and Lock Screen widgets

Requires WidgetKit and a shared App Group. The board frame is for review. System gallery → Pip. Small and Lock Screen widgets open Unread. Medium supports three pinned contacts in their saved order. Count is a dated snapshot. Replace stale data after 24 hours. Never expose excerpts. Redact when locked and clear on sign-out. VO “3 unread chats, updated 9:40”, “Open Maya Bell on WhatsApp”. Use system family insets.

<table>
<tr>
<td align="center"><a href="mockups/flows/widgets.png"><img src="mockups/flows/widgets.png" width="144" alt="Home Screen and Lock Screen widgets · Widgets"></a><br>Widgets</td>
<td align="center"><a href="mockups/flows/widgets-dark.png"><img src="mockups/flows/widgets-dark.png" width="144" alt="Home Screen and Lock Screen widgets · Dark widgets"></a><br>Dark widgets</td>
<td align="center"><a href="mockups/flows/widget-states.png"><img src="mockups/flows/widget-states.png" width="144" alt="Home Screen and Lock Screen widgets · Widget states"></a><br>Widget states</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-67"></a>

### Custom app icons and accent colors

Appearance → select icon, confirm and update selection only after iOS succeeds. Sun remains the original default. Sky and Mint are studies. Hide icon selection without bundled alternates. Tap accent → Choose to apply locally. Preserve system warnings and network colours. Light/dark pairs are Iris #6043C6 / #B9A7FF and Teal #006C72 / #61D6D4. Blue remains default. VO “Sun, default app icon, selected”.

<table>
<tr>
<td align="center"><a href="mockups/flows/identity-choice.png"><img src="mockups/flows/identity-choice.png" width="144" alt="Custom app icons and accent colors · Icons and accents"></a><br>Icons and accents</td>
<td align="center"><a href="mockups/flows/accents.png"><img src="mockups/flows/accents.png" width="144" alt="Custom app icons and accent colors · Accents"></a><br>Accents</td>
<td align="center"><a href="mockups/flows/accents-dark.png"><img src="mockups/flows/accents-dark.png" width="144" alt="Custom app icons and accent colors · Dark accents"></a><br>Dark accents</td>
<td align="center"><a href="mockups/flows/icon-states.png"><img src="mockups/flows/icon-states.png" width="144" alt="Custom app icons and accent colors · Icon states"></a><br>Icon states</td>
</tr>
</table>

[Contents](#contents)
