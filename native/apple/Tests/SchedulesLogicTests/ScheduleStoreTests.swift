import XCTest
@testable import IosAwnCore
@testable import SchedulesLogic

/// The schedules the system showed without the app (0.12.1 displayed events).
final class ScheduleStoreTests: XCTestCase {

    private let store = ScheduleStore()
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() {
        store.defaults = UserDefaults(suiteName: "awn.schedule.store.tests")!
        store.defaults.removePersistentDomain(forName: "awn.schedule.store.tests")
    }

    private func save(_ id: Int, _ schedule: [String: Any], channel: String = "news", group: String = "g") {
        let created = ScheduleDateTime(fromDate: start, inTimeZone: ScheduleDateTime.utcTimeZone)
        store.save([
            "content": ["id": id, "channelKey": channel, "groupKey": group, "body": NSNull()],
            "schedule": schedule.merging(
                ["timeZone": "UTC", "createdDate": created.description]) { current, _ in current }
        ])
    }

    private func displayed(_ from: TimeInterval, _ to: TimeInterval) -> [String] {
        store.displayed(from: start + from, to: start + to).map {
            "\($0.content["id"] as? Int ?? -1)@\(Int($0.date.timeIntervalSince(start)))"
        }
    }

    func testAOneTimeScheduleIsDisplayedOnce() {
        save(1, ["interval": 60, "repeats": false])
        XCTAssertEqual(displayed(0, 30), [])
        XCTAssertEqual(displayed(30, 90), ["1@60"])
        XCTAssertEqual(displayed(0, 900), [], "it ended")
    }

    func testARepeatingScheduleIsDisplayedEachTimeAndStays() {
        save(1, ["interval": 60, "repeats": true])
        XCTAssertEqual(displayed(0, 190), ["1@60", "1@120", "1@180"])
        XCTAssertEqual(displayed(190, 250), ["1@240"])
    }

    func testTheEventsOfAScheduleAreLimited() {
        save(1, ["interval": 60, "repeats": true])
        XCTAssertEqual(displayed(0, 60 * 1000).count, ScheduleStore.limit)
    }

    func testACancelledScheduleIsForgotten() {
        for id in 1...6 { save(id, ["interval": 60, "repeats": false], channel: "c\(id)", group: "g\(id)") }
        store.onNotificationsRemoved(.id(1), cancel: true)
        store.onNotificationsRemoved(.channelKey("c2"), cancel: true)
        store.onNotificationsRemoved(.groupKey("g3"), cancel: true)
        store.onNotificationsRemoved(.id(4), cancel: false)
        store.remove(sameIdAs: ["content": ["id": 5]])
        store.remove(sameIdAs: [:])
        XCTAssertEqual(displayed(0, 90), ["4@60", "6@60"])
        save(7, ["interval": 60, "repeats": false])
        store.onNotificationsRemoved(.all, cancel: true)
        XCTAssertEqual(displayed(0, 90), [])
    }

    func testSavingAgainReplacesTheSchedule() {
        save(1, ["interval": 60, "repeats": false])
        save(1, ["interval": 120, "repeats": false])
        XCTAssertEqual(displayed(0, 900), ["1@120"])
    }

    func testBrokenModelsAreIgnored() {
        store.save(["schedule": ["interval": 60]])
        store.save(["content": ["id": 1]])
        XCTAssertEqual(displayed(0, 900), [])
        save(2, ["hour": 9, "repeats": false, "createdDate": "bogus"])
        XCTAssertEqual(displayed(0, 90_000), [])
    }
}
