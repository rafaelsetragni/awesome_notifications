import XCTest
@testable import FcmLogic

final class FcmIdempotencyTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "FcmIdempotencyTests")
        defaults.removePersistentDomain(forName: "FcmIdempotencyTests")
    }

    func testTheKeyIsTheSendersElseTheMessageId() {
        XCTAssertEqual(FcmIdempotency.key(of: ["idempotencyKey": "k", "gcm.message_id": "m"]), "k")
        XCTAssertEqual(FcmIdempotency.key(of: ["idempotencyKey": " ", "gcm.message_id": "m"]), "m")
        XCTAssertEqual(FcmIdempotency.key(of: ["gcm.message_id": "m"]), "m")
        XCTAssertNil(FcmIdempotency.key(of: ["gcm.message_id": ""]))
        XCTAssertNil(FcmIdempotency.key(of: ["idempotencyKey": 3]))
    }

    func testAKeyIsReceivedOncePerScope() {
        XCTAssertFalse(FcmIdempotency.isDuplicate("a", scope: "app", defaults: defaults))
        XCTAssertTrue(FcmIdempotency.isDuplicate("a", scope: "app", defaults: defaults))
        XCTAssertFalse(FcmIdempotency.isDuplicate("a", scope: "extension", defaults: defaults),
                       "the extension and the app each see a push once")
        XCTAssertFalse(FcmIdempotency.isDuplicate(nil, scope: "app", defaults: defaults))
        XCTAssertFalse(FcmIdempotency.isDuplicate("", scope: "app", defaults: defaults))
    }

    func testTheLastKeysAreKept() {
        for i in 0...FcmIdempotency.capacity {
            _ = FcmIdempotency.isDuplicate("k\(i)", scope: "app", defaults: defaults)
        }
        XCTAssertFalse(FcmIdempotency.isDuplicate("k0", scope: "app", defaults: defaults))
        XCTAssertTrue(FcmIdempotency.isDuplicate("k\(FcmIdempotency.capacity)", scope: "app", defaults: defaults))
        FcmIdempotency.forgetAll(scope: "app", defaults: defaults)
        XCTAssertFalse(FcmIdempotency.isDuplicate("k\(FcmIdempotency.capacity)", scope: "app", defaults: defaults))
    }

    func testTheAppGroupIsTheDefaultStore() {
        FcmIdempotency.forgetAll(scope: "test")
        XCTAssertFalse(FcmIdempotency.isDuplicate("x", scope: "test"))
        XCTAssertTrue(FcmIdempotency.isDuplicate("x", scope: "test"))
        FcmIdempotency.forgetAll(scope: "test")
    }
}
