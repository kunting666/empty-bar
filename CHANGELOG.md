# Changelog

All notable changes to Empty Bar are documented in this file.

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
