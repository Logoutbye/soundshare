import CoreAudio
import XCTest
@testable import ShareSound

final class DiscoveryTests: XCTestCase {
    private let mac = Output(id: "mac", device: 1, name: "MacBook Pro Speakers",
                             transport: kAudioDeviceTransportTypeBuiltIn, channels: 2)
    private let wired = Output(id: "wired", device: 2, name: "External Headphones",
                               transport: kAudioDeviceTransportTypeBuiltIn, channels: 2)
    private let buds = Output(id: "buds", device: 3, name: "Muhammad’s AirPods",
                              transport: kAudioDeviceTransportTypeBluetooth, channels: 2)

    func testSpeakerIsLastAndNeverJoinsAutomatically() {
        let screen = Output(id: "screen", device: 4, name: "Monitor",
                            transport: kAudioDeviceTransportTypeHDMI, channels: 2)
        let speaker = Output(id: "room", device: 5, name: "Room speaker",
                             transport: kAudioDeviceTransportTypeBluetooth, channels: 2)
        let ports = [mac, buds, screen, wired, speaker].sorted(by: Output.displayOrder)
        XCTAssertEqual(ports.last, mac)
        var discovery = HeadphoneDiscovery()
        XCTAssertEqual(discovery.arrivals(in: ports), [buds.id, wired.id])
    }

    func testManualDeselectionAndReconnect() {
        var discovery = HeadphoneDiscovery()
        XCTAssertEqual(discovery.arrivals(in: [mac, buds]), [buds.id])
        // A refresh or an unrelated arrival must not undo an unchecked row.
        XCTAssertTrue(discovery.arrivals(in: [buds, mac]).isEmpty)
        XCTAssertEqual(discovery.arrivals(in: [wired, buds, mac]), [wired.id])
        XCTAssertTrue(discovery.arrivals(in: [mac, wired]).isEmpty)
        XCTAssertTrue(discovery.arrivals(in: [mac, wired, buds]).isEmpty)
        for _ in 0..<2 { XCTAssertTrue(discovery.arrivals(in: [mac, wired]).isEmpty) }
        XCTAssertEqual(discovery.arrivals(in: [mac, wired, buds]), [buds.id])
    }

    func testPartyModeFollowsFirstAndLastHeadphonesWithoutOverridingTheSwitch() {
        var discovery = HeadphoneDiscovery()
        let ports = [wired, buds, mac]
        XCTAssertNil(discovery.partyModeChange(in: ports, members: [mac.id]))
        XCTAssertEqual(discovery.partyModeChange(in: ports, members: [wired.id]), true)
        XCTAssertNil(discovery.partyModeChange(in: ports, members: [wired.id, buds.id]))
        XCTAssertNil(discovery.partyModeChange(in: ports, members: [buds.id]))
        XCTAssertEqual(discovery.partyModeChange(in: ports, members: [mac.id]), false)
        XCTAssertEqual(discovery.partyModeChange(in: ports, members: [buds.id]), true)
    }

    func testConnectedOutputsReadOnly() throws {
        guard ProcessInfo.processInfo.environment["SHARESOUND_DISCOVERY"] == "1" else {
            throw XCTSkip("Set SHARESOUND_DISCOVERY=1 to check the Mac’s actual output list.")
        }
        let ports = try CoreAudioSystem().outputs().filter { !$0.id.hasPrefix(SharingSession.prefix) }
            .sorted(by: Output.displayOrder)
        var discovery = HeadphoneDiscovery()
        let joined = discovery.arrivals(in: ports)
        for port in ports { print("Discovery", port.name, port.terminal, joined.contains(port.id) ? "automatic" : "manual") }
        XCTAssertFalse(ports.isEmpty)
        XCTAssertTrue(discovery.arrivals(in: ports).isEmpty)
        XCTAssertFalse(ports.contains { $0.isMacSpeaker && joined.contains($0.id) })
    }
}
