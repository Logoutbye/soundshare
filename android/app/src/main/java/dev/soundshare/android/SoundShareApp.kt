package dev.soundshare.android

import android.app.Application

class SoundShareApp : Application() {
    override fun onCreate() {
        super.onCreate()
        ShareState.init(this)
    }
}
