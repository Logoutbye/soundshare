import AppKit
import MediaPlayer

// Bluetooth AVRCP commands can go straight to Now Playing. The Mac's
// transport keys can also produce a separate auxiliary button event.
// Match one press to one command. Never monitor typing or volume.
final class TransportKeys {
    enum Key { case play, next, previous }
    private let lock = NSLock()
    private var last: (key: Key, time: TimeInterval)?
    private var monitors: [Any] = []
    private var allowKeys = false

    func setForwarding(_ enabled: Bool) {
        stop()
        guard enabled else { return }
        lock.lock()
        allowKeys = true
        lock.unlock()
        // Only auxiliary media-button events, without HID or keyboard access.
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .systemDefined, handler: { [weak self] in
            self?.record($0)
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .systemDefined, handler: { [weak self] event in
            self?.record(event)
            return event
        }) { monitors.append(local) }
    }

    private func record(_ event: NSEvent) {
        guard event.subtype.rawValue == 8, (event.data1 & 0xff00) == 0x0a00 else { return }
        let key: Key
        switch event.data1 >> 16 {
        case 16: key = .play
        case 17, 19: key = .next
        case 18, 20: key = .previous
        default: return
        }
        #if PARTY_CHECK
        print("Media key observed")
        fflush(stdout)
        #endif
        record(key, at: ProcessInfo.processInfo.systemUptime)
    }

    func record(_ key: Key, at time: TimeInterval) {
        lock.lock()
        if allowKeys { last = (key, time) }
        lock.unlock()
    }

    func consume(_ key: Key?, at time: TimeInterval) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard allowKeys, let last, last.key == key, time >= last.time, time - last.time < 0.2 else { return false }
        self.last = nil
        return true
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        lock.lock()
        allowKeys = false
        last = nil
        lock.unlock()
    }
}

/// macOS chooses which Now Playing app receives remote commands. It doesn't
/// identify the originating headset, so never change a listener's volume here.
final class PartyMode {
    private var handlers: [(command: MPRemoteCommand, token: Any, wasEnabled: Bool)] = []
    private var session: UUID?
    private let keys = TransportKeys()
    private var timer: Timer?

    private var activation: NSObjectProtocol?
    private var pendingReclaim: DispatchWorkItem?

    func setKeyboardForwarding(_ enabled: Bool) {
        guard session != nil else { return }
        keys.setForwarding(enabled)
        if !enabled { reclaim() }
    }

    func start(allowKeyboard: Bool = false, onCommand: @escaping () -> Void) {
        guard session == nil else { return }
        let id = UUID()
        session = id
        let remote = MPRemoteCommandCenter.shared()
        keys.setForwarding(allowKeyboard)
        activation = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.claimControls()
            self?.scheduleReclaim()
        }
        let commands: [(MPRemoteCommand, TransportKeys.Key?)] = [
            (remote.playCommand, .play), (remote.pauseCommand, .play),
            (remote.togglePlayPauseCommand, .play), (remote.stopCommand, nil),
            (remote.nextTrackCommand, .next), (remote.previousTrackCommand, .previous),
            (remote.skipForwardCommand, .next), (remote.skipBackwardCommand, .previous)
        ]
        for (command, key) in commands {
            let enabled = command.isEnabled
            let token = command.addTarget { [weak self, keys] event in
                // Let macOS try the actual player for a matching media key.
                if keys.consume(key, at: ProcessInfo.processInfo.systemUptime) {
                    #if PARTY_CHECK
                    print("Matched media key, passing through")
                    fflush(stdout)
                    #endif
                    DispatchQueue.main.async {
                        guard self?.session == id else { return }
                        self?.scheduleReclaim()
                    }
                    return .noSuchContent
                }
                DispatchQueue.main.async {
                    guard self?.session == id else { return }
                    onCommand()
                }
                return .success
            }
            handlers.append((command, token, enabled))
            command.isEnabled = true
        }
        claimControls()
        // Safari can register a fresh Now Playing item on navigation or autoplay.
        let refresh = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            self?.claimControls()
        }
        RunLoop.main.add(refresh, forMode: .common)
        timer = refresh
    }

    // Allow the player to handle one forwarded press before trying to take
    // back the Now Playing destination. Never send a play command to the player.
    private func scheduleReclaim() {
        pendingReclaim?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.reclaim() }
        pendingReclaim = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: item)
    }

    private func reclaim() {
        guard session != nil else { return }
        MPNowPlayingInfoCenter.default().playbackState = .paused
        claimControls()
    }

    private func claimControls() {
        guard session != nil else { return }
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = [
            MPMediaItemPropertyTitle: "ShareSound · Party Mode",
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: 1.0
        ]
        center.playbackState = .playing
    }

    func stop() {
        guard session != nil else { return }
        session = nil
        pendingReclaim?.cancel()
        pendingReclaim = nil
        if let activation { NSWorkspace.shared.notificationCenter.removeObserver(activation) }
        activation = nil
        timer?.invalidate()
        timer = nil
        keys.stop()
        let center = MPNowPlayingInfoCenter.default()
        center.playbackState = .stopped
        center.nowPlayingInfo = nil
        for handler in handlers {
            handler.command.removeTarget(handler.token)
            handler.command.isEnabled = handler.wasEnabled
        }
        handlers.removeAll()
    }

    deinit { stop() }
}
