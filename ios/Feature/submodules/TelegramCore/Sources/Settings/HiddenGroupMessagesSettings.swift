import Foundation
import Postbox
import SwiftSignalKit

/// Client-side "hide messages from this group participant" state.
///
/// For the demo the whole state is local to the device. Production sync would use a dedicated
/// per-group hidden-members list on the server (separate from `contacts.block`, so hiding someone
/// in a group does not block them in private chats).
public struct HiddenGroupMessagesSettings: Equatable {
    /// group peer id -> ids of participants whose messages are collapsed into a placeholder pill
    public var hidden: [PeerId: Set<PeerId>]
    /// group peer id -> author id -> full `MessageId`s of that author's messages the user tapped
    /// "Show" on (per-strip reveal). Keyed by author so toggling an author's hidden state drops
    /// exactly their reveals, and storing full `MessageId` keeps legacy pre-migration group ids
    /// distinct from supergroup message ids.
    public var revealedByAuthor: [PeerId: [PeerId: Set<MessageId>]]

    /// group peer id -> ids of revealed messages, regardless of author
    public var revealed: [PeerId: Set<MessageId>] {
        var result: [PeerId: Set<MessageId>] = [:]
        for (groupId, authors) in self.revealedByAuthor {
            var ids = Set<MessageId>()
            for (_, messageIds) in authors {
                ids.formUnion(messageIds)
            }
            if !ids.isEmpty {
                result[groupId] = ids
            }
        }
        return result
    }

    public static var `default`: HiddenGroupMessagesSettings {
        return HiddenGroupMessagesSettings(hidden: [:], revealedByAuthor: [:])
    }

    public init(hidden: [PeerId: Set<PeerId>], revealedByAuthor: [PeerId: [PeerId: Set<MessageId>]]) {
        self.hidden = hidden
        self.revealedByAuthor = revealedByAuthor
    }

    public func isHidden(groupId: PeerId, authorId: PeerId) -> Bool {
        return self.hidden[groupId]?.contains(authorId) ?? false
    }

    public func isRevealed(groupId: PeerId, messageId: MessageId) -> Bool {
        guard let authors = self.revealedByAuthor[groupId] else {
            return false
        }
        return authors.values.contains(where: { $0.contains(messageId) })
    }

    /// Hides or unhides an author. Either way the author's reveals are dropped, so hiding again
    /// starts from a clean state with every one of their messages collapsed.
    public func withUpdatedHidden(groupId: PeerId, authorId: PeerId, hidden: Bool) -> HiddenGroupMessagesSettings {
        var updatedHidden = self.hidden
        var current = updatedHidden[groupId] ?? Set()
        if hidden {
            current.insert(authorId)
        } else {
            current.remove(authorId)
        }
        if current.isEmpty {
            updatedHidden.removeValue(forKey: groupId)
        } else {
            updatedHidden[groupId] = current
        }

        var updatedRevealed = self.revealedByAuthor
        if var authors = updatedRevealed[groupId] {
            authors.removeValue(forKey: authorId)
            if authors.isEmpty {
                updatedRevealed.removeValue(forKey: groupId)
            } else {
                updatedRevealed[groupId] = authors
            }
        }
        return HiddenGroupMessagesSettings(hidden: updatedHidden, revealedByAuthor: updatedRevealed)
    }

    public func withUpdatedRevealed(groupId: PeerId, authorId: PeerId, messageIds: [MessageId], revealed: Bool) -> HiddenGroupMessagesSettings {
        var updatedRevealed = self.revealedByAuthor
        var authors = updatedRevealed[groupId] ?? [:]
        var current = authors[authorId] ?? Set()
        for messageId in messageIds {
            if revealed {
                current.insert(messageId)
            } else {
                current.remove(messageId)
            }
        }
        if current.isEmpty {
            authors.removeValue(forKey: authorId)
        } else {
            authors[authorId] = current
        }
        if authors.isEmpty {
            updatedRevealed.removeValue(forKey: groupId)
        } else {
            updatedRevealed[groupId] = authors
        }
        return HiddenGroupMessagesSettings(hidden: self.hidden, revealedByAuthor: updatedRevealed)
    }
}

