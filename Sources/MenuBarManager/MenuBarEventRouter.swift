import ApplicationServices
import CoreGraphics
import Foundation

struct TargetedMenuBarMovePlan {
    let sourceWindowID: CGWindowID
    let destinationWindowID: CGWindowID
    let targetPID: pid_t
    let destinationPoint: CGPoint
}

@MainActor
final class MenuBarEventRouter {
    private let bridge: WindowServerBridge

    init(bridge: WindowServerBridge) {
        self.bridge = bridge
    }

    func click(target: EventTarget) -> Bool {
        guard AXIsProcessTrusted() else { return false }
        let point = CGPoint(x: target.frame.midX, y: target.frame.midY)
        let cursor = CGEvent(source: nil)?.location
        postTargetedClick(type: .leftMouseDown, location: point, target: target)
        usleep(35_000)
        postTargetedClick(type: .leftMouseUp, location: point, target: target)
        Self.restoreCursor(cursor, tap: .cgSessionEventTap)
        return true
    }

    func move(
        source: EventTarget,
        to section: MenuBarSection,
        separators: SeparatorFrames
    ) async -> Bool {
        guard AXIsProcessTrusted() else { return false }
        guard
            let targetPoint = Self.moveTargetPoint(
                sourceFrame: source.frame,
                section: section,
                separators: separators
            ),
            Self.isValidDrag(from: source.frame.center, to: targetPoint)
        else {
            return false
        }

        let originalCursor = CGEvent(source: nil)?.location ?? source.frame.center
        return await Task.detached(priority: .userInitiated) {
            Self.performCommandDrag(
                from: source.frame.center,
                to: targetPoint,
                restoreTo: originalCursor
            )
        }.value
    }

    func moveUsingWindowIDs(
        source: EventTarget,
        to section: MenuBarSection,
        targets: HostedMenuBarTargets
    ) async -> Bool {
        guard
            AXIsProcessTrusted(),
            let plan = Self.targetedMovePlan(
                source: source,
                section: section,
                targets: targets
            )
        else {
            return false
        }

        return await Task.detached(priority: .userInitiated) {
            Self.performTargetedMove(plan)
        }.value
    }

    func move(
        source: EventTarget,
        relativeTo destination: EventTarget,
        side: MoveSide
    ) async -> Bool {
        guard AXIsProcessTrusted() else { return false }
        let originalFrame = source.frame
        let destinationPoint = CGPoint(
            x: side == .left ? destination.frame.minX - 8 : destination.frame.maxX + 8,
            y: destination.frame.midY
        )
        guard Self.isValidDrag(from: source.frame.center, to: destinationPoint) else {
            return false
        }

        let originalCursor = CGEvent(source: nil)?.location ?? source.frame.center
        let posted = await Task.detached(priority: .userInitiated) {
            Self.performCommandDrag(
                from: source.frame.center,
                to: destinationPoint,
                restoreTo: originalCursor
            )
        }.value
        guard posted else { return false }

        for _ in 0 ..< 20 {
            try? await Task.sleep(for: .milliseconds(50))
            guard
                let currentFrame = bridge.frame(windowID: source.windowID),
                let currentDestinationFrame = bridge.frame(windowID: destination.windowID)
            else {
                continue
            }
            if Self.verifiesMove(
                originalSourceFrame: originalFrame,
                originalDestinationFrame: destination.frame,
                currentSourceFrame: currentFrame,
                currentDestinationFrame: currentDestinationFrame,
                side: side
            ) {
                return true
            }
        }
        return false
    }

    static func targetedMovePlan(
        source: EventTarget,
        section: MenuBarSection,
        targets: HostedMenuBarTargets
    ) -> TargetedMenuBarMovePlan? {
        let destination: WindowRecord
        switch section {
        case .visible:
            destination = targets.control
        case .hidden:
            destination = targets.hidden
        case .alwaysHidden:
            destination = targets.alwaysHidden
        case .system:
            return nil
        }

        return TargetedMenuBarMovePlan(
            sourceWindowID: source.windowID,
            destinationWindowID: destination.id,
            targetPID: source.ownerPID,
            destinationPoint: CGPoint(
                x: destination.frame.minX,
                y: destination.frame.midY
            )
        )
    }

