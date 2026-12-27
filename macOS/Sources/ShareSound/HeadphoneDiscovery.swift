import CoreAudio
import Foundation

extension Output {
    var isHeadphone: Bool {
        // USB Audio class reports 0x0302 for headphones and 0x0301 for speakers.
        if terminal == kAudioStreamTerminalTypeHeadphones || terminal == 0x0302 { return true }
        if terminal == kAudioStreamTerminalTypeSpeaker || terminal == 0x0301 { return false }
        let label = name.lowercased()
        guard transport == kAudioDeviceTransportTypeBuiltIn ||
              transport == kAudioDeviceTransportTypeUSB ||
              transport == kAudioDeviceTransportTypeBluetooth ||
              transport == kAudioDeviceTransportTypeBluetoothLE else { return false }
        return ["headphone", "headset", "airpod", "earbud", "airbud", "earphone", "earpod", "buds"]
            .contains(where: label.contains)
    }

    var isMacSpeaker: Bool {
        transport == kAudioDeviceTransportTypeBuiltIn && !isHeadphone
    }

    static func displayOrder(_ lhs: Output, _ rhs: Output) -> Bool {
        if lhs.isMacSpeaker != rhs.isMacSpeaker { return rhs.isMacSpeaker }
        return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }
}

/// Emit a device once per connection. Remember manually unchecked devices
/// through short Bluetooth renegotiations and changes to Core Audio IDs.
struct HeadphoneDiscovery {
    private var present = Set<String>()
    private var missing = Set<String>()
    private var hadHeadphones = false

    // An explicit Party Mode override lasts until the last listener leaves.
    mutating func partyModeChange(in outputs: [Output], members: Set<String>) -> Bool? {
        let hasHeadphones = outputs.contains { $0.isHeadphone && members.contains($0.id) }
        guard hadHeadphones != hasHeadphones else { return nil }
        hadHeadphones = hasHeadphones
        return hasHeadphones
    }

    mutating func arrivals(in outputs: [Output]) -> Set<String> {
        let now = Set(outputs.filter(\.isHeadphone).map(\.id))
        let joined = now.subtracting(present)
        let absent = present.subtracting(now)
        present = now.union(absent.subtracting(missing))
        missing = absent
        return joined
    }
}
