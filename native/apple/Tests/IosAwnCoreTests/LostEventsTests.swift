import UserNotifications
import XCTest
@testable import IosAwnCore

/// The App Group the app shares with its Notification Service Extension (0.12):
/// its name, the channels the extension reads there, and the created / displayed
/// events the extension keeps there until the app's listeners are set.
final class LostEventsTests: XCTestCase {

    private let core = AwesomeNotifications.shared
    private let builder = NotificationBuilder()
    private var recorder: EventRecorder!
    private let store = UserDefaults(suiteName: "awn.lostEvents.tests")!

    private final class Provider: RemoteModelProvider {
        let answer: [String: Any]?
        init(_ answer: [String: Any]?) { self.answer = answer }
        func model(from request: UNNotificationRequest) -> [String: Any]? { answer }
    }

    override func setUp() {
        super.setUp()
        FakeNotificationCenter.install()
        store.removePersistentDomain(forName: "awn.lostEvents.tests")
        AwesomeAppGroup.shared.useForTest(store)
        NotificationBuilderRegistry.shared.clearForTest()
        RemoteModelProviderRegistry.shared.clearForTest()
        ChannelManager.shared.clearForTest()
        CriticalAlertUtils.setCache(false)
        AppLifeCycle.current = .foreground
        recorder = EventRecorder()
        AwesomeEventsReceiver.shared.subscribe(listener: recorder)
    }

    override func tearDown() {
        AwesomeEventsReceiver.shared.unsubscribe(listener: recorder)
        RemoteModelProviderRegistry.shared.clearForTest()
        NotificationBuilderRegistry.shared.clearForTest()
        ChannelManager.shared.clearForTest()
        CriticalAlertUtils.clearCache()
        core.setEventHandles(actionHandle: 0) // listeners unset again
        _ = LostEventsManager.shared.takeAll()
        super.tearDown()
    }

    // MARK: - App Group name (as 0.12)

    func testTheGroupNameIsTheFixedOneOrTheOneGeneratedFromTheAppBundle() {
        XCTAssertEqual(AwesomeAppGroup.groupName(
            infoDictionary: ["AwnAppGroupName": "group.my.fixed"],
            bundleIdentifier: "me.carda.app", bundlePath: "/x/Runner.app"), "group.my.fixed")
        XCTAssertEqual(AwesomeAppGroup.groupName(
            infoDictionary: [:], bundleIdentifier: "me.carda.app", bundlePath: "/x/Runner.app"),
            "group.awn.5e6b176b")
        // The extension (bundle id = app's + one component) gets the app's name.
        XCTAssertEqual(AwesomeAppGroup.groupName(
            infoDictionary: nil, bundleIdentifier: "me.carda.app.NotificationService",
            bundlePath: "/x/Runner.app/PlugIns/NotificationService.appex"),
            "group.awn.5e6b176b")
    }

    // MARK: - Channels

    func testTheChannelsAreKeptInTheGroupForTheExtension() {
        ChannelManager.shared.setChannel([
            Definitions.NOTIFICATION_CHANNEL_KEY: "push",
            Definitions.NOTIFICATION_CHANNEL_NAME: "Push",
            "soundSource": NSNull()
        ])
        let stored = AwesomeAppGroup.shared.value(forKey: "awn.channels") as? [String: [String: Any]]
        XCTAssertEqual(stored?["push"]?[Definitions.NOTIFICATION_CHANNEL_NAME] as? String, "Push")

        // Another process (the extension) finds them there.
        ChannelManager.shared.clearForTest()
        AwesomeAppGroup.shared.set(
            ["news": [Definitions.NOTIFICATION_CHANNEL_KEY: "news",
                      Definitions.NOTIFICATION_CHANNEL_NAME: "News"]],
            forKey: "awn.channels")
        XCTAssertEqual(ChannelManager.shared.channel(forKey: "news")?[
            Definitions.NOTIFICATION_CHANNEL_NAME] as? String, "News")
        XCTAssertNil(ChannelManager.shared.channel(forKey: "missing"))
    }

    // MARK: - Events the extension keeps

    private let payload = ["message_id": "flow_42", "screen": "home"]

    private func pushModel(id: Int) -> [String: Any] {
        EngineFixtures.model(id: id, content: [
            Definitions.NOTIFICATION_PAYLOAD: payload,
            // As the FCM parser stamps a push (date, source and lifecycle together).
            Definitions.NOTIFICATION_CREATED_DATE: "2026-11-28 12:00:00",
            Definitions.NOTIFICATION_CREATED_SOURCE: "Firebase",
            Definitions.NOTIFICATION_CREATED_LIFECYCLE: "Terminated"
        ])
    }

    /// The extension rebuilds a push: what iOS then shows.
    private func renderInExtension(id: Int) -> UNNotification {
        RemoteModelProviderRegistry.shared.register(Provider(pushModel(id: id)))
        let original = UNMutableNotificationContent()
        original.title = "Original"
        let rendered = AwesomeServiceExtension.render(
            UNNotificationRequest(identifier: "push", content: original, trigger: nil))
        RemoteModelProviderRegistry.shared.clearForTest()
        return FakeNotificationCenter.notification(
            UNNotificationRequest(identifier: String(id), content: rendered, trigger: nil))
    }

    private func payloads(_ name: String) -> [[String: String]] {
        recorder.events.filter { $0.name == name }
            .map { $0.data[Definitions.NOTIFICATION_PAYLOAD] as? [String: String] ?? [:] }
    }

