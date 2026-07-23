// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "MenuBarManager",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(name: "MenuBarManager", targets: ["MenuBarManager"]),
    ],
    targets: [
        .executableTarget(
            name: "MenuBarManager",
            path: "Sources/MenuBarManager"
        ),
    ],
    swiftLanguageModes: [.v5]
)
