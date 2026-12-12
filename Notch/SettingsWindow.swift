import SwiftUI
import ApplicationServices

// MARK: - Window

final class SettingsWindowController {
    private let state: NotchState
    private var window: NSWindow?

    init(state: NotchState) {
        self.state = state
    }

    func show() {
        if window == nil {
            let host = NSHostingView(rootView: SettingsView(state: state))
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 560),
                             styleMask: [.titled, .closable, .miniaturizable],
                             backing: .buffered,
                             defer: false)
            w.title = "Notch Settings"
            w.isReleasedWhenClosed = false
            w.contentView = host
            w.setContentSize(host.fittingSize)
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

// MARK: - Content

struct SettingsView: View {
    @ObservedObject var state: NotchState
    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var accessibilityOK = AXIsProcessTrusted()

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            section("General") {
                Toggle("Launch Notch at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { value in
                        launchAtLogin = value
                        LaunchAtLogin.setEnabled(value)
                    }
                ))
                HStack {
                    Text("Style")
                    Spacer()
                    Picker("", selection: $state.style) {
                        ForEach(NotchStyle.allCases) { style in
                            Text(style.title).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 180)
                }
            }

            section("Shortcut apps") {
                ForEach(0..<3, id: \.self) { slot in
                    ShortcutRow(state: state, slot: slot)
                }
            }

            section("Features") {
                Toggle("Show WhatsApp messages", isOn: $state.whatsappEnabled)
                Toggle("Show music controls", isOn: $state.musicEnabled)
            }

            section("Permissions") {
                HStack(spacing: 8) {
                    Image(systemName: accessibilityOK ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundColor(accessibilityOK ? .green : .orange)
                    Text(accessibilityOK ? "Accessibility access granted" : "Accessibility access needed")
                    Spacer()
                    if !accessibilityOK {
                        Button("Open Settings") { openAccessibilitySettings() }
                    }
                }
                Text("Used only to read WhatsApp banners as macOS shows them.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Divider()

            HStack {
                Text("Notch \(version)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Button("Quit Notch") { NSApp.terminate(nil) }
            }
        }
        .padding(24)
        .frame(width: 460)
        .onReceive(timer) { _ in
            accessibilityOK = AXIsProcessTrusted()
        }
    }

    private func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            VStack(alignment: .leading, spacing: 10) {
                content()
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(NSColor.controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.08)))
        }
    }
}

struct ShortcutRow: View {
    @ObservedObject var state: NotchState
    let slot: Int

    private var path: String { state.shortcutPaths[slot] }

    private var appName: String {
        let name = FileManager.default.displayName(atPath: path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    var body: some View {
        HStack(spacing: 10) {
            if path.isEmpty {
                ZStack {
                    RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.08))
                    Image(systemName: "plus")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                .frame(width: 28, height: 28)
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                    .resizable()
                    .frame(width: 28, height: 28)
            }

            Text(path.isEmpty ? "Empty" : appName)
                .foregroundColor(path.isEmpty ? .secondary : .primary)

            Spacer()

            Button(path.isEmpty ? "Choose…" : "Change…") { state.chooseShortcut(slot) }
            Button("Remove") { state.clearShortcut(slot) }
                .disabled(path.isEmpty)
        }
    }
}
