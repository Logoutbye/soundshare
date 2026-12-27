import CoreAudio
import Foundation

// Exercise real device membership with silence on a private route.
// Never replace the user's default output or change volume.
@main struct LiveGroupCheck {
    static func main() throws {
        let audio = CoreAudioSystem()
        let original = try audio.defaultDevice()
        let ports = try audio.outputs().filter { $0.channels == 2 && !$0.id.hasPrefix("dev.multiaudio.mac.route.") }
        guard let first = ports.first(where: { $0.connection == "Bluetooth" }),
              let second = ports.first(where: { $0.id != first.id }) else {
            throw AudioFailure("Connect a Bluetooth headset and another stereo device.")
        }
        let uid = "dev.multiaudio.mac.check." + UUID().uuidString
        let group = try audio.makeDevice([first, second], uid: uid, isPrivate: true)
        defer { try? audio.destroy(group) }
        func verify(_ expected: [Output]) throws {
            for _ in 0..<60 {
                if audio.ready(group, members: expected) { break }
                Thread.sleep(forTimeInterval: 0.05)
            }
            guard audio.ready(group, members: expected), try audio.defaultDevice() == original else {
                throw AudioFailure("Unexpected group or default output.")
            }
            print("Ready", group, expected.map(\.name))
        }
        try verify([first, second])
        let frames = DispatchSemaphore(value: 0)
        var proc: AudioDeviceIOProcID?
        let status = AudioDeviceCreateIOProcIDWithBlock(&proc, group, nil) { _, _, _, output, _ in
            for buffer in UnsafeMutableAudioBufferListPointer(output) {
                if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
            }
            frames.signal()
        }
        guard status == 0, let proc else { throw AudioFailure("Cannot create audio callback.") }
        defer { AudioDeviceDestroyIOProcID(group, proc) }
        guard AudioDeviceStart(group, proc) == 0 else { throw AudioFailure("Cannot start audio.") }
        defer { AudioDeviceStop(group, proc) }
        for selection in [[first], [first, second], [second], [second, first]] {
            try audio.update(group, members: selection)
            try verify(selection)
            while frames.wait(timeout: .now()) == .success {}
            guard frames.wait(timeout: .now() + 2) == .success else { throw AudioFailure("Audio callback stopped.") }
            print("Audio callback continued")
        }
    }
}
