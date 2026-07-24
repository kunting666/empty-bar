import AppKit
import CoreGraphics
import Foundation

enum MenuBarSection: String, Codable, CaseIterable, Identifiable {
    case visible
    case hidden
    case alwaysHidden
    case system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .visible: "可见"
        case .hidden: "隐藏"
        case .alwaysHidden: "始终隐藏"
        case .system: "系统与未管理"
        }
    }
}

enum RevealMode: String, Codable, CaseIterable {
    case collapsed
    case expanded
    case all

    var title: String {
        switch self {
        case .collapsed: "已收起"
        case .expanded: "已展开"
        case .all: "全部显示"
        }
    }
}

enum MoveSide {
    case left
    case right
}

enum MenuBarVisibility {
    static func isShown(_ section: MenuBarSection) -> Bool {
        section == .visible || section == .system
    }

    static func sortRank(_ section: MenuBarSection) -> Int {
        isShown(section) ? 0 : 1
    }
}

struct WindowRecord: Identifiable, Hashable {
    let id: CGWindowID
    let ownerPID: pid_t
    let ownerName: String?
    let title: String?
    let frame: CGRect
    let isOnScreen: Bool
}

struct SeparatorFrames {
    let control: CGRect
    let hidden: CGRect
    let alwaysHidden: CGRect
}

struct EventTarget {
    let windowID: CGWindowID
    let ownerPID: pid_t
    let frame: CGRect
}

struct ManagedMenuBarItem: Identifiable {
    let id: String
    let stableIdentifier: String
    let displayName: String
    let windowID: CGWindowID
    let ownerPID: pid_t
    let frame: CGRect
    let isOnScreen: Bool
    let section: MenuBarSection
    let fallbackIcon: NSImage?
    var capturedIcon: NSImage?

    var icon: NSImage? {
        capturedIcon ?? fallbackIcon
    }

    var applicationIcon: NSImage? {
        fallbackIcon ?? capturedIcon
    }

    var menuBarIcon: NSImage? {
        isThirdPartyApplication
            ? (fallbackIcon ?? capturedIcon)
            : (capturedIcon ?? fallbackIcon)
    }

    var isThirdPartyApplication: Bool {
        stableIdentifier.contains(".")
            && !stableIdentifier.hasPrefix("com.apple.")
    }

    var isSystemMenuItem: Bool {
        stableIdentifier.hasPrefix("com.apple.")
            || stableIdentifier.hasPrefix("window:")
    }
}

struct InstalledApplication: Identifiable {
    let id: String
    let bundleIdentifier: String?
    let displayName: String
    let url: URL
    let icon: NSImage?

    var isAppleSystemApplication: Bool {
        if bundleIdentifier?.hasPrefix("com.apple.") == true {
            return true
        }
        let path = url.standardizedFileURL.path
        return path.hasPrefix("/System/Applications/")
            || path.hasPrefix("/System/Library/CoreServices/")
    }
}

struct VisibilityReconciliation: Equatable {
    let itemID: String
    let targetSection: MenuBarSection
}

enum SectionClassifier {
    static func classify(itemMidX: CGFloat, separators: SeparatorFrames) -> MenuBarSection {
        if itemMidX > separators.control.minX {
            return .system
        }
        if itemMidX > separators.hidden.maxX {
            return .visible
        }
        if itemMidX > separators.alwaysHidden.maxX {
            return .hidden
        }
        return .alwaysHidden
    }
}
