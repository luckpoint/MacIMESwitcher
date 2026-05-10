// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "IMESwitcher",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "ime-switcher", targets: ["IMESwitcher"])
    ],
    targets: [
        .executableTarget(name: "IMESwitcher")
    ]
)
