import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var preferences: Preferences
    @ObservedObject var loginItemManager: LoginItemManager

    init(model: AppModel, loginItemManager: LoginItemManager) {
        self.model = model
        preferences = model.preferences
        self.loginItemManager = loginItemManager
    }

    var body: some View {
        TabView {
            general
                .tabItem { Label("通用", systemImage: "gearshape") }
            permissions
                .tabItem { Label("权限", systemImage: "hand.raised") }
            diagnostics
                .tabItem { Label("诊断", systemImage: "stethoscope") }
        }
        .padding(18)
        .frame(width: 540, height: 410)
    }

    private var general: some View {
        Form {
            Toggle("展开后自动收起", isOn: $preferences.autoCollapseEnabled)
            HStack {
                Text("自动收起延时")
                Slider(value: $preferences.autoCollapseDelay, in: 2...30, step: 1)
                Text("\(Int(preferences.autoCollapseDelay)) 秒")
                    .monospacedDigit()
                    .frame(width: 48, alignment: .trailing)
            }
            Toggle("登录时自动启动", isOn: Binding(
                get: { loginItemManager.isEnabled },
                set: { loginItemManager.setEnabled($0) }
            ))
            if let error = loginItemManager.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Divider()

            HStack {
                Button("优化控制图标位置") {
                    model.preferences.resetLayoutMarker()
                    model.arrangeControlsIfNeeded(force: true)
                }
                Button("刷新图标") {
                    model.refresh()
                }
            }
        }
        .formStyle(.grouped)
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 18) {
            PermissionRow(
                title: "辅助功能",
                detail: "用于点击和调整菜单栏图标。",
                granted: model.permissions.accessibilityGranted,
                request: model.permissions.requestAccessibility,
                openSettings: model.permissions.openAccessibilitySettings
            )
            PermissionRow(
                title: "屏幕录制",
                detail: "仅捕获单个菜单栏图标，不保存屏幕其他内容。",
                granted: model.permissions.screenRecordingGranted,
                request: model.permissions.requestScreenRecording,
                openSettings: model.permissions.openScreenRecordingSettings
            )
            Spacer()
            HStack {
                Spacer()
                Button("重新检查") {
                    model.permissions.refresh()
                    model.refresh()
                }
            }
        }
        .padding(12)
    }

    private var diagnostics: some View {
        Form {
            LabeledContent("当前状态", value: model.revealMode.title)
            LabeledContent("已识别图标", value: "\(model.items.count)")
            LabeledContent("菜单栏中", value: "\(model.filteredItems(in: .visible).count)")
            LabeledContent("已收纳", value: "\(model.filteredItems(in: .hidden).count + model.filteredItems(in: .alwaysHidden).count)")
            LabeledContent("系统与未管理", value: "\(model.filteredItems(in: .system).count)")
            if let message = model.statusMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct PermissionRow: View {
    let title: String
    let detail: String
    let granted: Bool
    let request: () -> Void
    let openSettings: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.title2)
                .foregroundStyle(granted ? .green : .orange)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if granted {
                Text("已开启")
                    .foregroundStyle(.secondary)
            } else {
                Button("请求权限", action: request)
                Button("打开设置", action: openSettings)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.primary.opacity(0.05))
        )
    }
}
