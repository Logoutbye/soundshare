import CoreAudio
import XCTest
@testable import ShareSound

private final class Devices: AudioSystem {
    var ports = (1...4).map { Output(id: "port\($0)", device: UInt32($0), name: "Output \($0)",
                                    transport: $0 == 2 ? kAudioDeviceTransportTypeUSB : kAudioDeviceTransportTypeBluetooth,
                                    channels: 2) }
    var current: UInt32 = 1
    var sharedUID: String?
    var reject = false
    var connected: [Output] = []
    var rejectUpdate = false
    var transient = false
    var updates = 0
    func update(_ device: UInt32, members: [Output]) throws {
        XCTAssertEqual(device, 99)
        updates += 1
        if rejectUpdate { throw AudioFailure("Rejected update") }
        connected = members
    }
    func activeIDs(_ device: UInt32) throws -> Set<String> {
        Set(connected.filter { ports.contains($0) }.map(\.id))
    }
    func outputs() -> [Output] { ports }
    func defaultDevice() -> UInt32 { current }
    func setDefault(_ device: UInt32) throws {
        if reject { throw AudioFailure("Route rejected") }
        current = device
    }
    func create(_ members: [Output], uid: String) -> UInt32 {
        connected = members
        sharedUID = uid
        return 99
    }
    func ready(_ device: UInt32, members: [Output]) -> Bool {
        !transient && (try? activeIDs(device)) == Set(members.map(\.id))
    }
    func find(_ uid: String) -> UInt32? { uid == sharedUID ? 99 : nil }
    func destroy(_ device: UInt32) {
        XCTAssertNotEqual(current, device)
        XCTAssertEqual(device, 99)
        sharedUID = nil
    }
}

final class SessionTests: XCTestCase {
    private let audio = Devices()
    private let store = UserDefaults(suiteName: "test." + UUID().uuidString)!
    private lazy var session = SharingSession(system: audio, defaults: store)

    func testFourDevicesAndRestore() throws {
        try session.start(audio.ports)
        XCTAssertEqual(session.members.count, 4)
        XCTAssertEqual(session.members.first?.device, 2)
        let spec = CoreAudioSystem.description(session.members, uid: "test", isPrivate: false)
        XCTAssertEqual(spec[kAudioAggregateDeviceIsStackedKey] as? Int, 1)
        let subs = try XCTUnwrap(spec[kAudioAggregateDeviceSubDeviceListKey] as? [[String: Any]])
        XCTAssertEqual(subs.compactMap { $0[kAudioSubDeviceDriftCompensationKey] as? Int }, [0,1,1,1])
        XCTAssertEqual(audio.current, 99)
        try session.stop()
        XCTAssertNil(audio.sharedUID)
        XCTAssertEqual(audio.current, 1)
    }

    func testManualSwitchPreserved() throws {
        try session.start(audio.ports)
        audio.current = 3
        XCTAssertNotNil(try session.checkRoute())
        XCTAssertEqual(audio.current, 3)
        XCTAssertNil(audio.sharedUID)
    }

    func testLostOriginalUsesRemainingMember() throws {
        try session.start(audio.ports)
        audio.ports.removeFirst()
        _ = try session.checkRoute()
        _ = try session.checkRoute()
        XCTAssertEqual(audio.current, 99)
        XCTAssertEqual(session.members.count, 3)
        try session.stop()
        XCTAssertEqual(audio.current, 2)
        XCTAssertNil(audio.sharedUID)
    }

    func testRejectedRouteRollsBack() {
        audio.reject = true
        XCTAssertThrowsError(try session.start(audio.ports))
        XCTAssertFalse(session.needsCleanup)
        XCTAssertNil(audio.sharedUID)
    }

    func testRecoverAfterUnexpectedExit() throws {
        try session.start(audio.ports)
        let replacement = SharingSession(system: audio, defaults: store)
        try replacement.stop()
        XCTAssertEqual(audio.current, 1)
        XCTAssertNil(audio.sharedUID)
    }

    func testSelectAddUncheckSwitchAndClear() throws {
        let a = audio.ports[1], b = audio.ports[2]
        try session.apply([a])
        XCTAssertEqual(audio.current, a.device)
        XCTAssertNil(audio.sharedUID)
        try session.apply([a, b])
        XCTAssertEqual(audio.current, 99)
        try session.apply([b])
        XCTAssertEqual(audio.current, 99)
        XCTAssertEqual(audio.connected, [b])
        try session.apply([a])
        XCTAssertEqual(audio.connected, [a])
        try session.apply([])
        XCTAssertEqual(audio.current, 1)
        XCTAssertFalse(session.active)
    }

    func testDirectSelectionRespectsExternalChange() throws {
        try session.apply([audio.ports[1]])
        audio.current = 4
        XCTAssertNotNil(try session.checkRoute())
        XCTAssertFalse(session.active)
        XCTAssertEqual(audio.current, 4)
    }

    func testTemporaryDropoutDoesNotRestartPlayback() throws {
        try session.apply(audio.ports)
        audio.transient = true
        _ = try session.checkRoute()
        audio.transient = false
        _ = try session.checkRoute()
        XCTAssertEqual(audio.updates, 0)
        XCTAssertEqual(audio.current, 99)
        XCTAssertEqual(session.members.count, 4)
    }

    func testAutoSwitchOnNewHeadsetThenManualSwitch() throws {
        let new = audio.ports.removeLast()
        try session.apply(audio.ports)
        let uid = audio.sharedUID
        audio.ports.append(new)
        _ = try session.checkRoute()
        audio.current = new.device
        _ = try session.checkRoute()
        XCTAssertEqual(audio.current, 99)
        XCTAssertEqual(audio.sharedUID, uid)
        XCTAssertFalse(session.members.contains(new))
        XCTAssertEqual(audio.updates, 0)
        audio.current = new.device
        _ = try session.checkRoute()
        XCTAssertEqual(audio.current, new.device)
        XCTAssertFalse(session.active)
    }

    func testFailedJoinKeepsPlayingGroup() throws {
        let pair = Array(audio.ports.prefix(2))
        try session.apply(pair)
        let uid = audio.sharedUID
        audio.rejectUpdate = true
        XCTAssertThrowsError(try session.apply(audio.ports))
        XCTAssertEqual(audio.sharedUID, uid)
        XCTAssertEqual(audio.current, 99)
        XCTAssertEqual(Set(audio.connected.map(\.id)), Set(pair.map(\.id)))
        try session.stop()
    }

    func testOneHeadsetLeavesWhileMacFallsBack() throws {
        try session.apply(Array(audio.ports.suffix(2)))
        let uid = audio.sharedUID
        audio.ports.removeLast()
        audio.current = 1
        _ = try session.checkRoute()
        _ = try session.checkRoute()
        XCTAssertEqual(audio.current, 99)
        XCTAssertEqual(audio.sharedUID, uid)
        XCTAssertEqual(audio.connected, [audio.ports.last!])
        try session.stop()
        XCTAssertEqual(audio.current, 1)
    }

    func testMinimumDistinctOutputs() {
        XCTAssertThrowsError(try session.start([]))
        XCTAssertThrowsError(try session.start([audio.ports[0], audio.ports[0]]))
        XCTAssertNil(audio.sharedUID)
    }
}
