import AudioBus
import AudioToolbox
import CoreAudio
import Foundation

private func requireAudio(_ status: OSStatus, _ action: String) throws {
    guard status == noErr else { throw AudioFailure("Couldn’t \(action) (\(status)).") }
}

private func readRate(_ device: AudioDeviceID) throws -> Double {
    var key = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyNominalSampleRate,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var rate = 0.0
    var size = UInt32(MemoryLayout.size(ofValue: rate))
    try requireAudio(AudioObjectGetPropertyData(device, &key, 0, nil, &size, &rate), "read sample rate")
    guard (8000...192000).contains(rate) else { throw AudioFailure("Invalid audio sample rate.") }
    return rate
}

final class StereoBus {
    let raw: OpaquePointer
    init(rate: Double) throws {
        guard let raw = SSBusCreate(rate) else { throw AudioFailure("Couldn’t allocate the audio buffer.") }
        self.raw = raw
    }
    deinit { SSBusFree(raw) }
}

/// One output-only HAL unit per listener. It stays pinned to that hardware
/// device even if joining a new headset changes the system default.
final class ListenerStream {
    private let bus: StereoBus
    private var unit: AudioUnit?
    private var reader: OpaquePointer?
    let output: Output
    let rate: Double

    init(_ output: Output, bus: StereoBus) throws {
        self.output = output
        self.bus = bus
        rate = try readRate(output.device)
        var spec = AudioComponentDescription(componentType: kAudioUnitType_Output,
            componentSubType: kAudioUnitSubType_HALOutput, componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0, componentFlagsMask: 0)
        guard let component = AudioComponentFindNext(nil, &spec) else { throw AudioFailure("Missing HAL output.") }
        try requireAudio(AudioComponentInstanceNew(component, &unit), "create an output")
        guard let unit else { throw AudioFailure("No audio output available.") }
        var id = output.device
        try requireAudio(AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice,
            kAudioUnitScope_Global, 0, &id, 4), "select \(output.name)")
        var format = AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagsNativeFloatPacked, mBytesPerPacket: 8, mFramesPerPacket: 1,
            mBytesPerFrame: 8, mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0)
        try requireAudio(AudioUnitSetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input,
            0, &format, UInt32(MemoryLayout.size(ofValue: format))), "set stereo format on \(output.name)")
        reader = SSReaderCreate(bus.raw, rate)
        guard let reader else { throw AudioFailure("Couldn’t create listener buffer.") }
        var callback = AURenderCallbackStruct(inputProc: {
            SSRender($0, $1, $2, $3, $4, $5)
        }, inputProcRefCon: UnsafeMutableRawPointer(reader))
        try requireAudio(AudioUnitSetProperty(unit, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input,
            0, &callback, UInt32(MemoryLayout.size(ofValue: callback))), "register audio output")
        try requireAudio(AudioUnitInitialize(unit), "initialize \(output.name)")
        try requireAudio(AudioOutputUnitStart(unit), "start \(output.name)")
    }

    var renderCount: UInt64 { SSRenderCount(reader) }
    var maximumGap: Double {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return Double(SSMaxGap(reader)) * Double(info.numer) / Double(info.denom) / 1e6
    }

    deinit {
        if let unit {
            AudioOutputUnitStop(unit)
            AudioUnitUninitialize(unit)
            AudioComponentInstanceDispose(unit)
        }
        SSReaderFree(reader)
    }
}

@available(macOS 14.2, *)
final class SystemMix {
    private var tap: AudioObjectID = 0
    private var input: AudioDeviceID = 0
    private var proc: AudioDeviceIOProcID?
    private(set) var bus: StereoBus!

