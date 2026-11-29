import UserNotifications
import XCTest
@testable import IosAwnCore

/// The 0.12.1 calls of the core that aren't about showing a notification.
final class CoreApiTests: XCTestCase {

    private let permissions = PermissionManager.shared
    private let store = UserDefaults(suiteName: "awn.coreApi.tests")!

    private let authorized = PermissionSettings(
        authorizationStatus: .authorized,
        alertSetting: .enabled, soundSetting: .disabled, badgeSetting: .enabled,
        carPlaySetting: .notSupported, criticalAlertSetting: .notSupported)

    override func setUp() {
        super.setUp()
        FakeNotificationCenter.install()
        store.removePersistentDomain(forName: "awn.coreApi.tests")
        AwesomeAppGroup.shared.useForTest(store)
        ChannelManager.shared.clearForTest()
    }

    override func tearDown() {
        permissions.openSettings = nil
        permissions.onForeground()
        AppLifeCycle.current = .foreground
        ChannelManager.shared.clearForTest()
        super.tearDown()
    }

    private func call(_ method: String, _ arguments: Any? = nil) -> Any? {
        var answer: Any?
        let done = expectation(description: method)
        XCTAssertTrue(AwesomeMethodRouter.shared.handle(method: method, arguments: arguments) {
            answer = $0
            done.fulfill()
        })
        wait(for: [done], timeout: 5)
        return answer
    }

    // MARK: - Permissions

    func testCheckPermissionsAnswersTheAllowedOnes() {
        XCTAssertEqual(
            permissions.allowed(["Alert", "Sound", "Badge", "Vibration", "Nope"], settings: authorized, channelKey: nil),
            ["Alert", "Badge", "Vibration"])
        let denied = PermissionSettings(authorizationStatus: .denied, alertSetting: .enabled)
        XCTAssertEqual(permissions.allowed(["Alert"], settings: denied, channelKey: nil), [])
    }

    func testCheckPermissionsFollowsTheChannel() {
        ChannelManager.shared.setChannel(
            ["channelKey": "c", "importance": "High", "channelShowBadge": false])
        XCTAssertEqual(
            permissions.allowed(["Alert", "Badge"], settings: authorized, channelKey: "c"), ["Alert"])
        XCTAssertEqual(permissions.allowed(["Alert"], settings: authorized, channelKey: "nope"), [])
    }

    func testOverrideDnDIsAnsweredAsCriticalAlert() {
        let critical = PermissionSettings(authorizationStatus: .authorized, criticalAlertSetting: .enabled)
        XCTAssertEqual(permissions.allowed(["OverrideDnD"], settings: critical, channelKey: nil), ["CriticalAlert"])
    }

    func testShouldShowRationaleAnswersTheMissingOnes() {
        XCTAssertEqual(
            permissions.needingRationale(["Alert", "Sound", "Car", "Vibration", "CriticalAlert"], settings: authorized),
            ["Sound", "Car"])
        let denied = PermissionSettings(authorizationStatus: .denied)
        XCTAssertEqual(permissions.needingRationale(["Alert", "Vibration"], settings: denied), ["Alert", "Vibration"])
    }

    func testThePermissionCallsAnswerThroughTheRouter() {
        XCTAssertNotNil(call("checkPermissions", ["permissions": ["Alert"]]) as? [String])
        XCTAssertNotNil(call("shouldShowRationale", ["permissions": ["Alert"]]) as? [String])
        for method in ["checkPermissions", "shouldShowRationale"] {
            XCTAssertEqual((call(method) as? AwesomeNotificationsException)?.code, "MISSING_ARGUMENTS")
            let empty = call(method, ["permissions": [String]()]) as? AwesomeNotificationsException
            XCTAssertEqual(empty?.detailedCode, "arguments.required.permissionList")
        }
    }

    func testTheSettingsPagesAnswerWhenTheUserIsBack() {
        var opened = 0
        permissions.openSettings = { opened += 1; return true }
        for method in ["showNotificationPage", "showAlarmPage", "showGlobalDndPage"] {
            var answered = false
            XCTAssertTrue(AwesomeMethodRouter.shared.handle(method: method, arguments: nil) { _ in answered = true })
            XCTAssertFalse(answered)
            permissions.onForeground()
            XCTAssertTrue(answered)
        }
        XCTAssertEqual(opened, 3)
        permissions.openSettings = { false }
        XCTAssertEqual(call("showNotificationPage") as? Bool, true)
    }

    // MARK: - Life cycle, channels, images

    func testGetAppLifeCycle() {
        for (value, name) in [(NotificationLifeCycle.foreground, "Foreground"),
                              (.background, "Background"), (.terminated, "Terminated")] {
            AppLifeCycle.current = value
            XCTAssertEqual(call("getAppLifeCycle") as? String, name)
        }
    }

    func testRemoveChannel() {
        _ = call("setNotificationChannel", ["channelKey": "gone"])
        XCTAssertEqual(call("removeNotificationChannel", "gone") as? Bool, true)
        XCTAssertNil(ChannelManager.shared.channel(forKey: "gone"))
        // Nothing left to remove: 0.12.1 answers true all the same.
        XCTAssertEqual(call("removeNotificationChannel", "gone") as? Bool, true)
        XCTAssertEqual(call("removeNotificationChannel", "") as? Bool, false)
        XCTAssertEqual(
            (call("removeNotificationChannel") as? AwesomeNotificationsException)?.detailedCode,
            "arguments.invalid.channel.key")
    }

    func testGetDrawableData() throws {
        let png = Data(base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")!
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("awn_drawable.png")
        try png.write(to: file)
        let data = call("getDrawableData", "file://" + file.path) as? Data
        XCTAssertEqual(data?.prefix(4), Data([0x89, 0x50, 0x4E, 0x47]))
        XCTAssertNil(call("getDrawableData", "resource://drawable/none"))
    }

    // MARK: - displayOnForeground / displayOnBackground

    func testTheContentDecidesWhetherItIsPresented() {
        let builder = NotificationBuilder()
        XCTAssertTrue(builder.shouldDisplay([:], in: .foreground))
        XCTAssertFalse(builder.shouldDisplay(["displayOnForeground": false], in: .foreground))
        XCTAssertTrue(builder.shouldDisplay(["displayOnForeground": false], in: .background))
        XCTAssertFalse(builder.shouldDisplay(["displayOnBackground": false], in: .background))
    }
}
