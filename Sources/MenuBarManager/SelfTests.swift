import AppKit
import CoreGraphics
import Foundation

@MainActor
func runSelfTests() {
    let separators = SeparatorFrames(
        control: CGRect(x: 900, y: 0, width: 22, height: 22),
        hidden: CGRect(x: 600, y: 0, width: 1, height: 22),
        alwaysHidden: CGRect(x: 300, y: 0, width: 1, height: 22)
    )

    precondition(SectionClassifier.classify(itemMidX: 750, separators: separators) == .visible)
    precondition(SectionClassifier.classify(itemMidX: 450, separators: separators) == .hidden)
    precondition(SectionClassifier.classify(itemMidX: 250, separators: separators) == .alwaysHidden)
    precondition(SectionClassifier.classify(itemMidX: 950, separators: separators) == .system)
    precondition(MenuBarVisibility.isShown(.visible))
    precondition(MenuBarVisibility.isShown(.system))
    precondition(!MenuBarVisibility.isShown(.hidden))
    precondition(!MenuBarVisibility.isShown(.alwaysHidden))
    precondition(MenuBarVisibility.sortRank(.visible) < MenuBarVisibility.sortRank(.hidden))
    precondition(MenuBarVisibility.sortRank(.system) < MenuBarVisibility.sortRank(.alwaysHidden))
    let originalSource = CGRect(x: -4_297, y: 0, width: 34, height: 33)
    let movedSourceOnRight = CGRect(x: 773, y: 0, width: 34, height: 33)
    let currentDestination = CGRect(x: 735, y: 0, width: 38, height: 33)
    precondition(MenuBarEventRouter.verifiesMove(
        originalSourceFrame: originalSource,
        originalDestinationFrame: currentDestination,
        currentSourceFrame: movedSourceOnRight,
        currentDestinationFrame: currentDestination,
        side: .right
    ))
    precondition(!MenuBarEventRouter.verifiesMove(
        originalSourceFrame: originalSource,
        originalDestinationFrame: currentDestination,
        currentSourceFrame: originalSource,
        currentDestinationFrame: currentDestination,
        side: .right
    ))
    precondition(!MenuBarEventRouter.verifiesMove(
        originalSourceFrame: CGRect(x: 624, y: 0, width: 34, height: 33),
        originalDestinationFrame: CGRect(x: 658, y: 0, width: 17, height: 33),
        currentSourceFrame: CGRect(x: 2_542, y: -534, width: 34, height: 30),
        currentDestinationFrame: CGRect(x: 2_576, y: -534, width: 17, height: 30),
        side: .right
    ))
    if case .right = AppModel.moveSide(for: .visible) {
        // Expected: restored icons must cross to the control item's right side.
    } else {
        preconditionFailure("Visible items must be dropped to the right of the control item")
    }
    if case .left = AppModel.moveSide(for: .hidden) {
        // Expected: hidden icons are placed to the hidden separator's left side.
    } else {
        preconditionFailure("Hidden items must be dropped to the left of the hidden separator")
    }
    precondition(AppModel.requiresRevealSettle(sourceSection: .hidden))
    precondition(AppModel.requiresRevealSettle(sourceSection: .alwaysHidden))
    precondition(!AppModel.requiresRevealSettle(sourceSection: .visible))
    precondition(!AppModel.requiresRevealSettle(sourceSection: .system))
    let ownBundleIdentifier = "dev.limingrui.menubarmanager"
    let canonicalRecords = [
        WindowRecord(id: 1, ownerPID: 10, ownerName: "控制中心", title: ownBundleIdentifier, frame: CGRect(x: 2_600, y: -534, width: 17, height: 30), isOnScreen: true),
        WindowRecord(id: 2, ownerPID: 10, ownerName: "控制中心", title: ownBundleIdentifier, frame: CGRect(x: 2_651, y: -534, width: 17, height: 30), isOnScreen: true),
        WindowRecord(id: 3, ownerPID: 10, ownerName: "控制中心", title: "MenuBarManager.Control", frame: CGRect(x: 2_668, y: -534, width: 38, height: 30), isOnScreen: true),
        WindowRecord(id: 4, ownerPID: 10, ownerName: "控制中心", title: "com.zzd.Xnip", frame: CGRect(x: 2_617, y: -534, width: 34, height: 30), isOnScreen: true),
        WindowRecord(id: 9, ownerPID: 10, ownerName: "控制中心", title: "com.openai.codex", frame: CGRect(x: 2_706, y: -534, width: 34, height: 30), isOnScreen: true),
        WindowRecord(id: 5, ownerPID: 10, ownerName: "控制中心", title: "MenuBarManager.AlwaysHiddenSeparator", frame: CGRect(x: 701, y: 0, width: 17, height: 33), isOnScreen: true),
        WindowRecord(id: 6, ownerPID: 10, ownerName: "控制中心", title: "MenuBarManager.HiddenSeparator", frame: CGRect(x: 752, y: 0, width: 17, height: 33), isOnScreen: true),
        WindowRecord(id: 7, ownerPID: 10, ownerName: "控制中心", title: "MenuBarManager.Control", frame: CGRect(x: 769, y: 0, width: 38, height: 33), isOnScreen: true),
        WindowRecord(id: 8, ownerPID: 10, ownerName: "控制中心", title: "Item-0", frame: CGRect(x: 718, y: 0, width: 34, height: 33), isOnScreen: true),
    ]
    let selectedCanonicalWindows = WindowServerBridge.canonicalStatusWindows(records: canonicalRecords)
    precondition(selectedCanonicalWindows.allSatisfy { $0.frame.minY == -534 })
    precondition(selectedCanonicalWindows.contains(where: { $0.title == "com.zzd.Xnip" }))
    let canonicalTargets = WindowServerBridge.resolveCanonicalMenuBarTargets(
        records: canonicalRecords,
        bundleIdentifier: ownBundleIdentifier
    )
    precondition(canonicalTargets?.alwaysHidden.id == 1)
    precondition(canonicalTargets?.hidden.id == 2)
    precondition(canonicalTargets?.control.id == 3)
    precondition(canonicalTargets?.eventTarget(for: .visible)?.windowID == 2)
    precondition(canonicalTargets?.eventTarget(for: .hidden)?.windowID == 2)
    let mainDisplayTargets = WindowServerBridge.resolveMenuBarTargets(
        records: canonicalRecords,
        bundleIdentifier: ownBundleIdentifier,
        near: CGRect(x: 720, y: 0, width: 34, height: 33)
    )
    precondition(mainDisplayTargets?.alwaysHidden.id == 5)
    precondition(mainDisplayTargets?.hidden.id == 6)
    precondition(mainDisplayTargets?.control.id == 7)
    let externalDisplayTargets = WindowServerBridge.resolveMenuBarTargets(
        records: canonicalRecords,
        bundleIdentifier: ownBundleIdentifier,
        near: CGRect(x: 2_620, y: -534, width: 34, height: 30)
    )
    precondition(externalDisplayTargets?.alwaysHidden.id == 1)
    precondition(externalDisplayTargets?.hidden.id == 2)
    precondition(externalDisplayTargets?.control.id == 3)
    let hiddenTarget = MenuBarEventRouter.moveTargetPoint(
        sourceFrame: CGRect(x: 780, y: 0, width: 30, height: 22),
        section: .hidden,
        separators: separators
    )
    precondition(hiddenTarget.map {
        SectionClassifier.classify(itemMidX: $0.x, separators: separators) == .hidden
    } == true)
    let visibleTarget = MenuBarEventRouter.moveTargetPoint(
        sourceFrame: CGRect(x: 450, y: 0, width: 30, height: 22),
        section: .visible,
        separators: separators
    )
    precondition(visibleTarget.map {
        SectionClassifier.classify(itemMidX: $0.x, separators: separators) == .visible
    } == true)
    let targetedSource = EventTarget(
        windowID: 8,
        ownerPID: 10,
        frame: CGRect(x: 718, y: 0, width: 34, height: 33)
    )
    let visibleMovePlan = MenuBarEventRouter.targetedMovePlan(
        source: targetedSource,
        section: .visible,
        targets: mainDisplayTargets!
    )
    precondition(visibleMovePlan?.sourceWindowID == 8)
    precondition(visibleMovePlan?.destinationWindowID == 7)
    precondition(visibleMovePlan?.targetPID == 10)
    precondition(visibleMovePlan?.destinationPoint == CGPoint(x: 769, y: 16.5))
    precondition(MenuBarEventRouter.targetedMovePlan(
        source: targetedSource,
        section: .system,
        targets: mainDisplayTargets!
    ) == nil)
    precondition(MenuBarEventRouter.commandDragStepCount(distance: 0) == 10)
    precondition(MenuBarEventRouter.commandDragStepCount(distance: 1_000) == 14)
    let systemWindowRecords = [
        WindowRecord(id: 20, ownerPID: 10, ownerName: "控制中心", title: nil, frame: CGRect(x: 1_160, y: 0, width: 42, height: 33), isOnScreen: true),
        WindowRecord(id: 21, ownerPID: 10, ownerName: "控制中心", title: nil, frame: CGRect(x: 1_202, y: 0, width: 38, height: 33), isOnScreen: true),
        WindowRecord(id: 22, ownerPID: 10, ownerName: "控制中心", title: nil, frame: CGRect(x: 1_321, y: 0, width: 42, height: 33), isOnScreen: true),
        WindowRecord(id: 23, ownerPID: 10, ownerName: "控制中心", title: nil, frame: CGRect(x: 1_363, y: 0, width: 151, height: 33), isOnScreen: true),
        WindowRecord(id: 24, ownerPID: 11, ownerName: "Third Party", title: nil, frame: CGRect(x: 1_000, y: 0, width: 42, height: 33), isOnScreen: true),
    ]
    let systemDescriptors = [
        AccessibilityMenuBarItemDescriptor(identifier: "com.apple.menuextra.battery", label: "电池", frame: CGRect(x: 3_086, y: -530, width: 26, height: 22)),
        AccessibilityMenuBarItemDescriptor(identifier: "com.apple.menuextra.wifi", label: "Wi‑Fi", frame: CGRect(x: 3_128, y: -530, width: 22, height: 22)),
        AccessibilityMenuBarItemDescriptor(identifier: "com.apple.menuextra.controlcenter", label: "控制中心", frame: CGRect(x: 3_247, y: -530, width: 26, height: 22)),
        AccessibilityMenuBarItemDescriptor(identifier: "com.apple.menuextra.clock", label: "时钟", frame: CGRect(x: 3_289, y: -530, width: 134.5, height: 22)),
    ]
    let matchedSystemDescriptors = MenuBarInventoryService.matchMenuBarDescriptors(
        records: systemWindowRecords,
        descriptors: systemDescriptors,
        controlCenterOwnerPIDs: [10]
    )
    precondition(matchedSystemDescriptors[20]?.identifier == "com.apple.menuextra.battery")
    precondition(matchedSystemDescriptors[21]?.identifier == "com.apple.menuextra.wifi")
    precondition(matchedSystemDescriptors[22]?.identifier == "com.apple.menuextra.controlcenter")
    precondition(matchedSystemDescriptors[23]?.identifier == "com.apple.menuextra.clock")
    precondition(matchedSystemDescriptors[24] == nil)
    let proxiedApplicationRecords = [
        WindowRecord(id: 30, ownerPID: 10, ownerName: "控制中心", title: "Item-0", frame: CGRect(x: 1_161, y: 0, width: 34, height: 33), isOnScreen: true),
        WindowRecord(id: 31, ownerPID: 10, ownerName: "控制中心", title: "Item-0", frame: CGRect(x: 1_237, y: 0, width: 46, height: 33), isOnScreen: true),
        WindowRecord(id: 32, ownerPID: 10, ownerName: "控制中心", title: "Item-0", frame: CGRect(x: -4_230, y: 0, width: 47, height: 33), isOnScreen: true),
        WindowRecord(id: 33, ownerPID: 10, ownerName: "控制中心", title: "Item-0", frame: CGRect(x: 900, y: 0, width: 34, height: 33), isOnScreen: true),
    ]
    let applicationDescriptors = [
        AccessibilityMenuBarItemDescriptor(identifier: "com.openai.codex", label: nil, frame: CGRect(x: 1_160, y: 4.5, width: 36, height: 24)),
        AccessibilityMenuBarItemDescriptor(identifier: "com.electron.lark.helper", label: nil, frame: CGRect(x: 1_236, y: 4.5, width: 48, height: 24)),
        AccessibilityMenuBarItemDescriptor(identifier: "com.runningwithcrayons.Alfred", label: nil, frame: CGRect(x: -4_223, y: 4.5, width: 33, height: 24)),
    ]
    let matchedApplicationDescriptors = MenuBarInventoryService.matchMenuBarDescriptors(
        records: proxiedApplicationRecords,
        descriptors: applicationDescriptors,
        controlCenterOwnerPIDs: [10]
    )
    precondition(matchedApplicationDescriptors[30]?.identifier == "com.openai.codex")
    precondition(matchedApplicationDescriptors[31]?.identifier == "com.electron.lark.helper")
    precondition(matchedApplicationDescriptors[32]?.identifier == "com.runningwithcrayons.Alfred")
    precondition(matchedApplicationDescriptors[33] == nil)
    precondition(MenuBarInventoryService.resolvedStableTitle(
        reportedTitle: "",
        runningBundleIdentifier: "com.apple.controlcenter",
        matchedIdentifier: nil,
        isControlCenterProxy: true
    ).isEmpty)
    precondition(MenuBarInventoryService.resolvedStableTitle(
        reportedTitle: "",
        runningBundleIdentifier: "com.example.MenuApp",
        matchedIdentifier: nil,
        isControlCenterProxy: false
    ) == "com.example.MenuApp")
    precondition(AppModel.canChangeVisibility(stableIdentifier: "com.apple.menuextra.wifi"))
    precondition(!AppModel.canChangeVisibility(stableIdentifier: "com.apple.menuextra.controlcenter"))
    precondition(AppModel.isMenuExtraIdentifier("com.apple.menuextra.wifi"))
    let transparentIcon = makeTestIconImage(color: nil)
    precondition(IconCaptureService.preparedImage(
        from: transparentIcon,
        logicalSize: NSSize(width: 16, height: 16)
    ) == nil)
    let whiteTemplateIcon = makeTestIconImage(color: .white)
    let preparedWhiteTemplateIcon = IconCaptureService.preparedImage(
        from: whiteTemplateIcon,
        logicalSize: NSSize(width: 16, height: 16)
    )
    precondition(preparedWhiteTemplateIcon?.isTemplate == true)
    precondition(preparedWhiteTemplateIcon?.size == NSSize(width: 10, height: 10))
    let coloredIcon = makeTestIconImage(color: .systemBlue)
    precondition(IconCaptureService.preparedImage(
        from: coloredIcon,
        logicalSize: NSSize(width: 16, height: 16)
    )?.isTemplate == false)
    let capturedImage = NSImage(size: NSSize(width: 16, height: 16))
    let applicationImage = NSImage(size: NSSize(width: 16, height: 16))
    let thirdPartyItem = makeTestManagedItem(
        stableIdentifier: "com.example.MenuApp",
        fallbackIcon: applicationImage,
        capturedIcon: capturedImage
    )
    precondition(thirdPartyItem.menuBarIcon === applicationImage)
    let systemItem = makeTestManagedItem(
        stableIdentifier: "com.apple.controlcenter",
        fallbackIcon: applicationImage,
        capturedIcon: capturedImage
    )
    precondition(systemItem.menuBarIcon === capturedImage)
    precondition(ApplicationLifecyclePolicy.activationPolicy == .regular)
    precondition(ApplicationLifecyclePolicy.shouldRestoreMainWindow(hasVisibleWindows: false))
    precondition(!ApplicationLifecyclePolicy.shouldRestoreMainWindow(hasVisibleWindows: true))
    let mainWindow = PanelController.makeWindow()
    precondition(!(mainWindow is NSPanel))
    precondition(mainWindow.level == .normal)
    precondition(!mainWindow.collectionBehavior.contains(.canJoinAllSpaces))
    precondition(!mainWindow.collectionBehavior.contains(.fullScreenAuxiliary))
    print("MenuBarManager self-tests passed (68/68)")
}

private func makeTestIconImage(color: NSColor?) -> CGImage {
    let width = 16
    let height = 16
    let context = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            | CGBitmapInfo.byteOrder32Big.rawValue
    )!
    context.clear(CGRect(x: 0, y: 0, width: width, height: height))
    if let color {
        context.setFillColor(color.cgColor)
        context.fill(CGRect(x: 4, y: 4, width: 8, height: 8))
    }
    return context.makeImage()!
}

private func makeTestManagedItem(
    stableIdentifier: String,
    fallbackIcon: NSImage?,
    capturedIcon: NSImage?
) -> ManagedMenuBarItem {
    ManagedMenuBarItem(
        id: stableIdentifier,
        stableIdentifier: stableIdentifier,
        displayName: stableIdentifier,
        windowID: 1,
        ownerPID: 1,
        frame: CGRect(x: 0, y: 0, width: 22, height: 22),
        isOnScreen: true,
        section: .visible,
        fallbackIcon: fallbackIcon,
        capturedIcon: capturedIcon
    )
}
