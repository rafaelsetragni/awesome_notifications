import UserNotifications
import XCTest
@testable import AwesomeNotificationsBrazeExtension
@testable import IosAwnCore

/// The Braze push format (BrazeKit 19 keys) mapped to the core's model, and the
/// service extension built with it.
final class BrazeExtensionTests: XCTestCase {

    private let parser = BrazePushParser()
    private let defaults = UserDefaults(suiteName: "awn.braze.tests.extension")!

    override func setUp() {
        super.setUp()
        FakeNotificationCenter.install()
        RemoteModelProviderRegistry.shared.clearForTest()
        NotificationBuilderRegistry.shared.clearForTest()
        AwesomeServiceExtension.resetAddOnsForTest()
        ChannelManager.shared.clearForTest()
        ChannelManager.shared.setChannel(["channelKey": "push"])
        CriticalAlertUtils.setCache(false)
        _ = LostEventsManager.shared.takeAll()
        defaults.removePersistentDomain(forName: "awn.braze.tests.extension")
        BrazeSettings.defaults = defaults
        BrazeSettings.defaultChannelKey = "push"
    }

    override func tearDown() {
        RemoteModelProviderRegistry.shared.clearForTest()
        NotificationBuilderRegistry.shared.clearForTest()
        ChannelManager.shared.clearForTest()
        CriticalAlertUtils.clearCache()
        super.tearDown()
    }

    private func push(_ extra: [String: Any] = [:], alert: Any = ["title": "Title", "body": "Body"],
                      category: String? = nil, badge: Int? = nil) -> [String: Any] {
        var aps: [String: Any] = ["alert": alert, "mutable-content": 1]
        if let category = category { aps["category"] = category }
        if let badge = badge { aps["badge"] = badge }
        var userInfo: [String: Any] = ["aps": aps, "ab": ["c": "campaign"]]
        for (key, value) in extra { userInfo[key] = value }
        return userInfo
    }

    private func content(_ model: [String: Any]?) -> [String: Any] {
        model?[Definitions.NOTIFICATION_CONTENT] as? [String: Any] ?? [:]
    }

