import XCTest
@testable import FcmLogic

final class ApnsTokenGateTests: XCTestCase {

    private let token = Data([0x0a, 0xff, 0x01])
    private struct RegistrationError: Error {}

    func testARequestBeforeTheApnsTokenWaitsForIt() {
        let gate = ApnsTokenGate()
        var answers: [Error?] = []
        XCTAssertTrue(gate.whenReady { answers.append($0) })
        XCTAssertTrue(answers.isEmpty)

        gate.receive(token)
        XCTAssertEqual(answers.count, 1)
        XCTAssertNil(answers[0])

        // Answered once.
        gate.receive(token)
        XCTAssertEqual(answers.count, 1)
    }

    func testARequestAfterTheApnsTokenRunsAtOnce() {
        let gate = ApnsTokenGate()
        gate.receive(token)
        var runs = 0
        XCTAssertFalse(gate.whenReady { _ in runs += 1 })
        XCTAssertEqual(runs, 1)
    }

    func testATokenFirebaseAlreadyHasCounts() {
        let gate = ApnsTokenGate()
        var runs = 0
        XCTAssertFalse(gate.whenReady(firebaseHasToken: true) { _ in runs += 1 })
        XCTAssertEqual(runs, 1)
    }

    func testAFailedRegistrationAnswersTheWaitingRequestsWithItsError() {
        let gate = ApnsTokenGate()
        var answers: [Error?] = []
        gate.whenReady { answers.append($0) }
        gate.whenReady { answers.append($0) }

        gate.fail(RegistrationError())
        XCTAssertEqual(answers.count, 2)
        XCTAssertTrue(answers.allSatisfy { $0 is RegistrationError })
        XCTAssertNil(gate.nativeToken)

        // The next request waits for a new registration, and gets its token.
        XCTAssertTrue(gate.whenReady { answers.append($0) })
        gate.receive(token)
        XCTAssertEqual(answers.count, 3)
        XCTAssertNil(answers[2])
    }

    func testEveryWaitingRequestRunsInOrder() {
        let gate = ApnsTokenGate()
        var order: [Int] = []
        gate.whenReady { _ in order.append(1) }
        gate.whenReady { _ in order.append(2) }
        gate.receive(token)
        XCTAssertEqual(order, [1, 2])
    }

    func testKeepsTheLastTokenAndItsHex() {
        let gate = ApnsTokenGate()
        XCTAssertNil(gate.nativeToken)
        gate.receive(token)
        XCTAssertEqual(gate.nativeToken, token)
        // A failure later doesn't forget it.
        gate.fail(RegistrationError())
        XCTAssertEqual(gate.nativeToken, token)
        XCTAssertEqual(ApnsTokenGate.hex(token), "0aff01")
    }
}
