// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "awesome_notifications_airship",
    platforms: [
        // As airship_flutter 13 and the Airship SDK 21.
        .iOS("16.0")
    ],
    products: [
        .library(name: "awesome-notifications-airship", targets: ["awesome_notifications_airship"]),
        // For the app's Notification Service Extension (no Flutter).
        .library(
            name: "AwesomeNotificationsAirshipExtension",
            targets: ["AwesomeNotificationsAirshipExtension"])
    ],
    dependencies: [
        // The base plugin vends the shared IosAwnCore engine + builder registry.
        // The sibling paths resolve from Flutter's ephemeral .packages layout.
        .package(name: "awesome_notifications", path: "../awesome_notifications"),
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
        // The same Airship SDK airship_flutter 13 resolves.
        .package(url: "https://github.com/urbanairship/ios-library.git", from: "21.0.2")
    ],
    targets: [
        .target(
            name: "awesome_notifications_airship",
            dependencies: [
                "AwesomeNotificationsAirshipLogic",
                .product(name: "IosAwnCore", package: "awesome_notifications"),
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                .product(name: "AirshipCore", package: "ios-library")
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        ),
        // The Flutter-free logic: Airship's push → the core's model.
        .target(
            name: "AwesomeNotificationsAirshipLogic",
            dependencies: [
                .product(name: "IosAwnCore", package: "awesome_notifications")
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        ),
        .target(
            name: "AwesomeNotificationsAirshipExtension",
            dependencies: [
                "AwesomeNotificationsAirshipLogic",
                .product(name: "IosAwnCore", package: "awesome_notifications"),
                .product(name: "AirshipNotificationServiceExtension", package: "ios-library")
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        )
    ]
)
