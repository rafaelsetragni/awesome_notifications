import IosAwnCore
import UserNotifications
import XCTest
@testable import OneSignalLogic

final class OneSignalAddOnTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "OneSignalAddOnTests")
        defaults.removePersistentDomain(forName: "OneSignalAddOnTests")
    }

    private func request(_ userInfo: [AnyHashable: Any], id: String = "r") -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.body = "raw"
        content.userInfo = userInfo
        return UNNotificationRequest(identifier: id, content: content, trigger: nil)
    }

    private let oneSignal: [AnyHashable: Any] = [
        "aps": ["alert": ["title": "Hi", "body": "Body"]],
        "custom": ["i": "os-1"],
        "att": ["id": "https://img"],
        "buttons": [["i": "b", "n": "B"]],
        "os_data": ["att": ["a": "x"], "buttons": [], "i": "os-1"],
    ]

    // MARK: - Settings, methods, idempotency

    func testTheDefaultChannelIsKept() {
        XCTAssertEqual(OneSignalMethods.handle(
            method: "initialize", arguments: ["defaultChannelKey": "push"], defaults: defaults) as? Bool, true)
        XCTAssertEqual(OneSignalSettings.defaultChannel(defaults), "push")
        _ = OneSignalMethods.handle(method: "initialize", arguments: nil, defaults: defaults)
        XCTAssertNil(OneSignalSettings.defaultChannel(defaults))
        OneSignalSettings.setDefaultChannel(" ", defaults)
        XCTAssertNil(OneSignalSettings.defaultChannel(defaults))
        XCTAssertNil(OneSignalMethods.handle(method: "other", arguments: nil, defaults: defaults))
        // The App Group is the default store.
        OneSignalSettings.setDefaultChannel("group")
        XCTAssertEqual(OneSignalSettings.defaultChannel(), "group")
        OneSignalSettings.setDefaultChannel(nil)
    }

    func testAnIdIsReceivedOnce() {
        XCTAssertFalse(OneSignalIdempotency.isDuplicate("a", defaults: defaults))
        XCTAssertTrue(OneSignalIdempotency.isDuplicate("a", defaults: defaults))
        for i in 0...OneSignalIdempotency.capacity {
            _ = OneSignalIdempotency.isDuplicate("k\(i)", defaults: defaults)
        }
        XCTAssertFalse(OneSignalIdempotency.isDuplicate("a", defaults: defaults))
    }

    // MARK: - Provider

    func testTheProviderBuildsOneSignalPushesOnce() {
        let provider = OneSignalRemoteModelProvider()
        provider.defaults = defaults
        OneSignalSettings.setDefaultChannel("push", defaults)
        let first = provider.model(from: request(oneSignal))
        XCTAssertEqual((first?["content"] as? [String: Any])?["channelKey"] as? String, "push")
        XCTAssertNil(first?[AwesomeServiceExtension.repeatedPushKey])
        let again = provider.model(from: request(oneSignal))
        XCTAssertEqual(again?[AwesomeServiceExtension.repeatedPushKey] as? Bool, true)
        XCTAssertNil(provider.model(from: request(["aps": ["alert": "x"]])))
    }

    func testRegisterAddsTheProvider() {
        OneSignalAddOn.register()
        OneSignalAddOn.register()
    }

    // MARK: - Content for the SDK

    func testTheCoresContentKeepsOneSignalsData() {
        let rendered = UNMutableNotificationContent()
        rendered.title = "Built"
        rendered.categoryIdentifier = "awesome"
        rendered.userInfo = [Definitions.NOTIFICATION_JSON: "{}", "custom": "mine"]
        let original = request(oneSignal).content
        let content = OneSignalContent.forOneSignal(rendered: rendered, original: original)
        XCTAssertEqual(content.title, "Built")
        XCTAssertEqual(content.categoryIdentifier, "awesome")
        XCTAssertEqual(content.userInfo["custom"] as? String, "mine", "the core's keys win")
        XCTAssertNotNil(content.userInfo["aps"])
        XCTAssertNil(content.userInfo["att"])
        XCTAssertNil(content.userInfo["buttons"])
        let osData = content.userInfo["os_data"] as? [String: Any]
        XCTAssertEqual(osData?["i"] as? String, "os-1")
        XCTAssertNil(osData?["att"])
        XCTAssertNil(osData?["buttons"])
    }

    func testAContentTheCoreDidntBuildIsTheSdks() {
        let original = request(oneSignal).content
        let content = OneSignalContent.forOneSignal(rendered: original, original: original)
        XCTAssertEqual(content.body, "raw")
        XCTAssertNotNil(content.userInfo["att"])
    }
}
