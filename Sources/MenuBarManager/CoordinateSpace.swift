import AppKit
import CoreGraphics

enum CoordinateSpace {
    static func coreGraphicsFrame(of button: NSStatusBarButton?) -> CGRect? {
        guard let button, let window = button.window else { return nil }
        let rectInWindow = button.convert(button.bounds, to: nil)
        let appKitFrame = window.convertToScreen(rectInWindow)
        let mainDisplayHeight = CGDisplayBounds(CGMainDisplayID()).height
        return CGRect(
            x: appKitFrame.minX,
            y: mainDisplayHeight - appKitFrame.maxY,
            width: appKitFrame.width,
            height: appKitFrame.height
        )
    }

    static func displayBounds(containing point: CGPoint) -> CGRect? {
        activeDisplayBounds().first(where: { $0.contains(point) })
    }

    static func activeDisplayBounds() -> [CGRect] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else {
            return []
        }
        var displays = Array(repeating: CGDirectDisplayID(), count: Int(count))
        guard CGGetActiveDisplayList(count, &displays, &count) == .success else {
            return []
        }
        return displays.map(CGDisplayBounds)
    }

    static func normalizedAccessibilityFrame(_ frame: CGRect) -> CGRect {
        let mainHeight = CGDisplayBounds(CGMainDisplayID()).height
        let flipped = CGRect(
            x: frame.minX,
            y: mainHeight - frame.maxY,
            width: frame.width,
            height: frame.height
        )
        let candidates = [frame, flipped]
        let displays = activeDisplayBounds()

        return candidates.min { lhs, rhs in
            accessibilityFrameScore(lhs, displays: displays)
                < accessibilityFrameScore(rhs, displays: displays)
        } ?? frame
    }

    private static func accessibilityFrameScore(
        _ frame: CGRect,
        displays: [CGRect]
    ) -> CGFloat {
        guard let display = displays.first(where: { $0.contains(frame.center) }) else {
            return 1_000_000
        }
        // A status item should be in the narrow band at the top of its display.
        return abs(frame.minY - display.minY)
    }
}

private extension CGRect {
    var center: CGPoint {
        CGPoint(x: midX, y: midY)
    }
}
