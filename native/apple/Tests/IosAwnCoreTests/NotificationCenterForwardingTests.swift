import XCTest
import UserNotifications
@testable import IosAwnCore

/// The notification-center delegate the core replaces (another plugin's, e.g.
/// firebase_messaging, or the app's) keeps receiving what isn't the core's,
/// and sees the pushes the core shows, without ever answering for them.
///
/// Named to run after `AwesomeNotificationsEngineTests`, whose first test needs
/// the launch phase unsettled.
final class NotificationCenterForwardingTests: XCTestCase {

    private let core = AwesomeNotifications.shared
    private var fake: FakeNotificationCenter { .shared }
    private var recorder: EventRecorder!

    /// A delegate set before the core. With [forwardsTo], it forwards to the
    /// delegate it replaced, as firebase_messaging does (its "original" one).
    private final class OtherDelegate: NSObject, UNUserNotificationCenterDelegate {
        weak var forwardsTo: UNUserNotificationCenterDelegate?
        var answer: UNNotificationPresentationOptions = [.list]
        var presented: [String] = []
        var responded: [String] = []
        var settingsOpened = 0

        func userNotificationCenter(
            _ center: UNUserNotificationCenter,
            willPresent notification: UNNotification,
            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
        ) {
            presented.append(notification.request.identifier)
            if let next = forwardsTo {
                next.userNotificationCenter?(center, willPresent: notification,
                                             withCompletionHandler: completionHandler)
            } else {
                completionHandler(answer)
            }
        }

        func userNotificationCenter(
            _ center: UNUserNotificationCenter,
            didReceive response: UNNotificationResponse,
            withCompletionHandler completionHandler: @escaping () -> Void
        ) {
            responded.append(response.notification.request.identifier)
            if let next = forwardsTo {
                next.userNotificationCenter?(center, didReceive: response,
                                             withCompletionHandler: completionHandler)
            } else {
                completionHandler()
            }
        }

        func userNotificationCenter(
            _ center: UNUserNotificationCenter, openSettingsFor notification: UNNotification?
        ) {
            settingsOpened += 1
            if let next = forwardsTo { next.userNotificationCenter?(center, openSettingsFor: notification) }
        }
    }

    /// A delegate implementing none of the callbacks.
    private final class SilentDelegate: NSObject, UNUserNotificationCenterDelegate {}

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

    /// The core replaces [other] as the center's delegate.
    private func replace(_ other: NSObject) {
        fake.delegate = other
        core.attachToNotificationCenter()
        XCTAssertTrue(fake.delegate === core)
    }

    /// Presents [notification] through the center's delegate, as the system does.
    private func present(_ notification: UNNotification) -> [UNNotificationPresentationOptions] {
        var answers: [UNNotificationPresentationOptions] = []
        let delegate = fake.delegate as! UNUserNotificationCenterDelegate
        delegate.userNotificationCenter?(
            UNUserNotificationCenter.current(), willPresent: notification
        ) { answers.append($0) }
        return answers
    }

    /// Delivers [response] through the center's delegate; returns how many
    /// times it was completed.
    private func respond(_ response: UNNotificationResponse) -> Int {
        var completed = 0
        let delegate = fake.delegate as! UNUserNotificationCenterDelegate
        delegate.userNotificationCenter?(
            UNUserNotificationCenter.current(), didReceive: response
        ) { completed += 1 }
        return completed
    }

    private func pushRequest(_ model: [String: Any]) -> UNNotificationRequest {
        return EngineFixtures.request(model, trigger: FakeNotificationCenter.pushTrigger())
    }

    /// A notification the core built from a push's payload in the app (no APNs
    /// trigger, the push's keys in its userInfo).
    private func builtFromPush(_ id: Int) -> UNNotification {
        var model = EngineFixtures.model(id: id)
        model[NotificationBuilder.pushUserInfoKey] = [
            "aps": ["content-available": 1], "gcm.message_id": "m\(id)"]
        return FakeNotificationCenter.notification(EngineFixtures.request(model))
    }

    // MARK: - Claiming the center

    func testTheCoreKeepsTheDelegateItReplaces() {
        let other = OtherDelegate()
        replace(other)
        // Claiming again (initialize after attach) keeps it.
        core.initialize(channels: [])
        XCTAssertTrue(fake.delegate === core)
        XCTAssertEqual(present(EngineFixtures.foreign()), [[.list]])
        XCTAssertEqual(other.presented, ["foreign"])
    }

