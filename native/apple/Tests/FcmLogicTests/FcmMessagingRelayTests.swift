import XCTest
@testable import FcmLogic

/// Firebase Messaging has one delegate: the relay shares it with the one it
/// replaces (e.g. firebase_messaging's), so both get every token.
final class FcmMessagingRelayTests: XCTestCase {

    /// A Messaging delegate set before the plugin's (as firebase_messaging's).
    private final class PreviousDelegate: NSObject {
        var tokens: [String?] = []
        var registrations: [String] = []

        @objc(messaging:didReceiveRegistrationToken:)
        func messaging(_ messaging: AnyObject, didReceiveRegistrationToken token: String?) {
            tokens.append(token)
        }

        @objc(messaging:didReceiveRegistration:)
        func messaging(_ messaging: AnyObject, didReceiveRegistration installationId: String) {
            registrations.append(installationId)
        }
    }

    private var received: [String?] = []
    private lazy var relay = FcmMessagingRelay { [unowned self] in self.received.append($0) }

    func testTheTokenReachesThePluginAndTheReplacedDelegate() {
        let previous = PreviousDelegate()
        XCTAssertTrue(relay.replacing(previous) === relay)
        XCTAssertTrue(relay.previous === previous)
        relay.messaging(NSObject(), didReceiveRegistrationToken: "t1")
        XCTAssertEqual(received, ["t1"])
        XCTAssertEqual(previous.tokens, ["t1"])
    }

    func testAloneTheTokenOnlyReachesThePlugin() {
        _ = relay.replacing(nil)
        relay.messaging(NSObject(), didReceiveRegistrationToken: nil)
        XCTAssertEqual(received, [nil])
        XCTAssertFalse(relay.responds(to: NSSelectorFromString("messaging:didReceiveRegistration:")))
        XCTAssertNil(relay.forwardingTarget(for: NSSelectorFromString("messaging:didReceiveRegistration:")))
    }

    func testReplacingItselfKeepsThePreviousDelegate() {
        let previous = PreviousDelegate()
        _ = relay.replacing(previous)
        _ = relay.replacing(relay)
        XCTAssertTrue(relay.previous === previous)
        relay.messaging(NSObject(), didReceiveRegistrationToken: "t2")
        XCTAssertEqual(previous.tokens, ["t2"])
    }

    func testAPreviousDelegateWithoutTheTokenCallbackIsSkipped() {
        let previous = NSObject()
        _ = relay.replacing(previous)
        relay.messaging(NSObject(), didReceiveRegistrationToken: "t3")
        XCTAssertEqual(received, ["t3"])
    }

    func testTheOtherCallbacksGoToTheReplacedDelegate() {
        let previous = PreviousDelegate()
        _ = relay.replacing(previous)
        let selector = NSSelectorFromString("messaging:didReceiveRegistration:")
        XCTAssertTrue(relay.responds(to: selector))
        XCTAssertTrue(relay.forwardingTarget(for: selector) as AnyObject === previous)
        _ = relay.perform(selector, with: NSObject(), with: "fid")
        XCTAssertEqual(previous.registrations, ["fid"])
        XCTAssertTrue(relay.responds(to: FcmMessagingRelay.tokenSelector))
    }

    func testTheRefreshNotificationOnlyCountsWhenAnotherDelegateTookOver() {
        relay.tokenRefreshed("t4", currentDelegate: relay)
        XCTAssertTrue(received.isEmpty, "as the delegate it already had it")
        relay.tokenRefreshed("t5", currentDelegate: PreviousDelegate())
        relay.tokenRefreshed("t6", currentDelegate: nil)
        XCTAssertEqual(received, ["t5", "t6"])
    }
}
