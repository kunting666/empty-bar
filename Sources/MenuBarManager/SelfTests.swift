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
    let displayBounds = [CGRect(x: 0, y: 0, width: 1_512, height: 982)]
    let parkedDescriptors = [
        AccessibilityMenuBarItemDescriptor(
            identifier: "com.prowess.tundor",
            label: nil,
            frame: CGRect(x: -1, y: 981, width: 36, height: 24),
            ownerPID: 40
        ),
        AccessibilityMenuBarItemDescriptor(
            identifier: "com.netease.uuremote",
            label: nil,
            frame: CGRect(x: -1, y: 981, width: 37, height: 24),
            ownerPID: 41
        ),
        AccessibilityMenuBarItemDescriptor(
            identifier: "com.apple.menuextra.wifi",
            label: "Wi‑Fi",
            frame: CGRect(x: -1, y: 981, width: 22, height: 24),
            ownerPID: 42
        ),
    ]
    precondition(AccessibilityMenuBarResolver.isPlausibleMenuBarFrame(
        CGRect(x: 1_000, y: 4, width: 30, height: 24),
        displayBounds: displayBounds
    ))
    precondition(!AccessibilityMenuBarResolver.isPlausibleMenuBarFrame(
        parkedDescriptors[0].frame,
        displayBounds: displayBounds
    ))
    let includedParkedDescriptors = MenuBarInventoryService.parkedThirdPartyDescriptors(
        descriptors: parkedDescriptors,
        matchedDescriptors: [],
        existingStableIdentifiers: [],
        displayBounds: displayBounds
    )
    precondition(Set(includedParkedDescriptors.map(\.identifier)) == [
        "com.prowess.tundor",
        "com.netease.uuremote",
    ])
    precondition(MenuBarInventoryService.parkedThirdPartyDescriptors(
        descriptors: parkedDescriptors,
        matchedDescriptors: [],
        existingStableIdentifiers: ["com.prowess.tundor"],
        displayBounds: displayBounds
    ).map(\.identifier) == ["com.netease.uuremote"])
    precondition(MenuBarInventoryService.parkedThirdPartyDescriptors(
        descriptors: parkedDescriptors,
        matchedDescriptors: [parkedDescriptors[1]],
        existingStableIdentifiers: [],
        displayBounds: displayBounds
    ).map(\.identifier) == ["com.prowess.tundor"])
    precondition(AppModel.applicationRefreshDelaysMilliseconds == [250, 1_000, 2_500])
    precondition(AppModel.menuBarMonitoringIntervalSeconds == 5)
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
    let defaultsSuite = "EmptyBar.SelfTests.\(UUID().uuidString)"
    let testDefaults = UserDefaults(suiteName: defaultsSuite)!
    testDefaults.removePersistentDomain(forName: defaultsSuite)
    let testPreferences = Preferences(defaults: testDefaults)
    precondition(!testPreferences.didSeedMenuBarVisibility)
    precondition(testPreferences.desiredVisibility(for: "com.example.visible") == nil)
    precondition(testPreferences.seedMenuBarVisibilityIfNeeded([
        "com.example.visible": true,
        "com.example.hidden": false,
    ]))
    precondition(testPreferences.didSeedMenuBarVisibility)
    precondition(testPreferences.desiredVisibility(for: "com.example.visible") == true)
    precondition(testPreferences.desiredVisibility(for: "com.example.hidden") == false)
    precondition(!testPreferences.seedMenuBarVisibilityIfNeeded([
        "com.example.visible": false,
    ]))
    precondition(testPreferences.desiredVisibility(for: "com.example.visible") == true)
    precondition(testPreferences.setDesiredVisibilityIfMissing(
        true,
        for: "com.example.new"
    ))
    precondition(!testPreferences.setDesiredVisibilityIfMissing(
        false,
        for: "com.example.new"
    ))
    testPreferences.setDesiredVisibility(false, for: "com.example.new")
    precondition(testPreferences.desiredVisibility(for: "com.example.new") == false)
    testDefaults.removePersistentDomain(forName: defaultsSuite)

    let duplicateApplications = [
        InstalledApplication(
            id: "com.example.same",
            bundleIdentifier: "com.example.same",
            displayName: "First",
            url: URL(fileURLWithPath: "/Applications/First.app"),
            icon: nil
        ),
        InstalledApplication(
            id: "com.example.same",
            bundleIdentifier: "com.example.same",
            displayName: "Duplicate",
            url: URL(fileURLWithPath: "/Applications/Duplicate.app"),
            icon: nil
        ),
        InstalledApplication(
            id: "/Applications/NoBundle.app",
            bundleIdentifier: nil,
            displayName: "No Bundle",
            url: URL(fileURLWithPath: "/Applications/NoBundle.app"),
            icon: nil
        ),
    ]
    let deduplicatedApplications = InstalledApplicationCatalog.deduplicated(
        duplicateApplications
    )
    precondition(deduplicatedApplications.count == 2)
    precondition(deduplicatedApplications.first?.displayName == "First")
    precondition(!duplicateApplications[0].isAppleSystemApplication)
    let appleBundleApplication = InstalledApplication(
        id: "com.apple.Notes",
        bundleIdentifier: "com.apple.Notes",
        displayName: "备忘录",
        url: URL(fileURLWithPath: "/Applications/Notes.app"),
        icon: nil
    )
    precondition(appleBundleApplication.isAppleSystemApplication)
    let appleSystemPathApplication = InstalledApplication(
        id: "/System/Applications/Calculator.app",
        bundleIdentifier: nil,
        displayName: "计算器",
        url: URL(fileURLWithPath: "/System/Applications/Calculator.app"),
        icon: nil
    )
    precondition(appleSystemPathApplication.isAppleSystemApplication)
    let userApplicationWithoutBundle = InstalledApplication(
        id: "/Users/test/Applications/Utility.app",
        bundleIdentifier: nil,
        displayName: "Utility",
        url: URL(fileURLWithPath: "/Users/test/Applications/Utility.app"),
        icon: nil
    )
    precondition(!userApplicationWithoutBundle.isAppleSystemApplication)

    let actuallyVisible = makeTestManagedItem(
        stableIdentifier: "com.example.visible",
        section: .visible
    )
    let actuallyHidden = makeTestManagedItem(
        stableIdentifier: "com.example.hidden",
        section: .hidden
    )
    let parkedHidden = makeTestManagedItem(
        stableIdentifier: "com.example.parked",
        windowID: 0,
        section: .hidden
    )
    let fixedSystemItem = makeTestManagedItem(
        stableIdentifier: "com.apple.menuextra.controlcenter",
        section: .system
    )
    precondition(AppModel.nextVisibilityReconciliation(
        items: [actuallyVisible],
        desiredVisibility: ["com.example.visible": false]
    ) == VisibilityReconciliation(
        itemID: actuallyVisible.id,
        targetSection: .hidden
    ))
    precondition(AppModel.nextVisibilityReconciliation(
        items: [actuallyHidden],
        desiredVisibility: ["com.example.hidden": true]
    ) == VisibilityReconciliation(
        itemID: actuallyHidden.id,
        targetSection: .visible
    ))
    precondition(AppModel.nextVisibilityReconciliation(
        items: [actuallyVisible],
        desiredVisibility: ["com.example.visible": true]
    ) == nil)
    precondition(AppModel.nextVisibilityReconciliation(
        items: [parkedHidden],
        desiredVisibility: ["com.example.parked": true]
    ) == nil)
    precondition(AppModel.nextVisibilityReconciliation(
        items: [fixedSystemItem],
        desiredVisibility: ["com.apple.menuextra.controlcenter": false]
    ) == nil)
    precondition(AppModel.nextVisibilityReconciliation(
        items: [actuallyVisible],
        desiredVisibility: ["com.example.visible": false],
        excludingItemIDs: [actuallyVisible.id]
    ) == nil)
    precondition(ApplicationLifecyclePolicy.activationPolicy == .regular)
    precondition(ApplicationLifecyclePolicy.shouldRestoreMainWindow(hasVisibleWindows: false))
    precondition(!ApplicationLifecyclePolicy.shouldRestoreMainWindow(hasVisibleWindows: true))
    let mainWindow = PanelController.makeWindow()
    precondition(!(mainWindow is NSPanel))
    precondition(mainWindow.level == .normal)
    precondition(!mainWindow.collectionBehavior.contains(.canJoinAllSpaces))
    precondition(!mainWindow.collectionBehavior.contains(.fullScreenAuxiliary))
    let focusView = NSView(frame: .zero)
    mainWindow.contentView = focusView
    precondition(mainWindow.makeFirstResponder(focusView))
    PanelController.clearInitialFocus(in: mainWindow)
    precondition(mainWindow.firstResponder !== focusView)
    print("MenuBarManager self-tests passed (99/99)")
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
    fallbackIcon: NSImage? = nil,
    capturedIcon: NSImage? = nil,
    windowID: CGWindowID = 1,
    section: MenuBarSection = .visible
) -> ManagedMenuBarItem {
    ManagedMenuBarItem(
        id: stableIdentifier,
        stableIdentifier: stableIdentifier,
        displayName: stableIdentifier,
        windowID: windowID,
        ownerPID: 1,
        frame: CGRect(x: 0, y: 0, width: 22, height: 22),
        isOnScreen: true,
        section: section,
        fallbackIcon: fallbackIcon,
        capturedIcon: capturedIcon
    )
}
