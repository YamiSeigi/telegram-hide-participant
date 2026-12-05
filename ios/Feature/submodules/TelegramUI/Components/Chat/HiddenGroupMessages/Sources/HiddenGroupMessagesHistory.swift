import Foundation
import TelegramCore
import ChatHistoryEntry

/// Folds consecutive hidden placeholder entries from the same author on the same local calendar day
/// into a single pill ("3 hidden messages · Show"). Keeping the first entry preserves its `stableId`
/// as newer hidden messages arrive below, while storing all folded message ids and the highest index
/// (so scrolling past the pill still marks every collapsed message as read).
public func collapseHiddenGroupMessagePlaceholders(_ entries: inout [ChatHistoryEntry]) {
    func localDayKey(_ timestamp: Int32) -> (Int32, Int32) {
        var t = time_t(timestamp)
        var tmValue = tm()
        localtime_r(&t, &tmValue)
        return (tmValue.tm_year, tmValue.tm_yday)
    }
    
    func hiddenRunInfo(_ entry: ChatHistoryEntry) -> (authorId: EnginePeer.Id, day: (Int32, Int32), threadId: Int64?, ids: [EngineMessage.Id], maxIndex: EngineMessage.Index)? {
        switch entry {
        case let .MessageEntry(message, _, _, _, _, attributes) where attributes.isHiddenPlaceholder:
            guard let authorId = message.author?.id else {
                return nil
            }
            return (authorId, localDayKey(message.timestamp), message.threadId, [message.id], message.index)
        case let .MessageGroupEntry(_, messages, _) where messages.first?.3.isHiddenPlaceholder == true:
            guard let first = messages.first?.0, let last = messages.last?.0, let authorId = first.author?.id else {
                return nil
            }
            return (authorId, localDayKey(first.timestamp), first.threadId, messages.map { $0.0.id }, last.index)
        default:
            return nil
        }
    }
    
    var collapsed: [ChatHistoryEntry] = []
    collapsed.reserveCapacity(entries.count)
    var runAnchorIndex: Int?
    var runAuthorId: EnginePeer.Id?
    var runDay: (Int32, Int32)?
    var runThreadId: Int64?
    var runIds: [EngineMessage.Id] = []
    var runMaxIndex: EngineMessage.Index?
    
    func flushRun() {
        guard let anchorIndex = runAnchorIndex, let maxIndex = runMaxIndex else {
            return
        }
        switch collapsed[anchorIndex] {
        case .MessageEntry(let message, let data, let read, let loc, let sel, var attrs):
            attrs.hiddenPlaceholderMessageIds = runIds
            attrs.hiddenPlaceholderMaxIndex = maxIndex
            collapsed[anchorIndex] = .MessageEntry(message, data, read, loc, sel, attrs)
        case .MessageGroupEntry(let groupInfo, var messages, let data) where !messages.isEmpty:
            messages[0].3.hiddenPlaceholderMessageIds = runIds
            messages[0].3.hiddenPlaceholderMaxIndex = maxIndex
            collapsed[anchorIndex] = .MessageGroupEntry(groupInfo, messages, data)
        default:
            break
        }
        runAnchorIndex = nil
        runAuthorId = nil
        runDay = nil
        runThreadId = nil
        runIds = []
        runMaxIndex = nil
    }
    
    for entry in entries {
        if let info = hiddenRunInfo(entry) {
            if let currentAuthor = runAuthorId, let currentDay = runDay, currentAuthor == info.authorId, currentDay == info.day, runThreadId == info.threadId {
                runIds.append(contentsOf: info.ids)
                runMaxIndex = info.maxIndex
            } else {
                flushRun()
                runAnchorIndex = collapsed.count
                runAuthorId = info.authorId
                runDay = info.day
                runThreadId = info.threadId
                runIds = info.ids
                runMaxIndex = info.maxIndex
                collapsed.append(entry)
            }
        } else {
            flushRun()
            collapsed.append(entry)
        }
    }
    flushRun()
    entries = collapsed
}
