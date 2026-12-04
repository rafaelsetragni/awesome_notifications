import UserNotifications
import XCTest
@testable import AwesomeNotificationsAirshipLogic
@testable import IosAwnCore

/// Airship's iOS push → the core's model.
final class AirshipPushParserTests: XCTestCase {

    private let parser = AirshipPushParser()

    private func content(
        title: String = "", body: String = "", subtitle: String = "", thread: String = ""
    ) -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.subtitle = subtitle
        content.threadIdentifier = thread
        return content
    }

    private func build(
        _ userInfo: [String: Any],
        content: UNNotificationContent? = nil,
        buttons: [[String: Any]] = []
    ) -> [String: Any] {
        parser.buildModel(
            content: content ?? self.content(title: "Title", body: "Body"),
            userInfo: userInfo,
            notificationId: 7,
            buttons: buttons,
            createdDate: "2026-01-02 03:04:05",
            lifeCycle: .terminated)
    }

    private func contentOf(_ model: [String: Any]) -> [String: Any] {
        model[AirshipDefinitions.MODEL_CONTENT] as? [String: Any] ?? [:]
    }

    func testRecognizesAirshipsPushes() {
        XCTAssertTrue(AirshipPushParser.isAirship(["_": "send"]))
        XCTAssertTrue(AirshipPushParser.isAirship(["com.urbanairship.metadata": "m"]))
        XCTAssertTrue(AirshipPushParser.isAirship(["com.urbanairship.media_attachment": [:]]))
        XCTAssertFalse(AirshipPushParser.isAirship(["gcm.message_id": "1"]))
    }

    func testShowsOnlyPushesWithSomethingToShow() {
        XCTAssertTrue(parser.isDisplayable(content(title: "T"), [:]))
        XCTAssertTrue(parser.isDisplayable(content(body: "B"), [:]))
        XCTAssertTrue(parser.isDisplayable(content(), ["content": "{}"]))
        XCTAssertTrue(parser.isDisplayable(content(), ["content.title": "x"]))
        XCTAssertFalse(parser.isDisplayable(content(), ["_": "s", "contentType": "x"]))
    }

    func testTheIdempotencyKeyIsTheServersElseTheSendId() {
        XCTAssertEqual(parser.idempotencyKey(["idempotencyKey": "k", "_": "s"]), "k")
        XCTAssertEqual(parser.idempotencyKey(["idempotencyKey": " ", "_": "s"]), "s")
        XCTAssertNil(parser.idempotencyKey(["_": ""]))
        XCTAssertNil(parser.idempotencyKey([:]))
    }

    func testTheIdIsStableAndPositive() {
        let id = AirshipPushParser.notificationId(for: "request-1")
        XCTAssertEqual(id, AirshipPushParser.notificationId(for: "request-1"))
        XCTAssertNotEqual(id, AirshipPushParser.notificationId(for: "request-2"))
        XCTAssertGreaterThanOrEqual(id, 0)
        // FNV-1a of nothing, on 31 bits.
        XCTAssertEqual(AirshipPushParser.notificationId(for: ""), 2_166_136_261 & 0x7fffffff)
    }

    func testReadsTheCategoryOfThePush() {
        XCTAssertEqual(AirshipPushParser.categoryIdentifier(["aps": ["category": "ua_yes_no"]]), "ua_yes_no")
        XCTAssertNil(AirshipPushParser.categoryIdentifier(["aps": ["category": ""]]))
        XCTAssertNil(AirshipPushParser.categoryIdentifier([:]))
    }

    func testAirshipsButtonsBecomeTheCoresButtons() {
        let category = UNNotificationCategory(
            identifier: "ua_group",
            actions: [
                UNNotificationAction(identifier: "yes", title: "Yes", options: [.foreground]),
                UNNotificationAction(
                    identifier: "no", title: "No", options: [.destructive, .authenticationRequired]),
                UNTextInputNotificationAction(identifier: "reply", title: "Reply", options: [])
            ],
            intentIdentifiers: [])
        let buttons = AirshipPushParser.buttons(of: category)
        XCTAssertEqual(buttons.map { $0["key"] as? String }, ["yes", "no", "reply"])
        XCTAssertEqual(buttons[0]["label"] as? String, "Yes")
        XCTAssertEqual(buttons[0]["actionType"] as? String, "Default")
        XCTAssertNil(buttons[0]["isDangerousOption"])
        XCTAssertEqual(buttons[1]["actionType"] as? String, "SilentAction")
        XCTAssertEqual(buttons[1]["isDangerousOption"] as? Bool, true)
        XCTAssertEqual(buttons[1]["isAuthenticationRequired"] as? Bool, true)
        XCTAssertEqual(buttons[2]["requireInputText"] as? Bool, true)
        XCTAssertNil(buttons[0]["requireInputText"])
        XCTAssertTrue(AirshipPushParser.buttons(of: nil).isEmpty)
    }

    func testMapsAirshipsKeys() {
        let model = build([
            "_": "send-1",
            "com.urbanairship.metadata": "meta",
            "^d": "app://deals",
            "com.urbanairship.interactive_actions": ["yes": ["^d": "app://yes"]],
            "count": 3,
            "aps": ["alert": ["title": "Title"], "badge": 4, "interruption-level": "time-sensitive"]
        ], content: content(title: "Title", body: "Body", subtitle: "Sub", thread: "news"),
           buttons: [["key": "yes", "label": "Yes"]])
        let content = contentOf(model)
        XCTAssertEqual(content["id"] as? Int, 7)
        XCTAssertEqual(content["title"] as? String, "Title")
        XCTAssertEqual(content["body"] as? String, "Body")
        XCTAssertEqual(content["summary"] as? String, "Sub")
        XCTAssertEqual(content["groupKey"] as? String, "news")
        XCTAssertEqual(content["badge"] as? Int, 4)
        XCTAssertEqual(content["wakeUpScreen"] as? Bool, true)
        XCTAssertEqual(content["createdDate"] as? String, "2026-01-02 03:04:05")
        XCTAssertEqual(content["createdSource"] as? String, "Local")
        XCTAssertEqual(content["createdLifeCycle"] as? String, "Terminated")
        XCTAssertEqual(content["payload"] as? [String: String], [
            "_": "send-1",
            "com.urbanairship.metadata": "meta",
            "^d": "app://deals",
            "com.urbanairship.interactive_actions": "{\"yes\":{\"^d\":\"app://yes\"}}",
            "count": "3"
        ])
        XCTAssertEqual((model["actionButtons"] as? [[String: Any]])?.count, 1)
    }

    func testAnEmptyPushHasOnlyItsIdAndPayload() {
        let model = build(["_": "s", "aps": ["interruption-level": "active"]], content: content())
        let content = contentOf(model)
        XCTAssertNil(content["title"])
        XCTAssertNil(content["body"])
        XCTAssertNil(content["summary"])
        XCTAssertNil(content["groupKey"])
        XCTAssertNil(content["badge"])
        XCTAssertNil(content["wakeUpScreen"])
        XCTAssertNil(model["actionButtons"])
    }

    func testTheAwesomeSectionsWinAsJsonStrings() {
        let model = build([
            "_": "s",
            "content": "{\"id\":\"21\",\"title\":\"Awesome\",\"channelKey\":\"news\",\"createdDate\":\"2020-01-01 00:00:00\"}",
            "actionButtons": "[{\"key\":\"ok\",\"label\":\"OK\"}]",
            "schedule": "{\"interval\":60}",
            "ios": "{\"content\":{\"body\":\"iOS\"}}",
            "android": "{\"content\":{\"body\":\"Android\"}}",
            "localizations": "not json"
        ], buttons: [["key": "yes"]])
        let content = contentOf(model)
        XCTAssertEqual(content["id"] as? Int, 21)
        XCTAssertEqual(content["title"] as? String, "Awesome")
        XCTAssertEqual(content["body"] as? String, "iOS")
        XCTAssertEqual(content["channelKey"] as? String, "news")
        XCTAssertEqual(content["createdDate"] as? String, "2020-01-01 00:00:00")
        XCTAssertNil(content["createdSource"])
        XCTAssertEqual((model["actionButtons"] as? [[String: Any]])?.first?["key"] as? String, "ok")
        XCTAssertEqual((model["schedule"] as? [String: Any])?["interval"] as? Int, 60)
        XCTAssertNil(model["android"])
        XCTAssertNil(model["ios"])
        XCTAssertNil(model["localizations"])
        // The sections are not in the payload.
        XCTAssertEqual(content["payload"] as? [String: String], ["_": "s"])
    }

    func testTheAwesomeSectionsWinAsObjects() {
        let model = build([
            "_": "s",
            "content": ["id": 5, "title": "Object"],
            "actionButtons": [["key": "a"]]
        ])
        XCTAssertEqual(contentOf(model)["id"] as? Int, 5)
        XCTAssertEqual(contentOf(model)["title"] as? String, "Object")
        XCTAssertEqual((model["actionButtons"] as? [[String: Any]])?.count, 1)
    }

    func testTheAwesomeSectionsWinFlattened() {
        let model = build([
            "_": "s",
            "content.title": "Flat",
            "content.id": "9",
            "actionButtons.0.key": "first",
            "ios.content.body": "Flat iOS",
            "android.content.body": "Flat Android",
            "plain.key": "kept"
        ])
        let content = contentOf(model)
        XCTAssertEqual(content["title"] as? String, "Flat")
        XCTAssertEqual(content["id"] as? Int, 9)
        XCTAssertEqual(content["body"] as? String, "Flat iOS")
        XCTAssertEqual((model["actionButtons"] as? [[String: Any]])?.first?["key"] as? String, "first")
        XCTAssertEqual(content["payload"] as? [String: String], ["_": "s", "plain.key": "kept"])
    }

    func testAnInvalidIdKeepsTheGeneratedOne() {
        XCTAssertEqual(contentOf(build(["content": ["id": "x"]]))["id"] as? Int, 7)
        XCTAssertEqual(contentOf(build(["content": ["id": [1]]]))["id"] as? Int, 7)
    }

    func testThePushSoundIsKeptUnlessTheSectionsSetOne() {
        XCTAssertFalse(parser.keepsPushSound(["_": "s"]))
        XCTAssertTrue(parser.keepsPushSound(["aps": ["sound": "chime.caf"]]))
        XCTAssertFalse(parser.keepsPushSound([
            "aps": ["sound": "chime.caf"], "content": ["customSound": "resource://raw/x"]]))
        XCTAssertFalse(parser.keepsPushSound(["aps": ["sound": "chime.caf"], "content.playSound": "false"]))
    }

    func testParsesStructuredValues() {
        XCTAssertNil(AirshipPushParser.structured(nil))
        XCTAssertNil(AirshipPushParser.structured("3"))
        XCTAssertNil(AirshipPushParser.structured("{"))
        XCTAssertNotNil(AirshipPushParser.structured("[1]"))
        XCTAssertNil(AirshipPushParser.json(Date()))
        XCTAssertEqual(AirshipPushParser.json(true), "1")
    }

    func testFormatsDatesAsTheCore() {
        XCTAssertEqual(AirshipPushParser.nowUtc(Date(timeIntervalSince1970: 0)), "1970-01-01 00:00:00")
        XCTAssertEqual(AirshipPushParser.nowUtc().count, 19)
    }
}
