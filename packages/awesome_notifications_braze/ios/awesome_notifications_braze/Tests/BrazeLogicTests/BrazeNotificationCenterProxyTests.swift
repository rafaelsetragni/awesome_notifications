import UserNotifications
import XCTest
@testable import BrazeLogic
@testable import IosAwnCore

/// The proxy in front of the core's notification-center delegate: the core
/// keeps every event, Braze sees the Braze pushes (presented, opened, buttons).
final class BrazeNotificationCenterProxyTests: XCTestCase {

    private final class FakeBraze: BrazeNotificationHandling {
        var foreground: [String] = []
        var responses: [String] = []
        func isBrazeNotification(_ userInfo: [AnyHashable: Any]) -> Bool { userInfo["ab"] != nil }
        func handleForeground(_ notification: UNNotification) {
            foreground.append(notification.request.identifier)
        }
        func handleResponse(_ response: UNNotificationResponse) {
            responses.append(response.notification.request.identifier + "/" + response.actionIdentifier)
        }
    }

    private final class SilentDelegate: NSObject, UNUserNotificationCenterDelegate {}

    private let core = AwesomeNotifications.shared
    private var fake: FakeNotificationCenter { .shared }
    private var recorder: EventRecorder!
    private var proxy: BrazeNotificationCenterProxy!
    private var braze: FakeBraze!

    override func setUp() {
        super.setUp()
        FakeNotificationCenter.install()
        NotificationBuilderRegistry.shared.clearForTest()
        ChannelManager.shared.clearForTest()
        ChannelManager.shared.setChannel(["channelKey": "basic"])
        RemoteModelProviderRegistry.shared.clearForTest()
        CriticalAlertUtils.setCache(false)
        AppLifeCycle.current = .foreground
        core.forgetPreviousDelegateForTest()
        core.finishLaunching()
        recorder = EventRecorder()
        AwesomeEventsReceiver.shared.subscribe(listener: recorder)
        _ = LostEventsManager.shared.takeAll()
        core.setEventHandles(actionHandle: 1)
        fake.delegate = nil
        core.attachToNotificationCenter()
        proxy = BrazeNotificationCenterProxy()
        braze = FakeBraze()
    }

    override func tearDown() {
        AwesomeEventsReceiver.shared.unsubscribe(listener: recorder)
        core.forgetPreviousDelegateForTest()
        NotificationBuilderRegistry.shared.clearForTest()
        ChannelManager.shared.clearForTest()
        CriticalAlertUtils.clearCache()
        super.tearDown()
    }

    // MARK: - Helpers

