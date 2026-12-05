import Foundation
import TelegramPresentationData

/// Hardcoded feature strings (ru/en by the active language).
///
/// Temporary for the demo: production would add keys to the generated `PresentationStrings`
/// pipeline instead of branching here.
public enum HiddenGroupMessagesStrings {
    private static func isRussian(_ strings: PresentationStrings) -> Bool {
        return strings.baseLanguageCode.hasPrefix("ru")
    }
    
    public static func hideMessagesAction(_ strings: PresentationStrings) -> String {
        return isRussian(strings) ? "Скрывать сообщения" : "Hide Messages"
    }
    
    public static func showMessagesAction(_ strings: PresentationStrings) -> String {
        return isRussian(strings) ? "Показывать сообщения" : "Show Messages"
    }
    
    /// Pill label: "Hidden message" / "3 hidden messages".
    public static func stripTitle(hiddenCount: Int, _ strings: PresentationStrings) -> String {
        if isRussian(strings) {
            if hiddenCount == 1 {
                return "Скрыто сообщение"
            }
            let mod10 = hiddenCount % 10
            let mod100 = hiddenCount % 100
            if mod10 == 1 && mod100 != 11 {
                return "Скрыто \(hiddenCount) сообщение"
            } else if (2 ... 4).contains(mod10) && !(12 ... 14).contains(mod100) {
                return "Скрыто \(hiddenCount) сообщения"
            } else {
                return "Скрыто \(hiddenCount) сообщений"
            }
        } else {
            if hiddenCount == 1 {
                return "Hidden message"
            } else {
                return "\(hiddenCount) hidden messages"
            }
        }
    }
    
    public static func revealAction(_ strings: PresentationStrings) -> String {
        return isRussian(strings) ? "Показать" : "Show"
    }
    
    public static func unhideSwipeAction(_ strings: PresentationStrings) -> String {
        return isRussian(strings) ? "Показать" : "Show"
    }
    
    public static func hiddenMembersTitle(_ strings: PresentationStrings) -> String {
        return isRussian(strings) ? "Скрытые участники" : "Hidden Members"
    }
    
    public static func hiddenMembersEmptyText(_ strings: PresentationStrings) -> String {
        return isRussian(strings) ? "Здесь появятся участники, чьи сообщения вы скрыли." : "Group members whose messages you hide will appear here."
    }
    
    public static func hiddenMembersFooterText(_ strings: PresentationStrings) -> String {
        return isRussian(strings) ? "Сообщения этих участников скрыты в этой группе. Это видите только вы." : "Messages from these members are hidden in this group. Only you see this."
    }
    
    public static func viewProfileAction(_ strings: PresentationStrings) -> String {
        return isRussian(strings) ? "Открыть профиль" : "View Profile"
    }
    
    public static func hiddenToastText(name: String, _ strings: PresentationStrings) -> String {
        return isRussian(strings) ? "Сообщения от \(name) скрыты" : "Messages from \(name) hidden"
    }
    
    public static func shownToastText(name: String, _ strings: PresentationStrings) -> String {
        return isRussian(strings) ? "Сообщения от \(name) снова видны" : "Messages from \(name) shown"
    }
    
    public static func undoAction(_ strings: PresentationStrings) -> String {
        return isRussian(strings) ? "Отменить" : "Undo"
    }
}
