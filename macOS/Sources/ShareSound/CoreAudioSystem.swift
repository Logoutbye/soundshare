import CoreAudio
import Foundation

struct Output: Identifiable, Equatable {
    let id: String
    let device: AudioDeviceID
    let name: String
    let transport: UInt32
    let channels: Int
    var terminal: UInt32 = 0

    var connection: String {
        switch transport {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: "Bluetooth"
        case kAudioDeviceTransportTypeBuiltIn: "Built-in"
        case kAudioDeviceTransportTypeUSB: "USB"
        case kAudioDeviceTransportTypeHDMI: "HDMI"
        case kAudioDeviceTransportTypeDisplayPort: "DisplayPort"
        case kAudioDeviceTransportTypeAirPlay: "AirPlay"
        case kAudioDeviceTransportTypeThunderbolt: "Thunderbolt"
        case kAudioDeviceTransportTypeVirtual: "Virtual"
        case kAudioDeviceTransportTypeAggregate: "Combined"
        default: "Audio device"
        }
    }
}

struct AudioFailure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

protocol AudioSystem {
    func outputs() throws -> [Output]
    func defaultDevice() throws -> AudioDeviceID
    func setDefault(_ device: AudioDeviceID) throws
    func create(_ members: [Output], uid: String) throws -> AudioDeviceID
    func update(_ device: AudioDeviceID, members: [Output]) throws
    func activeIDs(_ device: AudioDeviceID) throws -> Set<String>
    func ready(_ device: AudioDeviceID, members: [Output]) -> Bool
    func destroy(_ device: AudioDeviceID) throws
    func find(_ uid: String) throws -> AudioDeviceID?
}

struct CoreAudioSystem: AudioSystem {
    let system = AudioObjectID(kAudioObjectSystemObject)
    private func check(_ result: OSStatus, _ action: String) throws {
        guard result == noErr else {
            throw AudioFailure("Couldn’t \(action). Core Audio error \(result).")
        }
    }

    private func address(_ selector: UInt32, scope: UInt32 = kAudioObjectPropertyScopeGlobal)
        -> AudioObjectPropertyAddress {
        .init(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private func number(_ object: AudioObjectID, _ selector: UInt32) throws -> UInt32 {
        var key = address(selector)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout.size(ofValue: value))
        try check(AudioObjectGetPropertyData(object, &key, 0, nil, &size, &value), "read device status")
        return value
    }

    private func string(_ object: AudioObjectID, _ selector: UInt32) throws -> String {
        var key = address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout.size(ofValue: value))
        try check(AudioObjectGetPropertyData(object, &key, 0, nil, &size, &value), "identify the device")
        guard let value else { throw AudioFailure("Missing device identity.") }
        return value.takeRetainedValue() as String
    }

    private func objects(_ object: AudioObjectID, _ selector: UInt32,
                         scope: UInt32 = kAudioObjectPropertyScopeGlobal) throws -> [AudioObjectID] {
        var key = address(selector, scope: scope)
        var size: UInt32 = 0
        try check(AudioObjectGetPropertyDataSize(object, &key, 0, nil, &size), "list audio devices")
        guard size > 0 else { return [] }
        let stride = MemoryLayout<AudioObjectID>.stride
        var values = [AudioObjectID](repeating: 0, count: Int(size) / stride)
        try values.withUnsafeMutableBytes { bytes in
            try check(AudioObjectGetPropertyData(object, &key, 0, nil, &size, bytes.baseAddress!), "list outputs")
        }
        return Array(values.prefix(Int(size) / stride))
    }

    private func channels(_ id: AudioDeviceID) throws -> Int {
        var key = address(kAudioDevicePropertyStreamConfiguration, scope: kAudioObjectPropertyScopeOutput)
        var size: UInt32 = 0
        try check(AudioObjectGetPropertyDataSize(id, &key, 0, nil, &size), "read output channels")
        guard size >= MemoryLayout<UInt32>.size else { return 0 }
        let data = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { data.deallocate() }
        try check(AudioObjectGetPropertyData(id, &key, 0, nil, &size, data), "read output format")
        let list = UnsafeMutableAudioBufferListPointer(data.assumingMemoryBound(to: AudioBufferList.self))
        return list.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    func outputs() throws -> [Output] {
        try objects(system, kAudioHardwarePropertyDevices).compactMap { device in
            guard let count = try? channels(device), count > 0,
                  (try? number(device, kAudioDevicePropertyDeviceIsAlive)) == 1,
                  let id = try? string(device, kAudioDevicePropertyDeviceUID),
                  let name = try? string(device, kAudioObjectPropertyName) else { return nil }
            let stream = try? objects(device, kAudioDevicePropertyStreams, scope: kAudioDevicePropertyScopeOutput).first
            let terminal = stream.flatMap { try? number($0, kAudioStreamPropertyTerminalType) }
            return Output(id: id, device: device, name: name,
                          transport: (try? number(device, kAudioDevicePropertyTransportType)) ?? 0,
                          channels: count, terminal: terminal ?? 0)
        }
    }

    func find(_ uid: String) throws -> AudioDeviceID? {
        try objects(system, kAudioHardwarePropertyDevices).first {
            (try? string($0, kAudioDevicePropertyDeviceUID)) == uid
        }
    }

    func defaultDevice() throws -> AudioDeviceID {
        try number(system, kAudioHardwarePropertyDefaultOutputDevice)
    }

    func setDefault(_ device: AudioDeviceID) throws {
        var key = address(kAudioHardwarePropertyDefaultOutputDevice)
        var value = device
        try check(AudioObjectSetPropertyData(system, &key, 0, nil, UInt32(MemoryLayout.size(ofValue: value)), &value),
                  "switch the Mac’s output")
        for _ in 0..<30 {
            if try defaultDevice() == device { return }
            Thread.sleep(forTimeInterval: 0.03)
        }
        throw AudioFailure("macOS didn’t switch outputs. Check Sound settings.")
    }

    /// The main volume control is preferred. Some devices expose only per-channel controls.
    private func volumeElements(_ device: AudioDeviceID) -> [UInt32] {
        func writable(_ element: UInt32) -> Bool {
            var property = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput, mElement: element)
            var settable: DarwinBoolean = false
            return AudioObjectHasProperty(device, &property) &&
                AudioObjectIsPropertySettable(device, &property, &settable) == noErr && settable.boolValue
        }
        if writable(0) { return [0] }
        let elements: [UInt32] = [1, 2]
        return elements.allSatisfy(writable) ? elements : []
    }

