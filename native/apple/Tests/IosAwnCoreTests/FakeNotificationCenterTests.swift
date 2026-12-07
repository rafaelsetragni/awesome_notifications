import XCTest
import ObjectiveC
import UserNotifications

/// The fake center is compiled into several test targets, which Xcode 26 runs
/// in one process, sorted by class name across targets. Each `install()` must
/// take the route back, or the core talks to another target's fake.
final class FakeNotificationCenterTests: XCTestCase {

    func testInstallTakesTheRouteBackFromAnotherFake() {
        // This target's tests already ran; then another target's fake took the route.
        FakeNotificationCenter.install()
        let other = NSObject()
        let method = class_getClassMethod(
            UNUserNotificationCenter.self, NSSelectorFromString("currentNotificationCenter"))!
        let block: @convention(block) (AnyObject) -> AnyObject = { _ in other }
        method_setImplementation(method, imp_implementationWithBlock(block))
        XCTAssertTrue((UNUserNotificationCenter.current() as AnyObject) === other)

        FakeNotificationCenter.install()

        XCTAssertTrue((UNUserNotificationCenter.current() as AnyObject) === FakeNotificationCenter.shared)
    }
}
