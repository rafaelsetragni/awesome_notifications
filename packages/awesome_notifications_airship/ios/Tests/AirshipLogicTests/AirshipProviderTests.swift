import UserNotifications
import XCTest
@testable import AwesomeNotificationsAirshipLogic
@testable import IosAwnCore

/// The service extension's provider, the idempotency, the categories kept
/// beside Airship's and what the shown notification keeps from the push.
final class AirshipProviderTests: XCTestCase {

    private var defaults: UserDefaults!
    private let suite = "awn.airship.tests"

    override func setUp() {
        super.setUp()
        FakeNotificationCenter.install()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        RemoteModelProviderRegistry.shared.clearForTest()
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        RemoteModelProviderRegistry.shared.clearForTest()
        super.tearDown()
    }

    private func request(_ userInfo: [String: Any], title: String = "Hello") -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.userInfo = userInfo
        return UNNotificationRequest(identifier: "push-1", content: content, trigger: nil)
    }

    private let yesNo = UNNotificationCategory(
        identifier: "ua_yes_no",
        actions: [UNNotificationAction(identifier: "yes", title: "Yes", options: [.foreground])],
        intentIdentifiers: [])

    // MARK: - Provider

    func testOnlyAirshipsPushesWithSomethingToShow() {
        let provider = AirshipRemoteModelProvider(categoryOf: { _ in nil }, defaults: defaults)
        XCTAssertNil(provider.model(from: request(["gcm.message_id": "1"])))
        XCTAssertNil(provider.model(from: request(["_": "s"], title: "")))
    }

    func testBuildsTheModelWithAirshipsButtonsAndKeys() {
        var asked: [String] = []
        let provider = AirshipRemoteModelProvider(
            categoryOf: { asked.append($0); return $0 == "ua_yes_no" ? self.yesNo : nil },
            defaults: defaults,
            clock: { Date(timeIntervalSince1970: 0) })
        let userInfo: [String: Any] = ["_": "send-1", "aps": ["category": "ua_yes_no"]]
        let model = provider.model(from: request(userInfo))!
        XCTAssertEqual(asked, ["ua_yes_no"])
        let content = model["content"] as! [String: Any]
        XCTAssertEqual(content["title"] as? String, "Hello")
        XCTAssertEqual(content["id"] as? Int, AirshipPushParser.notificationId(for: "push-1"))
        XCTAssertEqual(content["createdDate"] as? String, "1970-01-01 00:00:00")
        XCTAssertEqual((model["actionButtons"] as? [[String: Any]])?.first?["key"] as? String, "yes")
        let kept = model[NotificationBuilder.pushUserInfoKey] as? [String: Any]
        XCTAssertEqual(kept?["_"] as? String, "send-1")
        XCTAssertNil(model[AwesomeServiceExtension.repeatedPushKey])

        // The same push again: shown, with no events again.
        let repeated = provider.model(from: request(userInfo))!
        XCTAssertEqual(repeated[AwesomeServiceExtension.repeatedPushKey] as? Bool, true)
    }

    func testAPushWithoutCategoryHasNoButtons() {
        let provider = AirshipRemoteModelProvider(
            categoryOf: { _ in XCTFail("not asked"); return nil }, defaults: defaults)
        XCTAssertNil(provider.model(from: request(["_": "s"]))?["actionButtons"])
    }

    func testTheDefaultProviderReadsTheRegisteredCategories() {
        FakeNotificationCenter.shared.setNotificationCategories([yesNo])
        let model = AirshipRemoteModelProvider(defaults: defaults)
            .model(from: request(["_": "s", "aps": ["category": "ua_yes_no"]]))
        XCTAssertEqual((model?["actionButtons"] as? [[String: Any]])?.count, 1)
    }

    func testRegisterAddsTheProviderOnce() {
        AwesomeAirshipExtension.register()
        AwesomeAirshipExtension.register()
        XCTAssertNotNil(RemoteModelProviderRegistry.shared.model(from: request(["com.urbanairship.metadata": "m"])))
        XCTAssertNil(RemoteModelProviderRegistry.shared.model(from: request(["other": "x"])))
    }

    func testReadsOnlyTheTextKeysOfTheUserInfo() {
        let content = UNMutableNotificationContent()
        content.userInfo = ["a": 1, 2: "b"]
        XCTAssertEqual(AirshipRemoteModelProvider.userInfo(of: content).keys.sorted(), ["a"])
    }

    // MARK: - Idempotency

    func testAKeyIsReceivedOnce() {
        XCTAssertFalse(AirshipIdempotency.isDuplicate("a", defaults: defaults))
        XCTAssertTrue(AirshipIdempotency.isDuplicate("a", defaults: defaults))
        XCTAssertFalse(AirshipIdempotency.isDuplicate(nil, defaults: defaults))
        XCTAssertFalse(AirshipIdempotency.isDuplicate("", defaults: defaults))
        AirshipIdempotency.forgetAll(defaults: defaults)
        XCTAssertFalse(AirshipIdempotency.isDuplicate("a", defaults: defaults))
    }

    func testKeepsTheLastKeysOnly() {
        for i in 0...AirshipIdempotency.capacity {
            _ = AirshipIdempotency.isDuplicate("k\(i)", defaults: defaults)
        }
        XCTAssertFalse(AirshipIdempotency.isDuplicate("k0", defaults: defaults))
        XCTAssertTrue(AirshipIdempotency.isDuplicate("k\(AirshipIdempotency.capacity)", defaults: defaults))
    }

    func testTheAppGroupIsTheDefaultStore() {
        XCTAssertNotNil(AirshipIdempotency.store(nil))
        XCTAssertNotNil(AirshipCategories.store(nil))
    }

    // MARK: - Categories

    private func category(_ id: String, _ title: String = "T") -> UNNotificationCategory {
        UNNotificationCategory(
            identifier: id,
            actions: [UNNotificationAction(identifier: "a", title: title, options: [])],
            intentIdentifiers: [],
            options: [.customDismissAction])
    }

    func testRemembersTheCoresCategories() {
        AirshipCategories.remember(category("a,b"), defaults: defaults)
        AirshipCategories.remember(category("c", "first"), defaults: defaults)
        AirshipCategories.remember(category("c", "second"), defaults: defaults)
        let kept = AirshipCategories.remembered(defaults: defaults)
        XCTAssertEqual(kept.map { $0.identifier }, ["a,b", "c"])
        XCTAssertEqual(kept[1].actions.first?.title, "second")
        XCTAssertTrue(kept[1].options.contains(.customDismissAction))
        AirshipCategories.forgetAll(defaults: defaults)
        XCTAssertTrue(AirshipCategories.remembered(defaults: defaults).isEmpty)
    }

    func testKeepsTheLastCategoriesOnly() {
        for i in 0...AirshipCategories.capacity {
            AirshipCategories.remember(category("c\(i)"), defaults: defaults)
        }
        let kept = AirshipCategories.remembered(defaults: defaults)
        XCTAssertEqual(kept.count, AirshipCategories.capacity)
        XCTAssertEqual(kept.first?.identifier, "c1")
    }

    func testACorruptStoreIsEmpty() {
        XCTAssertTrue(AirshipCategories.decode(nil).isEmpty)
        XCTAssertTrue(AirshipCategories.decode(Data("x".utf8)).isEmpty)
    }

    func testRemembersARegisteredCategoryById() {
        FakeNotificationCenter.shared.setNotificationCategories([category("yes,no")])
        XCTAssertEqual(AirshipCategories.registered("yes,no")?.identifier, "yes,no")
        XCTAssertNil(AirshipCategories.registered("other"))
        AirshipCategories.remember("yes,no", defaults: defaults)
        AirshipCategories.remember("other", defaults: defaults)
        AirshipCategories.remember(Definitions.DEFAULT_CATEGORY_IDENTIFIER, defaults: defaults)
        XCTAssertEqual(AirshipCategories.remembered(defaults: defaults).map { $0.identifier }, ["yes,no"])
    }

    func testAdoptsTheCategoriesAirshipDoesntHave() {
        let adopted = AirshipCategories.toAdopt(
            registered: [category("core", "registered"), category("ua_yes_no")],
            remembered: [category("core", "remembered"), category("old")],
            airship: [category("ua_yes_no")])
        XCTAssertEqual(Set(adopted.map { $0.identifier }), ["core", "old"])
        XCTAssertEqual(adopted.first { $0.identifier == "core" }?.actions.first?.title, "registered")

        let merged = AirshipCategories.merging([category("core", "stale"), category("mine")], adopted)
        XCTAssertEqual(Set(merged.map { $0.identifier }), ["core", "old", "mine"])
        XCTAssertEqual(merged.first { $0.identifier == "core" }?.actions.first?.title, "registered")
    }

    // MARK: - Merger

    private func built(_ title: String = "Built") -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.userInfo = [Definitions.NOTIFICATION_JSON: "{}"]
        return content
    }

    private func attachment() throws -> UNNotificationAttachment {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("awn-airship-\(UUID().uuidString).png")
        // A 1x1 PNG.
        let png = Data(base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!
        try png.write(to: url)
        return try UNNotificationAttachment(identifier: "media", url: url)
    }

    func testKeepsWhatAirshipsExtensionAdded() throws {
        let push = UNMutableNotificationContent()
        push.subtitle = "Sub"
        push.sound = .default
        push.userInfo = ["_": "s", "aps": ["sound": "chime.caf"]]
        push.attachments = [try attachment()]
        let merged = AirshipContentMerger.merge(built: built(), push: push)
        XCTAssertEqual(merged.title, "Built")
        XCTAssertEqual(merged.subtitle, "Sub")
        XCTAssertEqual(merged.attachments.count, 1)
        XCTAssertNotNil(merged.sound)
    }

    func testTheCoresNotificationKeepsItsOwn() throws {
        let push = UNMutableNotificationContent()
        push.subtitle = "Sub"
        push.userInfo = ["_": "s"]
        push.attachments = [try attachment()]
        let own = built()
        own.subtitle = "Own"
        own.attachments = [try attachment(), try attachment()]
        let merged = AirshipContentMerger.merge(built: own, push: push)
        XCTAssertEqual(merged.subtitle, "Own")
        XCTAssertEqual(merged.attachments.count, 2)
        XCTAssertNil(merged.sound)
    }

    func testAPushNotRebuiltIsShownAsItIs() {
        let push = UNMutableNotificationContent()
        push.title = "Push"
        XCTAssertTrue(AirshipContentMerger.merge(built: push, push: push) === push)
        let other = UNMutableNotificationContent()
        other.title = "Other"
        XCTAssertEqual(AirshipContentMerger.merge(built: other, push: push).title, "Other")
    }
}
