import AppKit

@MainActor
final class StatusBarController: NSObject {
    private let layout: MenuBarLayoutController
    private let model: AppModel
    private let showPanel: () -> Void
    private let showSettings: () -> Void

    init(
        layout: MenuBarLayoutController,
        model: AppModel,
        showPanel: @escaping () -> Void,
        showSettings: @escaping () -> Void
    ) {
        self.layout = layout
        self.model = model
        self.showPanel = showPanel
        self.showSettings = showSettings
        super.init()

        layout.controlItem.button?.target = self
        layout.controlItem.button?.action = #selector(controlItemActivated(_:))
    }

    @objc private func controlItemActivated(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            model.toggleHiddenItems()
            return
        }

        if event.type == .rightMouseUp {
            showContextMenu(relativeTo: sender)
        } else if event.modifierFlags.contains(.option) || event.clickCount >= 2 {
            showPanel()
        } else {
            model.toggleHiddenItems()
        }
    }

    private func showContextMenu(relativeTo button: NSStatusBarButton) {
        let menu = NSMenu()
        menu.addItem(withTitle: "图标面板…", action: #selector(openPanel), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "收起隐藏图标", action: #selector(collapse), keyEquivalent: "")
        menu.addItem(withTitle: "展开隐藏图标", action: #selector(expand), keyEquivalent: "")
        menu.addItem(withTitle: "显示全部图标", action: #selector(showAll), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "设置…", action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(withTitle: "退出", action: #selector(quit), keyEquivalent: "q")
        for item in menu.items where item.action != nil {
            item.target = self
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY - 4), in: button)
    }

    @objc private func openPanel() { showPanel() }
    @objc private func openSettings() { showSettings() }
    @objc private func collapse() { model.setRevealMode(.collapsed) }
    @objc private func expand() { model.setRevealMode(.expanded) }
    @objc private func showAll() { model.setRevealMode(.all) }
    @objc private func quit() { NSApp.terminate(nil) }
}
