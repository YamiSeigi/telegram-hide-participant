# Hide Messages from a Group Member — decision log

What was decided while building the concept, and why. Each entry is one decision. Replaced decisions stay in the list, marked, so numbers referenced elsewhere remain valid.

## Environment (2026-11-16)

**D-001. Development runs against a self-hosted MTProto server (Teamgram).** Telegram's test servers didn't accept our test accounts, and the concept needs a group with several members who write on cue. The client gets the server address from a launch argument; that patch is **not** part of this submission.

**D-002. The simulator build uses `Make.py build --configuration=debug_sim_arm64` with the repository's fake signing.** No Apple developer team is needed.

## Behavior (2026-11-16)

**D-003. Hiding is personal and local.** The person is never told, other members see nothing, and nothing is sent to the server. This is the whole point of the feature: blocking doesn't help in shared groups, and admin restrictions apply to everyone.

**D-004. Only incoming messages from another person in a group are hidden.** Basic groups and supergroups, not broadcast channels. Not bots, not anonymous admins, and not the user's own messages: the menu item isn't offered for them.

**D-005. One placeholder strip per hidden message.** *Replaced by D-021.*

**D-006. Hidden placeholders get a distinct `stableId`.** ListView reuses a node when an item keeps its id, so swapping a message bubble for a placeholder pill under the same id hits the foreign-node assert in `updateNode`. Single messages use bit `8 << 40`; albums XOR bit `1 << 43` on top of `groupInfo | (2 << 40)` so there is zero collision across all 64-bit `groupingKey` values.

**D-007. Bubbles mode only.** List mode (search results, shared media lists) shows messages as before.

**D-008. "Show" reveals the collapsed message(s) and remembers the reveal.** A user who opens hidden messages to check them shouldn't have them collapse again on the next scroll.

**D-009. Three entry points (first menu item, member profile switch, group Hidden Members list).** *Replaced by D-022.*

## Storage (2026-11-16)

**D-010. State lives in one account preferences entry (`PreferencesKeys.hiddenGroupMessages`).** It survives restarts, needs no database migration, and is removed with the account.

**D-011. The entry is encoded as flat `Int64` arrays.** The synthesized `Codable` for `[PeerId: Set<…>]` dictionaries doesn't round-trip through `PostboxEncoder`/`PostboxDecoder`, so the on-disk shape is `(groupId, authorId)` pairs and `(groupId, authorId, msgPeerId, msgId)` 4-tuples (storing full `MessageId` keeps pre-migration basic-group IDs distinct from supergroup IDs).

**D-012. Reveals were stored per group by message id.** *Replaced by D-013.*

**D-013. Reveals are stored per author, and hiding or unhiding an author drops that author's reveals (2026-11-29).** Found while filming: a message revealed once stayed visible after Show Messages → Hide Messages. Hiding again now starts clean with every message collapsed. Older keys are ignored on decode, which only re-collapses previously revealed messages.

## Packaging for submission (2026-11-30)

**D-014. The concept sits behind the launch argument `--concepts-hide-participant`.** Without it, settings read as empty, no chat qualifies as a group for the feature, and neither the menu item nor the Hidden Members row is offered: the app behaves identically to upstream.

**D-015. Logic lives in the feature's own files; Telegram's files only call it.** State, launch gate, and actions live in `HiddenGroupMessagesSettings.swift` (TelegramCore); UI, history folding, context menu, and management screen live in the `HiddenGroupMessages` module.

**D-016. The group profile reads its group id from `peerId`, not from loaded profile data.** Reading from `data` arrived after the first settings emission and prevented the **Hidden Members** row from appearing. Broadcast channels are still excluded where the row is built.

**D-017. Feature strings are hardcoded (English and Russian) in `HiddenGroupMessagesStrings`, not added to `Localizable.strings`.** Adding keys requires regenerating `PresentationStrings`, burying the feature diff in generated noise. Production would move these strings into `HiddenGroupMessages.*` keys.

