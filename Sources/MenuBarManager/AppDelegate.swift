import AppKit

enum ApplicationLifecyclePolicy {
    static let activationPolicy: NSApplication.ActivationPolicy = .regular

    static func shouldRestoreMainWindow(hasVisibleWindows: Bool) -> Bool {
        !hasVisibleWindows
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var preferences: Preferences!
    private var permissionManager: PermissionManager!
    private var loginItemManager: LoginItemManager!
    private var layoutController: MenuBarLayoutController!
    private var appModel: AppModel!
    private var panelController: PanelController!
    private var settingsController: SettingsWindowController!
    private var statusBarController: StatusBarController!
    private var hotkeyManager: GlobalHotkeyManager!
    private var workspaceObservers: [NSObjectProtocol] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        preferences = Preferences()
        permissionManager = PermissionManager()
        loginItemManager = LoginItemManager()
        layoutController = MenuBarLayoutController()

        let bridge = WindowServerBridge()
        let inventory = MenuBarInventoryService(
            bridge: bridge,
            ownBundleIdentifier: "dev.limingrui.menubarmanager"
        )
        let eventRouter = MenuBarEventRouter(bridge: bridge)
        let captureService = IconCaptureService()
        let applicationCatalog = InstalledApplicationCatalog()

        appModel = AppModel(
            preferences: preferences,
            permissions: permissionManager,
            layout: layoutController,
            bridge: bridge,
            inventory: inventory,
            captureService: captureService,
            eventRouter: eventRouter,
            applicationCatalog: applicationCatalog
        )
        settingsController = SettingsWindowController(
            model: appModel,
            loginItemManager: loginItemManager
        )
        panelController = PanelController(
            model: appModel,
            layout: layoutController,
            openSettings: { [weak self] in self?.settingsController.show() }
        )
        statusBarController = StatusBarController(
            layout: layoutController,
            model: appModel,
            showPanel: { [weak self] in self?.panelController.toggle() },
            showSettings: { [weak self] in self?.settingsController.show() }
        )
        hotkeyManager = GlobalHotkeyManager { [weak self] in
            self?.appModel.toggleHiddenItems()
        }
        observeRunningApplications()
        appModel.startMenuBarMonitoring()

        appModel.refresh()

        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard let self else { return }
            permissionManager.refresh()
            appModel.refreshIncludingCollectedItems()
            panelController.show()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        let notificationCenter = NSWorkspace.shared.notificationCenter
        workspaceObservers.forEach(notificationCenter.removeObserver)
        workspaceObservers.removeAll()
        layoutController?.removeItems()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(
        _ sender: NSApplication,
        hasVisibleWindows flag: Bool
    ) -> Bool {
        if ApplicationLifecyclePolicy.shouldRestoreMainWindow(hasVisibleWindows: flag) {
            panelController?.show()
        }
        return true
    }

    private func observeRunningApplications() {
        let notificationCenter = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
        ]
        workspaceObservers = names.map { name in
            notificationCenter.addObserver(
                forName: name,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.appModel.runningApplicationsDidChange()
                }
            }
        }
    }
}
