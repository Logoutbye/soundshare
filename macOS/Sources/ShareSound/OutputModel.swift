import AppKit
import CoreAudio
import SwiftUI

final class OutputModel: ObservableObject {
    static let shared = OutputModel()
    @Published private(set) var outputs: [Output] = []
    @Published private(set) var selected: Set<String> = []
    @Published private(set) var current: AudioDeviceID?
    @Published private(set) var active = false
    @Published private(set) var partyMode = false
    @Published private(set) var blockedCommands = 0
    private var discovery = HeadphoneDiscovery()
    private let playbackGuard = PartyMode()
    @Published var allowMediaKeys = UserDefaults.standard.bool(forKey: "allowPartyMediaKeys") {
        didSet {
            guard allowMediaKeys != oldValue else { return }
            UserDefaults.standard.set(allowMediaKeys, forKey: "allowPartyMediaKeys")
            playbackGuard.setKeyboardForwarding(allowMediaKeys)
        }
    }

    func setPartyMode(_ enabled: Bool) {
        guard enabled != partyMode, !enabled || active else { return }
        if enabled {
            blockedCommands = 0
            playbackGuard.start(allowKeyboard: allowMediaKeys) { [weak self] in self?.blockedCommands += 1 }
        } else {
            playbackGuard.stop()
        }
        partyMode = enabled
    }

    private var selectionChanged = false
    @Published private(set) var busy = true
    @Published private(set) var message: String?
    @Published private(set) var volumes: [String: Double] = [:]
    private var volumeRevision = 0
    private let volumeLock = NSLock()

    var controlledOutputs: [Output] {
        let chosen = outputs.filter { selected.contains($0.id) && volumes[$0.id] != nil }
        if !selected.isEmpty { return chosen }
        return outputs.filter { $0.device == current && volumes[$0.id] != nil }
    }
    var groupVolume: Double {
        let values = controlledOutputs.compactMap { volumes[$0.id] }
        return values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
    }
    private var beforeMute: [String: Double] = [:]

    func toggleMute(_ device: Output) {
        guard let level = volumes[device.id] else { return }
        if level > 0 {
            beforeMute[device.id] = level
            setVolume(0, for: [device])
        } else if let previous = beforeMute.removeValue(forKey: device.id) {
            setVolume(previous, for: [device])
        } else {
            message = "Use the volume slider to set a listening level."
        }
    }

    func setVolume(_ value: Double, for devices: [Output]) {
        guard !devices.isEmpty else { return }
        volumeLock.lock()
        volumeRevision += 1
        volumeLock.unlock()
        for device in devices { volumes[device.id] = value }
        queue.async {
            var failures: [String] = []
            for device in devices {
                do { try self.system.setVolume(device.device, value: value) }
                catch { failures.append(device.name) }
            }
            if !failures.isEmpty {
                DispatchQueue.main.async { self.message = "Couldn’t change volume for " + failures.joined(separator: ", ") + "." }
            }
        }
    }


    private let system = CoreAudioSystem()
    private let queue = DispatchQueue(label: "dev.multiaudio.mac.audio")
    private lazy var standard = SharingSession(system: system)
    private lazy var route: PlaybackRoute = standard
    private static let routingKey = "useIndependentAudio"
    static func independentByDefault(in defaults: UserDefaults) -> Bool {
        guard #available(macOS 14.2, *) else { return false }
        return defaults.object(forKey: routingKey) as? Bool ?? true
    }

    @Published private(set) var independent = OutputModel.independentByDefault(in: .standard)

    func chooseIndependent(_ enabled: Bool) {
        guard !busy, !active, selected.isEmpty else { return }
        independent = enabled
        UserDefaults.standard.set(enabled, forKey: Self.routingKey)
        message = nil
    }
    @Published private(set) var scanning = false
    @Published private(set) var scanResult: String?
    private var scanTimer: Timer?
    private var scansRemaining = 0

    func refreshDevices() {
        guard !scanning else { return }
        scanTimer?.invalidate()
        scanResult = nil
        scanning = true
        scansRemaining = 3
        scanWhenReady()
    }

    // Core Audio can publish the Bluetooth connection before its output stream.
    // Repeat discovery without clearing existing selections or rebuilding the route.
    private func scanWhenReady() {
        if busy || refreshing {
            scheduleScan(after: 0.25)
            return
        }
        scansRemaining -= 1
        refresh(manual: true)
    }

