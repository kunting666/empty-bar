import AppKit
import Foundation

@MainActor
final class InstalledApplicationCatalog {
    private let fileManager: FileManager
    private let workspace: NSWorkspace

    init(
        fileManager: FileManager = .default,
        workspace: NSWorkspace = .shared
    ) {
        self.fileManager = fileManager
        self.workspace = workspace
    }

    func scan(excludingBundleIdentifier excludedBundleIdentifier: String) -> [InstalledApplication] {
        let homeApplications = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications", isDirectory: true)
        let roots = [
            homeApplications,
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
        ]

        var applications: [InstalledApplication] = []
        for root in roots where fileManager.fileExists(atPath: root.path) {
            guard let enumerator = fileManager.enumerator(
                at: root,
                includingPropertiesForKeys: [.isApplicationKey, .isDirectoryKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else {
                continue
            }

            for case let url as URL in enumerator where url.pathExtension == "app" {
                guard let bundle = Bundle(url: url) else { continue }
                let bundleIdentifier = bundle.bundleIdentifier
                guard bundleIdentifier != excludedBundleIdentifier else { continue }
                let displayName = (bundle.object(
                    forInfoDictionaryKey: "CFBundleDisplayName"
                ) as? String)
                    ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                    ?? url.deletingPathExtension().lastPathComponent
                let identifier = bundleIdentifier
                    ?? url.standardizedFileURL.path
                applications.append(InstalledApplication(
                    id: identifier,
                    bundleIdentifier: bundleIdentifier,
                    displayName: displayName,
                    url: url,
                    icon: workspace.icon(forFile: url.path)
                ))
            }
        }

        return Self.deduplicated(applications)
            .sorted {
                $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
            }
    }

    static func deduplicated(_ applications: [InstalledApplication]) -> [InstalledApplication] {
        var seen = Set<String>()
        return applications.filter { application in
            let key = application.bundleIdentifier ?? application.url.standardizedFileURL.path
            return seen.insert(key).inserted
        }
    }
}