/// Hide Messages concept (launch argument `--concepts-hide-participant`). Without the argument the
/// settings read as empty, no group id qualifies and no menu item or Hidden Members row is offered,
/// so the app behaves exactly as upstream.
public enum HiddenGroupMessagesConcept {
    public static let isEnabled: Bool = CommandLine.arguments.contains("--concepts-hide-participant")
}

/// The chat's peer id when the chat can be a group (basic group or supergroup namespace), nil otherwise
/// or when the concept is off.
public func hiddenGroupMessagesGroupId(_ peerId: PeerId?) -> PeerId? {
    guard HiddenGroupMessagesConcept.isEnabled, let peerId else {
        return nil
    }
    if peerId.namespace == Namespaces.Peer.CloudGroup || peerId.namespace == Namespaces.Peer.CloudChannel {
        return peerId
    }
    return nil
}

/// The chat peer's id when it is a basic group or a supergroup (not a broadcast channel), nil otherwise
/// or when the concept is off.
public func hiddenGroupMessagesGroupId(chatPeer: EnginePeer?) -> EnginePeer.Id? {
    guard HiddenGroupMessagesConcept.isEnabled, let chatPeer, chatPeer.isHiddenGroupMessagesGroup else {
        return nil
    }
    return chatPeer.id
}

public extension EnginePeer {
    /// A basic group or a supergroup (not a broadcast channel).
    var isHiddenGroupMessagesGroup: Bool {
        switch self {
        case .legacyGroup:
            return true
        case let .channel(channel):
            if case .group = channel.info {
                return true
            }
            return false
        default:
            return false
        }
    }
}

public extension HiddenGroupMessagesSettings {
    /// Hidden authors and revealed messages of one chat, in the form the chat history needs.
    func placeholderState(chatPeerId: PeerId?) -> (authors: Set<PeerId>, revealed: Set<MessageId>) {
        guard let groupId = chatPeerId else {
            return (Set(), Set())
        }
        return (self.hidden[groupId] ?? Set(), self.revealed[groupId] ?? Set())
    }
}

/// Whether an incoming group message from a hidden author renders as a placeholder pill.
/// Does not require `message.id.peerId == groupId`, so messages migrated from a basic group into
/// a supergroup are hidden together with newer supergroup messages.
public func isHiddenGroupMessagePlaceholder(_ message: Message, chatPeerId: PeerId?, hiddenAuthors: Set<PeerId>, revealed: Set<MessageId>) -> Bool {
    guard !hiddenAuthors.isEmpty, hiddenGroupMessagesGroupId(chatPeerId) != nil else {
        return false
    }
    guard message.flags.contains(.Incoming), let authorId = message.author?.id, hiddenAuthors.contains(authorId) else {
        return false
    }
    return !revealed.contains(message.id)
}

/// Hides or unhides an author in a group.
public func setHiddenGroupMessages(account: Account, groupId: PeerId, authorId: PeerId, hidden: Bool) -> Signal<Never, NoError> {
    return updateHiddenGroupMessagesSettingsInteractively(account: account, { settings in
        settings.withUpdatedHidden(groupId: groupId, authorId: authorId, hidden: hidden)
    })
}

/// Reveals collapsed placeholder messages (tap on a placeholder pill). Takes the author id directly
/// because collapsed runs keep only the first entry in `filteredEntries`.
public func revealHiddenGroupMessagesInteractively(account: Account, groupId: PeerId, authorId: PeerId, messageIds: [MessageId]) -> Signal<Never, NoError> {
    if messageIds.isEmpty {
        return .complete()
    }
    return updateHiddenGroupMessagesSettingsInteractively(account: account, { settings in
        return settings.withUpdatedRevealed(groupId: groupId, authorId: authorId, messageIds: messageIds, revealed: true)
    })
}

