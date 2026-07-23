import AppKit
import CoreGraphics
import Foundation

@MainActor
final class MenuBarInventoryService {
    private static let controlCenterBundleIdentifier = "com.apple.controlcenter"
    private static let legacySystemIdentifiers: [String: String] = [
        "AudioVideoModule": "com.apple.menuextra.audiovideo",
        "Battery": "com.apple.menuextra.battery",
        "BentoBox-0": "com.apple.menuextra.controlcenter",
        "Clock": "com.apple.menuextra.clock",
        "WiFi": "com.apple.menuextra.wifi",
    ]

    private let bridge: WindowServerBridge
    private let ownBundleIdentifier: String

    init(bridge: WindowServerBridge, ownBundleIdentifier: String) {
        self.bridge = bridge
        self.ownBundleIdentifier = ownBundleIdentifier
    }

    func scan(separators: SeparatorFrames) -> [ManagedMenuBarItem] {
        let canonical = bridge.canonicalStatusWindows()
        let menuBarDescriptors = AccessibilityMenuBarResolver.runningItemDescriptors(
            excludingBundleIdentifier: ownBundleIdentifier
        )
        let controlCenterOwnerPIDs = Set(
            NSRunningApplication.runningApplications(
                withBundleIdentifier: Self.controlCenterBundleIdentifier
            )
            .map(\.processIdentifier)
        )
        let matchedDescriptors = Self.matchMenuBarDescriptors(
            records: canonical,
            descriptors: menuBarDescriptors,
            controlCenterOwnerPIDs: controlCenterOwnerPIDs
        )
        let canonicalSeparators = bridge
            .canonicalMenuBarTargets(bundleIdentifier: ownBundleIdentifier)?
            .separatorFrames ?? separators

        var occurrences: [String: Int] = [:]
        var results: [ManagedMenuBarItem] = []

        for (index, canonicalWindow) in canonical.enumerated() {
            let reportedTitle = preferredTitle(canonical: canonicalWindow, active: canonicalWindow)
            let runningApplication = resolvedApplication(for: canonicalWindow)
            let matchedDescriptor = matchedDescriptors[canonicalWindow.id]
            let stableTitle = Self.resolvedStableTitle(
                reportedTitle: reportedTitle,
                runningBundleIdentifier: runningApplication?.bundleIdentifier,
                matchedIdentifier: matchedDescriptor?.identifier,
                isControlCenterProxy: controlCenterOwnerPIDs.contains(canonicalWindow.ownerPID)
            )
            guard
                stableTitle != ownBundleIdentifier,
                !stableTitle.hasPrefix("MenuBarManager.")
            else { continue }

            let stableBase = stableTitle.isEmpty
                ? "window:\(Int(canonicalWindow.frame.width.rounded())):\(index)"
                : stableTitle
            let occurrence = occurrences[stableBase, default: 0]
            occurrences[stableBase] = occurrence + 1
            let identifier = "\(stableBase)#\(occurrence)"
            let metadata = applicationMetadata(
                for: stableTitle,
                fallback: canonicalWindow.ownerName,
                runningApplication: runningApplication,
                systemLabel: matchedDescriptor?.label
            )
            let displayName = stableTitle.isEmpty
                ? "系统菜单项 \(index + 1)"
                : metadata.name

            results.append(
                ManagedMenuBarItem(
                    id: identifier,
                    stableIdentifier: stableBase,
                    displayName: displayName,
                    windowID: canonicalWindow.id,
                    ownerPID: canonicalWindow.ownerPID,
                    frame: canonicalWindow.frame,
                    isOnScreen: canonicalWindow.isOnScreen,
                    section: SectionClassifier.classify(
                        itemMidX: canonicalWindow.frame.midX,
                        separators: canonicalSeparators
                    ),
                    fallbackIcon: metadata.icon,
                    capturedIcon: nil
                )
            )
        }

        let parkedDescriptors = Self.parkedThirdPartyDescriptors(
            descriptors: menuBarDescriptors,
            matchedDescriptors: Array(matchedDescriptors.values),
            existingStableIdentifiers: Set(results.map(\.stableIdentifier)),
            displayBounds: CoordinateSpace.activeDisplayBounds()
        )
        for descriptor in parkedDescriptors {
            let stableBase = descriptor.identifier
            let occurrence = occurrences[stableBase, default: 0]
            occurrences[stableBase] = occurrence + 1
            let runningApplication = NSRunningApplication(
                processIdentifier: descriptor.ownerPID
            )
            let metadata = applicationMetadata(
                for: stableBase,
                fallback: runningApplication?.localizedName,
                runningApplication: runningApplication,
                systemLabel: descriptor.label
            )
            results.append(
                ManagedMenuBarItem(
                    id: "\(stableBase)#\(occurrence)",
                    stableIdentifier: stableBase,
                    displayName: metadata.name,
                    windowID: 0,
                    ownerPID: descriptor.ownerPID,
                    frame: descriptor.frame,
                    isOnScreen: false,
                    section: .hidden,
                    fallbackIcon: metadata.icon,
                    capturedIcon: nil
                )
            )
        }

        return results.sorted { lhs, rhs in
            if lhs.section != rhs.section {
                return sectionOrder(lhs.section) < sectionOrder(rhs.section)
            }
            return lhs.frame.minX < rhs.frame.minX
        }
    }

