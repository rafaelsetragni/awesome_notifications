import UserNotifications
import XCTest
@testable import AwesomeNotificationsAirshipExtension
@testable import AwesomeNotificationsAirshipLogic
@testable import IosAwnCore

/// The service extension: Airship's extension first, then the core.
final class AwesomeAirshipServiceExtensionTests: XCTestCase {

    /// Airship's extension, answering when told to.
    final class ManualAirship: UNNotificationServiceExtension {
        var handler: ((UNNotificationContent) -> Void)?
        var expired = 0
        var change: ((UNMutableNotificationContent) -> Void)?
        var answerAtOnce = false

        override func didReceive(
            _ request: UNNotificationRequest,
            withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
        ) {
            handler = contentHandler
            if answerAtOnce { answer(request.content) }
        }

        func answer(_ content: UNNotificationContent) {
            let mutable = content.mutableCopy() as! UNMutableNotificationContent
            change?(mutable)
            handler?(mutable)
        }

        override func serviceExtensionTimeWillExpire() { expired += 1 }
    }

    final class TestExtension: AwesomeAirshipServiceExtension {
        let airship = ManualAirship()
        var useAirshipsOwn = false
        override func makeAirshipExtension() -> UNNotificationServiceExtension {
            useAirshipsOwn ? super.makeAirshipExtension() : airship
        }
    }

    override func setUp() {
        super.setUp()
        FakeNotificationCenter.install()
        RemoteModelProviderRegistry.shared.clearForTest()
        NotificationBuilderRegistry.shared.clearForTest()
        AwesomeServiceExtension.resetAddOnsForTest()
        CriticalAlertUtils.setCache(false)
        AirshipIdempotency.forgetAll()
        AirshipCategories.forgetAll()
        _ = LostEventsManager.shared.takeAll()
    }

    override func tearDown() {
        RemoteModelProviderRegistry.shared.clearForTest()
        NotificationBuilderRegistry.shared.clearForTest()
        CriticalAlertUtils.clearCache()
        AirshipIdempotency.forgetAll()
        AirshipCategories.forgetAll()
        super.tearDown()
    }

