# SoundShare

Play one sound on more than one pair of headphones. SoundShare includes native macOS and Android apps and their download website.

[Download the macOS preview](https://github.com/Logoutbye/soundshare/releases/latest/download/SoundShare-macOS-arm64.dmg) · [Download the Android preview](https://github.com/Logoutbye/soundshare/releases/latest/download/SoundShare-Android.apk)

If macOS says Apple could not verify SoundShare, see [macOS first-launch help](macOS/README.md#macos-first-launch-help).

| Directory | Project | Requirements |
| --- | --- | --- |
| [macOS](macOS/README.md) | SwiftUI app and Core Audio routing | Apple silicon, macOS 14 or later |
| [android](android/README.md) | Kotlin app using Android playback capture | Android 10 or later |
| [website](website/README.md) | Next.js landing page, downloads, and tested devices | Node.js and npm |

## Build installers

- macOS. Run `./macOS/build-app.sh`. It writes a DMG and ZIP under `macOS/dist/`. The script signs locally for testing. For public downloads, sign with Developer ID and notarize the installer.
- Android. Run `cd android && ./gradlew assembleDebug` for a test APK at `app/build/outputs/apk/debug/app-debug.apk`. For public downloads, generate a signed release APK in Android Studio using the key you will use for future updates.

## Publish

1. Create a GitHub release and attach the macOS installer as `SoundShare-macOS-arm64.dmg` and the Android installer as `SoundShare-Android.apk`. Keep these asset names on each release so the website's download URLs continue to work.
2. Import the repository into Vercel as a Next.js project with `website` as its Root Directory. The site uses the latest SoundShare release by default. See the [website guide](website/README.md) for custom download URLs.

## License

SoundShare's original code is available under the [MIT License](LICENSE). Third-party components retain their own licenses.
