# Pip feature atlas

[Core layout and components](README.md) · [Editable sources](mockups/source/README.md)

Choose a feature below. Tap any thumbnail for the full-size board. Later features are proposals, visible only when the corresponding capability ships. The [core boards](mockups/light) show reused screens. [Flow boards](mockups/flows) add new screens and alternatives. **Uppercase captions on state sheets are annotations.** Show only the matching variant in the same slot. A sheet of alternatives is never an extra page in the app. Copy is literal except for interpolated data. The keyboard is omitted to show context. Dock the last strip immediately above it.

## Contents

| Section | Features |
| --- | --- |
| [Core screens](#core-screens) | [Sign-in and first sync](#pip-sign-in) · [Inbox and filters](#pip-inbox) · [Conversation and groups](#pip-conversation) · [Attachments and voice](#pip-attachments) · [Settings and account](#pip-settings) |
| [First version](#first-version) | [Search inside messages](#pip-1) · [Start a new chat](#pip-2) · [Chat details](#pip-3) · [Network health, with a warning when a network stops working](#pip-4) · [Typing indicators](#pip-5) · [Message requests (Instagram and Messenger)](#pip-7) · [Per-network capability limits, fallback cards, and "Open in native app"](#pip-8) · [@Mentions composer autocomplete and highlighting](#pip-9) · [Notifications (on hold)](#pip-6) |
| [Top ten](#top-ten) | [Swipe to reply](#pip-17) · [Quick reaction bar and double-tap to react](#pip-18) · [Customizable inbox swipe gestures](#pip-61) · [Low Priority inbox](#pip-10) · [Voice playback speed, waveform scrubbing, and Raise to Listen](#pip-39) · [On-device voice message transcription](#pip-40) · [Incognito mode (read without sending read receipts)](#pip-50) · [Forward messages (single and multi-select)](#pip-19) · [Shared media, links, and files browser](#pip-26) · [Snooze a chat](#pip-11) |

### Shared interaction contract

- Target iPhone portrait. Inherit [type, colour and access rules](README.md#visual-system). Use 52 pt minimum settings rows, 66 pt people, 44 pt action targets, 16 pt insets, 12 pt vertical gaps, 20 pt panel radius. At accessibility sizes stack values under names and move the action strip into a scrolling sheet if it leaves less than two visible rows. Keep focus on the initiating control on dismiss.
- Use native pushes for chevrons, Menu for short choices, and sheets with their own back stack for tasks. Back preserves position. Close and Cancel discard pending changes, retain the underlying draft and send nothing. A tick commits one choice immediately unless Save is shown. Switches commit immediately. For failed saves restore the prior value and show “Couldn’t save changes. Try again.” Use the [rollback example](mockups/flows/detail-states.png). Undo lasts five seconds, then the inverse action stays available.
- For all lists preserve cached rows and place progress or retry in the first unavailable section. Use [these variants](mockups/flows/jump-states.png) when navigating to any historic event. Retry repeats only the failed read with the same input. Disable double submissions. On lost write acknowledgements reconcile before allowing a repeat. Across networks “Sent to server” is the maximum send confirmation. A separately received Read receipt is independent.
- VoiceOver (VO) uses visible button titles, current values, selected states and network names in full. Announce loading once, then result count or failure. Expose every gesture in Actions. Read a message as author, time, content, status. Read “More actions”, “New chat”, “Settings”, “Attachments”, “Close” and “Clear search” for icon-only controls. Quoted VO additions below supply context.
- Unless called out, behaviour is identical on WhatsApp (WA), Instagram (IG) and Messenger (Msg). “Meta” means IG and Msg. Respect the current room’s published features, available bridge commands and permissions. Hide unavailable entry points. For a changed capability after selection, keep input and use the [limit panel](mockups/flows/limited.png). For unsupported content use the [native app fallback](mockups/flows/unsupported.png). Check [WA](https://github.com/mautrix/whatsapp/blob/main/pkg/connector/capabilities.go), [IG](https://github.com/mautrix/meta/blob/main/pkg/igconnector/capabilities.go) and [Msg](https://github.com/mautrix/meta/blob/main/pkg/connector/capabilities.go) against deployed versions.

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

<a id="pip-conversation"></a>

### Conversation and groups

Tap the title for Chat details. Reply targets sit above the composer. Long press opens available message actions. Explicit Retry only on confirmed failure. Preserve drafts and the first unread boundary.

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
<td align="center"><a href="mockups/flows/no-match.png"><img src="mockups/flows/no-match.png" width="144" alt="Search inside messages · No match"></a><br>No match</td>
<td align="center"><a href="mockups/flows/search-error.png"><img src="mockups/flows/search-error.png" width="144" alt="Search inside messages · Search error"></a><br>Search error</td>
<td align="center"><a href="mockups/light/search-hit.png"><img src="mockups/light/search-hit.png" width="144" alt="Search inside messages · Search hit"></a><br>Search hit</td>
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
<td align="center"><a href="mockups/flows/find-number.png"><img src="mockups/flows/find-number.png" width="144" alt="Start a new chat · Find number"></a><br>Find number</td>
<td align="center"><a href="mockups/flows/find-person.png"><img src="mockups/flows/find-person.png" width="144" alt="Start a new chat · Find person"></a><br>Find person</td>
</tr>
<tr>
<td align="center"><a href="mockups/light/lookup-loading.png"><img src="mockups/light/lookup-loading.png" width="144" alt="Start a new chat · Lookup loading"></a><br>Lookup loading</td>
<td align="center"><a href="mockups/flows/matches.png"><img src="mockups/flows/matches.png" width="144" alt="Start a new chat · Matches"></a><br>Matches</td>
<td align="center"><a href="mockups/light/lookup-empty.png"><img src="mockups/light/lookup-empty.png" width="144" alt="Start a new chat · Lookup empty"></a><br>Lookup empty</td>
<td align="center"><a href="mockups/flows/no-answer.png"><img src="mockups/flows/no-answer.png" width="144" alt="Start a new chat · No answer"></a><br>No answer</td>
</tr>
<tr>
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
<td align="center"><a href="mockups/flows/outages.png"><img src="mockups/flows/outages.png" width="144" alt="Network health, with a warning when a network stops working · Outages"></a><br>Outages</td>
<td align="center"><a href="mockups/light/paused-chat.png"><img src="mockups/light/paused-chat.png" width="144" alt="Network health, with a warning when a network stops working · Paused chat"></a><br>Paused chat</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/reports.png"><img src="mockups/flows/reports.png" width="144" alt="Network health, with a warning when a network stops working · Reports"></a><br>Reports</td>
<td align="center"><a href="mockups/light/network.png"><img src="mockups/light/network.png" width="144" alt="Network health, with a warning when a network stops working · Network"></a><br>Network</td>
<td align="center"><a href="mockups/light/reconnect.png"><img src="mockups/light/reconnect.png" width="144" alt="Network health, with a warning when a network stops working · Reconnect"></a><br>Reconnect</td>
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
<td align="center"><a href="mockups/flows/requests.png"><img src="mockups/flows/requests.png" width="144" alt="Message requests (Instagram and Messenger) · Requests"></a><br>Requests</td>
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
<td align="center"><a href="mockups/flows/mentioned-dark.png"><img src="mockups/flows/mentioned-dark.png" width="144" alt="`@Mentions` composer autocomplete and highlighting · Mentioned dark"></a><br>Mentioned dark</td>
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

Drag towards trailing edge 56 pt, reveal arrowshape.turn.up.left, give one light haptic, release to focus a quote. Reverse to cancel. Let edge Back win. VO “Reply to Nina”. Hide if replies are unavailable. Remove reply preserves text.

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
<td align="center"><a href="mockups/flows/inbox-prefs.png"><img src="mockups/flows/inbox-prefs.png" width="144" alt="Customizable inbox swipe gestures · Inbox prefs"></a><br>Inbox prefs</td>
<td align="center"><a href="mockups/flows/swipes.png"><img src="mockups/flows/swipes.png" width="144" alt="Customizable inbox swipe gestures · Swipe actions"></a><br>Swipe actions</td>
</tr>
<tr>
<td align="center"><a href="mockups/flows/swipe-picker.png"><img src="mockups/flows/swipe-picker.png" width="144" alt="Customizable inbox swipe gestures · Swipe picker"></a><br>Swipe picker</td>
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
<td align="center"><a href="mockups/flows/quiet-list.png"><img src="mockups/flows/quiet-list.png" width="144" alt="Low Priority inbox · Quiet list"></a><br>Quiet list</td>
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
<td align="center"><a href="mockups/flows/voice-prefs.png"><img src="mockups/flows/voice-prefs.png" width="144" alt="Voice playback speed, waveform scrubbing, and Raise to Listen · Voice prefs"></a><br>Voice prefs</td>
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
<td align="center"><a href="mockups/flows/voice-prefs.png"><img src="mockups/flows/voice-prefs.png" width="144" alt="On-device voice message transcription · Voice prefs"></a><br>Voice prefs</td>
</tr>
</table>

[Contents](#contents)

<a id="pip-50"></a>

### Incognito mode (read without sending read receipts)

Settings → Privacy sets the default. More toggles this chat only. Change opens overrides. Use private receipts to clear unread, including manual Mark read. Replying may imply a read on every network. VO “Incognito on for Maya. Replying can mark messages as read.”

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