    private func request(_ userInfo: [String: Any], id: String = "push") -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "Original"
        content.body = "Body"
        content.userInfo = userInfo
        return UNNotificationRequest(identifier: id, content: content, trigger: nil)
    }

    private final class Delivered {
        private let lock = NSLock()
        private var contents: [UNNotificationContent] = []
        func add(_ content: UNNotificationContent) { lock.lock(); contents.append(content); lock.unlock() }
        var all: [UNNotificationContent] { lock.lock(); defer { lock.unlock() }; return contents }
    }

    func testAirshipsPushIsRebuiltByTheCoreAfterAirshipsExtension() {
        let ext = TestExtension()
        ext.airship.answerAtOnce = true
        ext.airship.change = { $0.title = "From Airship" }
        let delivered = Delivered()
        ext.didReceive(request(["_": "send-1", "com.urbanairship.metadata": "m"])) { delivered.add($0) }
        waitUntil("rendered") { delivered.all.count == 1 }
        let content = delivered.all[0]
        XCTAssertEqual(content.title, "From Airship")
        XCTAssertNotNil(content.userInfo[Definitions.NOTIFICATION_JSON])
        // Airship recognizes its push when it is opened.
        XCTAssertEqual(content.userInfo["_"] as? String, "send-1")
        XCTAssertEqual(content.userInfo["com.urbanairship.metadata"] as? String, "m")
        // The app is told once it listens.
        let events = LostEventsManager.shared.takeAll().map { $0.eventType }
        XCTAssertEqual(events, [Definitions.EVENT_NOTIFICATION_CREATED, Definitions.EVENT_NOTIFICATION_DISPLAYED])
        // Expiring afterwards changes nothing.
        ext.serviceExtensionTimeWillExpire()
        XCTAssertEqual(delivered.all.count, 1)
    }

    func testAirshipsButtonsAreShownAsTheCoresAndRemembered() {
        FakeNotificationCenter.shared.setNotificationCategories([UNNotificationCategory(
            identifier: "ua_yes_no",
            actions: [
                UNNotificationAction(identifier: "yes", title: "Yes", options: [.foreground]),
                UNNotificationAction(identifier: "no", title: "No", options: [])
            ],
            intentIdentifiers: [])])
        let ext = TestExtension()
        ext.airship.answerAtOnce = true
        let delivered = Delivered()
        ext.didReceive(request(["_": "s", "aps": ["category": "ua_yes_no"]])) { delivered.add($0) }
        waitUntil("rendered") { delivered.all.count == 1 }
        XCTAssertEqual(delivered.all[0].categoryIdentifier, "yes,no")
        let registered = FakeNotificationCenter.shared.read { $0.categories }
        XCTAssertTrue(registered.contains { $0.identifier == "yes,no" })
        XCTAssertEqual(AirshipCategories.remembered().map { $0.identifier }, ["yes,no"])
    }

    func testAnotherPushIsLeftToTheCore() {
        let ext = TestExtension()
        let delivered = Delivered()
        ext.didReceive(request(["other": "x"])) { delivered.add($0) }
        waitUntil("delivered") { delivered.all.count == 1 }
        XCTAssertEqual(delivered.all[0].title, "Original")
        XCTAssertNil(ext.airship.handler, "Airship's extension is not asked")
    }

    func testExpiringDuringAirshipsWorkShowsThePushAsItArrived() {
        let ext = TestExtension()
        let delivered = Delivered()
        ext.didReceive(request(["_": "s"])) { delivered.add($0) }
        ext.serviceExtensionTimeWillExpire()
        XCTAssertEqual(ext.airship.expired, 1)
        XCTAssertEqual(delivered.all.map { $0.title }, ["Original"])
        // Airship answering late changes nothing.
        ext.airship.answer(request(["_": "s"]).content)
        ext.serviceExtensionTimeWillExpire()
        XCTAssertEqual(delivered.all.count, 1)
    }

    func testExpiringDuringTheCoresWorkShowsAirshipsResult() {
        CriticalAlertUtils.setCache(nil)
        FakeNotificationCenter.shared.read { $0.holdSettings = true }
        let ext = TestExtension()
        ext.airship.change = { $0.title = "From Airship" }
        let delivered = Delivered()
        ext.didReceive(request(["_": "s"])) { delivered.add($0) }
        ext.airship.answer(request(["_": "s"]).content)
        ext.serviceExtensionTimeWillExpire()
        XCTAssertEqual(delivered.all.map { $0.title }, ["From Airship"])
        FakeNotificationCenter.shared.releaseSettings()
        XCTAssertEqual(delivered.all.count, 1)
    }

    func testAirshipsOwnExtensionLeavesAPushWithoutMediaAsItIs() {
        let ext = TestExtension()
        ext.useAirshipsOwn = true
        let delivered = Delivered()
        ext.didReceive(request(["_": "s", "com.urbanairship.metadata": "m"])) { delivered.add($0) }
        waitUntil("rendered") { delivered.all.count == 1 }
        XCTAssertEqual(delivered.all[0].title, "Original")
        XCTAssertNotNil(delivered.all[0].userInfo[Definitions.NOTIFICATION_JSON])
    }

    func testAirshipsOwnExtensionAddsTheMediaAndTexts() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("awn-airship-media-\(UUID().uuidString).png")
        try Data(base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!
            .write(to: url)
        let ext = TestExtension()
        ext.useAirshipsOwn = true
        let delivered = Delivered()
        ext.didReceive(request([
            "_": "s",
            "com.urbanairship.media_attachment": [
                "url": [url.absoluteString],
                "content": ["subtitle": "Airship's subtitle", "body": "Airship's body"]
            ]
        ])) { delivered.add($0) }
        waitUntil("rendered", timeout: 10) { delivered.all.count == 1 }
        let content = delivered.all[0]
        XCTAssertEqual(content.body, "Airship's body")
        XCTAssertEqual(content.subtitle, "Airship's subtitle")
        XCTAssertNotNil(content.userInfo[Definitions.NOTIFICATION_JSON])
        let payload = (try? JSONSerialization.jsonObject(
            with: Data((content.userInfo[Definitions.NOTIFICATION_JSON] as? String ?? "{}").utf8)))
            as? [String: Any]
        XCTAssertNotNil(payload)
        // The core shows no media of its own: Airship's download is kept.
        XCTAssertEqual(content.attachments.count, 1)
    }

    func testDropsTheCoresStateWhenReleased() {
        let ext = TestExtension()
        ext.serviceExtensionTimeWillExpire()
    }
}