    private func scheduleScan(after delay: TimeInterval) {
        scanTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            self?.scanWhenReady()
        }
    }

    private func finishScan(_ list: [Output]?) {
        if scansRemaining > 0 {
            scheduleScan(after: 1.2)
            return
        }
        scanning = false
        guard let list else { return }
        let count = list.filter(\.isHeadphone).count
        scanResult = count == 0 ? "No headphones available for audio." :
            count == 1 ? "1 headphone output available." : "\(count) headphone outputs available."
        scanTimer = Timer.scheduledTimer(withTimeInterval: 8, repeats: false) { [weak self] _ in
            self?.scanResult = nil
        }
    }

    private var refreshing = false
    private var timer: Timer?

    init() {
        perform { try self.standard.stop() }
        // React to automatic switches promptly. Keep the timer for device
        // discovery and recovery when Bluetooth settles after the event.
        // Listener registration can wait indefinitely for Core Audio. Keep it
        // on the audio queue so an unresponsive service cannot block app launch.
        queue.async { [weak self] in
            guard let self else { return }
            for selector in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDevices] {
                var key = AudioObjectPropertyAddress(mSelector: selector,
                    mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
                AudioObjectAddPropertyListenerBlock(self.system.system, &key, .main) { [weak self] _, _ in
                    self?.refresh()
                }
            }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    func toggle(_ output: Output) {
        if !selected.insert(output.id).inserted { selected.remove(output.id) }
        selectionChanged = true
        if !busy { applySelection() }
    }

    private func applySelection() {
        selectionChanged = false
        let choices = outputs.filter { selected.contains($0.id) }
        let separate = independent
        perform {
            if self.route.members.isEmpty {
                if #available(macOS 14.2, *), separate {
                    if self.standard.needsCleanup { try self.standard.stop() }
                    self.route = IndependentRoute(system: self.system)
                } else {
                    self.route = self.standard
                }
            }
            try self.route.apply(choices)
        }
    }

    private func perform(_ operation: @escaping () throws -> Void) {
        busy = true
        message = nil
        queue.async {
            do {
                try operation()
                self.snapshot(finished: true)
            } catch {
                self.snapshot(finished: true, notice: error.localizedDescription)
            }
        }
    }

    private func refresh(manual: Bool = false) {
        guard !busy && !refreshing && (manual || !scanning) else { return }
        refreshing = true
        queue.async {
            do { self.snapshot(finished: false, notice: try self.route.checkRoute(), manual: manual) }
            catch { self.snapshot(finished: false, notice: error.localizedDescription, manual: manual) }
        }
    }

    private func snapshot(finished: Bool, notice: String? = nil, manual: Bool = false) {
        volumeLock.lock()
        let revision = volumeRevision
        volumeLock.unlock()
        let members = Set(route.members.map(\.id))
        do {
            let currentID = try? system.defaultDevice()
            let list = try system.outputs()
                .filter { !$0.id.hasPrefix(SharingSession.prefix) }
                .sorted(by: Output.displayOrder)
            let levels = Dictionary(uniqueKeysWithValues: list.compactMap { output in
                system.volume(output.device).map { (output.id, $0) }
            })
            DispatchQueue.main.async {
                if self.volumeRevision == revision { self.volumes = levels }
                if self.listChanged(list, currentID) {
                    self.outputs = list
                    self.current = currentID
                }
                self.finishSnapshot(finished, members, notice, discovered: list)
                if manual { self.finishScan(list) }
            }
        } catch {
            DispatchQueue.main.async {
                self.finishSnapshot(finished, members, error.localizedDescription)
                if manual { self.finishScan(nil) }
            }
        }
    }

    private func listChanged(_ list: [Output], _ device: AudioDeviceID?) -> Bool {
        outputs != list || current != device
    }

    private func finishSnapshot(_ finished: Bool, _ members: Set<String>, _ notice: String?, discovered: [Output]? = nil) {
        refreshing = false
        // A poll may have started just before a click. Never overwrite newer input.
        guard finished || !busy else { return }
        let arrivals = discovered.map { discovery.arrivals(in: $0) } ?? []
        let desired = (selectionChanged ? selected : members).union(arrivals)
        if selected != desired { selected = desired }
        if active != !members.isEmpty { active = !members.isEmpty }
        if let enabled = discovery.partyModeChange(in: discovered ?? outputs, members: members) {
            setPartyMode(enabled)
        }
        if !active { setPartyMode(false) }
        if desired != members {
            applySelection()
            return
        }
        selectionChanged = false
        if let notice { message = notice }
        if finished { busy = false }
    }

    func finishBeforeQuit() throws {
        try queue.sync { try route.stop() }
        setPartyMode(false)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        if let url = Bundle.main.url(forResource: "ShareSoundIcon", withExtension: "icns"),
           let image = NSImage(contentsOf: url) {
            NSApp.applicationIconImage = image
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    // Closing the window leaves the menu bar controls and active sharing available.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        do {
            try OutputModel.shared.finishBeforeQuit()
            return .terminateNow
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t restore the sound output"
            alert.informativeText = error.localizedDescription + " You can change it in System Settings → Sound."
            alert.addButton(withTitle: "Retry")
            alert.addButton(withTitle: "Quit Anyway")
            if alert.runModal() == .alertSecondButtonReturn { return .terminateNow }
            do { try OutputModel.shared.finishBeforeQuit(); return .terminateNow }
            catch { return .terminateCancel }
        }
    }
}
