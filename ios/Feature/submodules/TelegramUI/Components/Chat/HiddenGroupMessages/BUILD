load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "HiddenGroupMessages",
    module_name = "HiddenGroupMessages",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//submodules/AsyncDisplayKit",
        "//submodules/Display",
        "//submodules/SSignalKit/SwiftSignalKit",
        "//submodules/TelegramCore",
        "//submodules/TelegramPresentationData",
        "//submodules/AccountContext",
        "//submodules/TelegramUI/Components/ChatControllerInteraction",
        "//submodules/TelegramUI/Components/Chat/ChatHistoryEntry",
        "//submodules/TelegramUI/Components/Chat/ChatMessageItem",
        "//submodules/TelegramUI/Components/Chat/ChatMessageItemCommon",
        "//submodules/TelegramUI/Components/Chat/ChatMessageItemImpl",
        "//submodules/ItemListUI",
        "//submodules/ItemListPeerItem",
        "//submodules/PresentationDataUtils",
        "//submodules/ContextUI",
        "//submodules/UndoUI",
        "//submodules/AppBundle",
    ],
    visibility = [
        "//visibility:public",
    ],
)