    static func moveTargetPoint(
        sourceFrame: CGRect,
        section: MenuBarSection,
        separators: SeparatorFrames
    ) -> CGPoint? {
        let targetX: CGFloat
        switch section {
        case .visible:
            targetX = visibleInsertionTargetX(
                iconWidth: sourceFrame.width,
                separatorX: separators.hidden.maxX,
                visibleBoundaryX: separators.control.minX
            )
        case .hidden:
            targetX = hiddenInsertionTargetX(
                iconWidth: sourceFrame.width,
                alwaysHiddenBoundaryX: separators.alwaysHidden.maxX,
                separatorX: separators.hidden.minX
            )
        case .alwaysHidden:
            targetX = separators.alwaysHidden.minX - max(30, sourceFrame.width + 20)
        case .system:
            return nil
        }
        return CGPoint(x: targetX, y: sourceFrame.midY)
    }

    nonisolated static func commandDragStepCount(distance: CGFloat) -> Int {
        let proposedSteps = Int(ceil(max(0, distance) / 22))
        return min(max(proposedSteps, 10), 14)
    }

    static func verifiesMove(
        originalSourceFrame: CGRect,
        originalDestinationFrame: CGRect,
        currentSourceFrame: CGRect,
        currentDestinationFrame: CGRect,
        side: MoveSide
    ) -> Bool {
        let wasOnDesiredSide: Bool
        let isOnDesiredSide: Bool
        switch side {
        case .left:
            wasOnDesiredSide = originalSourceFrame.midX < originalDestinationFrame.midX
            isOnDesiredSide = currentSourceFrame.midX < currentDestinationFrame.midX
        case .right:
            wasOnDesiredSide = originalSourceFrame.midX > originalDestinationFrame.midX
            isOnDesiredSide = currentSourceFrame.midX > currentDestinationFrame.midX
        }
        return !wasOnDesiredSide && isOnDesiredSide
    }

    private static func visibleInsertionTargetX(
        iconWidth: CGFloat,
        separatorX: CGFloat,
        visibleBoundaryX: CGFloat
    ) -> CGFloat {
        let nearSeparatorOffset = max(CGFloat(8), min(CGFloat(24), iconWidth * 0.35))
        let visibleLaneWidth = visibleBoundaryX - separatorX
        guard visibleLaneWidth > 1 else {
            return separatorX + 1
        }

        let minX = separatorX
            + min(nearSeparatorOffset, max(CGFloat(1), visibleLaneWidth * 0.35))
        let mainSafety = max(nearSeparatorOffset, (iconWidth * 0.5) + 8)
        let maxX = max(visibleBoundaryX - mainSafety, minX)
        let laneMidX = separatorX + (visibleLaneWidth * 0.5)
        return min(max(laneMidX, minX), maxX)
    }

    private static func hiddenInsertionTargetX(
        iconWidth: CGFloat,
        alwaysHiddenBoundaryX: CGFloat,
        separatorX: CGFloat
    ) -> CGFloat {
        let laneWidth = separatorX - alwaysHiddenBoundaryX
        guard laneWidth > 1 else {
            return separatorX - 1
        }

        let laneMargin = min(CGFloat(6), max(CGFloat(1), laneWidth * 0.25))
        let minX = alwaysHiddenBoundaryX + laneMargin
        let separatorSafety = max(CGFloat(20), (iconWidth * 0.5) + 12)
        let boundedSafety = min(
            separatorSafety,
            max(laneMargin, laneWidth * 0.45)
        )
        let maxX = separatorX - boundedSafety
        guard minX <= maxX else {
            return alwaysHiddenBoundaryX + (laneWidth * 0.5)
        }

        let rightBiasInset = max(CGFloat(6), min(CGFloat(20), iconWidth * 0.45))
        return min(max(maxX - rightBiasInset, minX), maxX)
    }

