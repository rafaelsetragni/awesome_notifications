import UserNotifications
import XCTest
@testable import IosAwnCore

/// The 0.12.1 badge counter: the five calls, and the badge a notification sets.
final class BadgeTests: XCTestCase {

    private let store = UserDefaults(suiteName: "awn.badge.tests")!
    private let badge = BadgeManager.shared
    private let builder = NotificationBuilder()
    private var icon = 0

    override func setUp() {
        super.setUp()
        store.removePersistentDomain(forName: "awn.badge.tests")
        AwesomeAppGroup.shared.useForTest(store)
        ChannelManager.shared.clearForTest()
        badge.readIcon = { self.icon }
        badge.writeIcon = { self.icon = $0 }
    }

    override func tearDown() {
        badge.readIcon = nil
        badge.writeIcon = nil
        ChannelManager.shared.clearForTest()
        super.tearDown()
    }

    private func call(_ method: String, _ arguments: Any? = nil) -> Any? {
        var answer: Any?
        XCTAssertTrue(AwesomeMethodRouter.shared.handle(method: method, arguments: arguments) { answer = $0 })
        return answer
    }

    private func content(_ extra: [String: Any], channel: String = "badged") -> UNMutableNotificationContent? {
        var content: [String: Any] = ["id": 1, "channelKey": channel, "title": "T"]
        content.merge(extra) { $1 }
        return builder.createNotificationContent(fromModel: ["content": content])?.content
    }

    func testTheFiveCallsMoveTheIcon() {
        XCTAssertEqual(call("getBadgeCount") as? Int, 0)
        XCTAssertNil(call("setBadgeCount", 5))
        XCTAssertEqual(icon, 5)
        XCTAssertEqual(call("incBadgeCount") as? Int, 6)
        XCTAssertEqual(call("decBadgeCount") as? Int, 5)
        XCTAssertNil(call("resetBadge"))
        XCTAssertEqual(icon, 0)
        XCTAssertEqual(call("decBadgeCount") as? Int, 0)
    }

    func testAnInvalidBadgeIsRejected() {
        let error = call("setBadgeCount", "x") as? AwesomeNotificationsException
        XCTAssertEqual(error?.code, "INVALID_ARGUMENTS")
        XCTAssertEqual(error?.detailedCode, "arguments.invalid.badge.value")
    }

    func testAChannelShowingBadgesAddsOnePerNotification() {
        ChannelManager.shared.setChannel(["channelKey": "badged", "channelShowBadge": true])
        ChannelManager.shared.setChannel(["channelKey": "plain", "channelShowBadge": false])
        XCTAssertEqual(content([:])?.badge, 1)
        XCTAssertEqual(content([:])?.badge, 2)
        XCTAssertNil(content([:], channel: "plain")?.badge)
    }

    func testTheContentBadgeIsTheNotificationsBadgeNeverNegative() {
        XCTAssertEqual(content(["badge": 7])?.badge, 7)
        XCTAssertEqual(content(["badge": -3])?.badge, 0)
    }

    func testWithoutAReadableIconTheStoredValueCounts() {
        badge.readIcon = nil
        XCTAssertEqual(content(["badge": 4])?.badge, 4)
        XCTAssertEqual(badge.count, 4)
        XCTAssertEqual(badge.increment(), 5)
    }

    func testTheStoredValueFollowsTheIcon() {
        icon = 8
        badge.sync()
        XCTAssertEqual(store.integer(forKey: BadgeManager.key), 8)
    }
}
