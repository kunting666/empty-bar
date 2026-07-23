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
    @Published private(set) var installedApplications: [InstalledApplication] = []
    @Published private(set) var visibilityRevision = 0
    @Published var searchText = ""

    let preferences: Preferences
    let permissions: PermissionManager

    private let layout: MenuBarLayoutController
    private let bridge: WindowServerBridge
    private let inventory: MenuBarInventoryService
    private let captureService: IconCaptureService
    private let eventRouter: MenuBarEventRouter
    private let applicationCatalog: InstalledApplicationCatalog
    private var captureTask: Task<Void, Never>?
    private var autoCollapseTask: Task<Void, Never>?
    private var applicationRefreshTask: Task<Void, Never>?
    private var menuBarMonitoringTask: Task<Void, Never>?
    private var visibilityReconciliationTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var isReconcilingVisibility = false

    static let applicationRefreshDelaysMilliseconds = [250, 1_000, 2_500]
    static let menuBarMonitoringIntervalSeconds = 5

    init(
        preferences: Preferences,
        permissions: PermissionManager,
        layout: MenuBarLayoutController,
        bridge: WindowServerBridge,
        inventory: MenuBarInventoryService,
        captureService: IconCaptureService,
        eventRouter: MenuBarEventRouter,
        applicationCatalog: InstalledApplicationCatalog
    ) {
        self.preferences = preferences
        self.permissions = permissions
        self.layout = layout
        self.bridge = bridge
        self.inventory = inventory
        self.captureService = captureService
        self.eventRouter = eventRouter
        self.applicationCatalog = applicationCatalog
        revealMode = layout.revealMode
    }

    deinit {
        captureTask?.cancel()
        autoCollapseTask?.cancel()
        applicationRefreshTask?.cancel()
        menuBarMonitoringTask?.cancel()
        visibilityReconciliationTask?.cancel()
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
        if Self.canChangeVisibility(stableIdentifier: item.stableIdentifier),
           let desired = preferences.desiredVisibility(for: item.stableIdentifier) {
            return desired
        }
        return MenuBarVisibility.isShown(item.section)
    }

    func isVisibilityPending(_ item: ManagedMenuBarItem) -> Bool {
        guard Self.canChangeVisibility(stableIdentifier: item.stableIdentifier) else {
            return false
        }
        guard let desired = preferences.desiredVisibility(for: item.stableIdentifier) else {
            return false
        }
        return desired != MenuBarVisibility.isShown(item.section)
            || (desired && item.windowID == 0)
    }

    var menuBarItemsMatchingSearch: [ManagedMenuBarItem] {
        items.filter { item in
            searchText.isEmpty
                || item.displayName.localizedCaseInsensitiveContains(searchText)
                || item.stableIdentifier.localizedCaseInsensitiveContains(searchText)
        }
    }

    var installedApplicationsWithoutMenuBarItem: [InstalledApplication] {
        let managedIdentifiers = Set(items.map(\.stableIdentifier))
        return installedApplications.filter { application in
            let isManaged = application.bundleIdentifier.map(managedIdentifiers.contains) ?? false
            guard !isManaged else { return false }
            return searchText.isEmpty
                || application.displayName.localizedCaseInsensitiveContains(searchText)
                || (application.bundleIdentifier?.localizedCaseInsensitiveContains(searchText) ?? false)
        }
    }

    func setItemVisible(itemID: String, isVisible: Bool) {
        guard movingItemID == nil else { return }
        guard let item = items.first(where: { $0.id == itemID }) else { return }
        guard Self.canChangeVisibility(stableIdentifier: item.stableIdentifier) else {
            statusMessage = "\(item.displayName) 由 macOS 固定显示，不能收纳"
            return
        }
        preferences.setDesiredVisibility(isVisible, for: item.stableIdentifier)
        visibilityRevision += 1
        guard item.windowID != 0 else {
            statusMessage = isVisible
                ? "\(item.displayName) 的图标暂时停在菜单栏外，检测到后会自动显示"
                : nil
            return
        }
        guard MenuBarVisibility.isShown(item.section) != isVisible else {
            statusMessage = nil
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
        registerNewMenuBarItemsAndScheduleReconciliation()

        captureTask?.cancel()
        guard permissions.screenRecordingGranted else { return }
        let ids = scanned.map(\.windowID).filter { $0 != 0 }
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
            seedCurrentVisibilityIfNeeded()
            reloadInstalledApplications()
            applyModeWithoutRefresh(previousMode)
            scheduleVisibilityReconciliation()
        }
    }

    func runningApplicationsDidChange() {
        applicationRefreshTask?.cancel()
        applicationRefreshTask = Task { @MainActor [weak self] in
            guard let self else { return }
            for delay in Self.applicationRefreshDelaysMilliseconds {
                try? await Task.sleep(for: .milliseconds(delay))
                guard !Task.isCancelled else { return }
                refresh(preserveMissingCollectedItems: false)
            }
            reloadInstalledApplications()
        }
    }

    func startMenuBarMonitoring() {
        guard menuBarMonitoringTask == nil else { return }
        menuBarMonitoringTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(
                    for: .seconds(Self.menuBarMonitoringIntervalSeconds)
                )
                guard !Task.isCancelled, let self else { return }
                guard movingItemID == nil, !isRefreshing else { continue }
                refresh(preserveMissingCollectedItems: true)
            }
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

    private func performMove(
        itemID: String,
        to section: MenuBarSection,
        showsToast: Bool = true
    ) async {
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
        if moved, showsToast {
            showToast(section == .visible
                ? "\(item.displayName) 已放回菜单栏"
                : "\(item.displayName) 已收纳")
        }
        try? await Task.sleep(for: .milliseconds(350))
        refresh(preserveMissingCollectedItems: false)
    }

    private func seedCurrentVisibilityIfNeeded() {
        guard !items.isEmpty else { return }
        let baseline = Dictionary(
            items
                .filter {
                    Self.canChangeVisibility(stableIdentifier: $0.stableIdentifier)
                }
                .map {
                    ($0.stableIdentifier, MenuBarVisibility.isShown($0.section))
                },
            uniquingKeysWith: { first, _ in first }
        )
        if preferences.seedMenuBarVisibilityIfNeeded(baseline) {
            visibilityRevision += 1
        }
    }

    private func registerNewMenuBarItemsAndScheduleReconciliation() {
        guard preferences.didSeedMenuBarVisibility else { return }
        var didChangePreferences = false
        for item in items
            where Self.canChangeVisibility(stableIdentifier: item.stableIdentifier) {
            didChangePreferences = preferences.setDesiredVisibilityIfMissing(
                true,
                for: item.stableIdentifier
            ) || didChangePreferences
        }
        if didChangePreferences {
            visibilityRevision += 1
        }
        scheduleVisibilityReconciliation()
    }

    private func scheduleVisibilityReconciliation(
        delay: Duration = .milliseconds(250)
    ) {
        guard preferences.didSeedMenuBarVisibility else { return }
        guard !isReconcilingVisibility else { return }
        visibilityReconciliationTask?.cancel()
        visibilityReconciliationTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            await reconcileVisibilityPreferences()
        }
    }

    private func reconcileVisibilityPreferences() async {
        guard !isReconcilingVisibility, movingItemID == nil else { return }
        guard permissions.accessibilityGranted else { return }
        isReconcilingVisibility = true
        defer { isReconcilingVisibility = false }

        var attemptedItemIDs = Set<String>()
        for _ in 0 ..< 20 {
            guard let reconciliation = Self.nextVisibilityReconciliation(
                items: items,
                desiredVisibility: preferences.allDesiredVisibility,
                excludingItemIDs: attemptedItemIDs
            ) else {
                return
            }
            attemptedItemIDs.insert(reconciliation.itemID)
            await performMove(
                itemID: reconciliation.itemID,
                to: reconciliation.targetSection,
                showsToast: false
            )
        }
    }

    private func reloadInstalledApplications() {
        installedApplications = applicationCatalog.scan(
            excludingBundleIdentifier: ownBundleIdentifier
        )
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

    static func nextVisibilityReconciliation(
        items: [ManagedMenuBarItem],
        desiredVisibility: [String: Bool],
        excludingItemIDs: Set<String> = []
    ) -> VisibilityReconciliation? {
        for item in items {
            guard !excludingItemIDs.contains(item.id) else { continue }
            guard item.windowID != 0 else { continue }
            guard canChangeVisibility(stableIdentifier: item.stableIdentifier) else {
                continue
            }
            guard let desired = desiredVisibility[item.stableIdentifier] else {
                continue
            }
            let actual = MenuBarVisibility.isShown(item.section)
            guard desired != actual else { continue }
            return VisibilityReconciliation(
                itemID: item.id,
                targetSection: desired ? .visible : .hidden
            )
        }
        return nil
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
