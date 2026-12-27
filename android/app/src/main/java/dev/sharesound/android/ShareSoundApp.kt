package dev.sharesound.android

import android.app.Application

class ShareSoundApp : Application() {
    override fun onCreate() {
        super.onCreate()
        ShareState.init(this)
    }
}
