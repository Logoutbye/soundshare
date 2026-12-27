import CoreAudio
import Foundation

// Manual integration test. Only run with the listener's permission.
@main struct HardwareCheck {
    static func main() {
        do { try run() }
        catch { print(error.localizedDescription); exit(1) }
    }

    static func run() throws {
        let audio = CoreAudioSystem()
        let outputs = try audio.outputs()
        for port in outputs {
            print(port.name, port.device, port.channels, port.connection)
        }
        let pair = outputs.filter { $0.name == "External Headphones" || $0.name.contains("AirPods") }
        guard pair.count == 2, pair.allSatisfy({ $0.channels == 2 }) else {
            throw AudioFailure("Expected the wired headphones and AirPods.")
        }
        let before = try audio.defaultDevice()
        print("Original default", before)
        let route = SharingSession(system: audio, defaults: UserDefaults(suiteName: "dev.multiaudio.mac.check")!)
        try route.stop()
        try route.start(pair)
        defer { try? route.stop() }
        let group = try audio.defaultDevice()
        guard let info = try audio.outputs().first(where: { $0.device == group }), info.channels == 2,
              audio.ready(group, members: pair) else { throw AudioFailure("Unexpected device configuration.") }
        print("Shared default", group, "channels", info.channels, "active members", route.members.map(\.name))
        if CommandLine.arguments.contains("--chime") {
            let player = Process()
            player.executableURL = URL(fileURLWithPath: "/usr/bin/afplay")
            player.arguments = ["-v", "0.10", "/System/Library/Sounds/Glass.aiff"]
            try player.run()
            Thread.sleep(forTimeInterval: 0.28)
            print("During playback, default", try audio.defaultDevice(), "members ready", audio.ready(group, members: pair))
            player.waitUntilExit()
            print("afplay exit", player.terminationStatus)
            Thread.sleep(forTimeInterval: 0.7)
        }
        try route.stop()
        let restored = try audio.defaultDevice()
        print("Restored default", restored)
        guard restored == before, try audio.find(info.id) == nil else {
            throw AudioFailure("Check Sound settings. The original output was not restored cleanly.")
        }
    }
}