    static func matchMenuBarDescriptors(
        records: [WindowRecord],
        descriptors: [AccessibilityMenuBarItemDescriptor],
        controlCenterOwnerPIDs: Set<pid_t>
    ) -> [CGWindowID: AccessibilityMenuBarItemDescriptor] {
        guard !descriptors.isEmpty else { return [:] }

        var result: [CGWindowID: AccessibilityMenuBarItemDescriptor] = [:]
        var remainingDescriptors = descriptors

        for record in records {
            guard
                let title = record.title,
                let expectedIdentifier = legacySystemIdentifiers[title],
                let descriptorIndex = remainingDescriptors.firstIndex(where: {
                    $0.identifier == expectedIdentifier
                })
            else {
                continue
            }
            result[record.id] = remainingDescriptors.remove(at: descriptorIndex)
        }

        let unmatchedRecords = records
            .filter { result[$0.id] == nil }
            .sorted { $0.frame.minX < $1.frame.minX }
        for record in unmatchedRecords {
            guard
                let descriptorIndex = remainingDescriptors.indices.min(by: { lhs, rhs in
                    menuBarDescriptorScore(
                        record: record,
                        descriptor: remainingDescriptors[lhs]
                    ) < menuBarDescriptorScore(
                        record: record,
                        descriptor: remainingDescriptors[rhs]
                    )
                })
            else {
                continue
            }
            let descriptor = remainingDescriptors[descriptorIndex]
            guard menuBarDescriptorScore(record: record, descriptor: descriptor) <= 4 else {
                continue
            }
            result[record.id] = descriptor
            remainingDescriptors.remove(at: descriptorIndex)
        }

        let unmatchedProxyRecords = records
            .filter { record in
                let title = record.title ?? ""
                return (title.isEmpty || title.hasPrefix("Item-"))
                    && controlCenterOwnerPIDs.contains(record.ownerPID)
                    && result[record.id] == nil
            }
            .sorted { $0.frame.minX < $1.frame.minX }
        var remainingSystemDescriptors = remainingDescriptors.filter {
            $0.identifier.hasPrefix("com.apple.menuextra.")
        }
        remainingSystemDescriptors.sort { $0.frame.minX < $1.frame.minX }

        for record in unmatchedProxyRecords {
            guard
                let descriptorIndex = remainingSystemDescriptors.indices.min(by: { lhs, rhs in
                    systemWidthScore(
                        windowWidth: record.frame.width,
                        descriptorWidth: remainingSystemDescriptors[lhs].frame.width
                    ) < systemWidthScore(
                        windowWidth: record.frame.width,
                        descriptorWidth: remainingSystemDescriptors[rhs].frame.width
                    )
                })
            else {
                continue
            }
            let descriptor = remainingSystemDescriptors[descriptorIndex]
            guard systemWidthScore(
                windowWidth: record.frame.width,
                descriptorWidth: descriptor.frame.width
            ) <= 2 else {
                continue
            }
            result[record.id] = descriptor
            remainingSystemDescriptors.remove(at: descriptorIndex)
        }

        return result
    }

    static func parkedThirdPartyDescriptors(
        descriptors: [AccessibilityMenuBarItemDescriptor],
        matchedDescriptors: [AccessibilityMenuBarItemDescriptor],
        existingStableIdentifiers: Set<String>,
        displayBounds: [CGRect]
    ) -> [AccessibilityMenuBarItemDescriptor] {
        let matchedKeys = Set(matchedDescriptors.map(descriptorIdentity))
        var seenIdentifiers = existingStableIdentifiers

        return descriptors
            .filter { descriptor in
                !descriptor.identifier.hasPrefix("com.apple.")
                    && !AccessibilityMenuBarResolver.isPlausibleMenuBarFrame(
                        descriptor.frame,
                        displayBounds: displayBounds
                    )
                    && !matchedKeys.contains(descriptorIdentity(descriptor))
            }
            .sorted { $0.identifier < $1.identifier }
            .filter { descriptor in
                seenIdentifiers.insert(descriptor.identifier).inserted
            }
    }

    static func resolvedStableTitle(
        reportedTitle: String,
        runningBundleIdentifier: String?,
        matchedIdentifier: String?,
        isControlCenterProxy: Bool
    ) -> String {
        if let matchedIdentifier, !matchedIdentifier.isEmpty {
            return matchedIdentifier
        }
        if reportedTitle.contains(".") {
            return reportedTitle
        }
        if !isControlCenterProxy,
           let runningBundleIdentifier,
           !runningBundleIdentifier.isEmpty {
            return runningBundleIdentifier
        }
        return reportedTitle
    }