    static func currentAudioProcess() throws -> AudioObjectID {
        var pid = getpid()
        var process: AudioObjectID = 0
        var key = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 4
        try requireAudio(AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &key, 4,
            &pid, &size, &process), "identify ShareSound’s audio process")
        guard process != 0 else { throw AudioFailure("Cannot exclude ShareSound from the mix.") }
        return process
    }

    convenience init() throws {
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [try Self.currentAudioProcess()])
        description.muteBehavior = .mutedWhenTapped
        try self.init(description: description)
    }

    init(description: CATapDescription) throws {
        var size: UInt32 = 0
        var key = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        description.name = "ShareSound • App audio"
        description.isPrivate = true
        try requireAudio(AudioHardwareCreateProcessTap(description, &tap), "access app audio. Check System Audio Recording permission")
        let spec: [String: Any] = [
            kAudioAggregateDeviceNameKey: "ShareSound Input",
            kAudioAggregateDeviceUIDKey: SharingSession.prefix + UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString]]
        ]
        try requireAudio(AudioHardwareCreateAggregateDevice(spec as CFDictionary, &input), "create app audio input")
        var format = AudioStreamBasicDescription()
        size = UInt32(MemoryLayout.size(ofValue: format))
        try requireAudio(AudioObjectGetPropertyData(tap, &key, 0, nil, &size, &format), "read tap format")
        guard format.mFormatID == kAudioFormatLinearPCM, format.mChannelsPerFrame == 2,
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0, format.mBitsPerChannel == 32 else {
            throw AudioFailure("Unsupported app audio format.")
        }
        let mix = try StereoBus(rate: readRate(input))
        bus = mix
        try requireAudio(AudioDeviceCreateIOProcIDWithBlock(&proc, input, nil) { _, buffers, _, _, _ in
            SSPublish(mix.raw, buffers)
        }, "connect app audio")
    }

    func start() throws {
        guard let proc else { throw AudioFailure("No app audio input.") }
        try requireAudio(AudioDeviceStart(input, proc), "start app audio. Check System Audio Recording permission")
    }

    deinit {
        if let proc {
            AudioDeviceStop(input, proc)
            AudioDeviceDestroyIOProcID(input, proc)
        }
        if input != 0 { AudioHardwareDestroyAggregateDevice(input) }
        if tap != 0 { AudioHardwareDestroyProcessTap(tap) }
    }
}

protocol PlaybackRoute: AnyObject {
    var members: [Output] { get }
    func apply(_ selected: [Output]) throws
    func checkRoute() throws -> String?
    func stop() throws
}

extension SharingSession: PlaybackRoute {}

/// All lifetime changes happen on OutputModel's audio queue. The input owns
/// the one clock shared by all readers and never follows a particular listener.
@available(macOS 14.2, *)
final class IndependentRoute: PlaybackRoute {
    private let system: CoreAudioSystem
    private var source: SystemMix?
    private var listeners: [String: ListenerStream] = [:]
    var members: [Output] { listeners.values.map(\.output) }

    init(system: CoreAudioSystem) { self.system = system }

    func apply(_ selected: [Output]) throws {
        guard !selected.isEmpty else { return stop() }
        let available = try system.outputs()
        guard selected.allSatisfy({ item in
            !item.id.hasPrefix(SharingSession.prefix) &&
            available.contains { $0.id == item.id && $0.device == item.device }
        }) else { throw AudioFailure("An output disconnected. Try again.") }

        // Build the next set before retiring anything. A failed join leaves
        // the existing listener streams and the system mix untouched.
        let mix = try source ?? SystemMix()
        var next: [String: ListenerStream] = [:]
        for output in selected {
            if let current = listeners[output.id], current.output.device == output.device,
               current.rate == (try? readRate(output.device)) {
                next[output.id] = current
            } else {
                next[output.id] = try ListenerStream(output, bus: mix.bus)
            }
        }
        if source == nil { try mix.start() }
        source = mix
        listeners = next
    }

    func checkRoute() throws -> String? {
        guard let source else { return nil }
        let available = try system.outputs()
        let remaining = members.compactMap { member in available.first { $0.id == member.id } }
        if remaining.isEmpty {
            stop()
            return "All selected outputs disconnected."
        }
        // Discard dead ports even if another port is temporarily unavailable.
        let ids = Set(remaining.map(\.id))
        listeners = listeners.filter { ids.contains($0.key) }
        for port in remaining {
            guard let stream = listeners[port.id], let rate = try? readRate(port.device) else { continue }
            if port.device != stream.output.device || rate != stream.rate {
                listeners[port.id] = try ListenerStream(port, bus: source.bus)
            }
        }
        return nil
    }

    func stop() {
        listeners.removeAll()
        source = nil
    }
}