public func hiddenGroupMessagesSettings(account: Account) -> Signal<HiddenGroupMessagesSettings, NoError> {
    guard HiddenGroupMessagesConcept.isEnabled else {
        return .single(.default)
    }
    return account.postbox.preferencesView(keys: [PreferencesKeys.hiddenGroupMessages])
    |> map { view -> HiddenGroupMessagesSettings in
        return view.values[PreferencesKeys.hiddenGroupMessages]?.get(HiddenGroupMessagesSettings.self) ?? .default
    }
    |> distinctUntilChanged
}

public func updateHiddenGroupMessagesSettingsInteractively(account: Account, _ f: @escaping (HiddenGroupMessagesSettings) -> HiddenGroupMessagesSettings) -> Signal<Never, NoError> {
    return account.postbox.transaction { transaction -> Void in
        updateHiddenGroupMessagesSettings(transaction: transaction, f)
    }
    |> ignoreValues
}

public func updateHiddenGroupMessagesSettings(transaction: Transaction, _ f: (HiddenGroupMessagesSettings) -> HiddenGroupMessagesSettings) {
    transaction.updatePreferencesEntry(key: PreferencesKeys.hiddenGroupMessages, { current in
        let previous = current?.get(HiddenGroupMessagesSettings.self) ?? .default
        return PreferencesEntry(f(previous))
    })
}

/// Custom coding: flat Int64 arrays. The synthesized Codable for `[PeerId: Set<...>]` dictionaries
/// does not round-trip through PostboxEncoder/PostboxDecoder (preferences storage), so the on-disk
/// shape is two `[Int64]` arrays: `(groupId, authorId)` pairs and `(groupId, authorId, msgPeerId,
/// msgId)` 4-tuples. Older `"r"` / `"ra"` keys are ignored on decode, which only re-collapses
/// previously revealed messages.
extension HiddenGroupMessagesSettings: Codable {
    private enum CodingKeys: String, CodingKey {
        case hidden = "h"
        case revealedMessages = "rm"
    }
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let hiddenPairs = try container.decodeIfPresent([Int64].self, forKey: .hidden) ?? []
        var hidden: [PeerId: Set<PeerId>] = [:]
        var i = 0
        while i + 1 < hiddenPairs.count {
            let groupId = PeerId(hiddenPairs[i])
            let authorId = PeerId(hiddenPairs[i + 1])
            hidden[groupId, default: Set()].insert(authorId)
            i += 2
        }
        let revealedQuads = try container.decodeIfPresent([Int64].self, forKey: .revealedMessages) ?? []
        var revealedByAuthor: [PeerId: [PeerId: Set<MessageId>]] = [:]
        var j = 0
        while j + 3 < revealedQuads.count {
            let groupId = PeerId(revealedQuads[j])
            let authorId = PeerId(revealedQuads[j + 1])
            let msgPeerId = PeerId(revealedQuads[j + 2])
            let msgId = Int32(clamping: revealedQuads[j + 3])
            let fullId = MessageId(peerId: msgPeerId, namespace: Namespaces.Message.Cloud, id: msgId)
            revealedByAuthor[groupId, default: [:]][authorId, default: Set()].insert(fullId)
            j += 4
        }
        self.hidden = hidden
        self.revealedByAuthor = revealedByAuthor
    }
    
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        var hiddenPairs: [Int64] = []
        for (groupId, authors) in self.hidden {
            for authorId in authors {
                hiddenPairs.append(groupId.toInt64())
                hiddenPairs.append(authorId.toInt64())
            }
        }
        var revealedQuads: [Int64] = []
        for (groupId, authors) in self.revealedByAuthor {
            for (authorId, messageIds) in authors {
                for messageId in messageIds {
                    revealedQuads.append(groupId.toInt64())
                    revealedQuads.append(authorId.toInt64())
                    revealedQuads.append(messageId.peerId.toInt64())
                    revealedQuads.append(Int64(messageId.id))
                }
            }
        }
        try container.encode(hiddenPairs, forKey: .hidden)
        try container.encode(revealedQuads, forKey: .revealedMessages)
    }
}