    func testWithoutAPreviousDelegateNothingChanges() {
        core.attachToNotificationCenter()
        XCTAssertEqual(present(EngineFixtures.foreign()), [[.banner, .list, .sound, .badge]])
        XCTAssertEqual(respond(FakeNotificationCenter.response(EngineFixtures.foreign(), action: "x")), 1)
        XCTAssertTrue(recorder.names.isEmpty)
    }

    // MARK: - Foreign notifications

    func testAForeignNotificationIsPresentedByThePreviousDelegateOnce() {
        let other = OtherDelegate()
        other.answer = [.sound]
        replace(other)
        XCTAssertEqual(present(EngineFixtures.foreign()), [[.sound]])
        XCTAssertTrue(recorder.names.isEmpty)
    }

    func testAForeignResponseIsCompletedByThePreviousDelegateOnce() {
        let other = OtherDelegate()
        replace(other)
        let response = FakeNotificationCenter.response(
            EngineFixtures.foreign(), action: UNNotificationDefaultActionIdentifier)
        XCTAssertEqual(respond(response), 1)
        XCTAssertEqual(other.responded, ["foreign"])
        XCTAssertTrue(recorder.names.isEmpty)
    }

    func testAPreviousDelegateWithoutTheCallbacksLeavesThemToTheCore() {
        let other = SilentDelegate()
        replace(other)
        XCTAssertEqual(present(EngineFixtures.foreign()), [[.banner, .list, .sound, .badge]])
        XCTAssertEqual(respond(FakeNotificationCenter.response(EngineFixtures.foreign(), action: "x")), 1)
    }

    // MARK: - The core's notifications

    func testALocalNotificationOfTheCoreIsNotForwarded() {
        let other = OtherDelegate()
        replace(other)
        let notification = EngineFixtures.delivered(EngineFixtures.model(id: 70))
        XCTAssertEqual(present(notification), [[.banner, .list, .sound, .badge]])
        XCTAssertEqual(respond(FakeNotificationCenter.response(
            notification, action: UNNotificationDefaultActionIdentifier)), 1)
        XCTAssertTrue(other.presented.isEmpty)
        XCTAssertTrue(other.responded.isEmpty)
        XCTAssertEqual(recorder.names,
                       [Definitions.EVENT_NOTIFICATION_DISPLAYED, Definitions.EVENT_DEFAULT_ACTION])
    }

    func testAPushOfTheCoreIsPresentedByTheCoreAndSeenByThePreviousDelegate() {
        let other = OtherDelegate()
        other.answer = []
        replace(other)
        let push = FakeNotificationCenter.notification(pushRequest(EngineFixtures.model(id: 71)))
        // The core's answer only, once: the previous delegate's can't hide it.
        XCTAssertEqual(present(push), [[.banner, .list, .sound, .badge]])
        XCTAssertEqual(other.presented, ["71"])
        XCTAssertEqual(recorder.names, [Definitions.EVENT_NOTIFICATION_DISPLAYED])
    }

    func testATapOnAPushOfTheCoreReachesBoth() {
        let other = OtherDelegate()
        replace(other)
        let push = FakeNotificationCenter.notification(pushRequest(EngineFixtures.model(id: 72)))
        XCTAssertEqual(respond(FakeNotificationCenter.response(
            push, action: UNNotificationDefaultActionIdentifier)), 1)
        XCTAssertEqual(other.responded, ["72"])
        XCTAssertEqual(recorder.names, [Definitions.EVENT_DEFAULT_ACTION])
    }

    func testATapOnANotificationBuiltFromAPushReachesBoth() {
        let other = OtherDelegate()
        replace(other)
        let notification = builtFromPush(73)
        XCTAssertEqual(notification.request.content.userInfo["gcm.message_id"] as? String, "m73")
        XCTAssertEqual(respond(FakeNotificationCenter.response(
            notification, action: UNNotificationDefaultActionIdentifier)), 1)
        XCTAssertEqual(other.responded, ["73"])
        XCTAssertEqual(recorder.names, [Definitions.EVENT_DEFAULT_ACTION])
    }

    func testANotificationBuiltFromAPushIsNotPresentedToThePreviousDelegate() {
        // The previous delegate already had that push (as a remote notification).
        let other = OtherDelegate()
        replace(other)
        XCTAssertEqual(present(builtFromPush(74)), [[.banner, .list, .sound, .badge]])
        XCTAssertTrue(other.presented.isEmpty)
    }

