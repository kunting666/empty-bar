import AppKit
import SwiftUI

struct MenuBarPanelView: View {
    @ObservedObject var model: AppModel
    let openSettings: () -> Void

    private var orderedItems: [ManagedMenuBarItem] {
        model.menuBarItemsMatchingSearch.sorted { lhs, rhs in
            let leftVisible = model.isItemVisible(lhs)
            let rightVisible = model.isItemVisible(rhs)
            if leftVisible != rightVisible { return leftVisible && !rightVisible }
            return lhs.frame.minX < rhs.frame.minX
        }
    }

    private var visibleCount: Int {
        model.items.filter(model.isItemVisible).count
    }

    private var hiddenCount: Int {
        model.items.count - visibleCount
    }

    private var installedOnlyApplications: [InstalledApplication] {
        model.installedApplicationsWithoutMenuBarItem
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            mainContent
        }
        .frame(minWidth: 760, minHeight: 520)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(alignment: .bottom) {
            if let toastMessage = model.toastMessage {
                toast(message: toastMessage)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.16), value: model.toastMessage)
        .animation(.easeInOut(duration: 0.18), value: visibleCount)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 54, height: 54)
                Text("Empty Bar")
                    .font(.system(size: 14, weight: .semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 18)

            VStack(spacing: 4) {
                SidebarRow(
                    title: "菜单栏布局",
                    systemImage: "menubar.rectangle",
                    isSelected: true
                ) {}
                SidebarRow(
                    title: "通用设置",
                    systemImage: "gearshape",
                    isSelected: false,
                    action: openSettings
                )
            }

            Spacer()

            HStack(spacing: 7) {
                Circle()
                    .fill(model.permissions.allRequiredPermissionsGranted ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
                Text(model.permissions.allRequiredPermissionsGranted ? "权限正常" : "需要完成权限设置")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 9)
            .padding(.bottom, 8)
        }
        .padding(12)
        .frame(width: 168)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.72))
    }

    private var mainContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            pageHeader
            permissionBanner
            itemList
            footer
        }
        .padding(.top, 28)
        .padding(.horizontal, 28)
        .padding(.bottom, 18)
    }

    private var pageHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("菜单栏布局")
                    .font(.system(size: 23, weight: .bold))
                Text("新发现的菜单栏图标默认显示；取消勾选即可收纳。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            TextField("搜索应用", text: $model.searchText)
                .textFieldStyle(.roundedBorder)
                .frame(width: 190)
            Button {
                model.refreshIncludingCollectedItems()
            } label: {
                if model.isRefreshing {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 16, height: 16)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .frame(width: 16, height: 16)
                }
            }
            .buttonStyle(.bordered)
            .help("重新扫描菜单栏项目")
        }
    }

    @ViewBuilder
    private var permissionBanner: some View {
        if !model.permissions.allRequiredPermissionsGranted {
            HStack(spacing: 9) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text("完成权限设置后才能修改菜单栏布局")
                    .font(.subheadline)
                Spacer()
                Button("处理", action: openSettings)
                    .controlSize(.small)
            }
            .padding(10)
            .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private var itemList: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("显示")
                    .frame(width: 48, alignment: .center)
                Text("图标")
                    .frame(width: 30, alignment: .center)
                Text("名称")
                Spacer()
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.56))

            Divider()

            if orderedItems.isEmpty && installedOnlyApplications.isEmpty {
                VStack(spacing: 9) {
                    Image(systemName: model.searchText.isEmpty
                        ? "menubar.rectangle"
                        : "magnifyingglass")
                        .font(.title2)
                    Text(model.searchText.isEmpty
                        ? "暂未识别到应用"
                        : "没有找到匹配的应用")
                        .font(.callout)
                }
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(orderedItems) { item in
                            UnifiedMenuItemRow(item: item, model: model)
                            Divider().padding(.leading, 58)
                        }

                        if !installedOnlyApplications.isEmpty {
                            InstalledApplicationsSectionHeader(
                                count: installedOnlyApplications.count
                            )
                            ForEach(installedOnlyApplications) { application in
                                InstalledApplicationRow(application: application)
                                if application.id != installedOnlyApplications.last?.id {
                                    Divider().padding(.leading, 58)
                                }
                            }
                        }
                    }
                }
                .scrollIndicators(.visible)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.primary.opacity(0.10), lineWidth: 1)
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            if let message = model.statusMessage {
                Image(systemName: "exclamationmark.triangle")
                Text(message)
                    .lineLimit(1)
            } else {
                Image(systemName: "checkmark.circle")
                Text(
                    "菜单栏已显示 \(visibleCount) 个，已隐藏 \(hiddenCount) 个"
                        + " · 其他应用 \(model.installedApplicationsWithoutMenuBarItem.count) 个"
                )
                    .monospacedDigit()
            }
            Spacer()
            Text("修改会立即生效")
        }
        .font(.caption)
        .foregroundStyle(model.statusMessage == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.orange))
    }

    private func toast(message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text(message)
                .font(.callout.weight(.medium))
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
    }
}

