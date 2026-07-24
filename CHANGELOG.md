# Changelog

All notable changes to Empty Bar are documented in this file.

## [1.3.0] - 2026-07-24

### Changed

- Keep the menu bar layout focused on currently detected menu bar items.
- Move the full installed-application catalog into a concise “其他应用” sidebar page.
- Rename the primary sidebar page to “菜单栏应用” so the two application groups are named consistently.
- Sort third-party applications first and keep Apple system applications collapsed at the bottom by default.

### Fixed

- Prevent the search field from taking keyboard focus whenever the main window opens.

### Known limitations

- A menu bar item that cannot be moved may retry during later automatic scans and remain in a syncing state.
- Applications that own their menu bar icon through a separate helper process, such as Feishu/Lark, may appear once as a menu bar helper and once as the installed main application.

## [1.2.0] - 2026-07-24

### Added

- Preserve the existing menu bar layout when Empty Bar builds its first visibility baseline.
- Default newly detected menu bar items to visible, then keep the user's later visibility choice across restarts.
- Reconcile saved visibility choices automatically when applications recreate their menu bar items.
- Scan the menu bar every five seconds in addition to launch and termination events.
- List installed applications that do not currently expose a detectable menu bar item, with an explicit disabled state.
- Search both detected menu bar items and other installed applications.

### Changed

- Make the checkbox represent the user's desired state and show a pending label while a temporarily parked icon waits to reappear.

## [1.1.0] - 2026-07-24

### Added

- Detect third-party menu bar items temporarily parked outside the visible display bounds.
- Refresh at multiple delays after applications launch or terminate.

### Fixed

- Recover menu bar entries for applications such as UU Remote and 幽冥豹 when macOS reports no WindowServer window.
- Improve duplicate filtering and stable application naming.

## [1.0.0] - 2026-07-23

### Added

- Manage real macOS menu bar items in one list: checked items stay visible and unchecked items are collected.
- Reorder the list automatically by visibility state.
- Temporarily reveal or collapse collected items from the Empty Bar menu bar icon or `⌘⌥B`.
- Identify application and supported system menu bar icons.
- Support multi-display menu bars, automatic collapse, launch at login, and permission guidance.
- Ship a Universal 2 build for Apple Silicon and Intel Macs.

### Fixed

- Keep the main window reachable after it is closed or placed behind another window.
- Keep the app visible in the Dock and restore the main window when the app is reopened.
- Improve system item labels, icon sizing, and visibility-state detection.
