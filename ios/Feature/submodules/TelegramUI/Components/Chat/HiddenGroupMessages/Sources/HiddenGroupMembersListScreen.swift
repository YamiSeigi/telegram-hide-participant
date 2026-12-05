import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramUIPreferences
import ItemListUI
import PresentationDataUtils
import AccountContext
import ItemListPeerItem

private final class HiddenGroupMembersControllerArguments {
    let context: AccountContext
    let unhidePeer: (EnginePeer.Id) -> Void
    let openPeer: (EnginePeer) -> Void
    let setPeerIdWithRevealedOptions: (EnginePeer.Id?, EnginePeer.Id?) -> Void
    
    init(context: AccountContext, unhidePeer: @escaping (EnginePeer.Id) -> Void, openPeer: @escaping (EnginePeer) -> Void, setPeerIdWithRevealedOptions: @escaping (EnginePeer.Id?, EnginePeer.Id?) -> Void) {
        self.context = context
        self.unhidePeer = unhidePeer
        self.openPeer = openPeer
        self.setPeerIdWithRevealedOptions = setPeerIdWithRevealedOptions
    }
}

private enum HiddenGroupMembersSection: Int32 {
    case members
}

private enum HiddenGroupMembersEntryStableId: Hashable {
    case peer(EnginePeer.Id)
    case info
}

private enum HiddenGroupMembersEntry: ItemListNodeEntry {
    case peerItem(Int32, PresentationTheme, PresentationStrings, PresentationDateTimeFormat, PresentationPersonNameOrder, EnginePeer, EnginePeer.Id?)
    case info(PresentationTheme, String)
    
    var section: ItemListSectionId {
        return HiddenGroupMembersSection.members.rawValue
    }
    
    var stableId: HiddenGroupMembersEntryStableId {
        switch self {
        case let .peerItem(_, _, _, _, _, peer, _):
            return .peer(peer.id)
        case .info:
            return .info
        }
    }
    
    static func ==(lhs: HiddenGroupMembersEntry, rhs: HiddenGroupMembersEntry) -> Bool {
        switch lhs {
        case let .peerItem(lhsIndex, lhsTheme, lhsStrings, lhsDateTimeFormat, lhsNameOrder, lhsPeer, lhsRevealedPeerId):
            if case let .peerItem(rhsIndex, rhsTheme, rhsStrings, rhsDateTimeFormat, rhsNameOrder, rhsPeer, rhsRevealedPeerId) = rhs {
                if lhsIndex != rhsIndex {
                    return false
                }
                if lhsTheme !== rhsTheme {
                    return false
                }
                if lhsStrings !== rhsStrings {
                    return false
                }
                if lhsDateTimeFormat != rhsDateTimeFormat {
                    return false
                }
                if lhsNameOrder != rhsNameOrder {
                    return false
                }
                if lhsPeer != rhsPeer {
                    return false
                }
                if lhsRevealedPeerId != rhsRevealedPeerId {
                    return false
                }
                return true
            } else {
                return false
            }
        case let .info(lhsTheme, lhsText):
            if case let .info(rhsTheme, rhsText) = rhs, lhsTheme === rhsTheme, lhsText == rhsText {
                return true
            } else {
                return false
            }
        }
    }
    
    static func <(lhs: HiddenGroupMembersEntry, rhs: HiddenGroupMembersEntry) -> Bool {
        switch lhs {
        case let .peerItem(lhsIndex, _, _, _, _, _, _):
            switch rhs {
            case let .peerItem(rhsIndex, _, _, _, _, _, _):
                return lhsIndex < rhsIndex
            case .info:
                return true
            }
        case .info:
            return false
        }
    }
    
    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! HiddenGroupMembersControllerArguments
        switch self {
        case let .peerItem(_, _, strings, dateTimeFormat, nameDisplayOrder, peer, revealedPeerId):
            let revealOptions = ItemListPeerItemRevealOptions(options: [ItemListPeerItemRevealOption(type: .accent, title: HiddenGroupMessagesStrings.unhideSwipeAction(strings), action: {
                arguments.unhidePeer(peer.id)
            })])
            
            return ItemListPeerItem(presentationData: presentationData, systemStyle: .glass, dateTimeFormat: dateTimeFormat, nameDisplayOrder: nameDisplayOrder, context: arguments.context, peer: peer, presence: nil, text: .none, label: .none, editing: ItemListPeerItemEditing(editable: true, editing: false, revealed: peer.id == revealedPeerId), revealOptions: revealOptions, switchValue: nil, enabled: true, selectable: true, sectionId: self.section, action: {
                arguments.openPeer(peer)
            }, setPeerIdWithRevealedOptions: { previousId, id in
                arguments.setPeerIdWithRevealedOptions(previousId, id)
            }, removePeer: { _ in })
        case let .info(_, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        }
    }
}

private struct HiddenGroupMembersControllerState: Equatable {
    var peerIdWithRevealedOptions: EnginePeer.Id?
    
    init() {
        self.peerIdWithRevealedOptions = nil
    }
}

