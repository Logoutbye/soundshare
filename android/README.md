# SoundShare for Android

Play your phone's sound through two or more outputs at once (for example your speaker
plus a Bluetooth headset), all inside one app. No other apps, no root.

**Listen with me.**

## Use it

1. Connect headphones, a speaker, USB audio or Bluetooth in Android as usual.
2. Open SoundShare. Every connected output is listed (wired, USB, Bluetooth). The one your phone is already using is ticked for you.
3. Tick at least one more. Each ticked output has its own volume slider (the current one follows the phone's volume).
4. Tap **Start Sharing**. Allow the permissions Android asks for (first time only).
5. Play music or video in any app. Tap **Stop Sharing** (or the notification's Stop) when done.

## How it works

Android 10+ lets an app copy the sound other apps play (`AudioPlaybackCapture`, behind a
`MediaProjection` permission). SoundShare copies that sound and plays the copy on each extra
output with its own `AudioTrack` pinned to that device (`setPreferredDevice`). The original keeps
playing on the phone's normal output, so SoundShare only adds outputs. It never silences or
replaces anything. After starting, it checks that Android really routed each copy to the device
you chose, and removes any that were sent elsewhere so you don't hear an echo.

It uses no screen recording (no VirtualDisplay) and never opens the microphone, although Android
requires the microphone permission for audio capture and words its dialog as "record or cast".

## Honest limits (read before testing)

This is different from the Mac app, where macOS can send one stream to many devices. On Android:

- The copy trails the original slightly (capture + playback + Bluetooth delay). The Mac app
  has the same Bluetooth delay but no capture step.
- Many phones cannot use two Bluetooth audio devices at once. Speaker/wired/USB + one Bluetooth
  device is the combination most likely to work. Samsung "Dual Audio" and Pixel/LE Audio
  "Audio Sharing" are system features that do two Bluetooth devices; SoundShare does not replace them.
- Apps can opt out of being copied. Some streaming/DRM apps stay silent in the copy.
- Phone calls and system sounds are not copied.
- The phone speaker is not offered: it can't be shared reliably. Any output that fails to play alongside the others is hidden automatically.
- Every selected output has its own slider. The current output's slider is the phone's media volume (synced with the buttons); the others set their copy from 0 to 200%.
- Bluetooth devices that are connected but not the phone's active media device are listed as "Not active"; Android doesn't let apps play to them.

iOS is not possible in the same way: iOS does not let an app capture other apps' audio or route
it to multiple outputs.

## Build

Needs Android Studio (Koala or newer) and a phone on Android 10 or later.

1. Open the `android` folder in Android Studio and let Gradle sync.
2. Plug in your phone (USB debugging on) and press Run.

Or from a terminal with the Android SDK installed: `./gradlew assembleDebug`, then install
`app/build/outputs/apk/debug/app-debug.apk`.

For distribution, use **Build → Generate Signed App Bundle or APK → APK** in Android Studio,
select the release variant, and sign with your release keystore. Keep the key available for future updates.

## Status

The UI uses Material 3 in black, white and grey and the animated logo ported from the Mac app. See the website’s Tested devices page for current device coverage.

## Source map (compared with the Mac app)

| Mac file | Android file | Role |
| --- | --- | --- |
| `OutputModel.swift` | `ShareState.kt` | State: outputs, selection, volume, status |
| `CoreAudioSystem.swift` | `AudioOutputs.kt` | Finds output devices |
| `SharingSession.swift` | `MirrorEngine.kt` + `ShareService.kt` | Starts/stops sharing, cleans up |
| `SoundShareApp.swift` | `MainActivity.kt` + `ui/SoundShareScreen.kt` | Screen |
| `Brand/soundshare.svg` | `res/drawable/ic_logo.xml` | Logo |
