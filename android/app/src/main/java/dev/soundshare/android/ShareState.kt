package dev.soundshare.android

import android.app.Application
import android.os.Handler
import android.os.Looper
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update

data class InactiveDevice(val address: String, val name: String)

data class UiState(
    val outputs: List<Output> = emptyList(),
    /** Output Android is playing on right now. It is always part of the share. */
    val currentId: Int? = null,
    val selected: Set<Int> = emptySet(),
    /** Per-output level for the copies, 0..1. */
    val volumes: Map<Int, Float> = emptyMap(),
    /** The phone's own media volume, 0..1 (applies to the current output). */
    val systemVolume: Float = 0.5f,
    val systemSteps: Int = 15,
    /** Loudness of the current output, applied to the copies too. */
    val masterGain: Float = 0.25f,
    /** Outputs that turned out not to work alongside the others on this phone. */
    val hidden: Set<Int> = emptySet(),
    /** Paired Bluetooth devices that are connected but not the active one, so Android can't play to them. */
    val inactive: List<InactiveDevice> = emptyList(),
    val starting: Boolean = false,
    val sharing: Boolean = false,
    val message: String? = null,
) {
    val canStart: Boolean get() = currentId != null && currentId in selected && selected.size >= 2
}

/** Single source of truth shared by the screen and the sharing service. */
object ShareState {
    private val _state = MutableStateFlow(UiState())
    val state: StateFlow<UiState> = _state

    private lateinit var outputs: AudioOutputs
    private val handler = Handler(Looper.getMainLooper())
    /** Outputs present at the last refresh, so only newly connected ones join by themselves. */
    private var seen: Set<Int> = emptySet()
    private val poll = object : Runnable {
        override fun run() {
            refresh()
            handler.postDelayed(this, 400)
        }
    }

    fun init(app: Application) {
        outputs = AudioOutputs(app)
        outputs.register { refresh() }
        poll.run()
    }

    fun refresh() {
        val all = outputs.list()
        val currentRaw = outputs.current(all)
        val system = outputs.systemVolume()
        val steps = outputs.systemSteps()
        // As on the Mac: headphones join when they connect (and at launch). One you untick
        // stays off until it is reconnected, which gives it a new id. Screens never join alone.
        val arrivals = all.filter { it.kind != Output.Kind.HDMI && it.id !in seen }.map { it.id }.toSet()
        seen = all.map { it.id }.toSet()
        _state.update { s ->
            val list = all.filter { it.id !in s.hidden }
            val current = currentRaw?.takeIf { id -> list.any { it.id == id } }
            val selected = ((s.selected + arrivals) intersect list.map { it.id }.toSet()) + setOfNotNull(current)
            val gain = outputs.masterGain(list.firstOrNull { it.id == current })
            val inactive = outputs.inactiveBluetooth(list)
            if (list == s.outputs && current == s.currentId && selected == s.selected &&
                system == s.systemVolume && gain == s.masterGain && steps == s.systemSteps &&
                inactive == s.inactive
            ) s
            else s.copy(
                outputs = list, currentId = current, selected = selected,
                systemVolume = system, systemSteps = steps, masterGain = gain, inactive = inactive,
            )
        }
    }

    fun toggle(id: Int) = _state.update { s ->
        if (s.starting || id == s.currentId) s
        else s.copy(
            selected = if (id in s.selected) s.selected - id else s.selected + id,
            message = null,
        )
    }

    fun setVolume(id: Int, value: Float) =
        _state.update { it.copy(volumes = it.volumes + (id to value.coerceIn(0f, 1f))) }

    fun setSystemVolume(value: Float) {
        outputs.setSystemVolume(value)
        refresh()
    }

    fun beginStarting() = _state.update { it.copy(starting = true, message = null) }
    fun started() = _state.update { it.copy(starting = false, sharing = true, message = null) }
    fun failed(message: String) = _state.update { it.copy(starting = false, sharing = false, message = message) }
    fun stopped(message: String?) =
        _state.update { it.copy(starting = false, sharing = false, message = message ?: it.message) }

    /** This output can't play with the others on this phone: hide it so nobody has to struggle. */
    fun dropOutput(id: Int, message: String) = _state.update {
        it.copy(
            selected = it.selected - id,
            outputs = it.outputs.filter { o -> o.id != id },
            hidden = it.hidden + id,
            message = message,
        )
    }
}
