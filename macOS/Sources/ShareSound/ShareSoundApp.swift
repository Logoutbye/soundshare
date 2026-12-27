import SwiftUI
import CoreAudio

@main struct ShareSoundApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @ObservedObject private var model = OutputModel.shared

    var body: some Scene {
        Window("ShareSound", id: "outputs") {
            OutputPicker(model: model)
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .defaultPosition(.center)

        Settings {
            Form {
                Section("Playback controls") {
                    Toggle("Party Mode", isOn: Binding(get: { model.partyMode }, set: model.setPartyMode))
                        .disabled(!model.active)
                    Text(model.partyMode
                         ? "Playback commands blocked this session: \(model.blockedCommands). This includes media keys and headset taps."
                         : model.active ? "Turn on to help prevent accidental pauses for everyone." : "Turns on automatically when headphones join.")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Toggle("Allow playback keys (F7–F9)", isOn: $model.allowMediaKeys)
                    Text(model.allowMediaKeys
                         ? "You can use the keyboard to skip or pause. Some headphone taps may also get through."
                         : "Party Mode filters headphone taps and playback keys together. Use the player’s buttons or shortcuts to pause. Volume keys still work.")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if #available(macOS 14.2, *) {
                    Section("Audio routing") {
                        Toggle("Independent outputs",
                               isOn: Binding(get: { model.independent }, set: model.chooseIndependent))
                            .disabled(model.busy || model.active || !model.selected.isEmpty)
                        Text(model.independent
                             ? "Each listener gets a separate audio stream so others can keep listening when someone joins or leaves. macOS requires System Audio Recording access. ShareSound doesn’t save audio."
                             : "macOS sends sound to one shared group. Adding or removing a device may briefly interrupt everyone. No recording access is needed.")
                            .font(.callout).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if !model.selected.isEmpty {
                            Text("To change this setting, uncheck all devices first.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .frame(width: 420, height: 460)
            .onAppear { NSApp.activate(ignoringOtherApps: true) }
        }

        MenuBarExtra {
            MenuBarPanel(model: model)
        } label: {
            Image(nsImage: ShareSoundMark.menuBarImage)
                .accessibilityLabel(model.active ? "ShareSound — sharing audio" : "ShareSound")
                .help(model.active ? "ShareSound — sharing with \(model.selected.count) outputs" : "ShareSound — Listen with me")
        }
        .menuBarExtraStyle(.window)
    }
}

/// Both surfaces observe the same model so device selection and sharing stay in sync.
private struct MenuBarPanel: View {
    @ObservedObject var model: OutputModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 0) {
            OutputPicker(model: model, compact: true)
            Divider()
            HStack {
                Button("Open ShareSound") {
                    openWindow(id: "outputs")
                    NSApp.activate(ignoringOtherApps: true)
                }
                Spacer()
                Button("Quit ShareSound") { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .padding(14)
        }
        .background(NativeGlassBackground().allowsHitTesting(false))
        .background(PopupWindowCorners().allowsHitTesting(false))
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}

/// Applies the same continuous corners to the actual menu-extra window frame.
struct PopupWindowCorners: NSViewRepresentable {
    func makeNSView(context: Context) -> CornerView { CornerView() }
    func updateNSView(_ view: CornerView, context: Context) { view.applyCorners() }

    final class CornerView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            for event in [NSWindow.didBecomeKeyNotification, NSWindow.didResizeNotification,
                          NSWindow.didChangeOcclusionStateNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(refreshCorners),
                                                       name: event, object: window)
            }
            applyCorners()
            refreshCorners()
        }

        @objc private func refreshCorners() {
            DispatchQueue.main.async { [weak self] in self?.applyCorners() }
        }

        func applyCorners() {
            guard let window, let content = window.contentView else { return }
            window.isOpaque = false
            window.backgroundColor = .clear
            for frame in [content, content.superview].compactMap({ $0 }) {
                frame.wantsLayer = true
                guard let layer = frame.layer else { continue }
                layer.cornerRadius = 26
                layer.cornerCurve = .continuous
                layer.masksToBounds = true
            }
            window.invalidateShadow()
        }
    }
}

private extension Output {
    var icon: String {
        let lower = name.lowercased()
        if lower.contains("airpods max") { return "airpodsmax" }
        if lower.contains("airpods") { return "airpods" }
        if lower.contains("headphone") || lower.contains("headset") { return "headphones" }
        switch transport {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return "earbuds"
        case kAudioDeviceTransportTypeBuiltIn: return "laptopcomputer"
        case kAudioDeviceTransportTypeDisplayPort, kAudioDeviceTransportTypeHDMI: return "display"
        case kAudioDeviceTransportTypeAirPlay: return "airplayaudio"
        default: return "hifispeaker.2"
        }
    }

    var subtitle: String {
        if transport == kAudioDeviceTransportTypeBuiltIn && icon == "headphones" { return "Wired" }
        return connection
    }
}

struct OutputPicker: View {
    @ObservedObject var model: OutputModel
    var compact = false
    @State private var expanded: Set<String> = []
    @State private var outputListHeight: CGFloat = 44

    private var outputStatus: String {
        if model.busy { return model.outputs.isEmpty ? "Finding devices…" : "Updating devices…" }
        if !model.active { return "Headphones join automatically" }
        return model.independent ? "Independent outputs on" : "Sharing through macOS"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if compact {
                HStack(spacing: 10) {
                    brandMark(size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("ShareSound").font(.system(size: 16, weight: .semibold))
                        Text(outputStatus)
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    Spacer()

                }
                Divider().padding(.top, 10)
            } else {
                VStack(spacing: 5) {
                    NativeAnimatedBrandMark()
                        .frame(width: 112, height: 112)
                        .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
                    Text("ShareSound")
                        .font(.system(size: 21, weight: .semibold))
                    Text(outputStatus)
                        .font(.system(size: 13)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 10)
                Divider()
            }
            HStack {
                Text("Devices").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Text(model.busy ? "Updating…" : model.selected.isEmpty ? "Select a device" : "\(model.selected.count) selected")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }.padding(.top, 11).padding(.bottom, 5)
            if model.outputs.isEmpty {
                Text(model.busy ? "Looking for devices…" : "Connect headphones or speakers.")
                    .font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 70)
            } else {
                ScrollView {
                    VStack(spacing: 1) {
                        ForEach(model.outputs) { item in row(item) }
                    }
                    .background(GeometryReader { geometry in
                        Color.clear.preference(key: OutputListHeightKey.self, value: geometry.size.height)
                    })
                }
                .onPreferenceChange(OutputListHeightKey.self) { outputListHeight = $0 }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(compact ? 290 : 350, max(44, outputListHeight)))
            }
            Divider().padding(.vertical, 9)
            HStack(spacing: 10) {
                Button(action: model.refreshDevices) {
                    HStack(spacing: 6) {
                        if model.scanning {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                        Text(model.scanning ? "Checking devices…" : "Refresh devices")
                    }
                }
                .buttonStyle(.borderless)
                .disabled(model.scanning)
                Spacer()
                SettingsLink {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15))
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("ShareSound Settings")
                .accessibilityLabel("ShareSound Settings")
            }
            if let result = model.scanResult {
                VStack(alignment: .leading, spacing: 3) {
                    Text(result).foregroundStyle(.secondary)
                    Button("Missing a device? Open Bluetooth settings…") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
                            NSWorkspace.shared.open(url)
                        }
                    }.buttonStyle(.link)
                }
                .font(.caption)
                .padding(.top, 4)
            }
            if let message = model.message {
                Label(message, systemImage: "exclamationmark.circle")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).padding(.vertical, 8)
            }
        }
        .padding(.horizontal, compact ? 16 : 20)
        .padding(.top, compact ? 10 : 12).padding(.bottom, compact ? 18 : 16)
        .frame(width: compact ? 315 : 380)
        .background { if !compact { NativeGlassBackground().ignoresSafeArea() } }
    }

    private func brandMark(size: CGFloat) -> some View {
        AnimatedBrandMark()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func row(_ item: Output) -> some View {
        let selected = model.selected.contains(item.id)
        let isExpanded = expanded.contains(item.id)
        return VStack(spacing: 0) {
            HStack(spacing: 9) {
                Button { model.toggle(item) } label: {
                    HStack(spacing: 9) {
                        Image(systemName: item.icon).font(.system(size: 16))
                            .frame(width: 30, height: 30)
                            .background(selected ? Color.primary : Color.primary.opacity(0.1), in: Circle())
                            .foregroundStyle(selected ? Color(nsColor: .windowBackgroundColor) : Color.secondary)
                        Text(item.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                        Spacer(minLength: 2)
                        if selected { Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)) }
                    }.contentShape(Rectangle()).frame(height: 42)
                }
                .buttonStyle(.plain)
                .accessibilityValue(selected ? "Selected" : "Not selected")
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        if isExpanded { expanded.remove(item.id) } else { expanded.insert(item.id) }
                    }
                } label: {
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold)).frame(width: 24, height: 32)
                        .foregroundStyle(.secondary).contentShape(Rectangle())
                }.buttonStyle(.plain).help("Device controls for \(item.name)")
            }
            if isExpanded {
                VStack(alignment: .leading, spacing: 7) {
                    if let level = model.volumes[item.id] {
                        HStack {
                            Button { model.toggleMute(item) } label: {
                                Image(systemName: level == 0 ? "speaker.slash.fill" : "speaker.fill")
                                    .frame(width: 20, height: 24)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(level == 0 ? "Unmute \(item.name)" : "Mute only \(item.name)")
                            ShareSoundVolumeSlider(value: Binding(get: { model.volumes[item.id] ?? level },
                                set: { model.setVolume($0, for: [item]) }))
                                .frame(height: 24)
                                .accessibilityLabel("Volume for \(item.name)")
                            Text("\(Int(level * 100))%").font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary).frame(width: 36, alignment: .trailing)
                        }
                    } else {
                        Text("Adjust volume on the device").font(.caption).foregroundStyle(.secondary)
                    }
                    if item.transport == kAudioDeviceTransportTypeBluetooth || item.transport == kAudioDeviceTransportTypeBluetoothLE {
                        Button("Bluetooth settings…") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
                                NSWorkspace.shared.open(url)
                            }
                        }.buttonStyle(.link).font(.caption)
                    }
                }.padding(.leading, 39).padding(.trailing, 8).padding(.bottom, 10)
            }
        }
        .padding(.horizontal, 5)
        .background(Color.primary.opacity(selected ? 0.075 : 0.035),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.vertical, 2)
    }
}

private struct ShareSoundVolumeSlider: View {
    @Binding var value: Double
    var body: some View {
        GeometryReader { geometry in
            let radius: CGFloat = 10
            let width = max(1, geometry.size.width - radius * 2)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.14)).frame(height: 9)
                Capsule().fill(Color.primary).frame(width: max(9, geometry.size.width * value), height: 9)
                Circle().fill(Color(nsColor: .windowBackgroundColor))
                    .frame(width: 20, height: 20)
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.24), lineWidth: 1))
                    .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                    .offset(x: CGFloat(value) * width)
            }
            .frame(height: 24)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { gesture in
                value = min(1, max(0, Double((gesture.location.x - radius) / width)))
            })
        }
        .accessibilityElement()
        .accessibilityValue("\(Int(value * 100)) percent")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(1, value + 0.05)
            case .decrement: value = max(0, value - 0.05)
            @unknown default: break
            }
        }
    }
}

private struct OutputListHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
