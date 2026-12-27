# ShareSound for Mac

ShareSound is a native macOS app for playing the Mac's default sound output through one or more connected devices. The app uses macOS Core Audio and installs no audio driver.

**Listen with me.**

## Install and use

The current build targets an Apple silicon Mac running macOS 14 or later. It is signed locally and is not notarized for general distribution.

1. Open ShareSound.app. For installation, open the DMG and drag ShareSound into Applications. Use the [build from source](#build-from-source) commands to create both the app and the installer locally.
2. Connect wired headphones, pair Bluetooth headphones, or attach another audio device in macOS. Available outputs appear automatically. **Refresh devices** checks three times while macOS prepares the audio stream. If a pair is missing, check that it is connected to this Mac in Bluetooth and appears in System Settings → Sound → Output.
3. Click an output to use it immediately. Click more outputs to share, or click a checked output to remove it. Connected headphones join automatically at launch and on connection. If you uncheck a pair, it stays off until you reconnect it or restart the app. Mac speakers are listed last and only join if you check them. Expand an output to adjust its individual volume. Some outputs only support volume on the device.
4. Play audio in another app. The other app should use the Mac's default sound output. Apps with their own output selector may need that setting changed to **System Default**.
5. Uncheck the last output to return to the output you used before. Closing the window keeps ShareSound running in the menu bar, including any active sharing. Choose **Quit ShareSound** or press **⌘Q** to quit and restore the previous output.

The app allows any number of selected outputs. macOS and the connected devices determine which combinations work. A wired headset and AirPods were verified on this Mac. More than two physical outputs and multiple Bluetooth headphones still need testing. Bluetooth may introduce a noticeable delay relative to wired audio.

When one listener disconnects, ShareSound keeps the other listeners on the shared output. If macOS switches to a newly connected output, ShareSound attempts to restore the existing selection. New headphones join automatically in the background. To switch manually, use the picker or change the Mac’s output after discovery.

Expand a device and click its speaker icon to silence only that listener. This sets the device volume to zero. Click again to restore its previous level while the app is running. For devices without a slider, uncheck the device to leave the group.

### Independent outputs (macOS 14.2 or later)

Independent outputs is on by default on macOS 14.2 and later. Allow System Audio Recording when macOS asks so ShareSound can send sound to each device separately. ShareSound doesn’t save or upload the audio. To switch to standard routing, uncheck all devices, click the gear beside Refresh devices and turn off **Independent outputs**. ShareSound remembers your choice.

This mode routes capturable audio from other Mac apps using a private Core Audio tap, including audio from browsers and video players. It buffers the mix in memory with a target of 60 ms per output, plus device latency. Some protected media cannot be captured. If you hear silence, clear the selection, check permission in **System Settings → Privacy & Security**, or switch to standard routing. Bluetooth radio interruptions and macOS device changes can still cause gaps.

### Party Mode

Party Mode turns on automatically when the first pair of headphones joins. The switch and counter are in Settings. You can turn it off for the current group. The counter includes commands from different sources and cannot identify a connected headset. macOS can also send a command directly to a player, so headset taps can still pause playback.

Open the gear beside Refresh devices in the window or menu bar. **Allow playback keys (F7–F9)** is off by default. This filters playback commands delivered to ShareSound, including F8, without asking macOS to forward them to the player. Regular shortcuts, clicks and volume controls stay available.

Turn the option on to try forwarding F7, F8 and F9. The change takes effect immediately and is saved. ShareSound matches auxiliary media-button events without requesting Input Monitoring. Headsets can send indistinguishable events. Party Mode requests playback controls again after a forwarded key and on app switches, but macOS decides where commands go. If you saved the old Lock YouTube favorite, reload the tab to clear its separate lock.

## Menu bar controls

While ShareSound is running, its shared-headphones icon appears in the macOS menu bar alongside your other status icons. Click it to select or deselect devices and adjust available volumes. Expanding a Bluetooth output offers a shortcut to Bluetooth settings. Battery information and device-specific noise controls are not yet available in ShareSound. **Open ShareSound** brings back the full window; both views share the same selection and status. **Quit ShareSound** stops sharing and exits.

## Visual identity

The app uses monochrome controls and native macOS vibrancy, following light, dark, and transparency preferences. The [shared-headphones SVG](Brand/sharesound.svg) is the source artwork for the app and menu bar icon. The [animated version](Brand/sharesound-animated.svg) plays in the popup header and respects Reduce Motion. The main window draws the animated mark natively at a larger size.

## Source map for Flutter developers

The Mac project uses SwiftUI for screens, AppKit for macOS-specific window and system integration, and Core Audio for routing. It is a native Swift Package, not a Flutter target, so there is no `pubspec.yaml`, widget tree, or Dart `lib/` directory. The roles line up roughly like this:

| Flutter concept | ShareSound Mac file | What it does |
| --- | --- | --- |
| `main.dart` / `MaterialApp` | [ShareSoundApp.swift](Sources/ShareSound/ShareSoundApp.swift) | Starts the app and defines the main window and menu bar popup. `OutputPicker` is the shared screen for both. |
| Stateful widget / app state | [OutputModel.swift](Sources/ShareSound/OutputModel.swift) | Holds discovered outputs, selections, volume, and sharing status. Views observe its published values. |
| Platform channel or plugin | [CoreAudioSystem.swift](Sources/ShareSound/CoreAudioSystem.swift) | Talks directly to macOS Core Audio for devices, volume, and aggregate outputs. |
| Service / operation class | [SharingSession.swift](Sources/ShareSound/SharingSession.swift) | Starts and stops a sharing route, restores the previous output, and recovers a leftover session. |
| Custom painter / animation widget | [NativeAnimatedBrandMark.swift](Sources/ShareSound/NativeAnimatedBrandMark.swift) | Draws the animated logo in the main window using SwiftUI Canvas. |
| Embedded web view artwork | [AnimatedBrandMark.swift](Sources/ShareSound/AnimatedBrandMark.swift) | Shows the animated SVG in the menu bar popup. |
| Theme and native surface setup | [NativeGlassBackground.swift](Sources/ShareSound/NativeGlassBackground.swift) | Applies macOS material and window appearance. |
| Assets | [Brand](Brand/) | Source SVG logos and a browser preview. |
| App icon generation | [DrawIcon.swift](Checks/DrawIcon.swift) | Makes icon PNGs and the app icon resource from the vector mark. |
| Tests | [SessionTests.swift](Tests/ShareSoundTests/SessionTests.swift) | Exercises route start, stop, restore, and failure handling. |
| Build and packaging | [build-app.sh](build-app.sh) | Compiles the package, creates `ShareSound.app`, and packages ZIP and DMG installers. |
| App metadata | [Info.plist](Info.plist) | Sets the macOS app name, bundle ID, icon, version, and minimum OS. |

Swift source files are picked up by Swift Package Manager from `Sources/ShareSound`; `Package.swift` defines the executable and test targets. In VS Code, open the `macOS` folder to work only on the Mac app. Run `swift run` for a quick source launch, or use the build script to refresh the packaged app and installers.

## How it works

| Part | Technology | Role |
| --- | --- | --- |
| Window and device selection | SwiftUI, AppKit | Shows live output devices, selection, and status. |
| Device discovery | Core Audio Audio Hardware Services | Reads each connected device's stable ID, name, output channel count, and connection type. |
| Sharing | Core Audio Multi-Output Device | Creates a temporary stacked aggregate device whose members receive the same audio from the Mac's default output. |
| Synchronization | Core Audio drift compensation | Uses a local device as the clock when available and enables drift compensation for the others. This does not remove Bluetooth transmission delay. |
| Cleanup | Core Audio, local session record | Restores the previous output and removes the temporary device. The session record permits cleanup after an unexpected exit. |

Standard routing uses no audio capture. Independent outputs captures app playback locally while listeners are selected. ShareSound writes no audio files and does not access microphone input.

The source is a standalone Swift Package in [Sources](Sources/). It has no third-party dependencies. [Session tests](Tests/ShareSoundTests/SessionTests.swift) cover multi-device selection, route changes, disconnects, and restoration.

## Build from source

Install Xcode with the macOS SDK and command-line tools. From the repository root, run the following commands.

```sh
cd macOS
swift test -c release
./build-app.sh
open "ShareSound.app"
```

The build script compiles the Swift package, generates the app icon, assembles the bundle, applies a local ad hoc signature, and writes `ShareSound.app`, `dist/ShareSound-macOS-2.5-arm64.zip`, and `dist/ShareSound-macOS-2.5-arm64.dmg`. The app is signed locally but not notarized; other Macs may show a first-open security prompt. Broad distribution requires Apple Developer ID signing and notarization.

## Verification so far

The default test run skips live hardware checks, including audio process identity, so it does not depend on Core Audio responding. Set `SHARESOUND_DISCOVERY=1` to opt into device discovery and process identity checks; these query the Mac’s live audio system and can stall if it is unresponsive.

The silent hardware test started and ended separate streams for Airbud 590, wired headphones, and Muhammad’s AirPods while AirPods Pro kept rendering. The longest measured callback interval on the retained device was about 11 ms. This checks callback scheduling, not audible Bluetooth continuity. A separate private input test used only the test process’s own silence. Run these opt-in tests with `SHARESOUND_SILENT_OUTPUTS=1 swift test --filter IndependentAudioTests` and `SHARESOUND_PRIVATE_CHECK=1 swift test --filter testPrivateInputWithOnlyTestProcess`.

On this Mac, Core Audio combined wired External Headphones and Bluetooth AirPods, each with two channels at 48 kHz. The shared output reported two channels and both devices active. A separate macOS player sent a quiet chime through the shared output. The listener confirmed hearing it in both headphones. Stopping restored the AirPods and removed the temporary device. The packaged app was opened and showed both outputs selected while sharing was active.
