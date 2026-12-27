package dev.sharesound.android

import android.media.AudioDeviceInfo

/** One place sound can be played: phone speaker, headphones, Bluetooth, USB, ... */
class Output(
    val id: Int,
    val name: String,
    val kind: Kind,
    val info: AudioDeviceInfo,
) {
    enum class Kind(val label: String) {
        WIRED("Wired"),
        USB("USB"),
        BLUETOOTH("Bluetooth"),
        HEARING("Hearing aid"),
        HDMI("HDMI"),
    }

    // AudioDeviceInfo has no value equality, so compare the visible fields only.
    override fun equals(other: Any?) =
        other is Output && other.id == id && other.name == name && other.kind == kind

    override fun hashCode() = id
}