    private var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }
    private var delegate: UNUserNotificationCenterDelegate { fake.delegate as! UNUserNotificationCenterDelegate }

    /// A notification the core built from a Braze push (the push's keys kept).
    private func brazeNotification(_ id: Int, buttons: [[String: Any]]? = nil) -> UNNotification {
        var model = EngineFixtures.model(id: id, buttons: buttons)
        model[NotificationBuilder.pushUserInfoKey] = [
            "aps": ["alert": ["title": "T", "body": "B"], "mutable-content": 1],
            "ab": ["c": "campaign"]]
        return FakeNotificationCenter.notification(
            EngineFixtures.request(model, trigger: FakeNotificationCenter.pushTrigger()))
    }

    private func present(_ notification: UNNotification) -> [UNNotificationPresentationOptions] {
        var answers: [UNNotificationPresentationOptions] = []
        delegate.userNotificationCenter?(center, willPresent: notification) { answers.append($0) }
        return answers
    }

    private func respond(_ notification: UNNotification, _ action: String = UNNotificationDefaultActionIdentifier) -> Int {
        var completed = 0
        delegate.userNotificationCenter?(
            center, didReceive: FakeNotificationCenter.response(notification, action: action)
        ) { completed += 1 }
        return completed
    }

    // MARK: - Installing

    func testItStandsInFrontOfTheCoreOnce() {
        proxy.install(on: center)
        XCTAssertTrue(fake.delegate === proxy)
        XCTAssertTrue(proxy.inner === core)
        proxy.install(on: center)
        XCTAssertTrue(proxy.inner === core, "installing again keeps the core behind")
    }

    // MARK: - Both plugins see the Braze pushes

    func testATapReachesTheCoreAndBraze() {
        proxy.install(on: center)
        proxy.attach(braze)
        XCTAssertEqual(respond(brazeNotification(1)), 1, "completed once, by the core")
        XCTAssertEqual(recorder.names, [Definitions.EVENT_DEFAULT_ACTION])
        XCTAssertEqual(braze.responses, ["1/" + UNNotificationDefaultActionIdentifier])
    }

    func testAButtonReachesTheCoreAndBraze() {
        proxy.install(on: center)
        proxy.attach(braze)
        let notification = brazeNotification(2, buttons: [["key": "ab_pb_accept", "label": "Accept"]])
        XCTAssertEqual(respond(notification, "ab_pb_accept"), 1)
        XCTAssertEqual(recorder.contents(of: Definitions.EVENT_DEFAULT_ACTION).first?["buttonKeyPressed"] as? String,
                       "ab_pb_accept")
        XCTAssertEqual(braze.responses, ["2/ab_pb_accept"])
    }

    func testAForegroundPushIsPresentedByTheCoreAndSeenByBraze() {
        proxy.install(on: center)
        proxy.attach(braze)
        XCTAssertEqual(present(brazeNotification(3)), [[.banner, .list, .sound, .badge]])
        XCTAssertEqual(recorder.names, [Definitions.EVENT_NOTIFICATION_DISPLAYED])
        XCTAssertEqual(braze.foreground, ["3"])
    }

    func testOtherNotificationsOnlyReachTheCore() {
        proxy.install(on: center)
        proxy.attach(braze)
        let local = FakeNotificationCenter.notification(EngineFixtures.request(EngineFixtures.model(id: 4)))
        XCTAssertEqual(respond(local), 1)
        XCTAssertEqual(present(local).count, 1)
        XCTAssertEqual(recorder.names, [Definitions.EVENT_DEFAULT_ACTION, Definitions.EVENT_NOTIFICATION_DISPLAYED])
        XCTAssertTrue(braze.responses.isEmpty)
        XCTAssertTrue(braze.foreground.isEmpty)
    }

    /// The core claims the center again (initialized after this package): it
    /// forwards the pushes' taps here, which hand them back; each is handled
    /// once by each plugin.
    func testWhenTheCoreClaimsTheCenterAgainNothingRunsTwice() {
        proxy.install(on: center)
        proxy.attach(braze)
        core.initialize(channels: [])
        XCTAssertTrue(fake.delegate === core)
        XCTAssertEqual(respond(brazeNotification(5)), 1)
        XCTAssertEqual(recorder.names, [Definitions.EVENT_DEFAULT_ACTION])
        XCTAssertEqual(braze.responses.count, 1)
        XCTAssertEqual(present(brazeNotification(6)).count, 1)
        XCTAssertEqual(braze.foreground, ["6"])
    }

    // MARK: - Before Braze starts

    func testResponsesWaitForBraze() {
        proxy.install(on: center)
        XCTAssertEqual(respond(brazeNotification(7)), 1)
        let local = FakeNotificationCenter.notification(EngineFixtures.request(EngineFixtures.model(id: 8)))
        XCTAssertEqual(respond(local), 1)
        XCTAssertEqual(present(brazeNotification(9)).count, 1)
        XCTAssertEqual(proxy.keptResponses, 1)
        XCTAssertEqual(recorder.names.filter { $0 == Definitions.EVENT_DEFAULT_ACTION }.count, 2,
                       "the core never waits")
        proxy.attach(braze)
        XCTAssertEqual(braze.responses, ["7/" + UNNotificationDefaultActionIdentifier])
        XCTAssertEqual(proxy.keptResponses, 0)
    }

    func testOnlyAFewResponsesAreKept() {
        proxy.install(on: center)
        for id in 10..<(10 + BrazeNotificationCenterProxy.maxPending + 3) {
            _ = respond(brazeNotification(id))
        }
        XCTAssertEqual(proxy.keptResponses, BrazeNotificationCenterProxy.maxPending)
    }

    // MARK: - Without a delegate behind

    func testWithoutADelegateBehindItCompletesItself() {
        fake.delegate = nil
        proxy.install(on: center)
        proxy.attach(braze)
        XCTAssertNil(proxy.inner)
        XCTAssertEqual(present(brazeNotification(30)), [BrazeNotificationCenterProxy.defaultPresentation])
        XCTAssertEqual(respond(brazeNotification(31)), 1)
        delegate.userNotificationCenter?(center, openSettingsFor: nil)
        XCTAssertEqual(braze.responses.count, 1)

        let silent = SilentDelegate()
        fake.delegate = silent
        let other = BrazeNotificationCenterProxy()
        other.install(on: center)
        XCTAssertEqual(present(brazeNotification(32)), [BrazeNotificationCenterProxy.defaultPresentation])
        XCTAssertEqual(respond(brazeNotification(33)), 1)
    }

    func testSettingsAndReentryGuards() {
        proxy.install(on: center)
        delegate.userNotificationCenter?(center, openSettingsFor: nil)
        XCTAssertTrue(proxy.begin("k"))
        XCTAssertFalse(proxy.begin("k"))
        proxy.end("k")
        XCTAssertTrue(proxy.begin("k"))
        proxy.end("k")

        // A callback coming back while it is forwarded is completed at once.
        XCTAssertTrue(proxy.begin("willPresent:40"))
        XCTAssertTrue(proxy.begin("didReceive:41:" + UNNotificationDefaultActionIdentifier))
        XCTAssertTrue(proxy.begin("openSettings"))
        let first = FakeNotificationCenter.notification(
            UNNotificationRequest(identifier: "40", content: UNMutableNotificationContent(), trigger: nil))
        let second = FakeNotificationCenter.notification(
            UNNotificationRequest(identifier: "41", content: UNMutableNotificationContent(), trigger: nil))
        XCTAssertEqual(present(first), [[]])
        XCTAssertEqual(respond(second), 1)
        delegate.userNotificationCenter?(center, openSettingsFor: nil)
        XCTAssertTrue(recorder.names.isEmpty)
    }

    // MARK: - Settings shared with the extension

    func testTheDefaultChannelIsShared() {
        let defaults = UserDefaults(suiteName: "awn.braze.tests.logic")!
        defaults.removePersistentDomain(forName: "awn.braze.tests.logic")
        BrazeSettings.defaults = defaults
        XCTAssertNil(BrazeSettings.defaultChannelKey)
        BrazeSettings.defaultChannelKey = "push"
        XCTAssertEqual(BrazeSettings.defaultChannelKey, "push")
        BrazeSettings.defaultChannelKey = " "
        XCTAssertNil(BrazeSettings.defaultChannelKey)
        defaults.set(" ", forKey: BrazeSettings.defaultChannelKeyName)
        XCTAssertNil(BrazeSettings.defaultChannelKey)
    }

    func testBrazeKeysBeforeTheSdk() {
        XCTAssertTrue(BrazePushParserCheck.looksLikeBraze(["ab": ["c": "x"]]))
        XCTAssertFalse(BrazePushParserCheck.looksLikeBraze(["ab": "x"]))
    }
}
