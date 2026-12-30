import XCTest
import UserNotifications
@testable import IosAwnCore

/// 0.12.1 `requestUserPermissions` decisions, plus `openSettingsWhenDenied`.
final class PermissionRequestTests: XCTestCase {

    private let manager = PermissionManager.shared
    private let base = ["Alert", "Sound", "Badge"]

    override func setUp() {
        super.setUp()
        ChannelManager.shared.clearForTest()
    }

    override func tearDown() {
        ChannelManager.shared.clearForTest()
        super.tearDown()
    }

    private func step(
        _ permissions: [String], _ settings: PermissionSettings, openSettings: Bool = false,
        channelKey: String? = nil
    ) -> PermissionManager.RequestStep {
        return manager.requestStep(
            permissions, settings: settings, channelKey: channelKey,
            openSettingsWhenDenied: openSettings)
    }

    private let authorized = PermissionSettings(
        authorizationStatus: .authorized,
        alertSetting: .enabled, soundSetting: .enabled, badgeSetting: .enabled,
        criticalAlertSetting: .notSupported)

    func testAllowedPermissionsAnswerAtOnce() {
        XCTAssertEqual(step(base, authorized), .answer([]))
    }

    func testFirstRequestShowsTheSystemDialog() {
        let notDetermined = PermissionSettings(authorizationStatus: .notDetermined)
        XCTAssertEqual(step(base, notDetermined, channelKey: "basic"),
                       .dialog(request: base, channelKey: "basic"))
        XCTAssertEqual(step(base, notDetermined, openSettings: true),
                       .dialog(request: base, channelKey: nil))
    }

    func testDeniedOpensTheSettingsOnlyWhenAsked() {
        let denied = PermissionSettings(authorizationStatus: .denied)
        XCTAssertEqual(step(base, denied), .refresh)
        XCTAssertEqual(step(base, denied, openSettings: true), .settings)
    }

    func testASwitchTurnedOffInTheSettingsOpensThemOnlyWhenAsked() {
        var soundOff = authorized
        soundOff.soundSetting = .disabled
        XCTAssertEqual(step(base, soundOff), .refresh)
        XCTAssertEqual(step(base, soundOff, openSettings: true), .settings)
    }

    func testCriticalAlertsWithoutTheEntitlementAreAnsweredMissing() {
        let notDetermined = PermissionSettings(authorizationStatus: .notDetermined)
        XCTAssertEqual(step(["CriticalAlert"], notDetermined), .answer(["CriticalAlert"]))
        // With others, those are still asked.
        XCTAssertEqual(step(["Alert", "CriticalAlert"], notDetermined),
                       .dialog(request: ["Alert"], channelKey: nil))
    }

    func testCriticalAlertsGetTheirOwnDialogOnceTheBaseIsGranted() {
        let critical = ["Alert", "Sound", "Badge", "CriticalAlert"]
        XCTAssertEqual(step(["CriticalAlert"], authorized),
                       .dialog(request: critical, channelKey: nil))
        var disabled = authorized
        disabled.criticalAlertSetting = .disabled
        XCTAssertEqual(step(["CriticalAlert"], disabled, channelKey: "basic"),
                       .dialog(request: critical, channelKey: nil))
    }

    func testRefusedCriticalAlertsOpenTheSettingsOnlyWhenAsked() {
        var disabled = authorized
        disabled.criticalAlertSetting = .disabled
        func asked(openSettings: Bool) -> PermissionManager.RequestStep {
            return manager.requestStep(
                ["CriticalAlert"], settings: disabled, channelKey: nil,
                openSettingsWhenDenied: openSettings, criticalAlertsAsked: true)
        }
        XCTAssertEqual(asked(openSettings: false), .refresh)
        XCTAssertEqual(asked(openSettings: true), .settings)
    }

    func testAndroidOnlyPermissionsNeedNoIntervention() {
        // Without a channel, Vibration and Light are allowed on Apple.
        XCTAssertEqual(step(["Vibration", "Light"], authorized), .answer([]))
    }

    func testAuthorizationOptionsFollowThePermissions() {
        let options = manager.authorizationOptions(
            ["Alert", "Sound", "Badge", "CriticalAlert", "Provisional", "Vibration"])
        XCTAssertEqual(options, [.alert, .sound, .badge, .criticalAlert, .provisional])
    }

    func testGrantedPermissionsTurnTheChannelOn() {
        ChannelManager.shared.setChannel([
            Definitions.NOTIFICATION_CHANNEL_KEY: "basic",
            Definitions.NOTIFICATION_IMPORTANCE: "Low",
            Definitions.NOTIFICATION_PLAY_SOUND: false,
        ])
        manager.updateChannel("basic", throughPermissions: ["Alert", "Sound", "Badge", "CriticalAlert"])
        let channel = ChannelManager.shared.channel(forKey: "basic") ?? [:]
        XCTAssertEqual(channel[Definitions.NOTIFICATION_IMPORTANCE] as? String, "Max")
        XCTAssertEqual(channel[Definitions.NOTIFICATION_PLAY_SOUND] as? Bool, true)
        XCTAssertEqual(channel[Definitions.NOTIFICATION_CHANNEL_SHOW_BADGE] as? Bool, true)
        XCTAssertEqual(channel[Definitions.NOTIFICATION_CHANNEL_CRITICAL_ALERTS] as? Bool, true)
    }

    func testAnExtensionNeverAsks() {
        PermissionManager.isRunningOnExtension = true
        defer { PermissionManager.isRunningOnExtension = false }
        let answered = expectation(description: "answered")
        manager.requestUserPermissions(
            base, filteringByChannelKey: nil, openSettingsWhenDenied: true
        ) { missing in
            XCTAssertEqual(missing, self.base)
            answered.fulfill()
        }
        wait(for: [answered], timeout: 5)
    }
}
