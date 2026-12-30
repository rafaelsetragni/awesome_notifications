import XCTest
@testable import IosAwnCore

/// The channels saved in the App Group, the only place the Notification Service
/// Extension can read them from.
final class ChannelStorageTests: XCTestCase {

    override func setUp() {
        super.setUp()
        ChannelManager.shared.clearForTest()
    }

    override func tearDown() {
        ChannelManager.shared.clearForTest()
        super.tearDown()
    }

    private var storedChannels: [String: [String: Any]]? {
        AwesomeAppGroup.shared.value(forKey: "awn.channels") as? [String: [String: Any]]
    }

    /// Flutter sends `vibrationPattern` as `FlutterStandardTypedData`; `Data`
    /// stands for it here, as neither is a JSON value.
    func testTypedDataDoesNotStopTheChannelsFromBeingSaved() {
        ChannelManager.shared.setChannel([
            Definitions.NOTIFICATION_CHANNEL_KEY: "alarm",
            Definitions.NOTIFICATION_CHANNEL_CRITICAL_ALERTS: true,
            "vibrationPattern": Data([0, 1, 2]),
            Definitions.NOTIFICATION_SOUND_SOURCE: NSNull()
        ])
        ChannelManager.shared.setChannel([Definitions.NOTIFICATION_CHANNEL_KEY: "basic"])

        XCTAssertEqual(storedChannels?.keys.sorted(), ["alarm", "basic"])
        let alarm = storedChannels?["alarm"]
        XCTAssertEqual(alarm?[Definitions.NOTIFICATION_CHANNEL_CRITICAL_ALERTS] as? Bool, true)
        XCTAssertNil(alarm?["vibrationPattern"])
        XCTAssertTrue(alarm?[Definitions.NOTIFICATION_SOUND_SOURCE] is NSNull)
    }
}
