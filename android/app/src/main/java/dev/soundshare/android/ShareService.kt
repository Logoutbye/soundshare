package dev.soundshare.android

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.ServiceCompat
import androidx.core.content.IntentCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/**
 * Keeps sharing alive while the app is in the background. Android requires a visible
 * notification for any app that is capturing audio.
 */
class ShareService : Service() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var engine: MirrorEngine? = null
    private var projection: MediaProjection? = null
    private var projectionCallback: MediaProjection.Callback? = null
    private var watcher: Job? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopSharing(null)
            return START_NOT_STICKY
        }
        // Started with startForegroundService(), so Android requires startForeground() promptly,
        // even if we are about to give up. On Android 14+ it must also come before the projection.
        try {
            ServiceCompat.startForeground(
                this, NOTIFICATION_ID, buildNotification(),
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION,
            )
        } catch (ex: Exception) {
            fail("Couldn’t start sharing: ${ex.message ?: "unknown error"}")
            return START_NOT_STICKY
        }
        if (engine != null) return START_NOT_STICKY // already sharing

        val code = intent?.getIntExtra(EXTRA_CODE, Activity.RESULT_CANCELED) ?: Activity.RESULT_CANCELED
        val data = intent?.let { IntentCompat.getParcelableExtra(it, EXTRA_DATA, Intent::class.java) }
        if (code != Activity.RESULT_OK || data == null) {
            fail("Android didn’t give SoundShare permission to copy sound.")
            return START_NOT_STICKY
        }

        try {
            val manager = getSystemService(MediaProjectionManager::class.java)
            val p = manager.getMediaProjection(code, data)
            val callback = object : MediaProjection.Callback() {
                override fun onStop() = stopSharing("Android stopped sharing sound.")
            }
            p.registerCallback(callback, Handler(Looper.getMainLooper()))
            projection = p
            projectionCallback = callback

            val e = MirrorEngine(p) { output, why -> ShareState.dropOutput(output.id, why) }
            e.start()
            engine = e
        } catch (ex: Exception) {
            fail("Couldn’t start sharing: ${ex.message ?: "unknown error"}")
            return START_NOT_STICKY
        }

        ShareState.started()
        watcher = scope.launch {
            ShareState.state.collect { s ->
                // The current output already plays the original; only the others get a copy.
                val targets = s.outputs.filter { it.id in s.selected && it.id != s.currentId }
                if (targets.isEmpty()) {
                    stopSharing(if (s.message == null) "Choose another output to share to." else null)
                } else {
                    // Each output's own slider: 0..1 maps to 0..200% of the copied sound.
                    engine?.setTargets(targets, targets.associate { t -> t.id to (s.volumes[t.id] ?: 0.5f) * 2f })
                }
            }
        }
        return START_NOT_STICKY
    }

    private fun fail(message: String) {
        releaseAll()
        ShareState.failed(message)
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun stopSharing(message: String?) {
        if (engine == null && projection == null) return
        releaseAll()
        ShareState.stopped(message)
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun releaseAll() {
        watcher?.cancel()
        watcher = null
        val e = engine
        val p = projection
        val cb = projectionCallback
        engine = null
        projection = null
        projectionCallback = null
        e?.stop()
        if (p != null) {
            cb?.let { p.unregisterCallback(it) }
            p.stop()
        }
    }

    override fun onDestroy() {
        stopSharing(null)
        scope.cancel()
        super.onDestroy()
    }

    private fun buildNotification(): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "Sharing sound", NotificationManager.IMPORTANCE_LOW),
        )
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val stop = PendingIntent.getService(
            this, 1, Intent(this, ShareService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_share)
            .setContentTitle("SoundShare")
            .setContentText("Sharing your phone’s sound")
            .setContentIntent(open)
            .setOngoing(true)
            .addAction(Notification.Action.Builder(Icon.createWithResource(this, R.drawable.ic_stat_share), "Stop", stop).build())
            .build()
    }

    companion object {
        const val ACTION_STOP = "dev.soundshare.android.STOP"
        const val EXTRA_CODE = "code"
        const val EXTRA_DATA = "data"
        private const val CHANNEL_ID = "sharing"
        private const val NOTIFICATION_ID = 1
    }
}
