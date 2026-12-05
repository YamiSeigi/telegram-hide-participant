import Foundation
import UIKit
import TelegramCore
import Display
import SwiftSignalKit
import TelegramPresentationData
import AccountContext
import ChatControllerInteraction
import ContextUI
import UndoUI
import AppBundle

/// "Hide Messages" / "Show Messages" for the context menu of a message (or album) from another
/// person in a group. Nil for anything else, and when the concept is off.
public func hiddenGroupMessagesContextMenuItem(context: AccountContext, chatPeerId: EnginePeer.Id?, chatPeer: EngineRawPeer?, messages: [EngineRawMessage], settings: HiddenGroupMessagesSettings, strings: PresentationStrings, controllerInteraction: ChatControllerInteraction? = nil) -> ContextMenuItem? {
    guard !messages.isEmpty, let groupId = hiddenGroupMessagesGroupId(chatPeerId), let author = messages[0].author, author.id != context.account.peerId else {
        return nil
    }
    guard messages.allSatisfy({ $0.author?.id == author.id }) else {
        return nil
    }
    guard let chatPeer, EnginePeer(chatPeer).isHiddenGroupMessagesGroup else {
        return nil
    }
    // People only: not bots, not anonymous admins (the group is the author), not members posting as a channel.
    guard let user = author as? TelegramUser, user.botInfo == nil else {
        return nil
    }
    let authorId = author.id
    let authorName = EnginePeer(author).compactDisplayTitle
    let isHidden = settings.isHidden(groupId: groupId, authorId: authorId)
    let text = isHidden ? HiddenGroupMessagesStrings.showMessagesAction(strings) : HiddenGroupMessagesStrings.hideMessagesAction(strings)
    return .action(ContextMenuActionItem(text: text, icon: { theme in
        return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Restrict"), color: theme.actionSheet.primaryTextColor)
    }, action: { _, f in
        f(.default)
        let _ = setHiddenGroupMessages(account: context.account, groupId: groupId, authorId: authorId, hidden: !isHidden).startStandalone()
        if let controllerInteraction {
            Queue.mainQueue().after(0.2) { [weak controllerInteraction] in
                guard let controllerInteraction else {
                    return
                }
                let presentationData = context.sharedContext.currentPresentationData.with { $0 }
                let toastText = !isHidden
                    ? HiddenGroupMessagesStrings.hiddenToastText(name: authorName, presentationData.strings)
                    : HiddenGroupMessagesStrings.shownToastText(name: authorName, presentationData.strings)
                let undoText = !isHidden ? HiddenGroupMessagesStrings.undoAction(presentationData.strings) : nil
                let undoController = UndoOverlayController(
                    presentationData: presentationData,
                    content: .info(title: nil, text: toastText, timeout: nil, customUndoText: undoText),
                    elevatedLayout: false,
                    animateInAsReplacement: false,
                    action: { action in
                        if case .undo = action {
                            let _ = setHiddenGroupMessages(account: context.account, groupId: groupId, authorId: authorId, hidden: isHidden).startStandalone()
                            return true
                        }
                        return false
                    }
                )
                controllerInteraction.presentControllerInCurrent(undoController, nil)
            }
        }
    }))
}

/// Hidden member count for a group profile's "Hidden Members" row.
public func hiddenGroupMessagesCount(account: Account, groupId: EnginePeer.Id?) -> Signal<Int, NoError> {
    guard let groupId else {
        return .single(0)
    }
    return hiddenGroupMessagesSettings(account: account)
    |> map { settings -> Int in
        return settings.hidden[groupId]?.count ?? 0
    }
    |> distinctUntilChanged
}