    private static func menuBarDescriptorScore(
        record: WindowRecord,
        descriptor: AccessibilityMenuBarItemDescriptor
    ) -> CGFloat {
        abs(record.frame.midX - descriptor.frame.midX)
            + abs(record.frame.midY - descriptor.frame.midY)
    }

    private static func descriptorIdentity(
        _ descriptor: AccessibilityMenuBarItemDescriptor
    ) -> String {
        [
            descriptor.identifier,
            String(descriptor.ownerPID),
            String(Int((descriptor.frame.midX * 2).rounded())),
            String(Int((descriptor.frame.midY * 2).rounded())),
        ].joined(separator: ":")
    }

    private static func systemWidthScore(
        windowWidth: CGFloat,
        descriptorWidth: CGFloat
    ) -> CGFloat {
        [
            abs(windowWidth - descriptorWidth),
            abs(windowWidth - descriptorWidth - 8),
            abs(windowWidth - descriptorWidth - 16),
        ].min() ?? .greatestFiniteMagnitude
    }

    private func preferredTitle(canonical: WindowRecord?, active: WindowRecord) -> String {
        let canonicalTitle = canonical?.title ?? ""
        if !canonicalTitle.isEmpty, !canonicalTitle.hasPrefix("Item-") {
            return canonicalTitle
        }
        let activeTitle = active.title ?? ""
        return activeTitle.hasPrefix("Item-") ? "" : activeTitle
    }

    private func resolvedApplication(for window: WindowRecord) -> NSRunningApplication? {
        let directApplication = NSRunningApplication(processIdentifier: window.ownerPID)
        if let bundleIdentifier = directApplication?.bundleIdentifier,
           !bundleIdentifier.hasPrefix("com.apple.controlcenter"),
           !bundleIdentifier.hasPrefix("com.apple.systemuiserver") {
            return directApplication
        }

        guard let ownerName = window.ownerName, !ownerName.isEmpty else {
            return directApplication
        }
        let normalizedOwnerName = normalizedApplicationName(ownerName)
        let matchedApplication = NSWorkspace.shared.runningApplications.first { application in
            let candidates = [
                application.localizedName,
                application.executableURL?.deletingPathExtension().lastPathComponent,
                application.bundleURL?.deletingPathExtension().lastPathComponent,
            ]
            return candidates.compactMap { $0 }.contains { candidate in
                normalizedApplicationName(candidate) == normalizedOwnerName
            }
        }
        return matchedApplication ?? directApplication
    }

    private func normalizedApplicationName(_ value: String) -> String {
        value
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .filter { $0.isLetter || $0.isNumber }
    }

    private func applicationMetadata(
        for stableTitle: String,
        fallback: String?,
        runningApplication: NSRunningApplication?,
        systemLabel: String?
    ) -> (name: String, icon: NSImage?) {
        let systemName: String? = switch stableTitle {
        case "com.apple.menuextra.audiovideo": "音频与视频控制"
        case "com.apple.menuextra.battery": "电池"
        case "com.apple.menuextra.clock": "日期与时间"
        case "com.apple.menuextra.controlcenter": "控制中心"
        case "com.apple.menuextra.wifi": "Wi‑Fi"
        case "com.apple.TextInputMenuAgent": "当前输入法"
        case "com.apple.Spotlight": "聚焦搜索"
        case "com.apple.systemuiserver": "系统状态菜单"
        default: nil
        }
        if let systemName {
            return (systemName, runningApplication?.icon)
        }
        if let systemLabel, !systemLabel.isEmpty {
            return (systemLabel, runningApplication?.icon)
        }

        guard stableTitle.contains(".") else {
            let name = runningApplication?.localizedName
                ?? (stableTitle.isEmpty ? (fallback ?? "未知图标") : humanized(stableTitle))
            return (name, runningApplication?.icon)
        }

        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: stableTitle) {
            let bundle = Bundle(url: url)
            let name = (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? url.deletingPathExtension().lastPathComponent
            return (name, NSWorkspace.shared.icon(forFile: url.path))
        }

        if let runningApplication {
            return (
                runningApplication.localizedName ?? fallback ?? humanized(stableTitle),
                runningApplication.icon
            )
        }

        return (humanized(stableTitle.components(separatedBy: ".").last ?? stableTitle), nil)
    }

    private func humanized(_ value: String) -> String {
        value
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
    }

    private func sectionOrder(_ section: MenuBarSection) -> Int {
        switch section {
        case .visible: 0
        case .hidden: 1
        case .alwaysHidden: 2
        case .system: 3
        }
    }
}
