import Foundation
import UIKit
import TelegramCore
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramPresentationData
import AccountContext
import ChatControllerInteraction
import ChatMessageItem
import ChatMessageItemCommon
import ChatMessageItemImpl

private let titleFont = UIFont.systemFont(ofSize: 13.0, weight: .regular)
private let actionFont = UIFont.systemFont(ofSize: 13.0, weight: .semibold)

/// Compact Telegram-style pill shown in place of one or more consecutive messages from a member
/// hidden in a group chat. Tap reveals the collapsed run (stored in the revealed set).
public class HiddenGroupMessagePlaceholderItem: ListViewItem, ChatHistoryItemWithHeaders {
    public let authorId: EnginePeer.Id
    public let messageIds: [EngineMessage.Id]
    public let maxMessageIndex: EngineMessage.Index
    public let hiddenCount: Int
    public let isInSelectionMode: Bool
    public let presentationData: ChatPresentationData
    public let header: ChatMessageDateHeader
    public let revealMessages: (EnginePeer.Id, [EngineMessage.Id]) -> Void
    
    public var headers: [ListViewItemHeader] {
        return [self.header]
    }
    
    public var neighborDescriptor: AnyEquatable {
        // Publishes the date header id (so the day's header run is not split) and nothing else:
        // neighbors decode anything that is not `.message` to nil, which means "do not merge".
        return AnyEquatable(ChatHistoryItemNeighbor.replyCount(dateHeaderId: self.header.id))
    }
    
    public init(authorId: EnginePeer.Id, messageIds: [EngineMessage.Id], maxMessageIndex: EngineMessage.Index, timestamp: Int32, isInSelectionMode: Bool, presentationData: ChatPresentationData, controllerInteraction: ChatControllerInteraction, context: AccountContext) {
        self.authorId = authorId
        self.messageIds = messageIds
        self.maxMessageIndex = maxMessageIndex
        self.hiddenCount = messageIds.count
        self.isInSelectionMode = isInSelectionMode
        self.presentationData = presentationData
        self.revealMessages = { [weak controllerInteraction] authorId, ids in
            controllerInteraction?.revealHiddenGroupMessages(authorId, ids)
        }
        self.header = ChatMessageDateHeader(timestamp: timestamp, separableThreadId: nil, scheduled: false, displayHeader: nil, presentationData: presentationData, controllerInteraction: controllerInteraction, context: context, action: { [weak controllerInteraction] timestamp, alreadyThere in
            var calendar = NSCalendar.current
            calendar.timeZone = TimeZone(abbreviation: "UTC")!
            let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
            let components = calendar.dateComponents([.year, .month, .day], from: date)
            if let date = calendar.date(from: components) {
                controllerInteraction?.navigateToFirstDateMessage(Int32(date.timeIntervalSince1970), alreadyThere)
            }
        })
    }
    
    public func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        async {
            let node = HiddenGroupMessagePlaceholderItemNode()
            
            let dateAtBottom = !chatItemsHaveCommonDateHeader(self.header.id, ChatHistoryItemNeighbors(neighbors).next)
            let (layout, apply) = node.asyncLayout()(self, params, dateAtBottom)
            
            node.contentSize = layout.contentSize
            node.insets = layout.insets
            
            Queue.mainQueue().async {
                completion(node, {
                    return (nil, { _ in
                        apply(.None)
                    })
                })
            }
        }
    }
    
    public func updateNode(async: @escaping (@escaping () -> Void) -> Void, node: @escaping () -> ListViewItemNode, params: ListViewItemLayoutParams, neighbors: ListViewItemNeighbors, animation: ListViewItemUpdateAnimation, completion: @escaping (ListViewItemNodeLayout, @escaping (ListViewItemApply) -> Void) -> Void) {
        Queue.mainQueue().async {
            if let nodeValue = node() as? HiddenGroupMessagePlaceholderItemNode {
                let nodeLayout = nodeValue.asyncLayout()
                
                async {
                    let dateAtBottom = !chatItemsHaveCommonDateHeader(self.header.id, ChatHistoryItemNeighbors(neighbors).next)
                    
                    let (layout, apply) = nodeLayout(self, params, dateAtBottom)
                    Queue.mainQueue().async {
                        completion(layout, { _ in
                            apply(animation)
                        })
                    }
                }
            } else {
                assertionFailure()
            }
        }
    }
}

