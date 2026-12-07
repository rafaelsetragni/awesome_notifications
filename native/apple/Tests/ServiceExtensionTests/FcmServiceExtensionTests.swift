import UserNotifications
import XCTest
@testable import AwesomeNotificationsFcmExtension
@testable import IosAwnCore

/// The 0.12-named FCM service extension and the push → model provider.
final class FcmServiceExtensionTests: XCTestCase {

    override func setUp() {
        super.setUp()
        FakeNotificationCenter.install()
        RemoteModelProviderRegistry.shared.clearForTest()
        NotificationBuilderRegistry.shared.clearForTest()
        AwesomeServiceExtension.resetAddOnsForTest()
        CriticalAlertUtils.setCache(false)
        FcmIdempotency.forgetAll(scope: FcmIdempotency.extensionScope)
        _ = LostEventsManager.shared.takeAll()
    }

    override func tearDown() {
        RemoteModelProviderRegistry.shared.clearForTest()
        NotificationBuilderRegistry.shared.clearForTest()
        CriticalAlertUtils.clearCache()
        super.tearDown()
    }

    private func request(_ userInfo: [String: Any]) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "Original"
        content.userInfo = userInfo
        return UNNotificationRequest(identifier: "push", content: content, trigger: nil)
    }

    private func id(_ model: [String: Any]?) -> Int? {
        (model?[Definitions.NOTIFICATION_CONTENT] as? [String: Any])?[Definitions.NOTIFICATION_ID] as? Int
    }

    func testTheDartServiceExtensionHandlesFcmPushes() {
        let ext = DartAwesomeServiceExtension()
        var delivered: [UNNotificationContent] = []
        ext.didReceive(request([
            "content": "{\"id\":4,\"channelKey\":\"push\",\"title\":\"From the server\"}"
        ])) { delivered.append($0) }
        waitUntil("rendered") { delivered.count == 1 }
        XCTAssertEqual(delivered[0].title, "From the server")
        XCTAssertNotNil(delivered[0].userInfo[Definitions.NOTIFICATION_JSON])
        XCTAssertNotNil(delivered[0].userInfo["content"], "the push's own keys are kept")
        // registerAddOns registered the FCM provider.
        XCTAssertNotNil(RemoteModelProviderRegistry.shared.model(from: request(["content.title": "x"])))
    }

    func testTheIdComesFromTheContentOrTheTime() {
        let provider = FcmRemoteModelProvider()
        XCTAssertNil(provider.model(from: request(["orderId": "9"])), "not displayable")
        XCTAssertEqual(id(provider.model(from: request(["content": "{\"id\":12}"]))), 12)
        XCTAssertEqual(id(provider.model(from: request(["content.id": "13", "content.title": "Hi"]))), 13)

        // Without an id: one derived from the time, a positive 31-bit value.
        let before = Int(Date().timeIntervalSince1970 * 1000) & 0x7fffffff
        let derived = id(provider.model(from: request(["content.title": "Hi"])))
        let after = Int(Date().timeIntervalSince1970 * 1000) & 0x7fffffff
        XCTAssertNotNil(derived)
        XCTAssertGreaterThanOrEqual(derived ?? -1, 0)
        if before <= after {
            XCTAssertTrue((before...after).contains(derived ?? -1))
        }
        // A non-numeric flattened id also falls back to the time.
        XCTAssertNotNil(id(provider.model(from: request(["content.id": "abc", "content.title": "Hi"]))))
    }

    func testARepeatedPushIsShownWithNoEventsAgain() {
        RemoteModelProviderRegistry.shared.register(FcmRemoteModelProvider())
        let push = request([
            "gcm.message_id": "1234",
            "content": "{\"id\":21,\"channelKey\":\"push\",\"title\":\"Once\"}",
        ])
        XCTAssertEqual(AwesomeServiceExtension.render(push).title, "Once")
        XCTAssertEqual(LostEventsManager.shared.takeAll().map(\.eventType),
                       [Definitions.EVENT_NOTIFICATION_CREATED, Definitions.EVENT_NOTIFICATION_DISPLAYED])

        // iOS shows it again (only the filtering entitlement could drop it),
        // but nothing is told twice.
        XCTAssertEqual(AwesomeServiceExtension.render(push).title, "Once")
        XCTAssertTrue(LostEventsManager.shared.takeAll().isEmpty)

        // The sender's key wins over the message id.
        let keyed = request([
            "gcm.message_id": "5678",
            "idempotencyKey": "order-7",
            "content": "{\"id\":22,\"channelKey\":\"push\",\"title\":\"Order\"}",
        ])
        _ = AwesomeServiceExtension.render(keyed)
        XCTAssertEqual(LostEventsManager.shared.takeAll().count, 2)
        let resent = request([
            "gcm.message_id": "9999",
            "idempotencyKey": "order-7",
            "content": "{\"id\":22,\"channelKey\":\"push\",\"title\":\"Order\"}",
        ])
        _ = AwesomeServiceExtension.render(resent)
        XCTAssertTrue(LostEventsManager.shared.takeAll().isEmpty)
    }
}
