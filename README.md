# Hide Messages: tune out one member in a group without leaving it

Long-press a message in a group and choose **Hide Messages**. Everything that member posts in the group folds into a compact Telegram-style placeholder pill ("Hidden message · Show" or "3 hidden messages · Show"). Nobody else sees a difference, and the hidden member is never notified.

[![Hide Messages preview](Media/preview.png)](Media/demo.mp4)

▶︎ [Watch demo video (Media/demo.mp4)](Media/demo.mp4) — iOS Simulator, 1920×1920, 60 fps, 18.6 s.

## Why

Every big group has someone you'd rather tune out: the member who posts ten messages in all caps, the coworker who replies to everything, the relative with forwarded videos. Leaving isn't an option: you still need everyone else.

Telegram has nothing for this today:
- **Blocking** a member doesn't hide their messages in groups you share.
- **Muting** the group silences everyone, including the people you want to hear.
- **Admin restrictions** apply to the whole group, and most members aren't admins.

## Product & Business Impact

- **Retention:** people stay active in large groups instead of leaving or muting the whole chat because of one member.
- **Trust:** hiding is private and silent, so users manage their own feed without confrontation or asking admins.
- **Premium:** per-group hiding (and future cross-device sync) stays free; hiding a member across all shared groups at once is a natural Premium extra.

## What it does

### 1. Hide
- Long-press any message (or album) from another member and tap **Hide Messages**. It sits next to **Report**, so **Reply** and **Copy** don't move.
- A native Telegram toast confirms the action (**Messages from Name hidden · Undo**) so an accidental tap can be reversed right away.
- Their messages fold into native semi-transparent pills right where they were, so you can still tell something was said. Consecutive messages from the same member on the same day (and in the same topic) collapse into one pill (e.g. **3 hidden messages · Show**).
- Works in basic groups and supergroups, including history migrated from a basic group. Not available for your own messages, bots, anonymous admins, or broadcast channels.

### 2. Peek
- Tap **Show** on a pill to reveal that message (or collapsed run). Tapping empty space beside the pill does nothing, and tapping in multi-select mode does nothing.
- Revealed messages stay visible when you scroll away or restart the app.
- Scrolling past hidden pills at the bottom of a chat still marks those messages as read, so unread badges don't get stuck.

### 3. Show again
- Long-press any of their visible messages (or albums) and tap **Show Messages**. All of their messages come back.
- Hiding the member again collapses every message, including ones you previously revealed with **Show**.

### 4. Manage
- When at least one member is hidden, the group's profile shows a **Hidden Members** row with a count. It opens the list of members you hid in this group, where you can swipe left or tap a member to **Show Messages** again.

## Limitations

1. **Stored on this device only.** Hidden members don't sync to your other devices yet. See [Server changes](#server-changes).
2. **Per-group only.** Hiding a member in one group doesn't hide them in other groups you share.
3. **Only the chat timeline changes.** Push notifications, mentions, quotes in other people's replies, chat list previews, shared media, reactions, polls, pinned banners, and list mode (search results) still show their content.
4. **Tested in the iOS Simulator** (iOS 27.0, iPhone 17 Pro) against a self-hosted server with test accounts, with and without the launch flag. Not tested on a physical iPhone, and forum "View as Messages" topic headers aren't rendered on placeholder pills (the test server has no forums).

## Server changes

None for this version. Everything runs on the client.

For cross-device sync, this should stay **separate** from `contacts.block` — blocking a member also cuts off private chats, whereas hiding them in a noisy group shouldn't affect DMs. The simplest server addition is a dedicated per-group hidden-members list (synced like peer notification settings):

```tl
messages.toggleGroupParticipantHidden#... peer:InputPeer participant:InputPeer hidden:Bool = Bool;
messages.getHiddenGroupParticipants#... peer:InputPeer = Vector<Peer>;
```

Clients that don't support the feature never call these methods and keep rendering the group as usual.

## How it works