private func hiddenGroupMembersEntries(presentationData: PresentationData, state: HiddenGroupMembersControllerState, peers: [EnginePeer]) -> [HiddenGroupMembersEntry] {
    var entries: [HiddenGroupMembersEntry] = []
    var index: Int32 = 0
    for peer in peers {
        entries.append(.peerItem(index, presentationData.theme, presentationData.strings, presentationData.dateTimeFormat, presentationData.nameDisplayOrder, peer, state.peerIdWithRevealedOptions))
        index += 1
    }
    if !peers.isEmpty {
        entries.append(.info(presentationData.theme, HiddenGroupMessagesStrings.hiddenMembersFooterText(presentationData.strings)))
    }
    return entries
}

/// "Hidden Members" management screen: the list behind the row in the group's profile.
public func hiddenGroupMembersListController(context: AccountContext, groupId: EnginePeer.Id) -> ViewController {
    let statePromise = ValuePromise(HiddenGroupMembersControllerState(), ignoreRepeated: true)
    let stateValue = Atomic(value: HiddenGroupMembersControllerState())
    let updateState: ((HiddenGroupMembersControllerState) -> HiddenGroupMembersControllerState) -> Void = { f in
        statePromise.set(stateValue.modify { f($0) })
    }
    
    var pushControllerImpl: ((ViewController) -> Void)?
    var presentControllerImpl: ((ViewController) -> Void)?
    
    let arguments = HiddenGroupMembersControllerArguments(context: context, unhidePeer: { peerId in
        let _ = setHiddenGroupMessages(account: context.account, groupId: groupId, authorId: peerId, hidden: false).startStandalone()
    }, openPeer: { peer in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let actionSheet = ActionSheetController(presentationData: presentationData)
        let dismissAction: () -> Void = { [weak actionSheet] in
            actionSheet?.dismissAnimated()
        }
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: HiddenGroupMessagesStrings.showMessagesAction(presentationData.strings), color: .accent, action: {
                    dismissAction()
                    let _ = setHiddenGroupMessages(account: context.account, groupId: groupId, authorId: peer.id, hidden: false).startStandalone()
                }),
                ActionSheetButtonItem(title: HiddenGroupMessagesStrings.viewProfileAction(presentationData.strings), color: .accent, action: {
                    dismissAction()
                    if let controller = context.sharedContext.makePeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .generic, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil) {
                        pushControllerImpl?(controller)
                    }
                })
            ]),
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: presentationData.strings.Common_Cancel, color: .accent, font: .bold, action: {
                    dismissAction()
                })
            ])
        ])
        presentControllerImpl?(actionSheet)
    }, setPeerIdWithRevealedOptions: { peerId, fromPeerId in
        updateState { state in
            if (peerId == nil && fromPeerId == state.peerIdWithRevealedOptions) || (peerId != nil && fromPeerId == nil) {
                var updated = state
                updated.peerIdWithRevealedOptions = peerId
                return updated
            } else {
                return state
            }
        }
    })
    
    let hiddenPeers: Signal<[EnginePeer], NoError> = hiddenGroupMessagesSettings(account: context.account)
    |> map { $0.hidden[groupId] ?? Set() }
    |> distinctUntilChanged
    |> mapToSignal { ids -> Signal<[EnginePeer], NoError> in
        var signals: [Signal<EnginePeer?, NoError>] = []
        for id in ids {
            signals.append(context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: id)))
        }
        if signals.isEmpty {
            return .single([])
        }
        return combineLatest(signals)
        |> map { peers in
            // A stable order: the ids come from a Set, and an unordered list reshuffles when one member leaves it.
            return peers.compactMap { $0 }.sorted(by: { lhs, rhs in
                let lhsTitle = lhs.compactDisplayTitle, rhsTitle = rhs.compactDisplayTitle
                if lhsTitle != rhsTitle {
                    return lhsTitle.localizedCaseInsensitiveCompare(rhsTitle) == .orderedAscending
                }
                return lhs.id < rhs.id
            })
        }
    }
    
    let signal = combineLatest(context.sharedContext.presentationData, statePromise.get(), hiddenPeers)
    |> deliverOnMainQueue
    |> map { presentationData, state, peers -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let emptyStateItem: ItemListControllerEmptyStateItem? = peers.isEmpty ? ItemListTextEmptyStateItem(text: HiddenGroupMessagesStrings.hiddenMembersEmptyText(presentationData.strings)) : nil
        
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(HiddenGroupMessagesStrings.hiddenMembersTitle(presentationData.strings)), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back), animateChanges: true)
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: hiddenGroupMembersEntries(presentationData: presentationData, state: state, peers: peers), style: .blocks, emptyStateItem: emptyStateItem, animateChanges: true, scrollEnabled: true)
        
        return (controllerState, (listState, arguments))
    }
    
    let controller = ItemListController(context: context, state: signal)
    pushControllerImpl = { [weak controller] c in
        if let controller = controller {
            (controller.navigationController as? NavigationController)?.pushViewController(c)
        }
    }
    presentControllerImpl = { [weak controller] c in
        controller?.present(c, in: .window(.root))
    }
    return controller
}
