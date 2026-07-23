import AppKit
import Combine

@MainActor
final class MenuBarLayoutController: ObservableObject {
    let controlItem: NSStatusItem
    let hiddenSeparatorItem: NSStatusItem
    let alwaysHiddenSeparatorItem: NSStatusItem

    @Published private(set) var revealMode: RevealMode = .all

    init() {
        controlItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        hiddenSeparatorItem = NSStatusBar.system.statusItem(withLength: 1)
        alwaysHiddenSeparatorItem = NSStatusBar.system.statusItem(withLength: 1)

        controlItem.autosaveName = "MenuBarManager.Control"
        hiddenSeparatorItem.autosaveName = "MenuBarManager.HiddenSeparator"
        alwaysHiddenSeparatorItem.autosaveName = "MenuBarManager.AlwaysHiddenSeparator"

        configureControlItem()
        configureSeparator(hiddenSeparatorItem, tooltip: "隐藏分区边界")
        configureSeparator(alwaysHiddenSeparatorItem, tooltip: "始终隐藏分区边界")
        apply(.collapsed)
    }

    func apply(_ mode: RevealMode) {
        revealMode = mode
        switch mode {
        case .collapsed:
            alwaysHiddenSeparatorItem.length = 1
            hiddenSeparatorItem.length = collapseLength
        case .expanded:
            hiddenSeparatorItem.length = 1
            alwaysHiddenSeparatorItem.length = collapseLength
        case .all:
            hiddenSeparatorItem.length = 1
            alwaysHiddenSeparatorItem.length = 1
        }
        updateControlImage()
    }

    func toggleHiddenItems() {
        apply(revealMode == .collapsed ? .expanded : .collapsed)
    }

    func separatorFrames() -> SeparatorFrames? {
        guard
            let control = CoordinateSpace.coreGraphicsFrame(of: controlItem.button),
            let hidden = CoordinateSpace.coreGraphicsFrame(of: hiddenSeparatorItem.button),
            let alwaysHidden = CoordinateSpace.coreGraphicsFrame(of: alwaysHiddenSeparatorItem.button)
        else {
            return nil
        }
        return SeparatorFrames(control: control, hidden: hidden, alwaysHidden: alwaysHidden)
    }

    func statusItem(for section: MenuBarSection) -> NSStatusItem? {
        switch section {
        case .visible: controlItem
        case .hidden: hiddenSeparatorItem
        case .alwaysHidden: alwaysHiddenSeparatorItem
        case .system: nil
        }
    }

    func removeItems() {
        NSStatusBar.system.removeStatusItem(alwaysHiddenSeparatorItem)
        NSStatusBar.system.removeStatusItem(hiddenSeparatorItem)
        NSStatusBar.system.removeStatusItem(controlItem)
    }

    private var collapseLength: CGFloat {
        let frames = NSScreen.screens.map(\.frame)
        guard
            let minX = frames.map(\.minX).min(),
            let maxX = frames.map(\.maxX).max()
        else {
            return 10_000
        }
        return max(10_000, (maxX - minX) * 2)
    }

    private func configureControlItem() {
        guard let button = controlItem.button else { return }
        button.toolTip = "Empty Bar"
        button.imagePosition = .imageOnly
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        updateControlImage()
    }

    private func configureSeparator(_ item: NSStatusItem, tooltip: String) {
        item.button?.title = ""
        item.button?.toolTip = tooltip
        item.button?.isEnabled = false
    }

    private func updateControlImage() {
        let symbolName = switch revealMode {
        case .collapsed: "chevron.left.2"
        case .expanded: "chevron.right.2"
        case .all: "ellipsis"
        }
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: revealMode.title)
        image?.isTemplate = true
        controlItem.button?.image = image
        controlItem.button?.title = image == nil ? "◇" : ""
    }
}
