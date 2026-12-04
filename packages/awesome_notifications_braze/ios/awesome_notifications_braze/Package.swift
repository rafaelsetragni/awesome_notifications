// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "awesome_notifications_braze",
    platforms: [
        // The Braze Swift SDK requires iOS 15.
        .iOS("15.0")
    ],
    products: [
        .library(name: "awesome-notifications-braze", targets: ["awesome_notifications_braze"]),
        // For the app's Notification Service Extension (no Flutter, no Braze SDK).
        .library(name: "AwesomeNotificationsBrazeExtension", targets: ["AwesomeNotificationsBrazeExtension"])
    ],
    dependencies: [
        // Depend on the base plugin package and use its vended IosAwnCore product,
        // so pushes are displayed through the very same IosAwnCore engine +
        // decorator registries the base plugin uses. The sibling path resolves
        // from Flutter's ios/Flutter/ephemeral/Packages/.packages layout.
        .package(name: "awesome_notifications", path: "../awesome_notifications"),
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
        // The Braze Swift SDK, as braze_plugin declares it (the same URL, so both
        // resolve to one copy): its notifications API for the app side.
        .package(url: "https://github.com/braze-inc/braze-swift-sdk", "19.2.0"..<"20.0.0")
    ],
    targets: [
        .target(
            name: "awesome_notifications_braze",
            dependencies: [
                .product(name: "IosAwnCore", package: "awesome_notifications"),
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                .product(name: "BrazeKit", package: "braze-swift-sdk")
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        ),
        .target(
            name: "AwesomeNotificationsBrazeExtension",
            dependencies: [
                .product(name: "IosAwnCore", package: "awesome_notifications")
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        )
    ]
)
