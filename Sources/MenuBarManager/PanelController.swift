import AppKit
import SwiftUI

@MainActor
final class PanelController {
    private let window: NSWindow
    private let layout: MenuBarLayoutController
    private let model: AppModel

    init(model: AppModel, layout: MenuBarLayoutController, openSettings: @escaping () -> Void) {
        self.model = model
        self.layout = layout

        window = Self.makeWindow()
        window.contentView = NSHostingView(
            rootView: MenuBarPanelView(model: model, openSettings: openSettings)
        )
    }

    static func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 820, height: 600),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Empty Bar"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 760, height: 520)
        return window
    }

    func toggle() {
        window.isVisible ? close() : show()
    }

    func show() {
        model.refresh()
        positionPanel()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        Self.clearInitialFocus(in: window)
        DispatchQueue.main.async { [weak window] in
            guard let window else { return }
            Self.clearInitialFocus(in: window)
        }
    }

    func close() {
        window.orderOut(nil)
    }

    static func clearInitialFocus(in window: NSWindow) {
        window.makeFirstResponder(nil)
    }

    private func positionPanel() {
        guard
            let button = layout.controlItem.button,
            let buttonWindow = button.window
        else {
            window.center()
            return
        }

        let itemFrame = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = buttonWindow.screen ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        var origin = NSPoint(
            x: itemFrame.midX - window.frame.width / 2,
            y: itemFrame.minY - window.frame.height - 8
        )
        origin.x = min(max(origin.x, visibleFrame.minX + 8), visibleFrame.maxX - window.frame.width - 8)
        origin.y = max(origin.y, visibleFrame.minY + 8)
        window.setFrameOrigin(origin)
    }
}