    private nonisolated static func isValidDrag(from: CGPoint, to: CGPoint) -> Bool {
        guard
            from.x.isFinite,
            from.y.isFinite,
            to.x.isFinite,
            to.y.isFinite,
            let sourceDisplay = CoordinateSpace.displayBounds(containing: from),
            let targetDisplay = CoordinateSpace.displayBounds(containing: to)
        else {
            return false
        }
        return sourceDisplay.intersects(targetDisplay)
    }

    /// Reorders a status item without tracing a pointer path across the menu
    /// bar. The targeted WindowServer event fields are adapted from SaneBar's
    /// MIT-licensed cross-notch movement research.
    private nonisolated static func performTargetedMove(
        _ plan: TargetedMenuBarMovePlan
    ) -> Bool {
        guard
            let source = CGEventSource(stateID: .hidSystemState),
            let privateWindowIDField = CGEventField(rawValue: 0x33)
        else {
            return false
        }

        if let combinedSource = CGEventSource(stateID: .combinedSessionState) {
            let permitAll: CGEventFilterMask = [
                .permitLocalMouseEvents,
                .permitLocalKeyboardEvents,
                .permitSystemDefinedEvents,
            ]
            combinedSource.setLocalEventsFilterDuringSuppressionState(
                permitAll,
                state: .eventSuppressionStateRemoteMouseDrag
            )
            combinedSource.setLocalEventsFilterDuringSuppressionState(
                permitAll,
                state: .eventSuppressionStateSuppressionInterval
            )
            combinedSource.localEventsSuppressionInterval = 0
        }

        guard
            let mouseDown = targetedMoveEvent(
                type: .leftMouseDown,
                location: CGPoint(x: 20_000, y: 20_000),
                windowID: plan.sourceWindowID,
                targetPID: plan.targetPID,
                flags: .maskCommand,
                source: source,
                privateWindowIDField: privateWindowIDField
            ),
            let mouseUp = targetedMoveEvent(
                type: .leftMouseUp,
                location: plan.destinationPoint,
                windowID: plan.destinationWindowID,
                targetPID: plan.targetPID,
                flags: [],
                source: source,
                privateWindowIDField: privateWindowIDField
            )
        else {
            return false
        }

        mouseDown.post(tap: .cgSessionEventTap)
        Thread.sleep(forTimeInterval: 0.08)
        mouseUp.post(tap: .cgSessionEventTap)
        Thread.sleep(forTimeInterval: 0.25)
        return true
    }

    private nonisolated static func targetedMoveEvent(
        type: CGEventType,
        location: CGPoint,
        windowID: CGWindowID,
        targetPID: pid_t,
        flags: CGEventFlags,
        source: CGEventSource,
        privateWindowIDField: CGEventField
    ) -> CGEvent? {
        guard let event = CGEvent(
            mouseEventSource: source,
            mouseType: type,
            mouseCursorPosition: location,
            mouseButton: .left
        ) else {
            return nil
        }

        let integerWindowID = Int64(windowID)
        let eventUserData = Int64(
            truncatingIfNeeded: Int(bitPattern: ObjectIdentifier(event))
        )
        event.flags = flags
        event.setIntegerValueField(
            .eventTargetUnixProcessID,
            value: Int64(targetPID)
        )
        event.setIntegerValueField(
            .eventSourceUserData,
            value: eventUserData
        )
        event.setIntegerValueField(
            .mouseEventWindowUnderMousePointer,
            value: integerWindowID
        )
        event.setIntegerValueField(
            .mouseEventWindowUnderMousePointerThatCanHandleThisEvent,
            value: integerWindowID
        )
        event.setIntegerValueField(
            privateWindowIDField,
            value: integerWindowID
        )
        return event
    }

