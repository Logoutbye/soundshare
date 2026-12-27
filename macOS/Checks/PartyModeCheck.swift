import AppKit
import MediaPlayer

// Run while a video is playing. Tap the headset once and confirm the
// video keeps going. The probe never changes audio outputs or volume.
@main struct PartyModeCheck {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let mode = PartyMode()
        var received = 0
        mode.start {
            received += 1
            print("Received playback command", received)
            fflush(stdout)
        }
        print("Party Mode ready for 60 seconds")
        fflush(stdout)
        Timer.scheduledTimer(withTimeInterval: 60, repeats: false) { _ in
            mode.stop()
            let center = MPNowPlayingInfoCenter.default()
            print("Commands received:", received, "Released:", center.nowPlayingInfo == nil && center.playbackState == .stopped)
            fflush(stdout)
            app.terminate(nil)
        }
        app.run()
    }
}