| File | What |
|---|---|
| `TelegramCore/Sources/Settings/HiddenGroupMessagesSettings.swift` | **New.** State (hidden members and revealed `MessageId`s per group) in one account preferences entry; `--concepts-hide-participant` launch flag; group checks; hide and reveal actions. |
| `TelegramUI/Components/Chat/HiddenGroupMessages/` | **New module.** Native pill row (`HiddenGroupMessagePlaceholderItem.swift`), consecutive-run folding (`HiddenGroupMessagesHistory.swift`), **Hidden Members** screen, context menu item with native Undo toast, group count helper, and hardcoded EN/RU strings (`HiddenGroupMessagesStrings.swift`, kept out of `Localizable.strings` to avoid noisy generated localization diffs). |

- **History & folding.** When chat history entries are built in main bubbles mode (`!isInline`), incoming messages (including thread heads and migrated legacy-group messages) from hidden members get `isHiddenPlaceholder = true`. A post-pass folds consecutive hidden entries by the same member on the same day and topic into one pill, keeping the first entry's `stableId` so newly arriving messages update the pill count in place.
- **Stable IDs.** Hidden single messages use type bit `8 << 40`; hidden album entries flip bit `1 << 43` via XOR on the base group ID, so a hidden album never collides with its own visible row.
- **Read state, calendar & accessibility.** Each pill carries `maxMessageIndex` so scrolling past hidden messages advances the chat's read position, wires date-header taps to jump to the calendar, uses Telegram's native `NavigationBackgroundNode` + `selectDateFillStaticColor` pill styling for contrast on any wallpaper, and wires `AccessibilityAreaNode.activate` for VoiceOver.
- **Storage.** Saved in a single preferences entry encoded as flat `Int64` arrays (`(groupId, authorId)` pairs and `(groupId, authorId, msgPeerId, msgId)` 4-tuples), since dictionary keys don't round-trip cleanly through Postbox preferences encoding.

Hooks in existing files (see `ios/Integration/telegram-ios.patch`):
- `ChatHistoryEntry.swift` — `isHiddenPlaceholder`, `hiddenPlaceholderMessageIds`, `hiddenPlaceholderMaxIndex`, and distinct `stableId` bits.
- `ChatHistoryEntriesForView.swift` — flag incoming/thread-head messages in main bubbles mode (`!isInline`) and call `collapseHiddenGroupMessagePlaceholders(&entries)`.
- `ChatHistoryListNode.swift` — instantiate `HiddenGroupMessagePlaceholderItem`, feed settings into associated data, and include visible pills in read-position tracking.
- `ChatInterfaceStateContextMenus.swift` — append **Hide Messages** / **Show Messages** next to **Report**.
- `ChatController.swift` (TelegramUI and AccountContext), `ChatControllerInteraction.swift` — wire `revealHiddenGroupMessages` and pass hidden state in associated data.
- `PeerInfoScreen.swift`, `PeerInfoProfileItems.swift`, `PeerInfoInteraction.swift` — **Hidden Members** row in the group profile.
- `SyncCore_Namespaces.swift` — preferences key. `BUILD` files — link the `HiddenGroupMessages` module.

Every decision and trade-off: [docs/decisions.md](docs/decisions.md).

## Apply

Base commit: `fb0e62ba8a147f0821da6aa63c09da7d79a10111` (TelegramMessenger/Telegram-iOS).

```sh
cd Telegram-iOS
git checkout fb0e62ba8a147f0821da6aa63c09da7d79a10111
cp -R /path/to/this-repo/ios/Feature/submodules/ submodules/
git apply /path/to/this-repo/ios/Integration/telegram-ios.patch
```

Or apply the whole feature at once: `git apply /path/to/this-repo/ios/hide-participant.patch`.

Build as usual (`build-system/Make/Make.py build`) and launch with `--concepts-hide-participant`. Without it nothing changes: no menu item, no Hidden Members row, and no hidden messages.

20 files, +1245 −22: 7 new files, and hooks in 13 existing files (+191 −22). Built with `debug_sim_arm64`.

## License

Changes to [Telegram-iOS](https://github.com/TelegramMessenger/Telegram-iOS), published under the terms of the original project (GPL-2.0).
