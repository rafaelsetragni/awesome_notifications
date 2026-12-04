import IosAwnCore
import XCTest
@testable import OneSignalLogic

/// The OneSignal push (APNs userInfo) as the core's model: the same mapping as
/// on Android.
final class OneSignalPushParserTests: XCTestCase {
    private let parser = OneSignalPushParser()

    private func push(
        alert: Any? = ["title": "Hi", "body": "Body"],
        custom: [String: Any] = ["i": "os-1"],
        extra: [String: Any] = [:]
    ) -> [AnyHashable: Any] {
        var aps: [String: Any] = ["mutable-content": 1, "thread-id": "chat"]
        if let alert = alert { aps["alert"] = alert }
        var userInfo: [AnyHashable: Any] = ["aps": aps, "custom": custom]
        for (key, value) in extra { userInfo[key] = value }
        return userInfo
    }

    private func model(_ userInfo: [AnyHashable: Any], channel: String? = "push") -> [String: Any]? {
        parser.model(userInfo: userInfo, defaultChannelKey: channel, lifeCycle: .terminated)
    }

    private func content(_ model: [String: Any]?) -> [String: Any] {
        model?["content"] as? [String: Any] ?? [:]
    }

    func testTheStandardFieldsMakeTheContent() {
        let model = model(push(
            custom: ["i": "os-1", "u": "https://site", "a": ["k": "v", "n": 3, "o": ["x": 1]]],
            extra: [
                "att": ["id": "https://img/big.png", "local": "file.png"],
                "buttons": [["i": "yes", "n": "Yes"], ["n": "Later"], ["i": "bad"]],
            ]))
        let content = content(model)
        XCTAssertEqual(content["title"] as? String, "Hi")
        XCTAssertEqual(content["body"] as? String, "Body")
        XCTAssertEqual(content["channelKey"] as? String, "push")
        XCTAssertEqual(content["bigPicture"] as? String, "https://img/big.png")
        XCTAssertEqual(content["notificationLayout"] as? String, "BigPicture")
        XCTAssertEqual(content["groupKey"] as? String, "chat")
        XCTAssertEqual(content["createdSource"] as? String, "OneSignal")
        XCTAssertEqual(content["createdLifeCycle"] as? String, "Terminated")
        XCTAssertNotNil(content["createdDate"])
        XCTAssertEqual(content["payload"] as? [String: String], [
            "k": "v", "n": "3", "o": "{\"x\":1}",
            "onesignalId": "os-1", "onesignalLaunchUrl": "https://site",
        ])
        let buttons = model?["actionButtons"] as? [[String: String]]
        XCTAssertEqual(buttons, [["key": "yes", "label": "Yes"], ["key": "Later", "label": "Later"]])
    }

    func testTheIdIsJavasHashOfOneSignalsId() {
        // "os-1".hashCode() on the JVM: the same notification id on Android.
        XCTAssertEqual(OneSignalPushParser.id(nil, "os-1"), 3_418_760)
        XCTAssertEqual(content(model(push()))["id"] as? Int, 3_418_760)
        XCTAssertEqual(OneSignalPushParser.id(5, "x"), 5)
        XCTAssertEqual(OneSignalPushParser.id(NSNumber(value: 6), "x"), 6)
        XCTAssertEqual(OneSignalPushParser.id("7", "x"), 7)
        XCTAssertEqual(OneSignalPushParser.id("x7", "ab"), 3105)
        // A long id overflows as the JVM's does, and stays positive.
        let long = String(repeating: "z", count: 40)
        XCTAssertGreaterThanOrEqual(OneSignalPushParser.id(nil, long), 0)
    }

    func testTheAwesomeSectionsWin() {
        let model = model(push(custom: ["i": "os-1", "a": [
            "content": ["id": 7, "title": "Awesome", "channelKey": "orders", "payload": ["mine": "1"]],
            "actionButtons": "[{\"key\":\"OK\",\"label\":\"Ok\"}]",
            "schedule": "{\"interval\":60}",
            "localizations": "not json",
            "iOS": ["content": ["body": "iOS body"]],
            "Android": ["content": ["body": "Android body"]],
            "extra": "x",
        ]], extra: ["buttons": [["i": "yes", "n": "Yes"]]]))
        let content = content(model)
        XCTAssertEqual(content["id"] as? Int, 7)
        XCTAssertEqual(content["title"] as? String, "Awesome")
        XCTAssertEqual(content["body"] as? String, "iOS body")
        XCTAssertEqual(content["channelKey"] as? String, "orders")
        XCTAssertEqual((model?["actionButtons"] as? [[String: String]])?.first?["key"], "OK")
        XCTAssertEqual((model?["schedule"] as? [String: Int])?["interval"], 60)
        XCTAssertNil(model?["localizations"])
        XCTAssertEqual(content["payload"] as? [String: String],
                       ["extra": "x", "mine": "1", "onesignalId": "os-1"])
    }

    func testTheOsDataFormat() {
        let userInfo: [AnyHashable: Any] = [
            "aps": ["alert": "Just a body"],
            "os_data": ["i": "os-9", "u": "https://u", "att": ["a": "https://img"],
                        "buttons": ["o": [["i": "b", "n": "B"]]]],
            "k": "v",
        ]
        let model = model(userInfo)
        let content = content(model)
        XCTAssertEqual(content["body"] as? String, "Just a body")
        XCTAssertNil(content["title"])
        XCTAssertEqual(content["bigPicture"] as? String, "https://img")
        XCTAssertEqual(content["payload"] as? [String: String],
                       ["k": "v", "onesignalId": "os-9", "onesignalLaunchUrl": "https://u"])
        XCTAssertEqual(model?["actionButtons"] as? [[String: String]], [["key": "b", "label": "B"]])
        XCTAssertEqual(OneSignalPushParser.oneSignalId(userInfo), "os-9")
    }

    func testAContentAloneIsShown() {
        let model = model(push(alert: nil, custom: ["i": "os-1", "a": "{\"content\":{\"title\":\"T\",\"createdDate\":\"2024-01-01 00:00:00\"}}"]))
        let content = content(model)
        XCTAssertEqual(content["title"] as? String, "T")
        XCTAssertEqual(content["createdDate"] as? String, "2024-01-01 00:00:00")
        XCTAssertNil(content["createdSource"])
    }

    func testNothingToShowOrNotOneSignalIsNil() {
        XCTAssertNil(model(["aps": ["alert": "x"]]))
        XCTAssertNil(model(push(custom: ["i": ""])))
        XCTAssertNil(model(push(alert: ["title": " "])))
        XCTAssertNil(model(push(alert: nil)))
        XCTAssertFalse(content(model(push(), channel: " ")).keys.contains("channelKey"))
        XCTAssertFalse(content(model(push(), channel: nil)).keys.contains("channelKey"))
    }

    func testHelpers() {
        XCTAssertNil(OneSignalPushParser.object(3))
        XCTAssertNil(OneSignalPushParser.list("{}"))
        XCTAssertEqual(OneSignalPushParser.list([1]) as? [Int], [1])
        XCTAssertNil(OneSignalPushParser.oneSignalButtons(nil))
        XCTAssertEqual(OneSignalPushParser.string(3), "3")
        XCTAssertEqual(OneSignalPushParser.string([1, 2]), "[1,2]")
        let merged = OneSignalPushParser.deepMerge(["a": ["x": 1, "y": 2]], ["a": ["y": 3], "b": 1])
        XCTAssertEqual(merged["a"] as? [String: Int], ["x": 1, "y": 3])
        XCTAssertEqual(merged["b"] as? Int, 1)
    }
}
