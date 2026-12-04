import IosAwnCore
import UserNotifications
import XCTest
@testable import OneSignalLogic

final class OneSignalServiceFlowTests: XCTestCase {

    private final class FakeWork: OneSignalExtensionWork {
        var received: [UNMutableNotificationContent] = []
        var expired = 0
        var holds = false
        var held: ((UNNotificationContent) -> Void)?

        func didReceive(
            _ request: UNNotificationRequest,
            content: UNMutableNotificationContent,
            handler: @escaping (UNNotificationContent) -> Void
        ) {
            received.append(content)
            content.badge = 3
            if holds { held = handler } else { handler(content) }
        }

        func willExpire(
            _ request: UNNotificationRequest, content: UNMutableNotificationContent
        ) -> UNMutableNotificationContent {
            expired += 1
            content.subtitle = "expired"
            return content
        }
    }

    private let work = FakeWork()
    private var delivered: [UNNotificationContent] = []

    private func request(oneSignal: Bool = true) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.body = "raw"
        content.userInfo = oneSignal ? ["custom": ["i": "os-1"], "att": ["a": "x"]] : ["k": "v"]
        return UNNotificationRequest(identifier: "r", content: content, trigger: nil)
    }

    private func flow(_ request: UNNotificationRequest) -> OneSignalServiceFlow {
        OneSignalServiceFlow(request: request, work: work, queue: DispatchQueue(label: "test")) {
            self.delivered.append($0)
        }
    }

    private func rendered() -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "Built"
        content.userInfo = [Definitions.NOTIFICATION_JSON: "{}"]
        return content
    }

    private func waitForDelivery(_ count: Int = 1) {
        let done = expectation(description: "delivered")
        DispatchQueue.global().async {
            while self.delivered.count < count { usleep(1000) }
            done.fulfill()
        }
        wait(for: [done], timeout: 2)
    }

    func testTheSdkWorksOnTheCoresContent() {
        let flow = flow(request())
        XCTAssertTrue(flow.isOneSignal)
        flow.rendered(rendered())
        waitForDelivery()
        XCTAssertEqual(work.received.single?.title, "Built")
        XCTAssertNil(work.received.single?.userInfo["att"])
        XCTAssertEqual(delivered.single?.badge, 3)
        // Once only.
        flow.expire()
        flow.rendered(rendered())
        XCTAssertEqual(delivered.count, 1)
    }

    func testOtherPushesSkipTheSdk() {
        let flow = flow(request(oneSignal: false))
        XCTAssertFalse(flow.isOneSignal)
        flow.rendered(rendered())
        XCTAssertEqual(delivered.single?.title, "Built")
        XCTAssertTrue(work.received.isEmpty)
    }

    func testTheExpiryDeliversTheContentInProgress() {
        work.holds = true
        let flow = flow(request())
        flow.rendered(rendered())
        let started = expectation(description: "sdk started")
        DispatchQueue.global().async {
            while self.work.held == nil { usleep(1000) }
            started.fulfill()
        }
        wait(for: [started], timeout: 2)
        flow.expire()
        XCTAssertEqual(delivered.single?.title, "Built")
        work.held?(UNMutableNotificationContent())
        XCTAssertEqual(delivered.count, 1)
    }

    func testAnExpiryBeforeTheRenderHasTheSdkAddItsButtons() {
        let flow = flow(request())
        flow.expire()
        flow.rendered(request().content)
        XCTAssertEqual(work.expired, 1)
        XCTAssertEqual(delivered.single?.subtitle, "expired")

        let other = self.flow(request(oneSignal: false))
        other.expire()
        other.rendered(rendered())
        XCTAssertEqual(work.expired, 1)
        XCTAssertEqual(delivered.count, 2)
    }
}

private extension Array {
    var single: Element? { count == 1 ? first : nil }
}
