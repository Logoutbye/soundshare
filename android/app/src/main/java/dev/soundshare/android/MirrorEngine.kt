package dev.soundshare.android

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioPlaybackCaptureConfiguration
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.projection.MediaProjection
import android.os.Handler
import android.os.Looper
import android.os.Process
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit

private const val RATE = 48_000
private const val CHUNK_SAMPLES = 960 * 2 // 20 ms of stereo 16-bit audio
private const val CHUNK_BYTES = CHUNK_SAMPLES * 2

/**
 * Copies the sound other apps are playing (Android "audio playback capture") and plays the
 * copy on every chosen output at the same time. The original keeps playing on the phone's
 * normal output, so nothing here silences or replaces it.
 */
class MirrorEngine(
    private val projection: MediaProjection,
    /** Called on the main thread when an output cannot play next to the others. */
    private val onProblem: (Output, String) -> Unit,
) {
    private val main = Handler(Looper.getMainLooper())
    private val sinks = ConcurrentHashMap<Int, Sink>()
    @Volatile private var running = false
    private var record: AudioRecord? = null
    private var thread: Thread? = null

    fun start() {
        val config = AudioPlaybackCaptureConfiguration.Builder(projection)
            .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
            .addMatchingUsage(AudioAttributes.USAGE_GAME)
            .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
            .excludeUid(Process.myUid()) // never re-capture our own copies (would echo forever)
            .build()
        val format = AudioFormat.Builder()
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setSampleRate(RATE)
            .setChannelMask(AudioFormat.CHANNEL_IN_STEREO)
            .build()
        val minBytes = AudioRecord.getMinBufferSize(
            RATE, AudioFormat.CHANNEL_IN_STEREO, AudioFormat.ENCODING_PCM_16BIT,
        )
        val rec = AudioRecord.Builder()
            .setAudioFormat(format)
            .setBufferSizeInBytes(maxOf(minBytes, CHUNK_BYTES) * 4)
            .setAudioPlaybackCaptureConfig(config)
            .build()
        if (rec.state != AudioRecord.STATE_INITIALIZED) {
            rec.release()
            throw IllegalStateException("Android would not start audio capture.")
        }
        rec.startRecording()
        record = rec
        running = true
        thread = Thread({ captureLoop(rec) }, "soundshare-capture").also { it.start() }
    }

    /** Make the set of playing outputs match [targets]. Safe to call repeatedly. */
    fun setTargets(targets: List<Output>, gains: Map<Int, Float>) {
        val wanted = targets.associateBy { it.id }
        for (id in sinks.keys.toList()) {
            if (id !in wanted) sinks.remove(id)?.close()
        }
        for ((id, output) in wanted) {
            val volume = gains[id] ?: 1f
            val existing = sinks[id]
            if (existing != null) {
                existing.setVolume(volume)
                continue
            }
            try {
                val sink = Sink(output, volume)
                sinks[id] = sink
                main.postDelayed({ verifyRoute(sink) }, 700)
            } catch (e: Exception) {
                onProblem(output, "${output.name} can’t play together with the others on this phone, so it’s hidden.")
            }
        }
    }

    /** If Android quietly sent a copy somewhere else, remove it instead of causing an echo. */
    private fun verifyRoute(sink: Sink, attempt: Int = 0) {
        if (!running || sinks[sink.output.id] !== sink) return
        val routed = sink.routedDeviceId()
        if (routed == sink.output.id) return
        if (attempt < 2) {
            main.postDelayed({ verifyRoute(sink, attempt + 1) }, 500)
            return
        }
        sinks.remove(sink.output.id)?.close()
        onProblem(
            sink.output,
            "${sink.output.name} can’t play together with the others on this phone, so it’s hidden.",
        )
    }

    fun stop() {
        running = false
        main.removeCallbacksAndMessages(null)
        try { record?.stop() } catch (_: IllegalStateException) {}
        thread?.join(500)
        record?.release()
        record = null
        thread = null
        sinks.values.forEach { it.close() }
        sinks.clear()
    }

    private fun captureLoop(rec: AudioRecord) {
        Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
        val buffer = ShortArray(CHUNK_SAMPLES)
        while (running) {
            val n = rec.read(buffer, 0, buffer.size, AudioRecord.READ_BLOCKING)
            if (n < 0) break
            if (n == 0) continue
            val chunk = buffer.copyOf(n)
            for (sink in sinks.values) sink.offer(chunk)
        }
    }

    /** One output device with its own player and queue, so a slow device never stalls the others. */
    private class Sink(val output: Output, gain: Float) {
        @Volatile private var gain = gain
        private val queue = ArrayBlockingQueue<ShortArray>(12) // ~240 ms; older audio is dropped
        @Volatile private var alive = true
        private val track: AudioTrack
        private val pump: Thread

        init {
            val minBytes = AudioTrack.getMinBufferSize(
                RATE, AudioFormat.CHANNEL_OUT_STEREO, AudioFormat.ENCODING_PCM_16BIT,
            )
            track = AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build(),
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setSampleRate(RATE)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_STEREO)
                        .build(),
                )
                .setBufferSizeInBytes(maxOf(minBytes, CHUNK_BYTES * 2))
                .setTransferMode(AudioTrack.MODE_STREAM)
                .setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY)
                .build()
            track.setPreferredDevice(output.info)
            track.play()
            pump = Thread({ pumpLoop() }, "soundshare-out-${output.id}").also { it.start() }
        }

        fun offer(chunk: ShortArray) {
            if (!queue.offer(chunk)) {
                queue.poll() // fall behind gracefully: drop the oldest audio, keep latency bounded
                queue.offer(chunk)
            }
        }

        fun setVolume(value: Float) { gain = value }

        fun routedDeviceId(): Int? = track.routedDevice?.id

        private fun pumpLoop() {
            Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
            try {
                while (alive) {
                    val chunk = queue.poll(100, TimeUnit.MILLISECONDS) ?: continue
                    val g = gain
                    val out = if (g == 1f) chunk else ShortArray(chunk.size) { i ->
                        (chunk[i] * g).toInt().coerceIn(-32768, 32767).toShort()
                    }
                    track.write(out, 0, out.size) // blocks until the device takes it
                }
            } catch (_: InterruptedException) {
            } catch (_: IllegalStateException) {
            }
        }

        fun close() {
            alive = false
            try { track.stop() } catch (_: IllegalStateException) {}
            pump.interrupt()
            pump.join(500)
            track.release()
        }
    }
}