public class HiddenGroupMessagePlaceholderItemNode: ListViewItemNode {
    public var item: HiddenGroupMessagePlaceholderItem?
    public let backgroundNode: NavigationBackgroundNode
    public let labelNode: TextNode
    public let activateArea: AccessibilityAreaNode
    
    private let layoutConstants = ChatMessageItemLayoutConstants.default
    
    public init() {
        self.backgroundNode = NavigationBackgroundNode(color: .clear)
        self.backgroundNode.isUserInteractionEnabled = false
        
        self.labelNode = TextNode()
        self.labelNode.isUserInteractionEnabled = false
        
        self.activateArea = AccessibilityAreaNode()
        self.activateArea.accessibilityTraits = .button
        
        super.init(layerBacked: false, rotated: true)
        
        self.addSubnode(self.backgroundNode)
        self.addSubnode(self.labelNode)
        self.addSubnode(self.activateArea)
        
        self.transform = CATransform3DMakeRotation(CGFloat.pi, 0.0, 0.0, 1.0)
        
        self.scrollPositioningInsets = UIEdgeInsets(top: 3.0, left: 0.0, bottom: 3.0, right: 0.0)
        self.canBeUsedAsScrollToItemAnchor = false
        
        self.activateArea.activate = { [weak self] in
            guard let strongSelf = self, let item = strongSelf.item, !item.isInSelectionMode else {
                return false
            }
            item.revealMessages(item.authorId, item.messageIds)
            return true
        }
    }
    
    override public func didLoad() {
        super.didLoad()
        
        let tapRecognizer = UITapGestureRecognizer(target: self, action: #selector(self.tapGesture(_:)))
        self.view.addGestureRecognizer(tapRecognizer)
    }
    
    @objc private func tapGesture(_ recognizer: UITapGestureRecognizer) {
        if case .ended = recognizer.state, let item = self.item, !item.isInSelectionMode {
            let point = recognizer.location(in: self.view)
            if self.activateArea.frame.contains(point) {
                item.revealMessages(item.authorId, item.messageIds)
            }
        }
    }
    
    override public func animateInsertion(_ currentTimestamp: Double, duration: Double, options: ListViewItemAnimationOptions) {
        super.animateInsertion(currentTimestamp, duration: duration, options: options)
        
        self.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.2)
    }
    
