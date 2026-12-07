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
        badge.forgetWorkingForTest()
        badge.readIcon = { self.icon }
        badge.writeIcon = { self.icon = $0; $1() }
    }

    /// The system applies the icon later: the working value answers meanwhile.
    func testEveryChangeCountsWhileTheIconIsLate() {
        var written: [(value: Int, confirm: () -> Void)] = []
        badge.writeIcon = { written.append(($0, $1)) } // not applied yet
        XCTAssertNil(call("setBadgeCount", 5))
        XCTAssertEqual(call("getBadgeCount") as? Int, 5)
        XCTAssertEqual((0..<3).map { _ in call("incBadgeCount") as? Int }, [6, 7, 8])
        XCTAssertEqual((0..<2).map { _ in call("decBadgeCount") as? Int }, [7, 6])
        XCTAssertNil(call("resetBadge"))
        XCTAssertEqual(written.map(\.value), [5, 6, 7, 8, 7, 6, 0])

        // An older write landing (or the icon still at the first 0) settles nothing.
        written[0].confirm()
        icon = 5
        XCTAssertEqual(call("getBadgeCount") as? Int, 0)
        // Confirmed, the icon not updated yet.
        written[6].confirm()
        XCTAssertEqual(call("getBadgeCount") as? Int, 0)
        icon = 0
        XCTAssertEqual(call("getBadgeCount") as? Int, 0)
        // Settled: what the system shows (a push, for instance) is the count at once.
        icon = 9
        XCTAssertEqual(call("getBadgeCount") as? Int, 9)
        XCTAssertEqual(call("incBadgeCount") as? Int, 10)
    }

    func testTheSystemsValueWinsWhenTheWriteNeverShows() {
        var time = Date()
        badge.now = { time }
        badge.writeIcon = { _, _ in } // refused, never confirmed
        XCTAssertNil(call("setBadgeCount", 5))
        XCTAssertEqual(call("getBadgeCount") as? Int, 5)
        time += BadgeManager.settleTime
        XCTAssertEqual(call("getBadgeCount") as? Int, 0)
    }

    override func tearDown() {
        badge.readIcon = nil
        badge.writeIcon = nil
        badge.forgetWorkingForTest()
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
