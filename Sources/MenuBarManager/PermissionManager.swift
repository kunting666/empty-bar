import AppKit
import ApplicationServices
import Combine
import CoreGraphics

@MainActor
final class PermissionManager: ObservableObject {
    @Published private(set) var accessibilityGranted = false
    @Published private(set) var screenRecordingGranted = false

    var allRequiredPermissionsGranted: Bool {
        accessibilityGranted && screenRecordingGranted
    }

    init() {
        refresh()
    }

    func refresh() {
        accessibilityGranted = AXIsProcessTrusted()
        screenRecordingGranted = CGPreflightScreenCaptureAccess()
    }

    func requestAccessibility() {
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary)
        refreshSoon()
    }

    func requestScreenRecording() {
        _ = CGRequestScreenCaptureAccess()
        refreshSoon()
    }

    func openAccessibilitySettings() {
        openSettings(path: "Privacy_Accessibility")
    }

    func openScreenRecordingSettings() {
        openSettings(path: "Privacy_ScreenCapture")
    }

    private func refreshSoon() {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            self?.refresh()
        }
    }

    private func openSettings(path: String) {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(path)") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
