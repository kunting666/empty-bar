import AppKit
import Combine
import Foundation

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var items: [ManagedMenuBarItem] = []
    @Published private(set) var revealMode: RevealMode = .all
    @Published private(set) var isRefreshing = false
    @Published private(set) var statusMessage: String?
    @Published private(set) var toastMessage: String?
    @Published private(set) var movingItemID: String?
    @Published var searchText = ""

    let preferences: Preferences
    let permissions: PermissionManager

    private let layout: MenuBarLayoutController
    private let bridge: WindowServerBridge
    private let inventory: MenuBarInventoryService
    private let captureService: IconCaptureService
    private let eventRouter: MenuBarEventRouter
    private var captureTask: Task<Void, Never>?
    private var autoCollapseTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    init(
        preferences: Preferences,
        permissions: PermissionManager,
        layout: MenuBarLayoutController,
        bridge: WindowServerBridge,
        inventory: MenuBarInventoryService,
        captureService: IconCaptureService,
        eventRouter: MenuBarEventRouter
    ) {
        self.preferences = preferences
        self.permissions = permissions
        self.layout = layout
        self.bridge = bridge
        self.inventory = inventory
        self.captureService = captureService
        self.eventRouter = eventRouter
        revealMode = layout.revealMode
    }

    deinit {
        captureTask?.cancel()
        autoCollapseTask?.cancel()
        toastTask?.cancel()
    }

    func filteredItems(in section: MenuBarSection) -> [ManagedMenuBarItem] {
        items.filter { item in
            guard item.section == section else { return false }
            guard !searchText.isEmpty else { return true }
            return item.displayName.localizedCaseInsensitiveContains(searchText)
                || item.stableIdentifier.localizedCaseInsensitiveContains(searchText)
        }
    }

    func isItemVisible(_ item: ManagedMenuBarItem) -> Bool {
        MenuBarVisibility.isShown(item.section)
    }

    func setItemVisible(itemID: String, isVisible: Bool) {
        guard movingItemID == nil else { return }
        guard let item = items.first(where: { $0.id == itemID }) else { return }
        guard Self.canChangeVisibility(stableIdentifier: item.stableIdentifier) else {
            statusMessage = "\(item.displayName) 由 macOS 固定显示，不能收纳"
            return
        }
        Task { @MainActor [weak self] in
            await self?.performMove(itemID: itemID, to: isVisible ? .visible : .hidden)
        }
    }

    func refresh(preserveMissingCollectedItems: Bool = true) {
        permissions.refresh()
        guard let separators = layout.separatorFrames() else {
            statusMessage = "菜单栏控制项尚未就绪"
            return
        }

        isRefreshing = true
        let scanned = inventory.scan(separators: separators)
        var merged = scanned
        if preserveMissingCollectedItems {
            let scannedIDs = Set(scanned.map(\.id))
            let missingCollectedItems = items.filter { item in
                (item.section == .hidden || item.section == .alwaysHidden)
                    && !scannedIDs.contains(item.id)
            }
            merged.append(contentsOf: missingCollectedItems)
        }
        items = merged.sorted { lhs, rhs in
            let leftRank = sectionRank(lhs.section)
            let rightRank = sectionRank(rhs.section)
            if leftRank != rightRank { return leftRank < rightRank }
            return lhs.frame.minX < rhs.frame.minX
        }
        isRefreshing = false
        if merged.isEmpty {
            statusMessage = "暂未识别到菜单栏图标"
        } else if statusMessage == "暂未识别到菜单栏图标" {
            statusMessage = nil
        }

        captureTask?.cancel()
        guard permissions.screenRecordingGranted else { return }
        let ids = scanned.map(\.windowID)
        captureTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let images = await captureService.capture(windowIDs: ids)
            guard !Task.isCancelled else { return }
            for index in items.indices {
                items[index].capturedIcon = images[items[index].windowID]
            }
        }
    }

    func setRevealMode(_ mode: RevealMode) {
        autoCollapseTask?.cancel()
        layout.apply(mode)
        revealMode = mode
        scheduleRefresh()

        if mode != .collapsed, preferences.autoCollapseEnabled {
            autoCollapseTask = Task { @MainActor [weak self] in
                guard let self else { return }
                try? await Task.sleep(for: .seconds(preferences.autoCollapseDelay))
                guard !Task.isCancelled else { return }
                setRevealMode(.collapsed)
            }
        }
    }

    func toggleHiddenItems() {
        setRevealMode(revealMode == .collapsed ? .expanded : .collapsed)
    }

    func refreshIncludingCollectedItems() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            statusMessage = nil
            let previousMode = revealMode
            applyModeWithoutRefresh(.all)
            try? await Task.sleep(for: .milliseconds(300))
            refresh(preserveMissingCollectedItems: false)
            applyModeWithoutRefresh(previousMode)
        }
    }

    func activate(itemID: String) {
        guard let item = items.first(where: { $0.id == itemID }) else { return }
        guard permissions.accessibilityGranted else {
            statusMessage = "请先开启辅助功能权限"
            return
        }
        let target = EventTarget(windowID: item.windowID, ownerPID: item.ownerPID, frame: item.frame)
        statusMessage = eventRouter.click(target: target) ? nil : "未能点击 \(item.displayName)"
    }

    func move(itemID: String, to section: MenuBarSection) {
        guard section != .system else { return }
        guard movingItemID == nil else { return }
        Task { @MainActor [weak self] in
            await self?.performMove(itemID: itemID, to: section)
        }
    }

    func arrangeControlsIfNeeded(force: Bool = false) {
        guard force || !preferences.didArrangeControls else { return }
        guard permissions.accessibilityGranted else {
            statusMessage = "授予辅助功能权限后才能完成初始布局"
            return
        }
        Task { @MainActor [weak self] in
            await self?.performInitialArrangement()
        }
    }

    private func performInitialArrangement() async {
        applyModeWithoutRefresh(.all)
        defer {
            if revealMode == .all {
                applyModeWithoutRefresh(.collapsed)
            }
        }
        try? await Task.sleep(for: .milliseconds(500))
        guard let separators = layout.separatorFrames() else { return }
        let candidates = inventory.scan(separators: separators)
            .filter { item in
                item.section == .system
                    && item.stableIdentifier.contains(".")
                    && !item.stableIdentifier.hasPrefix("com.apple.")
            }
            .sorted { $0.frame.minX < $1.frame.minX }
        guard
            let destinationItem = candidates.last,
            let source = bridge
                .canonicalMenuBarTargets(bundleIdentifier: ownBundleIdentifier)?
                .eventTarget(for: .visible)
        else {
            statusMessage = "没有找到可用的初始布局目标"
            return
        }

        let destination = EventTarget(
            windowID: destinationItem.windowID,
            ownerPID: destinationItem.ownerPID,
            frame: destinationItem.frame
        )
        if await eventRouter.move(source: source, relativeTo: destination, side: .right) {
            preferences.didArrangeControls = true
            statusMessage = nil
            try? await Task.sleep(for: .milliseconds(250))
            refresh(preserveMissingCollectedItems: false)
            applyModeWithoutRefresh(.collapsed)
        } else {
            statusMessage = "自动布局未完成，可按住 Command 手动拖动菜单栏控制图标"
            applyModeWithoutRefresh(.collapsed)
        }
    }

    private func performMove(itemID: String, to section: MenuBarSection) async {
        guard permissions.accessibilityGranted else {
            statusMessage = "请先开启辅助功能权限"
            return
        }
        let sourceNeedsRevealSettle = items
            .first(where: { $0.id == itemID })
            .map { Self.requiresRevealSettle(sourceSection: $0.section) } ?? false
        movingItemID = itemID
        defer {
            movingItemID = nil
        }
        let previousMode = revealMode
        applyModeWithoutRefresh(.all)
        defer { applyModeWithoutRefresh(previousMode) }
        try? await Task.sleep(for: sourceNeedsRevealSettle ? .milliseconds(900) : .milliseconds(350))
        refresh(preserveMissingCollectedItems: false)

        guard let item = items.first(where: { $0.id == itemID }) else {
            statusMessage = "图标位置已变化，请刷新后重试"
            return
        }

        let accessibilityFrame = await Task.detached(priority: .userInitiated) {
            Self.accessibilityFrame(
                stableIdentifier: item.stableIdentifier,
                preferredCenterX: item.frame.midX,
                stable: true
            )
        }.value
        guard
            let sourceFrame = accessibilityFrame
                ?? bridge.record(windowID: item.windowID)?.frame,
            let targets = bridge.menuBarTargets(
                bundleIdentifier: ownBundleIdentifier,
                near: sourceFrame
            )
        else {
            statusMessage = "无法定位 \(item.displayName) 的菜单栏图标"
            return
        }

        let source = EventTarget(
            windowID: item.windowID,
            ownerPID: item.ownerPID,
            frame: sourceFrame
        )
        let targetedMovePosted = await eventRouter.moveUsingWindowIDs(
            source: source,
            to: section,
            targets: targets
        )
        var moved = false
        if targetedMovePosted {
            moved = await waitForMove(
                windowID: item.windowID,
                stableIdentifier: item.stableIdentifier,
                preferredCenterX: sourceFrame.midX,
                to: section
            )
        }
        if !moved {
            let dragPosted = await eventRouter.move(
                source: source,
                to: section,
                separators: targets.separatorFrames
            )
            if dragPosted {
                moved = await waitForMove(
                    windowID: item.windowID,
                    stableIdentifier: item.stableIdentifier,
                    preferredCenterX: sourceFrame.midX,
                    to: section
                )
            }
        }
        statusMessage = moved ? nil : "未能移动 \(item.displayName)"
        if moved {
            showToast(section == .visible
                ? "\(item.displayName) 已放回菜单栏"
                : "\(item.displayName) 已收纳")
        }
        try? await Task.sleep(for: .milliseconds(350))
        refresh(preserveMissingCollectedItems: false)
    }

    private func waitForMove(
        windowID: CGWindowID,
        stableIdentifier: String,
        preferredCenterX: CGFloat,
        to section: MenuBarSection
    ) async -> Bool {
        var matchingSamples = 0
        for attempt in 0 ..< 30 {
            if attempt > 0 {
                try? await Task.sleep(for: .milliseconds(100))
            }
            let accessibilityFrame = await Task.detached(priority: .userInitiated) {
                Self.accessibilityFrame(
                    stableIdentifier: stableIdentifier,
                    preferredCenterX: preferredCenterX,
                    stable: false
                )
            }.value
            let currentFrame = accessibilityFrame
                ?? bridge.record(windowID: windowID)?.frame
            guard
                let currentFrame,
                let targets = bridge.menuBarTargets(
                    bundleIdentifier: ownBundleIdentifier,
                    near: currentFrame
                )
            else {
                matchingSamples = 0
                continue
            }

            let actualSection = SectionClassifier.classify(
                itemMidX: currentFrame.midX,
                separators: targets.separatorFrames
            )

            let isInTargetSection = switch section {
            case .visible:
                MenuBarVisibility.isShown(actualSection)
            case .hidden, .alwaysHidden:
                !MenuBarVisibility.isShown(actualSection)
            case .system:
                false
            }
            if isInTargetSection {
                matchingSamples += 1
                if matchingSamples >= 2 {
                    return true
                }
            } else {
                matchingSamples = 0
            }
        }
        return false
    }

    static func canChangeVisibility(stableIdentifier: String) -> Bool {
        ![
            "com.apple.menuextra.audiovideo",
            "com.apple.menuextra.clock",
            "com.apple.menuextra.controlcenter",
        ].contains(stableIdentifier)
    }

    nonisolated static func accessibilityFrame(
        stableIdentifier: String,
        preferredCenterX: CGFloat?,
        stable: Bool
    ) -> CGRect? {
        if isMenuExtraIdentifier(stableIdentifier) {
            return AccessibilityMenuBarResolver.frame(
                menuExtraIdentifier: stableIdentifier,
                preferredCenterX: preferredCenterX
            )
        }
        if stable {
            return AccessibilityMenuBarResolver.stableFrame(
                bundleIdentifier: stableIdentifier,
                preferredCenterX: preferredCenterX
            )
        }
        return AccessibilityMenuBarResolver.frame(
            bundleIdentifier: stableIdentifier,
            preferredCenterX: preferredCenterX
        )
    }

    nonisolated static func isMenuExtraIdentifier(_ identifier: String) -> Bool {
        identifier.hasPrefix("com.apple.menuextra.")
    }

    private func scheduleRefresh(delay: Duration = .milliseconds(350)) {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: delay)
            self?.refresh()
        }
    }

    private func applyModeWithoutRefresh(_ mode: RevealMode) {
        autoCollapseTask?.cancel()
        layout.apply(mode)
        revealMode = mode
    }

    private func sectionRank(_ section: MenuBarSection) -> Int {
        switch section {
        case .visible: 0
        case .hidden: 1
        case .alwaysHidden: 2
        case .system: 3
        }
    }

    private func showToast(_ message: String) {
        toastTask?.cancel()
        toastMessage = message
        toastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }

    private var ownBundleIdentifier: String {
        Bundle.main.bundleIdentifier ?? "dev.limingrui.menubarmanager"
    }

    static func moveSide(for section: MenuBarSection) -> MoveSide {
        section == .visible ? .right : .left
    }

    static func requiresRevealSettle(sourceSection: MenuBarSection) -> Bool {
        sourceSection == .hidden || sourceSection == .alwaysHidden
    }
}
