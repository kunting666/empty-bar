import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

struct AccessibilityMenuBarItemDescriptor {
    let identifier: String
    let label: String?
    let frame: CGRect
    let ownerPID: pid_t

    init(
        identifier: String,
        label: String?,
        frame: CGRect,
        ownerPID: pid_t = 0
    ) {
        self.identifier = identifier
        self.label = label
        self.frame = frame
        self.ownerPID = ownerPID
    }
}

/// Resolves the live, interactive frame of a third-party menu bar item.
///
/// WindowServer may report a stale replica when multiple displays are attached.
/// Reading the owning application's AXExtrasMenuBar instead gives us the item
/// that can actually receive a Command-drag.
///
/// The bounded Accessibility lookup is adapted from SaneBar's
/// AccessibilityMenuExtraService (MIT License, Copyright 2025-2026 SaneApps).
enum AccessibilityMenuBarResolver {
    private static let controlCenterBundleIdentifier = "com.apple.controlcenter"
    private static let inspectableAppleMenuExtraProcesses: Set<String> = [
        "com.apple.Siri",
        "com.apple.Spotlight",
        "com.apple.TextInputMenuAgent",
        "com.apple.controlcenter",
        "com.apple.systemuiserver",
    ]
    private static let maximumChildren = 128
    private static let maximumTraversalDepth = 12
    private static let maximumTraversalNodes = 512

    static func stableFrame(
        bundleIdentifier: String,
        preferredCenterX: CGFloat?,
        attempts: Int = 20,
        interval: TimeInterval = 0.05
    ) -> CGRect? {
        var previousFrame: CGRect?

        for _ in 0 ..< attempts {
            guard let frame = frame(
                bundleIdentifier: bundleIdentifier,
                preferredCenterX: preferredCenterX
            ) else {
                return nil
            }

            if let previousFrame,
               abs(previousFrame.minX - frame.minX) < 2,
               abs(previousFrame.minY - frame.minY) < 2 {
                return frame
            }

            previousFrame = frame
            Thread.sleep(forTimeInterval: interval)
        }

        return previousFrame
    }

    static func frame(
        bundleIdentifier: String,
        preferredCenterX: CGFloat?
    ) -> CGRect? {
        guard
            let application = NSRunningApplication
                .runningApplications(withBundleIdentifier: bundleIdentifier)
                .first
        else {
            return nil
        }

        let applicationElement = AXUIElementCreateApplication(application.processIdentifier)
        guard let root = menuExtrasRoot(of: applicationElement) else {
            return nil
        }

        let candidates = menuBarItems(from: root)
        let frames = candidates.compactMap(frame(of:))
        guard !frames.isEmpty else { return nil }

        let selected: CGRect
        if frames.count == 1 || preferredCenterX == nil {
            selected = frames[0]
        } else {
            selected = frames.min { lhs, rhs in
                let leftDistance = abs(lhs.midX - preferredCenterX!)
                let rightDistance = abs(rhs.midX - preferredCenterX!)
                return leftDistance == rightDistance
                    ? lhs.minX < rhs.minX
                    : leftDistance < rightDistance
            } ?? frames[0]
        }

        return CoordinateSpace.normalizedAccessibilityFrame(selected)
    }

    static func itemDescriptors(
        bundleIdentifier: String
    ) -> [AccessibilityMenuBarItemDescriptor] {
        guard
            let application = NSRunningApplication
                .runningApplications(withBundleIdentifier: bundleIdentifier)
                .first
        else {
            return []
        }

        let applicationElement = AXUIElementCreateApplication(application.processIdentifier)
        guard let root = menuExtrasRoot(of: applicationElement) else {
            return []
        }

        return menuBarItems(from: root).compactMap { element in
            guard
                let identifier = stringAttribute(
                    kAXIdentifierAttribute as String,
                    of: element
                ),
                !identifier.isEmpty,
                let frame = frame(of: element),
                frame.width > 1,
                frame.height > 1
            else {
                return nil
            }

            return AccessibilityMenuBarItemDescriptor(
                identifier: identifier,
                label: stringAttribute(
                    kAXDescriptionAttribute as String,
                    of: element
                ),
                frame: CoordinateSpace.normalizedAccessibilityFrame(frame),
                ownerPID: application.processIdentifier
            )
        }
    }

