<p align="center">
  <img src="Resources/AppIcon-1024.png" width="128" height="128" alt="Empty Bar">
</p>

<h1 align="center">Empty Bar</h1>

<p align="center">
  一个简单、原生的 macOS 菜单栏图标管理器。
  <br>
  勾选显示，取消勾选收纳。
</p>

## 功能

- 一列展示当前真实存在的菜单栏项目。
- 在“其他应用”独立页面列出未检测到菜单栏图标的软件。
- 其他应用优先展示第三方软件，Apple 系统应用默认折叠在列表底部。
- 侧栏以“菜单栏应用 / 其他应用”区分当前菜单栏项目和其余应用。
- 勾选的项目显示在上方，取消勾选的项目自动排到下方。
- 新发现的菜单栏图标默认显示；用户的显示或收纳选择会持久保存。
- 每 5 秒自动扫描菜单栏，并在应用启动或退出后追加扫描。
- 直接移动真实菜单栏图标，修改立即生效。
- 单击 Empty Bar 菜单栏图标，临时展开或收起已收纳项目。
- 支持多显示器菜单栏、应用图标识别和系统项目识别。
- 支持开机启动、自动收起和全局快捷键 `⌘⌥B`。
- 所有识别与操作均在本机完成，不上传菜单栏、屏幕或应用信息。

## 系统要求

- macOS 14 或更高版本。
- 支持 Apple Silicon 和 Intel Mac。
- 需要开启“辅助功能”和“屏幕与系统音频录制”权限。

## 下载与安装

1. 前往 [Releases](../../releases/latest) 下载 `Empty-Bar-1.3.0-macOS-universal.zip`。
2. 解压后，将 `Empty Bar.app` 拖入“应用程序”文件夹。
3. 第一次启动时，右键点击 `Empty Bar.app`，选择“打开”，再确认“打开”。
4. 如果仍被系统阻止，打开“系统设置 → 隐私与安全性”，滚动到“安全性”，点击 Empty Bar 后面的“仍要打开”，再确认“打开”。
5. 根据应用内提示授予“辅助功能”和“屏幕与系统音频录制”权限。

当前安装包使用 ad-hoc 签名，尚未完成 Apple 公证，因此直接双击可能被 Gatekeeper 阻止。代码与构建脚本均公开，可自行审查和构建。

## 使用方法

- 取消勾选：把项目收纳到 Empty Bar 后方。
- 重新勾选：把项目恢复到可见菜单栏。
- 单击菜单栏控制图标：临时展开或收起已收纳项目。
- Option + 单击或双击：打开聚合面板。
- 右键菜单栏控制图标：打开快捷菜单。
- `⌘⌥B`：全局展开或收起。

## 已知边界

- 只管理已经创建菜单栏图标的应用，不能把普通 Dock 应用变成菜单栏应用。
- macOS 固定系统项目会显示为“系统固定”，不能通过 Empty Bar 隐藏。
- 菜单栏重排依赖 macOS 的 WindowServer 行为；新的 macOS 大版本发布后需要重新验证。
- 少数应用可能会自行重建菜单栏图标，导致其位置被应用自身恢复。

## 从源码构建

需要 Xcode Command Line Tools 与 Swift 6：

```bash
git clone https://github.com/kunting666/empty-bar.git
cd empty-bar
./build-app.sh
```

输出：

- `dist/Empty-Bar-1.3.0-macOS-universal.zip`
- `dist/SHA256SUMS.txt`

默认构建 Apple Silicon + Intel 通用二进制，并使用 ad-hoc 签名。正式签名时传入：

```bash
CODESIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
APPLE_NOTARY_PROFILE="notary-profile" \
./build-app.sh
```

## 测试

```bash
swift run MenuBarManager --self-test
```

当前内建纯逻辑测试覆盖菜单栏分区、图标移动目标、系统项目识别、图标处理、显示偏好持久化、自动恢复、应用目录去重、Apple 应用分组和窗口焦点生命周期，共 99 项。

## 隐私

Empty Bar 不包含账号、网络服务、广告或遥测。辅助功能权限用于定位和移动菜单栏项目；屏幕录制权限仅用于截取单个菜单栏图标，以便在列表中显示。

## 许可证

[MIT License](LICENSE)。第三方代码声明见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
