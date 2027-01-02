// swift-tools-version: 6.3
import PackageDescription

let mainActor: [SwiftSetting] = [.defaultIsolation(MainActor.self)]

let package = Package(
    name: "ShortcodeMac",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "ShortcodeAbout", type: .static, targets: ["ShortcodeAbout"])
    ],
    targets: [
        .target(name: "ShortcodeAbout", swiftSettings: mainActor),
        .testTarget(
            name: "ShortcodeAboutTests", dependencies: ["ShortcodeAbout"], swiftSettings: mainActor),
    ]
)
