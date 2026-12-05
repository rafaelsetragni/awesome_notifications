import XCTest
@testable import IosAwnCore

/// 0.12.1 `LifeCycleManager`: the app keeps its lifecycle in the App Group, and
/// its Notification Service Extension stamps the pushes it builds with it.
final class AppLifeCycleSharingTests: XCTestCase {

    private var previous: NotificationLifeCycle = .foreground
    private let processCheck = AppLifeCycle.isProcessAlive

    override func setUp() {
        super.setUp()
        previous = AppLifeCycle.current
        AwesomeAppGroup.shared.remove(forKey: AppLifeCycle.sharedKey)
    }

    override func tearDown() {
        AppLifeCycle.isProcessAlive = processCheck
        AppLifeCycle.readsShared = false
        AppLifeCycle.current = previous
        super.tearDown()
    }

    func testTheExtensionReadsTheAppsLifecycle() {
        AppLifeCycle.current = .background
        AppLifeCycle.readsShared = true
        XCTAssertEqual(AppLifeCycle.current, .background)

        AppLifeCycle.readsShared = false
        AppLifeCycle.current = .foreground
        AppLifeCycle.readsShared = true
        XCTAssertEqual(AppLifeCycle.current, .foreground)
    }

    func testTheExtensionAloneReadsTerminated() {
        AppLifeCycle.readsShared = true
        XCTAssertEqual(AppLifeCycle.current, .terminated)
    }

    func testTheExtensionDoesNotOverwriteTheApps() {
        AppLifeCycle.current = .background
        AppLifeCycle.readsShared = true
        AppLifeCycle.current = .foreground
        XCTAssertEqual(AppLifeCycle.current, .background)
    }

    /// Closed from the app switcher, the app is never told: its process is gone.
    func testTheAppsLifecycleIsTerminatedOnceItsProcessIsGone() {
        AppLifeCycle.current = .background
        AppLifeCycle.readsShared = true
        var asked: Int32?
        AppLifeCycle.isProcessAlive = { asked = $0; return false }
        XCTAssertEqual(AppLifeCycle.current, .terminated)
        XCTAssertEqual(asked, ProcessInfo.processInfo.processIdentifier)

        AppLifeCycle.isProcessAlive = { _ in true }
        XCTAssertEqual(AppLifeCycle.current, .background)
    }

    /// A value saved without the app's process (an older version) is read as is.
    func testAValueWithoutTheProcessIsReadAsIs() {
        AwesomeAppGroup.shared.set(["Background"], forKey: AppLifeCycle.sharedKey)
        AppLifeCycle.readsShared = true
        AppLifeCycle.isProcessAlive = { _ in false }
        XCTAssertEqual(AppLifeCycle.current, .background)
    }

    func testTheProcessCheckTellsALiveProcessFromAMissingOne() {
        XCTAssertTrue(AppLifeCycle.isProcessAlive(ProcessInfo.processInfo.processIdentifier))
        XCTAssertFalse(AppLifeCycle.isProcessAlive(Int32.max))
    }
}
