// swift-tools-version: 6.3
import PackageDescription

let mainActor: [SwiftSetting] = [.defaultIsolation(MainActor.self)]

let package = Package(
    name: "ShortcodeMac",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "ShortcodeAbout", type: .static, targets: ["ShortcodeAbout"]),
        .library(name: "ShortcodeShell", type: .static, targets: ["ShortcodeShell"]),
        .library(name: "ShortcodePicture", type: .static, targets: ["ShortcodePicture"]),
    ],
    targets: [
        .target(name: "ShortcodeAbout", swiftSettings: mainActor),
        .target(name: "ShortcodeShell", swiftSettings: mainActor),
        .target(name: "ShortcodePicture", dependencies: ["ShortcodeShell"], swiftSettings: mainActor),
        .testTarget(
            name: "ShortcodeAboutTests", dependencies: ["ShortcodeAbout"], swiftSettings: mainActor),
        .testTarget(
            name: "ShortcodeShellTests", dependencies: ["ShortcodeShell"], swiftSettings: mainActor),
    ]
)