    func testDismissingOrPressingAButtonOfAPushIsTheCoreOnly() {
        let other = OtherDelegate()
        replace(other)
        let push = FakeNotificationCenter.notification(pushRequest(EngineFixtures.model(id: 75)))
        XCTAssertEqual(respond(FakeNotificationCenter.response(
            push, action: UNNotificationDismissActionIdentifier)), 1)
        XCTAssertEqual(respond(FakeNotificationCenter.response(push, action: "reply")), 1)
        XCTAssertTrue(other.responded.isEmpty)
    }

    // MARK: - Delegates that forward back (no loop)

    func testAPreviousDelegateForwardingBackEndsTheChain() {
        // firebase_messaging replaced the core first (keeping it as its
        // original delegate), then the core claimed the center again.
        let other = OtherDelegate()
        other.forwardsTo = core
        replace(other)

        // Foreign: the previous delegate sees it, the core answers as before, once.
        XCTAssertEqual(present(EngineFixtures.foreign()), [[.banner, .list, .sound, .badge]])
        XCTAssertEqual(other.presented, ["foreign"])
        XCTAssertEqual(respond(FakeNotificationCenter.response(EngineFixtures.foreign(), action: "x")), 1)
        XCTAssertEqual(other.responded, ["foreign"])

        // The core's push: handled once, seen once.
        let push = FakeNotificationCenter.notification(pushRequest(EngineFixtures.model(id: 76)))
        XCTAssertEqual(present(push), [[.banner, .list, .sound, .badge]])
        XCTAssertEqual(respond(FakeNotificationCenter.response(
            push, action: UNNotificationDefaultActionIdentifier)), 1)
        XCTAssertEqual(other.presented, ["foreign", "76"])
        XCTAssertEqual(other.responded, ["foreign", "76"])
        XCTAssertEqual(recorder.names,
                       [Definitions.EVENT_NOTIFICATION_DISPLAYED, Definitions.EVENT_DEFAULT_ACTION])

        // Settings: forwarded once, not back.
        (fake.delegate as! UNUserNotificationCenterDelegate).userNotificationCenter?(
            UNUserNotificationCenter.current(), openSettingsFor: nil)
        XCTAssertEqual(other.settingsOpened, 1)
    }

    func testWhenThePreviousDelegateIsAboveTheCoreItIsNotCalledTwice() {
        // The previous delegate took the center back and forwards here.
        let other = OtherDelegate()
        other.forwardsTo = core
        replace(other)
        fake.delegate = other

        let push = FakeNotificationCenter.notification(pushRequest(EngineFixtures.model(id: 77)))
        XCTAssertEqual(present(push), [[.banner, .list, .sound, .badge]])
        XCTAssertEqual(respond(FakeNotificationCenter.response(
            push, action: UNNotificationDefaultActionIdentifier)), 1)
        XCTAssertEqual(other.presented, ["77"])
        XCTAssertEqual(other.responded, ["77"])
        XCTAssertEqual(present(EngineFixtures.foreign()), [[.banner, .list, .sound, .badge]])
        XCTAssertEqual(other.presented, ["77", "foreign"])
        (fake.delegate as! UNUserNotificationCenterDelegate).userNotificationCenter?(
            UNUserNotificationCenter.current(), openSettingsFor: nil)
        XCTAssertEqual(other.settingsOpened, 1)
    }

    func testOpenSettingsWithoutAPreviousDelegateDoesNothing() {
        core.attachToNotificationCenter()
        core.userNotificationCenter(UNUserNotificationCenter.current(), openSettingsFor: nil)
    }

    // MARK: - The push's keys

    func testThePushKeysAreKeptBesideTheCoresAndNotStored() {
        var model = EngineFixtures.model(id: 78)
        model[NotificationBuilder.pushUserInfoKey] = [
            "gcm.message_id": "m78", Definitions.NOTIFICATION_JSON: "not this one"]
        let built = try! NotificationBuilder().build(model: model)!
        XCTAssertEqual(built.content.userInfo["gcm.message_id"] as? String, "m78")
        XCTAssertNotEqual(built.content.userInfo[Definitions.NOTIFICATION_JSON] as? String, "not this one")
        XCTAssertNil(built.model[NotificationBuilder.pushUserInfoKey])
        let stored = NotificationBuilder().notificationModel(fromUserInfo: built.content.userInfo)
        XCTAssertNil(stored?[NotificationBuilder.pushUserInfoKey])
    }
}