**D-018. Base commit `fb0e62ba8a147f0821da6aa63c09da7d79a10111`.** Feature commits are cherry-picked onto it and the package is verified by re-applying it to a clean checkout.

**D-019. Sync would ride on `contacts.block`.** *Replaced by D-023.*

**D-020. First review fixes (2026-11-30).**
- **Show** now works in reply threads (using `chatLocation.peerId` instead of `.peer`-only matching);
- the menu item excludes anonymous admins and members posting as a channel (people only);
- the **Hidden Members** list marks rows editable so swipe-to-**Show** works, and sorts rows deterministically by name.

## V2 polish & second-opinion review fixes (2026-12-05)

**D-021. Consecutive hidden messages from the same author on the same day fold into one native Telegram pill.** In the primary spam scenario (10 messages in a row), 10 separate placeholder rows still clutter the chat. `collapseHiddenGroupMessagePlaceholders` merges consecutive hidden entries (same author, same local calendar day) into a single pill (**3 hidden messages · Show**) while preserving the first entry's `stableId` so new incoming messages update the count in place. The pill uses `NavigationBackgroundNode` + `selectDateFillStaticColor` + `dateFillNeedsBlur` so it stays legible on every wallpaper (including solid accent colors like `#3E88F7`).

**D-022. Two clean entry points, symmetric naming, and safe menu placement.** Removed the conditional per-member profile switch (which only appeared when opened from a group and added hooks across `AccountContext`, `SharedAccountContext`, and `ChatControllerOpenPeer`), leaving two predictable places: the message context menu and **Hidden Members** in the group profile. Moved **Hide Messages** / **Show Messages** down beside **Report** so **Reply** and **Copy** don't shift, and enabled it on albums from a single author.

**D-023. Production sync uses a dedicated per-group list, not `contacts.block`.** Piggybacking on the block list would conflate muting someone in a noisy group with blocking them in private chats.

**D-024. Edge-case & correctness fixes from static code review.**
- Album `stableId` now XORs bit `1 << 43` instead of ORing `8 << 40`, eliminating the ~25% bit-collision risk on random 64-bit `groupingKey` values.
- Visible placeholder pills advance `maxVisibleReadIncomingMessageIndex` via `maxMessageIndex`, so unread counters clear when scrolling past hidden messages at the end of a chat.
- VoiceOver `AccessibilityAreaNode.activate` reveals the messages.
- Taps on pills are ignored in multi-select mode so selecting messages never mutates reveal state.
- Thread head messages (`effectiveTopId`) and messages migrated from a basic group into a supergroup now hide and reveal consistently.

**D-025. Pass-2 verification polish (2026-12-05).**
- Guarded history placeholder substitution with `!associatedData.isInline` so non-rotated inline chat views (such as the group profile's **Polls** tab) never render upside-down pills.
- Added `threadId` to the consecutive-run folding key so forum "View as Messages" never merges hidden messages from different topics into one pill.
- Restricted tap reveal strictly to the pill's hit frame (`activateArea.frame`) so tapping empty chat background beside a pill doesn't reveal hidden messages.
- Wired `ChatMessageDateHeader` `action` on pills to `navigateToFirstDateMessage` so tapping a date header above hidden pills still opens the calendar.
- Added a native Telegram `UndoOverlayController` toast on **Hide Messages** ("Messages from Name hidden · Undo") for instant misclick recovery.

**D-026. Hidden Members row naming, explanatory footer, and tap action sheet (2026-12-05).**
- Kept the group-profile row and screen titled **Hidden Members** (matching **Members** below it and **Blocked Users** in Privacy Settings) because the row shows a member count (`1`) and lists people — calling it *Hidden Messages* next to `1` would contradict a member having 6+ hidden messages.
- Added a native section footer inside the screen ("Messages from these members are hidden in this group. Only you see this.") to bridge the **Hide Messages** action and **Hidden Members** list cleanly.
- Tapping a member row opens a native action sheet (**Show Messages** / **View Profile** / **Cancel**) in addition to left-swipe **Show**, so users who tap instead of swiping never hit a dead end now that the per-member profile switch is gone (D-022).
