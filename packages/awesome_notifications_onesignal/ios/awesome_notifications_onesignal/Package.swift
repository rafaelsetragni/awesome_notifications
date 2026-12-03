// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "awesome_notifications_onesignal",
    platforms: [
        // The OneSignal iOS SDK's own minimum.
        .iOS("15.0")
    ],
    products: [
        .library(name: "awesome-notifications-onesignal", targets: ["awesome_notifications_onesignal"]),
        // For the app's Notification Service Extension (no Flutter).
        .library(name: "AwesomeNotificationsOneSignalExtension", targets: ["AwesomeNotificationsOneSignalExtension"])
    ],
    dependencies: [
        // Depend on the base plugin package and use its vended IosAwnCore product,
        // so pushes are displayed through the very same IosAwnCore engine +
        // decorator registries the base plugin uses.
        //
        // Flutter lays every plugin out as a sibling under
        // ios/Flutter/ephemeral/Packages/.packages/<name>, and resolves a plugin's
        // relative dependency paths from THAT symlink location — so the sibling
        // path `../awesome_notifications` reaches the base plugin correctly
        // (whereas a path that climbs out of `.packages` would not).
        .package(name: "awesome_notifications", path: "../awesome_notifications"),
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
        // The OneSignal SDK's extension helpers, for the extension only (the
        // app gets the whole SDK from the official onesignal_flutter plugin,
        // which pins one 5.x version: this range accepts it).
        .package(url: "https://github.com/OneSignal/OneSignal-XCFramework", "5.8.1"..<"6.0.0")
    ],
    targets: [
        .target(
            name: "awesome_notifications_onesignal",
            dependencies: [
                .product(name: "IosAwnCore", package: "awesome_notifications"),
                .product(name: "FlutterFramework", package: "FlutterFramework")
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        ),
        .target(
            name: "AwesomeNotificationsOneSignalExtension",
            dependencies: [
                .product(name: "IosAwnCore", package: "awesome_notifications"),
                .product(name: "OneSignalExtension", package: "OneSignal-XCFramework")
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        )
    ]
)
