package dev.sharesound.android

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.media.projection.MediaProjectionConfig
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import dev.sharesound.android.ui.ShareSoundScreen
import dev.sharesound.android.ui.ShareSoundTheme

class MainActivity : ComponentActivity() {
    private var startAfterPermissions = false

    private val permissions =
        registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
            ShareState.refresh() // names of Bluetooth devices may now be available
            if (startAfterPermissions) {
                startAfterPermissions = false
                if (granted(Manifest.permission.RECORD_AUDIO)) requestCapture()
                else ShareState.failed(
                    "Android needs the microphone permission to copy other apps’ sound. " +
                        "ShareSound never records you.",
                )
            }
        }

    private val capture =
        registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
            val data = result.data
            if (result.resultCode == RESULT_OK && data != null) {
                val intent = Intent(this, ShareService::class.java)
                    .putExtra(ShareService.EXTRA_CODE, result.resultCode)
                    .putExtra(ShareService.EXTRA_DATA, data)
                ContextCompat.startForegroundService(this, intent)
            } else {
                ShareState.failed("Sharing needs Android’s permission to copy sound. Try again and tap Start now.")
            }
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        if (Build.VERSION.SDK_INT >= 31 && !granted(Manifest.permission.BLUETOOTH_CONNECT)) {
            permissions.launch(arrayOf(Manifest.permission.BLUETOOTH_CONNECT))
        }
        setContent {
            ShareSoundTheme {
                ShareSoundScreen(onStart = ::beginSharing, onStop = ::stopSharing)
            }
        }
    }

    private fun granted(permission: String) =
        ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

    private fun beginSharing() {
        ShareState.beginStarting()
        val missing = buildList {
            if (!granted(Manifest.permission.RECORD_AUDIO)) add(Manifest.permission.RECORD_AUDIO)
            if (Build.VERSION.SDK_INT >= 33 && !granted(Manifest.permission.POST_NOTIFICATIONS)) {
                add(Manifest.permission.POST_NOTIFICATIONS)
            }
        }
        if (missing.isEmpty()) {
            requestCapture()
        } else {
            startAfterPermissions = true
            permissions.launch(missing.toTypedArray())
        }
    }

    private fun requestCapture() {
        val manager = getSystemService(MediaProjectionManager::class.java)
        val intent = if (Build.VERSION.SDK_INT >= 34) {
            // Ask for the whole device so Android doesn't offer the "single app" choice.
            manager.createScreenCaptureIntent(MediaProjectionConfig.createConfigForDefaultDisplay())
        } else {
            manager.createScreenCaptureIntent()
        }
        capture.launch(intent)
    }

    private fun stopSharing() {
        startService(Intent(this, ShareService::class.java).setAction(ShareService.ACTION_STOP))
    }
}