    /// Enumerates live menu bar items and associates each frame with the app
    /// that owns the Accessibility element. On macOS 26, WindowServer reports
    /// many third-party status windows as ControlCenter-owned `Item-0` windows,
    /// so the AX owner is the reliable source of the application identity.
    static func runningItemDescriptors(
        excludingBundleIdentifier excludedBundleIdentifier: String
    ) -> [AccessibilityMenuBarItemDescriptor] {
        let applications = NSWorkspace.shared.runningApplications.filter { application in
            guard
                let bundleIdentifier = application.bundleIdentifier,
                bundleIdentifier != excludedBundleIdentifier
            else {
                return false
            }
            if inspectableAppleMenuExtraProcesses.contains(bundleIdentifier) {
                return true
            }
            if bundleIdentifier.hasPrefix("com.apple.") {
                return bundleIdentifier.localizedCaseInsensitiveContains("inputmethod")
            }
            return application.activationPolicy != .prohibited
                || bundleIdentifier.localizedCaseInsensitiveContains("inputmethod")
        }

        var descriptors: [AccessibilityMenuBarItemDescriptor] = []
        var seen = Set<String>()

        for application in applications {
            guard let bundleIdentifier = application.bundleIdentifier else { continue }
            let applicationElement = AXUIElementCreateApplication(application.processIdentifier)
            guard let root = menuExtrasRoot(of: applicationElement) else { continue }

            for element in menuBarItems(from: root) {
                guard
                    let rawFrame = frame(of: element),
                    rawFrame.width > 1,
                    rawFrame.height > 1
                else {
                    continue
                }
                let normalizedFrame = CoordinateSpace.normalizedAccessibilityFrame(rawFrame)

                let accessibilityIdentifier = stringAttribute(
                    kAXIdentifierAttribute as String,
                    of: element
                )
                let stableIdentifier: String
                if bundleIdentifier == controlCenterBundleIdentifier {
                    guard
                        let accessibilityIdentifier,
                        accessibilityIdentifier.hasPrefix("com.apple.menuextra.")
                    else {
                        // Identifier-less ControlCenter elements are proxy
                        // containers for third-party status items.
                        continue
                    }
                    stableIdentifier = accessibilityIdentifier
                } else {
                    stableIdentifier = bundleIdentifier
                }

                let identity = [
                    stableIdentifier,
                    String(Int((normalizedFrame.midX * 2).rounded())),
                    String(Int((normalizedFrame.midY * 2).rounded())),
                ].joined(separator: ":")
                guard seen.insert(identity).inserted else { continue }

                let label = stableIdentifier.hasPrefix("com.apple.")
                    ? stringAttribute(kAXDescriptionAttribute as String, of: element)
                        ?? application.localizedName
                    : nil
                descriptors.append(
                    AccessibilityMenuBarItemDescriptor(
                        identifier: stableIdentifier,
                        label: label,
                        frame: normalizedFrame,
                        ownerPID: application.processIdentifier
                    )
                )
            }
        }

        return descriptors
    }

    static func frame(
        menuExtraIdentifier: String,
        preferredCenterX: CGFloat?
    ) -> CGRect? {
        let matches = itemDescriptors(
            bundleIdentifier: controlCenterBundleIdentifier
        ).filter { $0.identifier == menuExtraIdentifier }
        guard !matches.isEmpty else { return nil }
        guard matches.count > 1, let preferredCenterX else {
            return matches[0].frame
        }
        return matches.min {
            abs($0.frame.midX - preferredCenterX)
                < abs($1.frame.midX - preferredCenterX)
        }?.frame
    }

    private static func menuBarItems(from root: AXUIElement) -> [AXUIElement] {
        let directChildren = children(of: root, maximumCount: maximumChildren)
        return directChildren.isComplete
            ? directChildren.elements
            : collectMenuBarItems(from: root)
    }

