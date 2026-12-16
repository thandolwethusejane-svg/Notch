import SwiftUI
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    static let toggleNotchSearch = Self("toggleNotchSearch",
                                        default: .init(.space, modifiers: [.option]))
}

@main
struct NotchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings { EmptyView() } // real settings window comes in the last step
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let state = NotchState()
    private var windowController: NotchWindowController?
    private var statusItem: NSStatusItem?
    private var watcher: NotificationWatcher?
    private var settingsController: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory) // no Dock icon
        AccessibilityPermission.requestIfNeeded() // asks macOS for Accessibility access
        LaunchAtLogin.refreshIfEnabled()
        settingsController = SettingsWindowController(state: state)
        windowController = NotchWindowController(state: state)
        windowController?.show()
        setupStatusItem()

        // Option+Space (changeable in settings) opens or closes the notch search panel
        KeyboardShortcuts.onKeyDown(for: .toggleNotchSearch) { [weak self] in
            self?.windowController?.togglePanel()
        }

        watcher = NotificationWatcher { [weak self] sender, text in
            self?.state.showMessage(sender: sender, text: text)
        }
        watcher?.start()
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "capsule.fill",
                                     accessibilityDescription: "Notch")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for style in NotchStyle.allCases {
            let mi = NSMenuItem(title: style.title, action: #selector(selectStyle(_:)), keyEquivalent: "")
            mi.target = self
            mi.representedObject = style.rawValue
            mi.state = (style == state.style) ? .on : .off
            menu.addItem(mi)
        }
        menu.addItem(.separator())
        let timerItem = NSMenuItem(title: "Timer", action: nil, keyEquivalent: "")
        let timerMenu = NSMenu()
        for minutes in [5, 10, 15, 25, 30, 60] {
            let mi = NSMenuItem(title: "\(minutes) minutes", action: #selector(startTimer(_:)), keyEquivalent: "")
            mi.target = self
            mi.tag = minutes
            timerMenu.addItem(mi)
        }
        if state.countdown.isRunning {
            timerMenu.addItem(.separator())
            let cancel = NSMenuItem(title: "Cancel timer (\(state.countdown.display) left)",
                                    action: #selector(cancelTimer), keyEquivalent: "")
            cancel.target = self
            timerMenu.addItem(cancel)
        }
        timerItem.submenu = timerMenu
        menu.addItem(timerItem)

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(NSMenuItem(title: "Quit",
                                action: #selector(NSApplication.terminate(_:)),
                                keyEquivalent: "q"))
    }

    @objc private func startTimer(_ sender: NSMenuItem) {
        state.countdown.start(minutes: sender.tag)
    }

    @objc private func cancelTimer() {
        state.countdown.cancel()
    }

    @objc private func openSettings() {
        settingsController?.show()
    }

    @objc private func selectStyle(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let s = NotchStyle(rawValue: raw) {
            state.style = s
        }
    }
}