private struct UnifiedMenuItemRow: View {
    let item: ManagedMenuBarItem
    @ObservedObject var model: AppModel

    private var isVisible: Bool {
        model.isItemVisible(item)
    }

    private var canChangeVisibility: Bool {
        AppModel.canChangeVisibility(stableIdentifier: item.stableIdentifier)
    }

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if model.movingItemID == item.id {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Toggle("", isOn: Binding(
                        get: { model.isItemVisible(item) },
                        set: { model.setItemVisible(itemID: item.id, isVisible: $0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.checkbox)
                    .disabled(!canChangeVisibility)
                }
            }
            .frame(width: 48)

            Button {
                model.setItemVisible(itemID: item.id, isVisible: !isVisible)
            } label: {
                HStack(spacing: 10) {
                    MenuBarGlyph(image: item.menuBarIcon)
                        .frame(width: 30)

                    Text(item.displayName)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)

                    Spacer()

                    if !canChangeVisibility {
                        Text("系统固定")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    } else if model.isVisibilityPending(item) {
                        Text(item.windowID == 0 ? "等待图标出现" : "正在同步")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    } else if item.isSystemMenuItem {
                        Text("系统")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canChangeVisibility)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 46)
        .contentShape(Rectangle())
        .opacity(model.movingItemID != nil && model.movingItemID != item.id ? 0.62 : 1)
        .disabled(model.movingItemID != nil && model.movingItemID != item.id)
        .contextMenu {
            if canChangeVisibility {
                Button(isVisible ? "隐藏" : "显示") {
                    model.setItemVisible(itemID: item.id, isVisible: !isVisible)
                }
            } else {
                Text("此项目由 macOS 固定显示")
            }
        }
    }
}

private struct InstalledApplicationsSectionHeader: View {
    let count: Int

    var body: some View {
        HStack(spacing: 8) {
            Text("其他已安装应用")
                .font(.caption.weight(.semibold))
            Text("\(count)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
            Spacer()
            Text("未检测到菜单栏图标")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.46))
    }
}

private struct InstalledApplicationRow: View {
    let application: InstalledApplication

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: .constant(false))
                .labelsHidden()
                .toggleStyle(.checkbox)
                .disabled(true)
                .frame(width: 48)

            Group {
                if let icon = application.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(systemName: "app")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 22, height: 22)
            .frame(width: 30)

            Text(application.displayName)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)

            Spacer()

            Text("未检测到菜单栏图标")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 46)
        .help("打开应用后，如果它创建了菜单栏图标，Empty Bar 会自动识别")
    }
}

private struct SidebarRow: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: systemImage)
                    .frame(width: 17)
                Text(title)
                Spacer()
            }
            .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
            .padding(.horizontal, 9)
            .frame(height: 34)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(isSelected ? Color.accentColor : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

private struct MenuBarGlyph: View {
    let image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .renderingMode(image.isTemplate ? .template : .original)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.primary)
            } else {
                Image(systemName: "app.dashed")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 22, height: 22)
    }
}
