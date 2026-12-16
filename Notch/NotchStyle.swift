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

    /// Collapsed size while something is happening (e.g. music playing)
    var liveSize: CGSize {
        self == .notch ? CGSize(width: 285, height: 32) : CGSize(width: 140, height: 26)
    }

    // Corner radii: (top, bottom)
    var collapsedRadii: (CGFloat, CGFloat) { self == .notch ? (0, 10) : (10, 10) }
    var expandedRadii: (CGFloat, CGFloat) { self == .notch ? (0, 24) : (24, 24) }
}

struct IncomingMessage: Equatable {
    enum Kind { case whatsapp, timer }
    let sender: String
    let text: String
    var kind: Kind = .whatsapp
}

/// Things the collapsed notch can show without hovering.
enum LiveActivity: Equatable {
    case music, timer
}

/// The sections you can scroll between when the notch is expanded.
enum NotchPage: Hashable {
    case apps, music, controls, agenda, shelf, clipboard, search, timer
}

final class NotchState: ObservableObject {
    @Published var style: NotchStyle {
        didSet { UserDefaults.standard.set(style.rawValue, forKey: "notchStyle") }
    }

    @Published var isHovering = false {
        didSet {
            // Each new hover starts on the most relevant page
            if isHovering && !oldValue && !isDropTargeted && !isEditing { page = defaultPage }
        }
    }
    @Published var isExpanded = false

    /// True while a file is being dragged over the notch (keeps it open and shows the shelf).
    @Published var isDropTargeted = false

    /// True while you're typing in the notch (keeps it open even if the mouse leaves).
    @Published var isEditing = false
    private var dropWork: DispatchWorkItem?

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
    private var musicCancellable: AnyCancellable?

    /// Timer
    let countdown = CountdownController()

    /// Calendar + reminders
    let agenda = AgendaController()

    /// Shelf (files you drop on the notch)
    let shelf = ShelfController()

    /// Clipboard history
    let clipboard = ClipboardController()

    /// Search
    let search = SearchController()

    /// Volume and brightness
    let controls = ControlsController()

    /// Pages (scroll between them when the notch is expanded)
    @Published var page: NotchPage = .apps

    var pages: [NotchPage] {
        var list: [NotchPage] = [.apps]
        if musicEnabled && music.hasTrack { list.append(.music) }
        list.append(.controls)
        list.append(.agenda)
        list.append(.shelf)
        list.append(.clipboard)
        list.append(.search)
        if countdown.isRunning { list.append(.timer) }
        return list
    }

    /// The page actually on screen (falls back to apps if the chosen one went away).
    var activePage: NotchPage {
        pages.contains(page) ? page : .apps
    }

    /// Where each hover starts: timer, then music, then apps.
    var defaultPage: NotchPage {
        if countdown.isRunning { return .timer }
        if musicEnabled && music.hasTrack && music.isPlaying { return .music }
        return .apps
    }

    func go(to newPage: NotchPage) {
        guard pages.contains(newPage) else { return }
        page = newPage
        if newPage == .agenda { agenda.open() }
    }

    /// +1 = next page, -1 = previous page
    func scroll(_ direction: Int) {
        guard isExpanded else { return }
        let list = pages
        guard let i = list.firstIndex(of: activePage) else { return }
        let next = i + direction
        guard list.indices.contains(next) else { return }
        go(to: list[next])
    }

    /// Live activities: the collapsed notch rotates through whatever is active.
    @Published var rotationIndex = 0
    private var rotationTimer: Timer?

    var activeActivities: [LiveActivity] {
        var list: [LiveActivity] = []
        if countdown.isRunning { list.append(.timer) }
        if musicEnabled && music.hasTrack && music.isPlaying { list.append(.music) }
        return list
    }

    var currentActivity: LiveActivity? {
        let list = activeActivities
        guard !list.isEmpty else { return nil }
        return list[rotationIndex % list.count]
    }

    var isLive: Bool { !activeActivities.isEmpty }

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

        // Re-render the notch whenever the music, timer or agenda info changes
        musicCancellable = Publishers.Merge3(music.objectWillChange,
                                             countdown.objectWillChange,
                                             agenda.objectWillChange)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }

        countdown.onFinish = { [weak self] in
            self?.timerFinished()
        }
        startRotation()
    }

    // MARK: - Shelf

    /// A drag entered (true) or left (false) the notch.
    func dragChanged(_ inside: Bool) {
        dropWork?.cancel()
        isDropTargeted = inside
        if inside { go(to: .shelf) }
    }

    func dropped(urls: [URL], images: [NSImage]) {
        shelf.add(urls)
        images.forEach { shelf.addImage($0) }
        go(to: .shelf)
        // Stay open for a moment so you can see it land
        let work = DispatchWorkItem { [weak self] in self?.isDropTargeted = false }
        dropWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    // MARK: - Music

    func togglePlayPause() {
        music.togglePlayPause()
    }

    // MARK: - Messages

    /// Shows a WhatsApp message in the notch for a few seconds, then returns to the previous state.
    func showMessage(sender: String, text: String) {
        guard whatsappEnabled else { return }
        present(IncomingMessage(sender: sender, text: text))
    }

    /// Called when the countdown reaches zero.
    func timerFinished() {
        NSSound(named: "Glass")?.play()
        present(IncomingMessage(sender: "Timer", text: "Time's up", kind: .timer))
    }

    private func present(_ message: IncomingMessage) {
        messageWork?.cancel()
        incomingMessage = message
        let work = DispatchWorkItem { [weak self] in
            self?.incomingMessage = nil
        }
        messageWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: work)
    }

    // MARK: - Rotation

    private func startRotation() {
        let t = Timer(timeInterval: 4, repeats: true) { [weak self] _ in
            guard let self = self, self.activeActivities.count > 1 else { return }
            self.rotationIndex += 1
        }
        RunLoop.main.add(t, forMode: .common)
        rotationTimer = t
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