    // The human-like HID drag sequence and timing are adapted from SaneBar
    // (MIT License, Copyright 2025-2026 SaneApps).
    private nonisolated static func performCommandDrag(
        from: CGPoint,
        to: CGPoint,
        restoreTo originalCursor: CGPoint
    ) -> Bool {
        let tap: CGEventTapLocation = .cghidEventTap

        guard let moveToStart = CGEvent(
            mouseEventSource: nil,
            mouseType: .mouseMoved,
            mouseCursorPosition: from,
            mouseButton: .left
        ) else {
            return false
        }
        moveToStart.post(tap: tap)
        Thread.sleep(forTimeInterval: 0.06)

        CGDisplayHideCursor(CGMainDisplayID())
        defer {
            CGDisplayShowCursor(CGMainDisplayID())
            restoreCursor(originalCursor, tap: tap)
        }

        guard let mouseDown = CGEvent(
            mouseEventSource: nil,
            mouseType: .leftMouseDown,
            mouseCursorPosition: from,
            mouseButton: .left
        ) else {
            return false
        }
        mouseDown.flags = .maskCommand
        mouseDown.post(tap: tap)
        Thread.sleep(forTimeInterval: 0.08)

        let distance = hypot(to.x - from.x, to.y - from.y)
        let steps = commandDragStepCount(distance: distance)
        for step in 1 ... steps {
            let progress = CGFloat(step) / CGFloat(steps)
            let point = CGPoint(
                x: from.x + ((to.x - from.x) * progress),
                y: from.y + ((to.y - from.y) * progress)
            )
            guard let dragged = CGEvent(
                mouseEventSource: nil,
                mouseType: .leftMouseDragged,
                mouseCursorPosition: point,
                mouseButton: .left
            ) else {
                forceMouseUp(at: point, tap: tap)
                return false
            }
            dragged.flags = .maskCommand
            dragged.post(tap: tap)
            Thread.sleep(forTimeInterval: 0.015)
        }

        guard let mouseUp = CGEvent(
            mouseEventSource: nil,
            mouseType: .leftMouseUp,
            mouseCursorPosition: to,
            mouseButton: .left
        ) else {
            forceMouseUp(at: to, tap: tap)
            return false
        }
        mouseUp.flags = .maskCommand
        mouseUp.post(tap: tap)
        Thread.sleep(forTimeInterval: 0.14)
        return true
    }

    private nonisolated static func forceMouseUp(
        at point: CGPoint,
        tap: CGEventTapLocation
    ) {
        guard let event = CGEvent(
            mouseEventSource: nil,
            mouseType: .leftMouseUp,
            mouseCursorPosition: point,
            mouseButton: .left
        ) else {
            return
        }
        event.post(tap: tap)
    }

    private func postTargetedClick(
        type: CGEventType,
        location: CGPoint,
        target: EventTarget
    ) {
        guard
            let source = CGEventSource(stateID: .hidSystemState),
            let event = CGEvent(
                mouseEventSource: source,
                mouseType: type,
                mouseCursorPosition: location,
                mouseButton: .left
            )
        else {
            return
        }

        event.setIntegerValueField(
            .eventTargetUnixProcessID,
            value: Int64(target.ownerPID)
        )
        let windowID = Int64(target.windowID)
        event.setIntegerValueField(.mouseEventWindowUnderMousePointer, value: windowID)
        event.setIntegerValueField(
            .mouseEventWindowUnderMousePointerThatCanHandleThisEvent,
            value: windowID
        )
        event.setIntegerValueField(.mouseEventClickState, value: 1)
        event.post(tap: .cgSessionEventTap)
    }

    private nonisolated static func restoreCursor(
        _ point: CGPoint?,
        tap: CGEventTapLocation
    ) {
        guard
            let point,
            CoordinateSpace.displayBounds(containing: point) != nil,
            let event = CGEvent(
                mouseEventSource: nil,
                mouseType: .mouseMoved,
                mouseCursorPosition: point,
                mouseButton: .left
            )
        else {
            return
        }
        event.post(tap: tap)
    }

}

private extension CGRect {
    var center: CGPoint {
        CGPoint(x: midX, y: midY)
    }
}
