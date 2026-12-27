import XCTest
@testable import ShareSound

final class TransportKeyTests: XCTestCase {
    func testDefaultBlocksF8AndSubsequentHeadsetCommands() {
        let keys = TransportKeys()
        keys.record(.play, at: 12)
        XCTAssertFalse(keys.consume(.play, at: 12.01))
        XCTAssertFalse(keys.consume(.play, at: 12.10))
    }

    func testDisablingForwardingDiscardsPendingF8() {
        let keys = TransportKeys()
        keys.setForwarding(true)
        keys.record(.play, at: 12)
        keys.setForwarding(false)
        XCTAssertFalse(keys.consume(.play, at: 12.01))
        keys.setForwarding(true)
        defer { keys.stop() }
        XCTAssertFalse(keys.consume(.play, at: 12.05))
    }

    func testHeadsetTapImmediatelyAfterKeyboardCommandIsStillFiltered() {
        let keys = TransportKeys()
        keys.setForwarding(true)
        defer { keys.stop() }
        keys.record(.play, at: 8)
        XCTAssertTrue(keys.consume(.play, at: 8.05))
        XCTAssertFalse(keys.consume(.play, at: 8.10))
    }

    func testUnrelatedOrOldKeyCannotReleaseCommand() {
        let keys = TransportKeys()
        keys.setForwarding(true)
        defer { keys.stop() }
        keys.record(.next, at: 10)
        XCTAssertFalse(keys.consume(.play, at: 10.02))
        XCTAssertFalse(keys.consume(nil, at: 10.03))
        XCTAssertFalse(keys.consume(.next, at: 12))
    }

    func testKeyDoesNotCarryOverBetweenSessions() {
        let keys = TransportKeys()
        keys.setForwarding(true)
        defer { keys.stop() }
        keys.record(.previous, at: 3)
        keys.stop()
        XCTAssertFalse(keys.consume(.previous, at: 3.05))
    }
}
