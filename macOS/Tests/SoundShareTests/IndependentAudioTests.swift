import XCTest
import AudioBus
import CoreAudio
@testable import SoundShare

final class IndependentAudioTests: XCTestCase {
    func testIndependentRoutingDefaultsOnAndRespectsExplicitChoice() throws {
        let suite = "routing-test." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        if #available(macOS 14.2, *) {
            XCTAssertTrue(OutputModel.independentByDefault(in: defaults))
            defaults.set(false, forKey: "useIndependentAudio")
            XCTAssertFalse(OutputModel.independentByDefault(in: defaults))
            defaults.set(true, forKey: "useIndependentAudio")
            XCTAssertTrue(OutputModel.independentByDefault(in: defaults))
        } else {
            XCTAssertFalse(OutputModel.independentByDefault(in: defaults))
        }
    }

    func testAudioProcessIdentity() throws {
        guard ProcessInfo.processInfo.environment["SOUNDSHARE_DISCOVERY"] == "1" else {
            throw XCTSkip("Set SOUNDSHARE_DISCOVERY=1 to check the Mac’s live audio process identity.")
        }
        if #available(macOS 14.2, *) {
            _ = try CoreAudioSystem().outputs()
            XCTAssertNotEqual(try SystemMix.currentAudioProcess(), kAudioObjectUnknown)
        }
    }

    func testPrivateInputWithOnlyTestProcess() throws {
        guard #available(macOS 14.2, *), ProcessInfo.processInfo.environment["SOUNDSHARE_PRIVATE_CHECK"] == "1" else {
            throw XCTSkip("Set SOUNDSHARE_PRIVATE_CHECK=1 to test a tap of this test process alone.")
        }
        let audio = CoreAudioSystem()
        let initial = try audio.defaultDevice()
        let target = try XCTUnwrap(try audio.outputs().first { $0.connection == "Bluetooth" })
        let silentBus = try StereoBus(rate: 48000)
        let silentOutput = try ListenerStream(target, bus: silentBus)
        let description = CATapDescription(stereoMixdownOfProcesses: [try SystemMix.currentAudioProcess()])
        let input = try SystemMix(description: description)
        try input.start()
        Thread.sleep(forTimeInterval: 1.2)
        XCTAssertGreaterThan(silentOutput.renderCount, 0)
        XCTAssertGreaterThan(SSFrameCount(input.bus.raw), 0)
        XCTAssertEqual(try audio.defaultDevice(), initial)
    }

    func testLiveListenerContinuity() throws {
        guard ProcessInfo.processInfo.environment["SOUNDSHARE_SILENT_OUTPUTS"] == "1" else {
            throw XCTSkip("Set SOUNDSHARE_SILENT_OUTPUTS=1 to run silent hardware checks.")
        }
        let audio = CoreAudioSystem()
        let before = try audio.defaultDevice()
        let ports = try audio.outputs().filter { $0.channels == 2 }
        let primary = try XCTUnwrap(ports.first { $0.connection == "Bluetooth" })
        let others = ports.filter { $0.id != primary.id && ($0.connection == "Bluetooth" || $0.name == "External Headphones") }
        XCTAssertFalse(others.isEmpty)
        let bus = try StereoBus(rate: 48000)
        let first = try ListenerStream(primary, bus: bus)
        Thread.sleep(forTimeInterval: 0.6)
        for output in others {
            let previous = first.renderCount
            let next = try ListenerStream(output, bus: bus)
            Thread.sleep(forTimeInterval: 0.7)
            XCTAssertGreaterThan(next.renderCount, 0)
            XCTAssertGreaterThan(first.renderCount, previous)
            print("Join", output.name, next.rate, "callbacks", next.renderCount)
        }
        Thread.sleep(forTimeInterval: 0.5)
        print("Maximum callback gap (ms)", first.maximumGap, primary.name, first.rate, first.renderCount)
        XCTAssertLessThan(first.maximumGap, 150)
        XCTAssertEqual(try audio.defaultDevice(), before)
    }

    func testDifferentRatesAndListenerChurn() throws {
        let bus = try StereoBus(rate: 48000)
        let first = try XCTUnwrap(SSReaderCreate(bus.raw, 44100))
        defer { SSReaderFree(first) }
        var second: OpaquePointer?
        defer { SSReaderFree(second) }
        let input = (0..<480).flatMap { i -> [Float] in
            let value = Float(sin(Double(i) * 2 * .pi / 48))
            return [value, -value]
        }
        func render(_ reader: OpaquePointer, frames: Int) -> [Float] {
            var samples = [Float](repeating: 0, count: frames*2)
            samples.withUnsafeMutableBytes { bytes in
                var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: 2,
                    mDataByteSize: UInt32(bytes.count), mData: bytes.baseAddress))
                XCTAssertEqual(SSRender(UnsafeMutableRawPointer(reader), nil, nil, 0, UInt32(frames), &list), 0)
            }
            return samples
        }
        for tick in 0..<400 {
            if tick % 40 == 10 { second = SSReaderCreate(bus.raw, 48000) }
            if tick % 40 == 30 { SSReaderFree(second); second = nil }
            input.withUnsafeBytes { bytes in
                var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: 2,
                    mDataByteSize: UInt32(bytes.count), mData: UnsafeMutableRawPointer(mutating: bytes.baseAddress)))
                SSPublish(bus.raw, &list)
            }
            let chunk = render(first, frames: 441)
            if tick >= 6 {
                XCTAssertGreaterThan(chunk.map(abs).max() ?? 0, 0.98)
                XCTAssertEqual(chunk[4], -chunk[5], accuracy: 0.0001)
            }
            if let second { _ = render(second, frames: 480) }
        }
    }
}