    func testTheExtensionsEventsReachTheListenersOnceSet() {
        _ = renderInExtension(id: 301)
        // Kept until the app sets its listeners.
        core.recoverLostEvents()
        core.setEventHandles(actionHandle: 0)
        XCTAssertTrue(recorder.events.isEmpty)

        core.setEventHandles(actionHandle: 7)
        XCTAssertEqual(recorder.names, [
            Definitions.EVENT_NOTIFICATION_CREATED, Definitions.EVENT_NOTIFICATION_DISPLAYED])
        XCTAssertEqual(payloads(Definitions.EVENT_NOTIFICATION_CREATED), [payload])
        XCTAssertEqual(payloads(Definitions.EVENT_NOTIFICATION_DISPLAYED), [payload])
        XCTAssertEqual(recorder.events[0].data[Definitions.NOTIFICATION_CREATED_SOURCE] as? String,
                       "Firebase")

        // Delivered once.
        recorder.clear()
        core.recoverLostEvents()
        XCTAssertTrue(recorder.events.isEmpty)
    }

    func testAPushShownInForegroundIsCreatedThenDisplayedOnce() {
        core.setEventHandles(actionHandle: 7)
        let shown = renderInExtension(id: 302)
        recorder.clear()
        var options: UNNotificationPresentationOptions?
        core.userNotificationCenter(UNUserNotificationCenter.current(), willPresent: shown) {
            options = $0
        }
        XCTAssertNotNil(options)
        XCTAssertEqual(recorder.names, [
            Definitions.EVENT_NOTIFICATION_CREATED, Definitions.EVENT_NOTIFICATION_DISPLAYED])
        XCTAssertEqual(payloads(Definitions.EVENT_NOTIFICATION_DISPLAYED), [payload])

        recorder.clear()
        core.recoverLostEvents()
        XCTAssertTrue(recorder.events.isEmpty, "the kept displayed event was replaced by the live one")
    }

    func testAPushTappedBeforeTheAppWasActiveIsCreatedAndDisplayedBeforeItsAction() {
        core.setEventHandles(actionHandle: 7)
        // Shown by the extension with the app in background, then tapped.
        let shown = renderInExtension(id: 303)
        recorder.clear()
        var completed = 0
        core.userNotificationCenter(
            UNUserNotificationCenter.current(),
            didReceive: FakeNotificationCenter.response(shown, action: UNNotificationDefaultActionIdentifier)
        ) { completed += 1 }
        XCTAssertEqual(completed, 1)
        XCTAssertEqual(recorder.names, [
            Definitions.EVENT_NOTIFICATION_CREATED, Definitions.EVENT_NOTIFICATION_DISPLAYED,
            Definitions.EVENT_DEFAULT_ACTION])
        XCTAssertEqual(payloads(Definitions.EVENT_DEFAULT_ACTION), [payload])
    }

    private func tapBeforeListening(id: Int) {
        core.setEventHandles(actionHandle: 0)
        let shown = renderInExtension(id: id)
        recorder.clear()
        core.userNotificationCenter(
            UNUserNotificationCenter.current(),
            didReceive: FakeNotificationCenter.response(shown, action: UNNotificationDefaultActionIdentifier)
        ) {}
        XCTAssertTrue(recorder.events.isEmpty, "Dart has no listeners yet: kept")
    }

    func testEventsBeforeTheListenersAreSetAreDeliveredOnceTheyAre() {
        tapBeforeListening(id: 304)
        core.setEventHandles(actionHandle: 7)
        XCTAssertEqual(recorder.names, [
            Definitions.EVENT_NOTIFICATION_CREATED, Definitions.EVENT_NOTIFICATION_DISPLAYED,
            Definitions.EVENT_DEFAULT_ACTION])
        XCTAssertEqual(payloads(Definitions.EVENT_DEFAULT_ACTION), [payload])
    }

    func testTheInitialActionRemovedFromTheEventsIsNotDeliveredToTheListener() {
        core.restartLaunchForTest()
        defer { core.finishLaunching() }
        tapBeforeListening(id: 305) // the tap that launched the app
        var initial: [String: Any]?
        core.getInitialAction(removeFromEvents: true) { initial = $0 }
        XCTAssertEqual(initial?[Definitions.NOTIFICATION_ID] as? Int, 305)
        XCTAssertEqual(initial?[Definitions.NOTIFICATION_PAYLOAD] as? [String: String], payload)
        core.setEventHandles(actionHandle: 7)
        // 0.12: the action is the initial one only; created / displayed still come.
        XCTAssertEqual(recorder.names, [
            Definitions.EVENT_NOTIFICATION_CREATED, Definitions.EVENT_NOTIFICATION_DISPLAYED])
    }

    func testAParkedInitialActionRequestAlsoRemovesItFromTheEvents() {
        core.restartLaunchForTest()
        defer { core.finishLaunching() }
        // The app asks before the launching tap is processed: parked.
        var initial: [String: Any]?
        core.getInitialAction(removeFromEvents: true) { initial = $0 }
        tapBeforeListening(id: 306)
        XCTAssertEqual(initial?[Definitions.NOTIFICATION_ID] as? Int, 306)
        core.setEventHandles(actionHandle: 7)
        XCTAssertEqual(recorder.names, [
            Definitions.EVENT_NOTIFICATION_CREATED, Definitions.EVENT_NOTIFICATION_DISPLAYED])
    }
}
