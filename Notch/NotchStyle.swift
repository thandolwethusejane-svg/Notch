import SwiftUI
import Combine
import UniformTypeIdentifiers

enum NotchStyle: String, CaseIterable, Identifiable {
    case notch, island

    var id: String { rawValue }
    var title: String { self == .notch ? "Notch" : "Island" }

    var collapsedSize: CGSize {
        self == .notch ? CGSize(width: 185, height: 32) : CGSize(width: 55, height: 20)
    }
    var expandedSize: CGSize { CGSize(width: 380, height: 120) }

    // Corner radii: (top, bottom)
    var collapsedRadii: (CGFloat, CGFloat) { self == .notch ? (0, 10) : (10, 10) }
    var expandedRadii: (CGFloat, CGFloat) { self == .notch ? (0, 24) : (24, 24) }
}

struct IncomingMessage: Equatable {
    let sender: String
    let text: String
}

final class NotchState: ObservableObject {
    @Published var style: NotchStyle {
        didSet { UserDefaults.standard.set(style.rawValue, forKey: "notchStyle") }
    }

    @Published var isHovering = false {
        didSet {
            // Each new hover starts fresh
            if !isHovering {
                showAppsInstead = false
                pausedFromNotch = false
            }
        }
    }
    @Published var isExpanded = false

    /// The WhatsApp message currently taking over the notch (nil when none).
    @Published var incomingMessage: IncomingMessage?
    private var messageWork: DispatchWorkItem?

    /// Feature switches (Settings)
    @Published var whatsappEnabled: Bool {
        didSet { UserDefaults.standard.set(whatsappEnabled, forKey: "whatsappEnabled") }
    }
    @Published var musicEnabled: Bool {
        didSet { UserDefaults.standard.set(musicEnabled, forKey: "musicEnabled") }
    }

    /// Music
    let music = MusicController()
    @Published var showAppsInstead = false   // user tapped "switch to apps" during this hover
    @Published var pausedFromNotch = false   // keeps the music panel up after pausing from the notch
    private var musicCancellable: AnyCancellable?

    /// True when the expanded notch should show the music panel.
    var showMusic: Bool {
        musicEnabled && music.hasTrack && (music.isPlaying || pausedFromNotch) && !showAppsInstead
    }

    /// 3 shortcut slots. Each holds an app path, or "" when empty.
    @Published var shortcutPaths: [String] {
        didSet { UserDefaults.standard.set(shortcutPaths, forKey: "shortcutPaths") }
    }

    init() {
        let raw = UserDefaults.standard.string(forKey: "notchStyle") ?? ""
        style = NotchStyle(rawValue: raw) ?? .notch

        let saved = UserDefaults.standard.stringArray(forKey: "shortcutPaths") ?? []
        shortcutPaths = Array((saved + ["", "", ""]).prefix(3))

        whatsappEnabled = UserDefaults.standard.object(forKey: "whatsappEnabled") as? Bool ?? true
        musicEnabled = UserDefaults.standard.object(forKey: "musicEnabled") as? Bool ?? true

        // Re-render the notch whenever the music info changes
        musicCancellable = music.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    // MARK: - Music

    func togglePlayPause() {
        if music.isPlaying { pausedFromNotch = true }
        music.togglePlayPause()
    }

    // MARK: - Messages

    /// Shows a message in the notch for a few seconds, then returns to the previous state.
    func showMessage(sender: String, text: String) {
        guard whatsappEnabled else { return }
        messageWork?.cancel()
        incomingMessage = IncomingMessage(sender: sender, text: text)
        let work = DispatchWorkItem { [weak self] in
            self?.incomingMessage = nil
        }
        messageWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: work)
    }

    // MARK: - Shortcuts

    func launchShortcut(_ slot: Int) {
        let path = shortcutPaths[slot]
        guard !path.isEmpty else { return }
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path),
                                           configuration: NSWorkspace.OpenConfiguration(),
                                           completionHandler: nil)
    }

    func chooseShortcut(_ slot: Int) {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.title = "Choose an app"
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            shortcutPaths[slot] = url.path
        }
    }

    func clearShortcut(_ slot: Int) {
        shortcutPaths[slot] = ""
    }
}
