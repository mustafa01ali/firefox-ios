// swift-tools-version:5.5
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Focus",
    platforms: [.iOS(.v15)],
    products: [
        .library(
            name: "UIHelpers",
            targets: ["UIHelpers"]),
        .library(
            name: "DesignSystem",
            targets: ["DesignSystem"]),
        .library(
            name: "Onboarding",
            targets: ["Onboarding"]),
        .library(
            name: "AppShortcuts",
            targets: ["AppShortcuts"]),
        .library(
            name: "UIComponents",
            targets: ["UIComponents"]),
        .library(
            name: "Licenses",
            targets: ["Licenses"]),
        .library(
            name: "FilterLists",
            targets: ["FilterLists"])
    ],
    dependencies: [
        .package(url: "https://github.com/SnapKit/SnapKit.git", from: "5.0.1"),
        .package(url: "https://github.com/AdguardTeam/SafariConverterLib.git", .exact("4.3.4"))
    ],
    targets: [
        .target(
            name: "UIComponents",
            dependencies: [
                "UIHelpers"
            ]
        ),
        .target(
            name: "UIHelpers"
        ),
        .target(
            name: "DesignSystem"
        ),
        .target(
            name: "Onboarding",
            dependencies: [
                "DesignSystem",
                .product(name: "SnapKit", package: "SnapKit")
            ]
        ),
        .target(
            name: "AppShortcuts",
            dependencies: [
                "UIComponents",
                "DesignSystem"
            ]
        ),
        .target(
            name: "Licenses",
            resources: [
                .copy("license-list.plist"),
                .copy("focus-ios.plist")
            ]
        ),
        .target(
            name: "FilterLists",
            dependencies: [
                "DesignSystem",
                .product(name: "ContentBlockerConverter", package: "SafariConverterLib")
            ]
        ),
        .testTarget(
            name: "BlockzillaPackageTests",
            dependencies: ["AppShortcuts", "UIHelpers", "FilterLists"])
    ]
)
