# How Pip is built

Pip is a SwiftUI app on the [Matrix Rust SDK](https://github.com/element-hq/matrix-rust-components-swift). The SDK syncs,
stores and encrypts. Pip turns what it reports into plain Swift values, and shows those.

```
SDK, on its own threads ──> Chat, Message (values) ──> Inbox, Conversation (@Observable) ──> views
```

## The main objects

| Object | What it owns |
| --- | --- |
| `AppModel` | Whether you are signed in, the `Router`, the `VoicePlayer` and the `Transcripts`. Lives as long as the app |
| `Router` | Where you are, and the offer to undo. Anything that leads into the app calls `router.open(.chat(id))` |
| `Inbox` | The live chat list and the actions on chats |
| `ChatSettings` | What Matrix has no place for: low priority, snoozing and incognito. Kept in the account with `AccountRecord` |
| `SyncEngine` | The connection: starting, stopping, and starting again after trouble |
| `BridgeInfo` | What each bridge announces: what a chat allows, and which chats are requests |
| `BridgeChats` | The chats with the bridges' bots: trouble they report, and commands |
| `Conversation` | One open chat: its messages, live, and what you can do with them |
| `MessageDraft` | What is being written, and whether it replies to or edits a message |
| `ConversationOverlays` | What a message can open over its chat: sheets, dialogs, viewers |
| `InlinePlayer` | The Reel that plays inside its message |
| `MediaLoader` | Pictures and link previews in memory, and downloaded files |

## Where a new feature goes

- **An action on a chat**, such as mute: a case in `ChatAction`. Swipes and menus take it from there.
- **An action on a message**, such as forward: a function in `Conversation+Actions.swift` and a button in
  `MessageRow.actions`. If it opens something, a property in `ConversationOverlays`.
- **Something to remember about the account or its chats**: a field in `SavedChatSettings`, or an `AccountRecord` of its own.
- **A screen**: a case in `Route` and a line in `InboxView.destination`.
- **Something a network may not allow**: a rule in `ChatRules`, which reads what the bridge announced.
- **How it looks**: [design/FEATURES.md](design/FEATURES.md) first, then `Theme`, `Glass` and the other shared views.

## Keeping it fast

- A table row may be laid out at any time, which undoes changes to its cell. What moves, such as a message during a swipe,
  moves in the row's own SwiftUI view.
- Calls into the SDK, JSON and pictures stay off the main thread. `RowsListener` turns a page of messages into rows on the
  SDK's thread, and hands the screen only the result.
- Views compare small things. `MessageTable` looks at `Conversation.revision` instead of every row, since it is updated for
  each frame of the keyboard's movement.
- Set an observed property only when its value changed: each change redraws every view that reads it.