    override public func animateAdded(_ currentTimestamp: Double, duration: Double) {
        self.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.2)
    }
    
    override public func layoutForParams(_ params: ListViewItemLayoutParams, item: ListViewItem, neighbors: ListViewItemNeighbors) {
        if let item = item as? HiddenGroupMessagePlaceholderItem {
            let dateAtBottom = !chatItemsHaveCommonDateHeader(item.header.id, ChatHistoryItemNeighbors(neighbors).next)
            let (layout, apply) = self.asyncLayout()(item, params, dateAtBottom)
            apply(.None)
            self.contentSize = layout.contentSize
            self.insets = layout.insets
        }
    }
    
    public func asyncLayout() -> (_ item: HiddenGroupMessagePlaceholderItem, _ params: ListViewItemLayoutParams, _ dateAtBottom: Bool) -> (ListViewItemNodeLayout, (ListViewItemUpdateAnimation) -> Void) {
        let labelLayout = TextNode.asyncLayout(self.labelNode)
        let layoutConstants = self.layoutConstants
        
        return { [weak self] item, params, dateAtBottom in
            let title = HiddenGroupMessagesStrings.stripTitle(hiddenCount: item.hiddenCount, item.presentationData.strings)
            let action = HiddenGroupMessagesStrings.revealAction(item.presentationData.strings)
            
            let theme = item.presentationData.theme
            let serviceTextColor = bubbleVariableColor(variableColor: theme.theme.chat.serviceMessage.dateTextColor, wallpaper: theme.wallpaper)
            let fillColor = selectDateFillStaticColor(theme: theme.theme, wallpaper: theme.wallpaper)
            let enableBlur = dateFillNeedsBlur(theme: theme.theme, wallpaper: theme.wallpaper)
            
            let attributedString = NSMutableAttributedString(string: "\(title) · \(action)", font: titleFont, textColor: serviceTextColor.withAlphaComponent(0.85))
            if let range = attributedString.string.range(of: action, options: .backwards) {
                let nsRange = NSRange(range, in: attributedString.string)
                attributedString.addAttribute(.font, value: actionFont, range: nsRange)
                attributedString.addAttribute(.foregroundColor, value: serviceTextColor, range: nsRange)
            }
            
            let horizontalPadding: CGFloat = 11.0
            let maxLabelWidth = max(40.0, params.width - params.leftInset - params.rightInset - horizontalPadding * 2.0 - 24.0)
            let (size, apply) = labelLayout(TextNodeLayoutArguments(attributedString: attributedString, backgroundColor: nil, maximumNumberOfLines: 1, truncationType: .end, constrainedSize: CGSize(width: maxLabelWidth, height: CGFloat.greatestFiniteMagnitude), alignment: .natural, cutout: nil, insets: UIEdgeInsets()))
            
            let pillHeight: CGFloat = 24.0
            let rowHeight: CGFloat = 28.0
            let pillWidth = size.size.width + horizontalPadding * 2.0
            
            return (ListViewItemNodeLayout(contentSize: CGSize(width: params.width, height: rowHeight), insets: UIEdgeInsets(top: 3.0 + (dateAtBottom ? layoutConstants.timestampHeaderHeight : 0.0), left: 0.0, bottom: 3.0, right: 0.0)), { animation in
                if let strongSelf = self {
                    strongSelf.item = item
                    
                    let _ = apply()
                    
                    strongSelf.backgroundNode.updateColor(color: fillColor, enableBlur: enableBlur, transition: .immediate)
                    let availableWidth = params.width - params.leftInset - params.rightInset
                    let pillFrame = CGRect(
                        origin: CGPoint(
                            x: params.leftInset + floorToScreenPixels((availableWidth - pillWidth) / 2.0),
                            y: floorToScreenPixels((rowHeight - pillHeight) / 2.0)
                        ),
                        size: CGSize(width: pillWidth, height: pillHeight)
                    )
                    animation.animator.updatePosition(layer: strongSelf.backgroundNode.layer, position: pillFrame.center, completion: nil)
                    strongSelf.backgroundNode.bounds = CGRect(origin: CGPoint(), size: pillFrame.size)
                    strongSelf.backgroundNode.update(size: pillFrame.size, cornerRadius: pillHeight / 2.0, transition: .immediate)
                    
                    let labelFrame = CGRect(
                        origin: CGPoint(
                            x: pillFrame.minX + horizontalPadding,
                            y: floorToScreenPixels((rowHeight - size.size.height) / 2.0)
                        ),
                        size: size.size
                    )
                    animation.animator.updatePosition(layer: strongSelf.labelNode.layer, position: labelFrame.center, completion: nil)
                    strongSelf.labelNode.bounds = CGRect(origin: CGPoint(), size: labelFrame.size)
                    
                    strongSelf.activateArea.frame = pillFrame.insetBy(dx: -8.0, dy: -4.0)
                    strongSelf.activateArea.accessibilityLabel = "\(title), \(action)"
                    strongSelf.activateArea.accessibilityTraits = item.isInSelectionMode ? .staticText : .button
                }
            })
        }
    }
    
    override public func headers() -> [ListViewItemHeader]? {
        if let item = self.item {
            return [item.header]
        } else {
            return nil
        }
    }
    
    override public func animateRemoved(_ currentTimestamp: Double, duration: Double) {
        super.animateRemoved(currentTimestamp, duration: duration)
        
        self.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.2, removeOnCompletion: false)
    }
}