    private func request(_ userInfo: [String: Any], id: String = "push-1") -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "Original"
        content.userInfo = userInfo
        return UNNotificationRequest(identifier: id, content: content, trigger: nil)
    }

    // MARK: - Parser

    func testWhichPushesAreBraze() {
        XCTAssertTrue(parser.isBrazePush(push()))
        XCTAssertFalse(parser.isBrazePush(["aps": [:]]))
        XCTAssertTrue(parser.isSupported(push()))
        XCTAssertFalse(parser.isSupported(push(category: "ab_cat_push_story_v2")), "push stories stay Braze's")
        XCTAssertFalse(parser.isSupported(["ab": [:], "aps": ["content-available": 1]]), "silent")
        XCTAssertFalse(parser.isSupported(["ab": [:]]))
    }

    func testAPlainPush() {
        let model = parser.model(userInfo: push(["coupon": "XYZ", "ab_uri": "app://deal", "n": 3]),
                                 identifier: "id-1", channelKey: "push")
        let content = content(model)
        XCTAssertEqual(content[Definitions.NOTIFICATION_ID] as? Int, parser.notificationId(identifier: "id-1"))
        XCTAssertEqual(content[Definitions.NOTIFICATION_CHANNEL_KEY] as? String, "push")
        XCTAssertEqual(content[Definitions.NOTIFICATION_TITLE] as? String, "Title")
        XCTAssertEqual(content[Definitions.NOTIFICATION_BODY] as? String, "Body")
        XCTAssertEqual(content[Definitions.NOTIFICATION_PAYLOAD] as? [String: String],
                       ["coupon": "XYZ", "ab_uri": "app://deal", "_ab": "true"])
        XCTAssertNil(model[Definitions.NOTIFICATION_BUTTONS])
        XCTAssertNil(content[Definitions.NOTIFICATION_BIG_PICTURE])
    }

    func testAlertsBadgeAndIds() {
        XCTAssertEqual(content(parser.model(userInfo: push(alert: "Only text"), identifier: "x", channelKey: nil))[
            Definitions.NOTIFICATION_BODY] as? String, "Only text")
        let empty = content(parser.model(userInfo: push(alert: ["title": "", "body": ""], badge: 4),
                                         identifier: "x", channelKey: nil))
        XCTAssertNil(empty[Definitions.NOTIFICATION_TITLE])
        XCTAssertNil(empty[Definitions.NOTIFICATION_CHANNEL_KEY])
        XCTAssertEqual(empty[Definitions.NOTIFICATION_BADGE] as? Int, 4)
        XCTAssertEqual(parser.notificationId(identifier: "a"), parser.notificationId(identifier: "a"))
        XCTAssertNotEqual(parser.notificationId(identifier: "a"), parser.notificationId(identifier: "b"))
        XCTAssertGreaterThanOrEqual(parser.notificationId(identifier: String(repeating: "z", count: 99)), 0)
    }

    func testTheRichMediaImage() {
        func image(_ attachment: [String: Any]) -> String? {
            var userInfo = push()
            userInfo["ab"] = ["att": attachment]
            return content(parser.model(userInfo: userInfo, identifier: "x", channelKey: nil))[
                Definitions.NOTIFICATION_BIG_PICTURE] as? String
        }
        XCTAssertEqual(image(["url": "https://x/a.jpg", "type": "JPG"]), "https://x/a.jpg")
        XCTAssertEqual(image(["url": "https://x/b.png"]), "https://x/b.png")
        XCTAssertNil(image(["url": "https://x/v.mp4", "type": "mp4"]), "videos stay Braze's")
        XCTAssertNil(image(["url": ""]))
        var withImage = push()
        withImage["ab"] = ["att": ["url": "https://x/a.gif", "type": "gif"]]
        XCTAssertEqual(content(parser.model(userInfo: withImage, identifier: "x", channelKey: nil))[
            Definitions.NOTIFICATION_LAYOUT] as? String, "BigPicture")
    }

    func testTheButtonsOfBrazesCategories() {
        for (category, keys) in [("ab_cat_accept_decline", ["ab_pb_accept", "ab_pb_decline"]),
                                 ("ab_cat_yes_no", ["ab_pb_yes", "ab_pb_no"]),
                                 ("ab_cat_confirm_cancel", ["ab_pb_confirm", "ab_pb_cancel"]),
                                 ("ab_cat_more", ["ab_pb_more"])] {
            let buttons = parser.model(userInfo: push(category: category), identifier: "x", channelKey: nil)[
                Definitions.NOTIFICATION_BUTTONS] as? [[String: Any]] ?? []
            XCTAssertEqual(buttons.map { $0[Definitions.NOTIFICATION_BUTTON_KEY] as? String }, keys)
            XCTAssertEqual(buttons.first?[Definitions.NOTIFICATION_ACTION_TYPE] as? String, "Default")
        }
        let decline = (parser.model(userInfo: push(category: "ab_cat_accept_decline"), identifier: "x", channelKey: nil)[
            Definitions.NOTIFICATION_BUTTONS] as? [[String: Any]])?.last
        XCTAssertEqual(decline?[Definitions.NOTIFICATION_ACTION_TYPE] as? String, "SilentAction")
        XCTAssertEqual(decline?[Definitions.NOTIFICATION_BUTTON_LABEL] as? String, "Decline")
        XCTAssertNil(parser.model(userInfo: push(category: "my_app_category"), identifier: "x", channelKey: nil)[
            Definitions.NOTIFICATION_BUTTONS])
    }

    func testStructuredSectionsTakePriority() {
        let model = parser.model(userInfo: push([
            "content": "{\"id\":\"7\",\"title\":\"Awesome\",\"channelKey\":\"promo\"}",
            "actionButtons": [["key": "OK", "label": "Ok"]],
            "schedule": "not json",
            "iOS": "{\"content\":{\"summary\":\"ios\"}}",
            "Android": "{\"content\":{\"color\":1}}",
        ], category: "ab_cat_yes_no"), identifier: "x", channelKey: "push")
        let content = content(model)
        XCTAssertEqual(content[Definitions.NOTIFICATION_ID] as? Int, 7)
        XCTAssertEqual(content[Definitions.NOTIFICATION_TITLE] as? String, "Awesome")
        XCTAssertEqual(content[Definitions.NOTIFICATION_BODY] as? String, "Body")
        XCTAssertEqual(content[Definitions.NOTIFICATION_CHANNEL_KEY] as? String, "promo")
        XCTAssertEqual(content["summary"] as? String, "ios")
        XCTAssertNil(content["color"])
        XCTAssertEqual((model[Definitions.NOTIFICATION_BUTTONS] as? [[String: Any]])?.count, 1)
        XCTAssertNil(model["schedule"])
        XCTAssertNil(model["iOS"])
        XCTAssertNil((content[Definitions.NOTIFICATION_PAYLOAD] as? [String: String])?["content"])
        XCTAssertEqual(parser.sectionChannel(push(["content": "{\"channelKey\":\"promo\"}"])), "promo")
    }

    func testFlattenedSectionsAndIds() {
        let model = parser.model(userInfo: push(["content.title": "Flat", "content.id": "9",
                                                 "actionButtons.0.key": "A", "actionButtons.0.label": "a",
                                                 "content.wakeUpScreen": "true", "content.x": "null"]),
                                 identifier: "x", channelKey: nil)
        XCTAssertEqual(content(model)[Definitions.NOTIFICATION_TITLE] as? String, "Flat")
        XCTAssertEqual(content(model)[Definitions.NOTIFICATION_ID] as? Int, 9)
        XCTAssertEqual(content(model)["wakeUpScreen"] as? Bool, true)
        XCTAssertEqual((model[Definitions.NOTIFICATION_BUTTONS] as? [[String: Any]])?.first?["key"] as? String, "A")
        XCTAssertEqual(parser.sectionChannel(push(["content.channelKey": "flat"])), "flat")
        XCTAssertNil(parser.sectionChannel(push()))

        let fallback = parser.notificationId(identifier: "x")
        func id(_ value: Any) -> Int? {
            content(parser.model(userInfo: push(["content": ["id": value]]), identifier: "x", channelKey: nil))[
                Definitions.NOTIFICATION_ID] as? Int
        }
        XCTAssertEqual(id(3.0), 3)
        XCTAssertEqual(id(5), 5)
        XCTAssertEqual(id("abc"), fallback)
        XCTAssertEqual(id(NSNull()), fallback)
        XCTAssertEqual(BrazePushParser.deepMerge(["a": ["b": 1]], ["a": ["c": 2]]) as NSDictionary,
                       ["a": ["b": 1, "c": 2]] as NSDictionary)
        XCTAssertNil(BrazeJson.parseObject(nil))
        XCTAssertNil(BrazeJson.parseList(42))
        XCTAssertEqual(BrazeJson.parseList("[1]") as? [Int], [1])
    }

    // MARK: - Provider and service extension

    func testTheProviderChoosesAnExistingChannel() {
        let provider = BrazeRemoteModelProvider()
        XCTAssertEqual(provider.channel(for: push()), "push")
        ChannelManager.shared.setChannel(["channelKey": "promo"])
        XCTAssertEqual(provider.channel(for: push(["content.channelKey": "promo"])), "promo")
        XCTAssertEqual(provider.channel(for: push(["content.channelKey": "gone"])), "push")
        BrazeSettings.defaultChannelKey = nil
        XCTAssertNil(provider.channel(for: push()))
        XCTAssertNil(provider.model(from: request(push())), "no channel: shown as it arrived")
        XCTAssertNil(provider.model(from: request(["aps": ["alert": "x"]])), "not Braze")
    }

    func testTheModelKeepsThePushKeys() {
        let model = BrazeRemoteModelProvider().model(from: request(push(["coupon": "XYZ"])))
        let kept = model?[NotificationBuilder.pushUserInfoKey] as? [String: Any]
        XCTAssertNotNil(kept?["ab"])
        XCTAssertEqual(kept?["coupon"] as? String, "XYZ")
    }

    func testTheServiceExtensionShowsBrazePushesThroughTheCore() {
        let ext = AwesomeBrazeServiceExtension()
        var delivered: [UNNotificationContent] = []
        ext.didReceive(request(push(category: "ab_cat_accept_decline"))) { delivered.append($0) }
        waitUntil("rendered") { delivered.count == 1 }
        XCTAssertEqual(delivered[0].title, "Title")
        XCTAssertNotNil(delivered[0].userInfo[Definitions.NOTIFICATION_JSON], "the core's model")
        XCTAssertNotNil(delivered[0].userInfo["ab"], "Braze's keys, for the open")
        XCTAssertFalse(delivered[0].categoryIdentifier.isEmpty, "the core's buttons")
        let events = LostEventsManager.shared.takeAll().map { $0.eventType }
        XCTAssertTrue(events.contains(Definitions.EVENT_NOTIFICATION_CREATED))

        // A push story is shown as it arrived (Braze's content extension).
        delivered = []
        let story = request(push(category: "ab_cat_push_story_v2"))
        ext.didReceive(story) { delivered.append($0) }
        waitUntil("passed through") { delivered.count == 1 }
        XCTAssertEqual(delivered[0].title, "Original")
    }

    func testRegisteringTwiceKeepsOneProvider() {
        AwesomeBrazeExtension.register()
        AwesomeBrazeExtension.register()
        XCTAssertNotNil(RemoteModelProviderRegistry.shared.model(from: request(push())))
    }
}
