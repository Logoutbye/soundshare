import CoreAudio
import Foundation

// Serialized by the app's audio queue. Keep the UID across abnormal termination
// because a device visible to other apps can survive its creating process.
final class SharingSession {
    private struct SavedRoute: Codable {
        let uid: String
        let previous: String
    }
    static let prefix = "dev.multiaudio.mac.route."
    private let system: AudioSystem
    private let defaults: UserDefaults
    private let key = "managedRoute"
    private(set) var members: [Output] = []
    private var created: AudioDeviceID?
    private var saved: SavedRoute? {
        get {
            guard let data = defaults.data(forKey: key) else { return nil }
            return try? JSONDecoder().decode(SavedRoute.self, from: data)
        }
        set {
            if let newValue { defaults.set(try? JSONEncoder().encode(newValue), forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }
    }
    var active: Bool { !members.isEmpty }
    private var directPrevious: String?
    var needsCleanup: Bool { saved != nil || directPrevious != nil }

    private var knownOutputs = Set<String>()
    private var justConnected = Set<String>()
    private var missedChecks = 0

    func apply(_ selected: [Output]) throws {
        guard !selected.isEmpty else { return try stop() }
        guard active else {
            if needsCleanup { try stop() }
            return try start(selected)
        }
        let available = try system.outputs()
        let wanted = Set(selected.map(\.id))
        guard wanted.count == selected.count, selected.allSatisfy({
            available.contains($0) && !$0.id.hasPrefix(Self.prefix)
        }) else { throw AudioFailure("An output is no longer connected.") }

        if let group = created {
            // Retain the clock and order of existing listeners. Even a group
            // reduced to one listener keeps its device ID until cleared.
            let retained = members.compactMap { old in selected.first { $0.id == old.id } }
            let next = retained + selected.filter { !retained.contains($0) }
            if next == members && system.ready(group, members: next) { return }
            do {
                try system.update(group, members: next)
            } catch {
                let rollback = members.filter { available.contains($0) }
                if !rollback.isEmpty, !system.ready(group, members: rollback) {
                    try system.update(group, members: rollback)
                }
                members = rollback
                throw error
            }
            members = next
            missedChecks = 0
            return
        }

        if selected.count == 1 {
            if try system.defaultDevice() != selected[0].device { try system.setDefault(selected[0].device) }
            members = selected
            return
        }
        // Promote a direct route only after the group is ready.
        let old = members
        let previous = directPrevious
        directPrevious = nil
        members = []
        do {
            try start(selected, restoreTo: previous)
        } catch {
            if !needsCleanup, (try? system.defaultDevice()) == old.first?.device {
                directPrevious = previous
                members = old
            }
            throw error
        }
    }

    init(system: AudioSystem, defaults: UserDefaults = .standard) {
        self.system = system
        self.defaults = defaults
    }

    func start(_ selected: [Output], restoreTo: String? = nil) throws {
        guard !needsCleanup else { throw AudioFailure("Stop the previous session first.") }
        let available = try system.outputs()
        knownOutputs = Set(available.map(\.id))
        justConnected = []
        missedChecks = 0
        let ids = Set(selected.map(\.id))
        guard !selected.isEmpty, ids.count == selected.count,
              selected.allSatisfy({ available.contains($0) && !$0.id.hasPrefix(Self.prefix) }) else {
            throw AudioFailure("Choose at least one connected output.")
        }
        let original = try system.defaultDevice()
        guard let previous = available.first(where: { $0.device == original }) else {
            throw AudioFailure("Choose a default sound output in macOS first.")
        }
        if selected.count == 1 {
            let target = selected[0]
            if target.device != original { try system.setDefault(target.device) }
            directPrevious = previous.id
            members = selected
            return
        }
        // A local hardware clock is generally more stable than a wireless one.
        let ordered = selected.filter { $0.connection != "Bluetooth" } +
                      selected.filter { $0.connection == "Bluetooth" }
        let uid = Self.prefix + UUID().uuidString
        saved = SavedRoute(uid: uid, previous: restoreTo ?? previous.id)
        do {
            let id = try system.create(ordered, uid: uid)
            created = id
            for _ in 0..<60 {
                if system.ready(id, members: ordered) { break }
                Thread.sleep(forTimeInterval: 0.05)
            }
            guard system.ready(id, members: ordered) else {
                throw AudioFailure("macOS couldn’t activate all selected outputs together. Reconnect them or try a smaller group.")
            }
            guard try system.defaultDevice() == original else {
                throw AudioFailure("The Mac’s output changed during setup. Try again.")
            }
            try system.setDefault(id)
            members = ordered
        } catch {
            let cause = error
            try stop()
            throw cause
        }
    }

    func checkRoute() throws -> String? {
        guard let first = members.first else { return nil }
        let ports = try system.outputs().filter { !$0.id.hasPrefix(Self.prefix) }
        let ids = Set(ports.map(\.id))
        let arrivals = ids.subtracting(knownOutputs)
        let recent = arrivals.union(justConnected)
        knownOutputs = ids
        justConnected = arrivals
        let current = try system.defaultDevice()
        let present = members.compactMap { member in ports.first { $0.id == member.id } }
        let expected = created ?? present.first?.device ?? first.device
        if created == nil, let refreshed = present.first { members = [refreshed] }

        // macOS may move the default to newly attached headphones a poll
        // after discovery. Reclaim it once, but respect later manual switches.
        if current != expected {
            // The default may change before the new port has finished registering.
            if !ports.contains(where: { $0.device == current }), missedChecks == 0 {
                missedChecks = 1
                return nil
            }
            let arrived = ports.contains { $0.device == current && recent.contains($0.id) }
            if !present.isEmpty && (arrived || (created != nil && present.count < members.count)) {
                try system.setDefault(expected)
                justConnected = []
            } else {
                try stop()
                return "The Mac’s output changed."
            }
        }
        guard let group = created else {
            missedChecks = 0
            return nil
        }
        if present.count == members.count && system.ready(group, members: present) {
            members = present
            missedChecks = 0
            return nil
        }
        // One bad sample is common during Bluetooth renegotiation.
        missedChecks += 1
        guard missedChecks >= 2 else { return nil }
        if present.isEmpty {
            try stop()
            return "All selected outputs disconnected."
        }
        let live = try system.activeIDs(group)
        let remaining = present.filter { live.contains($0.id) }
        let next = remaining.isEmpty ? present : remaining
        try apply(next)
        return nil
    }

    func stop() throws {
        if let previous = directPrevious {
            if let target = members.first, previous != target.id,
               try system.defaultDevice() == target.device,
               let original = try system.outputs().first(where: { $0.id == previous }) {
                try system.setDefault(original.device)
            }
            directPrevious = nil
            members = []
            return
        }
        guard let route = saved, route.uid.hasPrefix(Self.prefix) else { return }
        if let id = try system.find(route.uid) {
            if try system.defaultDevice() == id {
                let outputs = try system.outputs()
                let previous = outputs.first { $0.id == route.previous }
                let remaining = outputs.first { output in members.contains { $0.id == output.id } }
                guard let next = previous ?? remaining ?? outputs.first(where: { $0.device != id }) else {
                    throw AudioFailure("Connect an output so the Mac can leave sharing mode.")
                }
                try system.setDefault(next.device)
            }
            members = []
            try system.destroy(id)
        }
        members = []
        created = nil
        saved = nil
    }
}