    static func isPlausibleMenuBarFrame(
        _ frame: CGRect,
        displayBounds: [CGRect] = CoordinateSpace.activeDisplayBounds()
    ) -> Bool {
        displayBounds.contains { display in
            frame.midY >= display.minY - 1
                && frame.midY <= display.minY + 64
                && frame.width < 200
        }
    }

    private static func menuExtrasRoot(of application: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(
            application,
            "AXExtrasMenuBar" as CFString,
            &value
        )
        guard result == .success, let value else { return nil }
        return safeElement(value)
    }

    private static func collectMenuBarItems(from root: AXUIElement) -> [AXUIElement] {
        var collected: [AXUIElement] = []
        var visited = Set<CFHashCode>()
        var stack: [(element: AXUIElement, depth: Int)] = [(root, 0)]
        var visitedCount = 0

        while let next = stack.popLast() {
            guard
                next.depth <= maximumTraversalDepth,
                visitedCount < maximumTraversalNodes,
                collected.count < maximumChildren
            else {
                continue
            }

            let identity = CFHash(next.element)
            guard visited.insert(identity).inserted else { continue }
            visitedCount += 1

            if role(of: next.element) == kAXMenuBarItemRole as String {
                collected.append(next.element)
                continue
            }

            let remaining = max(
                0,
                maximumTraversalNodes - visitedCount - stack.count
            )
            let descendants = children(
                of: next.element,
                maximumCount: remaining
            ).elements
            for child in descendants.reversed() {
                stack.append((child, next.depth + 1))
            }
        }

        return collected
    }

    private static func children(
        of element: AXUIElement,
        maximumCount: Int
    ) -> (elements: [AXUIElement], isComplete: Bool) {
        guard maximumCount > 0 else { return ([], false) }

        var childCount: CFIndex = 0
        let countResult = AXUIElementGetAttributeValueCount(
            element,
            kAXChildrenAttribute as CFString,
            &childCount
        )
        let requestedCount = CFIndex(maximumCount)
        let fetchCount = countResult == .success
            ? min(childCount, requestedCount)
            : requestedCount
        guard fetchCount > 0 else {
            return ([], countResult == .success)
        }

        var values: CFArray?
        let result = AXUIElementCopyAttributeValues(
            element,
            kAXChildrenAttribute as CFString,
            0,
            fetchCount,
            &values
        )
        guard result == .success, let elements = values as? [AXUIElement] else {
            return ([], false)
        }
        let isComplete = countResult == .success
            && childCount <= requestedCount
            && elements.count == Int(fetchCount)
        return (elements, isComplete)
    }

    private static func role(of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            element,
            kAXRoleAttribute as CFString,
            &value
        ) == .success else {
            return nil
        }
        return value as? String
    }

    private static func stringAttribute(
        _ attribute: String,
        of element: AXUIElement
    ) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            element,
            attribute as CFString,
            &value
        ) == .success else {
            return nil
        }
        return value as? String
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        var positionValue: CFTypeRef?
        guard
            AXUIElementCopyAttributeValue(
                element,
                kAXPositionAttribute as CFString,
                &positionValue
            ) == .success,
            let positionValue,
            let position = safeValue(positionValue)
        else {
            return nil
        }

        var origin = CGPoint.zero
        guard AXValueGetValue(position, .cgPoint, &origin) else {
            return nil
        }

        var size = CGSize(width: 22, height: 22)
        var sizeValue: CFTypeRef?
        if AXUIElementCopyAttributeValue(
            element,
            kAXSizeAttribute as CFString,
            &sizeValue
        ) == .success,
           let sizeValue,
           let accessibilitySize = safeValue(sizeValue) {
            var resolvedSize = CGSize.zero
            if AXValueGetValue(accessibilitySize, .cgSize, &resolvedSize) {
                size = CGSize(
                    width: max(1, resolvedSize.width),
                    height: max(1, resolvedSize.height)
                )
            }
        }

        return CGRect(origin: origin, size: size)
    }

    private static func safeElement(_ value: CFTypeRef) -> AXUIElement? {
        guard CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return unsafeDowncast(value as AnyObject, to: AXUIElement.self)
    }

    private static func safeValue(_ value: CFTypeRef) -> AXValue? {
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        return unsafeDowncast(value as AnyObject, to: AXValue.self)
    }
}
