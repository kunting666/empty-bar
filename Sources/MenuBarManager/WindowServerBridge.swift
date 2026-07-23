import AppKit
import CoreGraphics

struct HostedMenuBarTargets {
    let alwaysHidden: WindowRecord
    let hidden: WindowRecord
    let control: WindowRecord

    var separatorFrames: SeparatorFrames {
        SeparatorFrames(
            control: control.frame,
            hidden: hidden.frame,
            alwaysHidden: alwaysHidden.frame
        )
    }

    func eventTarget(for section: MenuBarSection) -> EventTarget? {
        let record: WindowRecord
        switch section {
        case .visible: record = hidden
        case .hidden: record = hidden
        case .alwaysHidden: record = alwaysHidden
        case .system: return nil
        }
        return EventTarget(windowID: record.id, ownerPID: record.ownerPID, frame: record.frame)
    }
}

@MainActor
final class WindowServerBridge {
    func statusWindows() -> [WindowRecord] {
        let options: CGWindowListOption = [.optionAll, .excludeDesktopElements]
        guard let dictionaries = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[CFString: Any]] else {
            return []
        }
        let statusLevel = Int(CGWindowLevelForKey(.statusWindow))

        return dictionaries.compactMap { info in
            guard
                let layer = info[kCGWindowLayer] as? Int,
                layer == statusLevel,
                let windowID = info[kCGWindowNumber] as? UInt32,
                let ownerPID = info[kCGWindowOwnerPID] as? Int32,
                let bounds = info[kCGWindowBounds] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: bounds)
            else {
                return nil
            }
            return WindowRecord(
                id: CGWindowID(windowID),
                ownerPID: ownerPID,
                ownerName: info[kCGWindowOwnerName] as? String,
                title: info[kCGWindowName] as? String,
                frame: frame,
                isOnScreen: info[kCGWindowIsOnscreen] as? Bool ?? false
            )
        }
        .sorted { lhs, rhs in
            if lhs.frame.minY != rhs.frame.minY { return lhs.frame.minY < rhs.frame.minY }
            return lhs.frame.minX < rhs.frame.minX
        }
    }

    func record(windowID: CGWindowID) -> WindowRecord? {
        statusWindows().first(where: { $0.id == windowID })
    }

    func frame(windowID: CGWindowID) -> CGRect? {
        record(windowID: windowID)?.frame
    }

    func canonicalStatusWindows() -> [WindowRecord] {
        Self.canonicalStatusWindows(records: statusWindows())
    }

    static func canonicalStatusWindows(records: [WindowRecord]) -> [WindowRecord] {
        let menuBarRows = Dictionary(grouping: records.filter { record in
            record.frame.height > 10 && record.frame.height < 64
        }) { record in
            Int(record.frame.minY.rounded())
        }
        guard let bestRow = menuBarRows.max(by: { lhs, rhs in
            let leftScore = canonicalRowScore(lhs.value)
            let rightScore = canonicalRowScore(rhs.value)
            if leftScore.bundleIdentifiers != rightScore.bundleIdentifiers {
                return leftScore.bundleIdentifiers < rightScore.bundleIdentifiers
            }
            if leftScore.meaningfulTitles != rightScore.meaningfulTitles {
                return leftScore.meaningfulTitles < rightScore.meaningfulTitles
            }
            return leftScore.count < rightScore.count
        }) else {
            return []
        }
        return bestRow.value.sorted { $0.frame.minX < $1.frame.minX }
    }

    func canonicalMenuBarTargets(bundleIdentifier: String) -> HostedMenuBarTargets? {
        Self.resolveCanonicalMenuBarTargets(
            records: statusWindows(),
            bundleIdentifier: bundleIdentifier
        )
    }

    func menuBarTargets(
        bundleIdentifier: String,
        near sourceFrame: CGRect
    ) -> HostedMenuBarTargets? {
        Self.resolveMenuBarTargets(
            records: statusWindows(),
            bundleIdentifier: bundleIdentifier,
            near: sourceFrame
        )
    }

    static func resolveCanonicalMenuBarTargets(
        records: [WindowRecord],
        bundleIdentifier: String
    ) -> HostedMenuBarTargets? {
        resolveMenuBarTargets(
            records: canonicalStatusWindows(records: records),
            bundleIdentifier: bundleIdentifier,
            near: nil
        )
    }

    static func resolveMenuBarTargets(
        records: [WindowRecord],
        bundleIdentifier: String,
        near sourceFrame: CGRect?
    ) -> HostedMenuBarTargets? {
        let ownRecords = records.filter {
            isOwnStatusItem($0, bundleIdentifier: bundleIdentifier)
        }
        let rows = Dictionary(grouping: ownRecords) {
            Int($0.frame.minY.rounded())
        }
        let candidates = rows.values.compactMap { row -> HostedMenuBarTargets? in
            let ordered = row.sorted { $0.frame.minX < $1.frame.minX }
            guard ordered.count == 3 else { return nil }
            let control = row.first {
                $0.title?.hasSuffix(".Control") == true
            } ?? ordered[2]
            let remaining = ordered.filter { $0.id != control.id }
            let alwaysHidden = row.first {
                $0.title?.hasSuffix(".AlwaysHiddenSeparator") == true
            } ?? remaining.first
            let hidden = row.first {
                $0.title?.hasSuffix(".HiddenSeparator") == true
            } ?? remaining.last
            guard let alwaysHidden, let hidden else { return nil }
            return HostedMenuBarTargets(
                alwaysHidden: alwaysHidden,
                hidden: hidden,
                control: control
            )
        }
        guard let sourceFrame else { return candidates.first }
        return candidates.min { lhs, rhs in
            let leftDistance = abs(lhs.control.frame.midY - sourceFrame.midY)
            let rightDistance = abs(rhs.control.frame.midY - sourceFrame.midY)
            if leftDistance != rightDistance {
                return leftDistance < rightDistance
            }
            return abs(lhs.control.frame.midX - sourceFrame.midX)
                < abs(rhs.control.frame.midX - sourceFrame.midX)
        }
    }

    private static func isOwnStatusItem(
        _ record: WindowRecord,
        bundleIdentifier: String
    ) -> Bool {
        record.title == bundleIdentifier
            || record.title?.hasPrefix("MenuBarManager.") == true
    }

    private static func canonicalRowScore(
        _ records: [WindowRecord]
    ) -> (bundleIdentifiers: Int, meaningfulTitles: Int, count: Int) {
        let titles = records.compactMap(\.title)
        let bundleIdentifiers = titles.filter { title in
            title.contains(".") && !title.hasPrefix("Item-")
        }.count
        let meaningfulTitles = titles.filter { title in
            !title.isEmpty && !title.hasPrefix("Item-")
        }.count
        return (bundleIdentifiers, meaningfulTitles, records.count)
    }

    func target(for statusItem: NSStatusItem?) -> EventTarget? {
        guard let buttonFrame = CoordinateSpace.coreGraphicsFrame(of: statusItem?.button) else {
            return nil
        }
        // NSStatusItem fixed/square windows include an 8pt horizontal gutter
        // on each side and a 4pt vertical gutter on macOS 26.
        let expected = CGRect(
            x: buttonFrame.minX - 8,
            y: buttonFrame.minY - 4,
            width: buttonFrame.width + 16,
            height: buttonFrame.height + 8
        )

        let candidates = statusWindows().map { record -> (WindowRecord, CGFloat) in
            let score = abs(record.frame.minX - expected.minX)
                + abs(record.frame.minY - expected.minY)
                + abs(record.frame.width - expected.width)
                + abs(record.frame.height - expected.height)
            return (record, score)
        }
        guard let match = candidates.min(by: { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 < rhs.1 }
            return lhs.0.id > rhs.0.id
        }), match.1 <= 8 else {
            return nil
        }
        return EventTarget(windowID: match.0.id, ownerPID: match.0.ownerPID, frame: match.0.frame)
    }
}
