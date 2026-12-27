package dev.soundshare.android

import android.annotation.SuppressLint
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import kotlin.math.pow
import kotlin.math.roundToInt

/** Finds the sound outputs Android currently knows about. */
class AudioOutputs(context: Context) {
    private val am = context.getSystemService(AudioManager::class.java)
    private var a2dp: BluetoothProfile? = null

    init {
        try {
            context.getSystemService(BluetoothManager::class.java)?.adapter?.getProfileProxy(
                context,
                object : BluetoothProfile.ServiceListener {
                    override fun onServiceConnected(profile: Int, proxy: BluetoothProfile) { a2dp = proxy }
                    override fun onServiceDisconnected(profile: Int) { a2dp = null }
                },
                BluetoothProfile.A2DP,
            )
        } catch (_: SecurityException) {}
    }

    /**
     * Bluetooth headphones that are connected but not the phone's active media device.
     * Most phones keep only one active, and Android can't play to the others.
     */
    @SuppressLint("MissingPermission")
    fun inactiveBluetooth(active: List<Output>): List<InactiveDevice> {
        val proxy = a2dp ?: return emptyList()
        return try {
            proxy.connectedDevices
                .filter { d -> active.none { it.info.address == d.address } }
                .map { InactiveDevice(it.address, it.name ?: "Bluetooth audio") }
        } catch (_: SecurityException) {
            emptyList()
        }
    }

    fun list(): List<Output> =
        am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
            .mapNotNull(::toOutput)
            .sortedWith(compareBy({ it.kind.ordinal }, { it.name }))

    /**
     * The output Android is using for music right now. The original sound already plays
     * there, so SoundShare only copies it to the *other* outputs.
     */
    fun current(outputs: List<Output>): Int? {
        if (Build.VERSION.SDK_INT >= 33) {
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .build()
            val routed = am.getAudioDevicesForAttributes(attrs)
            for (device in routed) {
                outputs.firstOrNull { it.id == device.id }?.let { return it.id }
            }
        }
        // Older Android: use Android's usual priority order.
        val order = listOf(
            Output.Kind.WIRED, Output.Kind.USB, Output.Kind.BLUETOOTH,
            Output.Kind.HEARING, Output.Kind.HDMI,
        )
        for (kind in order) {
            outputs.firstOrNull { it.kind == kind }?.let { return it.id }
        }
        return null
    }

    fun systemVolume(): Float {
        val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        return if (max == 0) 0f else am.getStreamVolume(AudioManager.STREAM_MUSIC).toFloat() / max
    }

    fun systemSteps(): Int = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)

    /**
     * How loud the phone's volume setting makes the *current* output, 0..1 (1 = maximum).
     * Copies on other outputs ignore the phone volume, so we apply this same amount to them
     * and one volume control drives everything.
     */
    fun masterGain(current: Output?): Float {
        val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        val index = am.getStreamVolume(AudioManager.STREAM_MUSIC)
        if (max <= 0 || index <= 0) return 0f
        val linear = (index.toFloat() / max).let { it * it }
        if (current == null) return linear
        return try {
            val type = current.info.type
            val top = am.getStreamVolumeDb(AudioManager.STREAM_MUSIC, max, type)
            val low = am.getStreamVolumeDb(AudioManager.STREAM_MUSIC, 1, type)
            // Bluetooth with absolute volume reports a flat curve: use a simple curve instead.
            if (top - low < 3f) linear
            else 10f.pow((am.getStreamVolumeDb(AudioManager.STREAM_MUSIC, index, type) - top) / 20f).coerceIn(0f, 1f)
        } catch (_: Exception) {
            linear
        }
    }

    fun setSystemVolume(value: Float) {
        val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        try {
            am.setStreamVolume(AudioManager.STREAM_MUSIC, (value * max).roundToInt().coerceIn(0, max), 0)
        } catch (_: SecurityException) {}
    }

    /** Calls [onChange] on the main thread when a device is plugged in or removed. */
    fun register(onChange: () -> Unit): AutoCloseable {
        val callback = object : AudioDeviceCallback() {
            override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>?) = onChange()
            override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>?) = onChange()
        }
        am.registerAudioDeviceCallback(callback, Handler(Looper.getMainLooper()))
        return AutoCloseable { am.unregisterAudioDeviceCallback(callback) }
    }

    private fun toOutput(d: AudioDeviceInfo): Output? {
        val product = d.productName?.toString()?.trim().orEmpty()
        val (kind, fallback) = when (d.type) {
            AudioDeviceInfo.TYPE_WIRED_HEADSET,
            AudioDeviceInfo.TYPE_WIRED_HEADPHONES -> Output.Kind.WIRED to "Wired headphones"
            AudioDeviceInfo.TYPE_LINE_ANALOG,
            AudioDeviceInfo.TYPE_LINE_DIGITAL -> Output.Kind.WIRED to "Line out"
            AudioDeviceInfo.TYPE_USB_DEVICE,
            AudioDeviceInfo.TYPE_USB_HEADSET -> Output.Kind.USB to "USB audio"
            AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
            AudioDeviceInfo.TYPE_BLE_HEADSET,
            AudioDeviceInfo.TYPE_BLE_SPEAKER -> Output.Kind.BLUETOOTH to "Bluetooth audio"
            AudioDeviceInfo.TYPE_HEARING_AID -> Output.Kind.HEARING to "Hearing aid"
            AudioDeviceInfo.TYPE_HDMI,
            AudioDeviceInfo.TYPE_HDMI_ARC -> Output.Kind.HDMI to "HDMI display"
            else -> return null // phone speaker (cannot be shared reliably), earpiece, calls, buses
        }
        // Wired entries report the phone's model name, which is not helpful.
        val useProduct = product.isNotEmpty() && kind != Output.Kind.WIRED
        return Output(d.id, if (useProduct) product else fallback, kind, d)
    }
}