    func volume(_ device: AudioDeviceID) -> Double? {
        let elements = volumeElements(device)
        guard !elements.isEmpty else { return nil }
        var values: [Float32] = []
        for element in elements {
            var property = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput, mElement: element)
            var value: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            guard AudioObjectGetPropertyData(device, &property, 0, nil, &size, &value) == noErr else { return nil }
            values.append(value)
        }
        return Double(values.reduce(0, +) / Float32(values.count))
    }

    func setVolume(_ device: AudioDeviceID, value: Double) throws {
        let elements = volumeElements(device)
        guard !elements.isEmpty else { throw AudioFailure("This output does not offer volume control on this Mac.") }
        for element in elements {
            var property = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput, mElement: element)
            var scalar = Float32(max(0, min(1, value)))
            try check(AudioObjectSetPropertyData(device, &property, 0, nil,
                      UInt32(MemoryLayout<Float32>.size), &scalar), "change volume")
        }
    }

    static func description(_ members: [Output], uid: String, isPrivate: Bool) -> [String: Any] {
        let subs: [[String: Any]] = members.enumerated().map { index, output in
            [kAudioSubDeviceUIDKey: output.id, kAudioSubDeviceDriftCompensationKey: index == 0 ? 0 : 1]
        }
        return [
            kAudioAggregateDeviceNameKey: "ShareSound",
            kAudioAggregateDeviceUIDKey: uid,
            kAudioAggregateDeviceIsPrivateKey: isPrivate ? 1 : 0,
            kAudioAggregateDeviceIsStackedKey: 1,
            kAudioAggregateDeviceMainSubDeviceKey: members[0].id,
            kAudioAggregateDeviceSubDeviceListKey: subs
        ]
    }

    func create(_ members: [Output], uid: String) throws -> AudioDeviceID {
        try makeDevice(members, uid: uid, isPrivate: false)
    }

    func makeDevice(_ members: [Output], uid: String, isPrivate: Bool) throws -> AudioDeviceID {
        guard !members.isEmpty else { throw AudioFailure("Choose outputs first.") }
        var device = AudioDeviceID(kAudioObjectUnknown)
        let spec = Self.description(members, uid: uid, isPrivate: isPrivate)
        try check(AudioHardwareCreateAggregateDevice(spec as CFDictionary, &device), "combine these outputs")
        return device
    }

    func update(_ device: AudioDeviceID, members: [Output]) throws {
        var property = address(kAudioAggregateDevicePropertyFullSubDeviceList)
        let list = members.map(\.id) as CFArray
        try withUnsafePointer(to: list) { pointer in
            try check(AudioObjectSetPropertyData(device, &property, 0, nil,
                      UInt32(MemoryLayout<CFArray>.size), pointer), "update shared outputs")
        }
        for _ in 0..<60 {
            if ready(device, members: members) { break }
            Thread.sleep(forTimeInterval: 0.05)
        }
        guard ready(device, members: members) else {
            throw AudioFailure("macOS couldn’t activate the updated outputs.")
        }
        // A new member may use a different sample clock. Follow the actual clock
        // selected by Core Audio if the previous main device left the group.
        let main = try string(device, kAudioAggregateDevicePropertyMainSubDevice)
        for sub in try objects(device, kAudioAggregateDevicePropertyActiveSubDeviceList) {
            let uid = try string(sub, kAudioDevicePropertyDeviceUID)
            var key = address(kAudioSubDevicePropertyDriftCompensation)
            var drift: UInt32 = uid == main ? 0 : 1
            if (try? number(sub, key.mSelector)) == drift { continue }
            var writable = DarwinBoolean(false)
            if AudioObjectIsPropertySettable(sub, &key, &writable) == noErr && writable.boolValue {
                try check(AudioObjectSetPropertyData(sub, &key, 0, nil, 4, &drift), "sync output clocks")
            }
        }
    }

    func activeIDs(_ device: AudioDeviceID) throws -> Set<String> {
        let active = try objects(device, kAudioAggregateDevicePropertyActiveSubDeviceList)
        return Set(try active.map { try string($0, kAudioDevicePropertyDeviceUID) })
    }

    func ready(_ device: AudioDeviceID, members: [Output]) -> Bool {
        guard let width = try? channels(device), width > 0,
              width <= members.map(\.channels).max() ?? 0 else { return false }
        return (try? activeIDs(device)) == Set(members.map(\.id))
    }

    func destroy(_ device: AudioDeviceID) throws {
        let uid = try string(device, kAudioDevicePropertyDeviceUID)
        try check(AudioHardwareDestroyAggregateDevice(device), "remove the shared output")
        for _ in 0..<40 {
            if try find(uid) == nil { return }
            Thread.sleep(forTimeInterval: 0.05)
        }
        throw AudioFailure("macOS is still removing the shared output. Try stopping again.")
    }
}
