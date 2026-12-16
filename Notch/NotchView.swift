import SwiftUI

struct NotchView: View {
    @ObservedObject var state: NotchState

    var body: some View {
        let style = state.style
        let collapsed = state.isLive ? style.liveSize : style.collapsedSize
        let size = state.isExpanded ? style.expandedSize : collapsed
        let radii = state.isExpanded ? style.expandedRadii : style.collapsedRadii

        ZStack {
            NotchShape(topRadius: radii.0, bottomRadius: radii.1)
                .fill(Color.black)

            // Collapsed: show what's happening without hovering
            if !state.isExpanded, let activity = state.currentActivity {
                Group {
                    switch activity {
                    case .music: LiveMusicBar(music: state.music)
                    case .timer: LiveTimerBar(countdown: state.countdown)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id(activity)
                .transition(.scrollUp)
            }

            if state.isExpanded {
                ExpandedContent(state: state, countdown: state.countdown)
                    .padding(.top, style == .notch ? 34 : 12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .animation(.easeInOut(duration: 0.2), value: state.incomingMessage)
                    .transition(.opacity)
            }
        }
        .clipShape(NotchShape(topRadius: radii.0, bottomRadius: radii.1))
        .frame(width: size.width, height: size.height)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: state.isLive)
        .animation(.easeInOut(duration: 0.25), value: state.currentActivity)
        .contentShape(Rectangle())
        .onHover { state.isHovering = $0 }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

// MARK: - Expanded (hover) content

struct ExpandedContent: View {
    @ObservedObject var state: NotchState
    @ObservedObject var countdown: CountdownController

    var body: some View {
        if let message = state.incomingMessage {
            // A message takes over the notch for a few seconds
            MessageBanner(message: message)
                .transition(.opacity)
        } else {
            PagePager(state: state, countdown: countdown)
        }
    }
}

/// Sections side by side: scroll (swipe) left/right or up/down to move between them.
struct PagePager: View {
    @ObservedObject var state: NotchState
    @ObservedObject var countdown: CountdownController

    var body: some View {
        let pages = state.pages
        let current = state.activePage
        let index = pages.firstIndex(of: current) ?? 0

        GeometryReader { geo in
            HStack(spacing: 0) {
                ForEach(pages, id: \.self) { page in
                    pageView(page)
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                }
            }
            .offset(x: -CGFloat(index) * geo.size.width)
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: index)
        }
        .clipped()
        .overlay(alignment: .bottom) {
            HStack(spacing: 5) {
                ForEach(pages, id: \.self) { page in
                    Circle()
                        .fill(Color.white.opacity(page == current ? 0.9 : 0.25))
                        .frame(width: 4, height: 4)
                }
            }
            .padding(.bottom, 6)
        }
    }

    @ViewBuilder
    private func pageView(_ page: NotchPage) -> some View {
        switch page {
        case .apps:   AppsRow(state: state)
        case .music:  MusicPanel(state: state, music: state.music)
        case .controls: ControlsPanel(controls: state.controls)
        case .agenda: AgendaPanel(state: state, agenda: state.agenda)
        case .shelf:  ShelfPanel(state: state, shelf: state.shelf)
        case .clipboard: ClipboardPanel(clipboard: state.clipboard)
        case .search: SearchPanel(search: state.search)
        case .timer:  TimerPanel(countdown: countdown)
        }
    }
}

extension AnyTransition {
    /// New content scrolls up into place while the old content scrolls out the top.
    static var scrollUp: AnyTransition {
        .asymmetric(
            insertion: .move(edge: .bottom).combined(with: .opacity),
            removal: .move(edge: .top).combined(with: .opacity)
        )
    }
}

// MARK: - Timer (expanded notch)

struct TimerPanel: View {
    @ObservedObject var countdown: CountdownController

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(Color.orange)
                Image(systemName: "timer")
                    .font(.system(size: 20))
                    .foregroundColor(.white)
            }
            .frame(width: 50, height: 50)

            Text(countdown.display)
                .font(.system(size: 30, weight: .semibold).monospacedDigit())
                .foregroundColor(.orange)

            Spacer(minLength: 0)

            Button(action: { countdown.cancel() }) {
                Image(systemName: "stop.fill")
                    .font(.system(size: 14))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.white.opacity(0.15)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
    }
}

// MARK: - Live activity (collapsed notch)

struct LiveMusicBar: View {
    @ObservedObject var music: MusicController

    var body: some View {
        HStack(spacing: 0) {
            Group {
                if let art = music.artwork {
                    Image(nsImage: art)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    ZStack {
                        Color.white.opacity(0.15)
                        Image(systemName: "music.note")
                            .font(.system(size: 10))
                            .foregroundColor(.white.opacity(0.8))
                    }
                }
            }
            .frame(width: 20, height: 20)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))

            Spacer(minLength: 0)

            SoundBars()
        }
        .padding(.horizontal, 12)
    }
}

struct LiveTimerBar: View {
    @ObservedObject var countdown: CountdownController

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "timer")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.orange)
                .frame(width: 20, height: 20)

            Spacer(minLength: 0)

            Text(countdown.display)
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundColor(.orange)
        }
        .padding(.horizontal, 12)
    }
}

struct SoundBars: View {
    @State private var animate = false

    private let heights: [CGFloat] = [12, 8, 14, 9]
    private let durations: [Double] = [0.45, 0.6, 0.5, 0.7]

    var body: some View {
        HStack(alignment: .center, spacing: 2.5) {
            ForEach(0..<4, id: \.self) { i in
                Capsule()
                    .fill(Color.white.opacity(0.9))
                    .frame(width: 2.5, height: animate ? heights[i] : 4)
                    .animation(
                        .easeInOut(duration: durations[i])
                            .repeatForever(autoreverses: true)
                            .delay(Double(i) * 0.12),
                        value: animate
                    )
            }
        }
        .frame(height: 14)
        .onAppear { animate = true }
    }
}

// MARK: - Apps

struct AppsRow: View {
    @ObservedObject var state: NotchState

    var body: some View {
        HStack(spacing: 26) {
            ForEach(0..<3, id: \.self) { slot in
                ShortcutSlot(state: state, slot: slot)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Shelf

struct ShelfPanel: View {
    @ObservedObject var state: NotchState
    @ObservedObject var shelf: ShelfController

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 0) {
                HStack(spacing: 4) {
                    Image(systemName: "tray.fill").font(.system(size: 10, weight: .semibold))
                    Text(shelf.items.isEmpty ? "Shelf" : "Shelf · \(shelf.items.count)")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundColor(.white.opacity(0.5))

                Spacer(minLength: 0)

                if !shelf.items.isEmpty {
                    Button(action: { shelf.clear() }) {
                        Text("Clear")
                            .font(.system(size: 10))
                            .foregroundColor(.white.opacity(0.5))
                    }
                    .buttonStyle(.plain)
                }
            }

            if shelf.items.isEmpty {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color.white.opacity(state.isDropTargeted ? 0.8 : 0.25),
                                  style: StrokeStyle(lineWidth: 1.5, dash: [5]))
                    .overlay(
                        Text("Drop files or screenshots here")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.5))
                    )
                    .frame(height: 50)
            } else {
                HStack(spacing: 8) {
                    ForEach(shelf.items.prefix(5)) { item in
                        tile(item)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, 24)
    }

    private func tile(_ item: ShelfItem) -> some View {
        VStack(spacing: 3) {
            Image(nsImage: item.thumbnail)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            Text(item.name)
                .font(.system(size: 9))
                .foregroundColor(.white.opacity(0.6))
                .lineLimit(1)
                .frame(width: 48)
        }
        .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
        .contextMenu {
            Button("Remove") { shelf.remove(item) }
        }
    }
}

// MARK: - Volume and brightness

struct ControlsPanel: View {
    @ObservedObject var controls: ControlsController

    var body: some View {
        VStack(spacing: 8) {
            LevelSlider(icon: volumeIcon,
                        value: controls.volume,
                        enabled: controls.hasVolume,
                        onChange: { controls.setVolume($0) },
                        onDragging: { controls.setVolumeDragging($0) })

            LevelSlider(icon: controls.brightness < 0.5 ? "sun.min.fill" : "sun.max.fill",
                        value: controls.brightness,
                        enabled: controls.hasBrightness,
                        onChange: { controls.setBrightness($0) },
                        onDragging: { controls.setBrightnessDragging($0) })
        }
        .padding(.horizontal, 28)
        .padding(.top, 6)
    }

    private var volumeIcon: String {
        let v = controls.volume
        if v <= 0.01 { return "speaker.slash.fill" }
        if v < 0.34 { return "speaker.wave.1.fill" }
        if v < 0.67 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }
}

/// A drag-to-set slider: click or drag anywhere on the bar.
struct LevelSlider: View {
    let icon: String
    let value: Float
    let enabled: Bool
    let onChange: (Float) -> Void
    let onDragging: (Bool) -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.85))
                .frame(width: 22)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.2))
                        .frame(height: 8)
                    Capsule()
                        .fill(Color.white.opacity(0.92))
                        .frame(width: max(8, geo.size.width * CGFloat(value)), height: 8)
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            onDragging(true)
                            onChange(Float(min(max(drag.location.x / geo.size.width, 0), 1)))
                        }
                        .onEnded { _ in onDragging(false) }
                )
            }
            .frame(height: 24)
        }
        .opacity(enabled ? 1 : 0.35)
        .allowsHitTesting(enabled)
    }
}

// MARK: - Search

struct SearchPanel: View {
    @ObservedObject var search: SearchController
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.5))
                TextField("Search apps and files", text: $text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundColor(.white)
                    .onSubmit {
                        if let first = search.results.first { open(first) }
                    }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.1)))

            if search.results.isEmpty {
                Text(text.trimmingCharacters(in: .whitespaces).count < 2 ? "Click and start typing" : "No results")
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.4))
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
            } else {
                VStack(spacing: 2) {
                    ForEach(search.results.prefix(2)) { result in
                        SearchRow(result: result, open: { open(result) })
                    }
                }
            }
        }
        .padding(.horizontal, 24)
        .environment(\.colorScheme, .dark)
        .onChange(of: text) { search.update($0) }
    }

    private func open(_ result: SearchResult) {
        NSWorkspace.shared.open(result.url)
        text = ""
        search.clear()
    }
}

struct SearchRow: View {
    let result: SearchResult
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 8) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: result.id))
                    .resizable()
                    .frame(width: 16, height: 16)
                Text(result.name)
                    .font(.system(size: 11))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if !result.isApp {
                    Text(result.folder)
                        .font(.system(size: 9))
                        .foregroundColor(.white.opacity(0.4))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(0.08)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Clipboard

struct ClipboardPanel: View {
    @ObservedObject var clipboard: ClipboardController

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 0) {
                HStack(spacing: 4) {
                    Image(systemName: "doc.on.clipboard").font(.system(size: 10, weight: .semibold))
                    Text("Clipboard").font(.system(size: 10, weight: .semibold))
                }
                .foregroundColor(.white.opacity(0.5))

                Spacer(minLength: 0)

                if !clipboard.items.isEmpty {
                    Button(action: { clipboard.clear() }) {
                        Text("Clear")
                            .font(.system(size: 10))
                            .foregroundColor(.white.opacity(0.5))
                    }
                    .buttonStyle(.plain)
                }
            }

            if clipboard.items.isEmpty {
                Text("Copy something and it shows up here")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.4))
                    .frame(maxWidth: .infinity, minHeight: 50)
            } else {
                VStack(spacing: 3) {
                    ForEach(clipboard.items.prefix(3)) { item in
                        ClipboardRow(item: item, clipboard: clipboard)
                    }
                }
            }
        }
        .padding(.horizontal, 24)
    }
}

struct ClipboardRow: View {
    let item: ClipboardItem
    let clipboard: ClipboardController
    @State private var copied = false

    var body: some View {
        Button(action: copy) {
            HStack(spacing: 6) {
                Text(item.text.replacingOccurrences(of: "\n", with: " "))
                    .font(.system(size: 10))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 9))
                    .foregroundColor(.white.opacity(copied ? 0.9 : 0.4))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(0.08)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func copy() {
        clipboard.copy(item)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { copied = false }
    }
}

// MARK: - Agenda (calendar + reminders)

struct AgendaPanel: View {
    @ObservedObject var state: NotchState
    @ObservedObject var agenda: AgendaController

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            // Calendar
            VStack(alignment: .leading, spacing: 5) {
                header("Calendar", icon: "calendar")
                if !agenda.eventsAllowed {
                    note("Allow Calendar access in System Settings")
                } else if agenda.events.isEmpty {
                    note("Nothing coming up")
                } else {
                    ForEach(agenda.events) { event in
                        HStack(spacing: 6) {
                            Text(event.when)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(.red)
                                .fixedSize()
                            Text(event.title)
                                .font(.system(size: 11))
                                .foregroundColor(.white)
                                .lineLimit(1)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Reminders
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 0) {
                    header("Reminders", icon: "list.bullet")
                    Spacer(minLength: 0)
                    Button(action: { state.go(to: .apps) }) {
                        Image(systemName: "square.grid.2x2.fill")
                            .font(.system(size: 10))
                            .foregroundColor(.white.opacity(0.8))
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(Color.white.opacity(0.12)))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
                if !agenda.remindersAllowed {
                    note("Allow Reminders access in System Settings")
                } else if agenda.reminders.isEmpty {
                    note("All clear")
                } else {
                    ForEach(agenda.reminders) { reminder in
                        Button(action: { agenda.complete(reminder.id) }) {
                            HStack(spacing: 6) {
                                Image(systemName: "circle")
                                    .font(.system(size: 11))
                                    .foregroundColor(.white.opacity(0.6))
                                Text(reminder.title)
                                    .font(.system(size: 11))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 24)
        .onAppear { agenda.refresh() }
    }

    private func header(_ title: String, icon: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10, weight: .semibold))
            Text(title).font(.system(size: 10, weight: .semibold))
        }
        .foregroundColor(.white.opacity(0.5))
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10))
            .foregroundColor(.white.opacity(0.4))
            .lineLimit(2)
    }
}

// MARK: - Music

struct MusicPanel: View {
    @ObservedObject var state: NotchState
    @ObservedObject var music: MusicController

    var body: some View {
        HStack(spacing: 14) {
            artwork

            VStack(alignment: .leading, spacing: 4) {
                Text(music.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(music.artist)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.6))
                    .lineLimit(1)

                HStack(spacing: 20) {
                    control("backward.fill", size: 14) { music.previous() }
                    control(music.isPlaying ? "pause.fill" : "play.fill", size: 18) { state.togglePlayPause() }
                    control("forward.fill", size: 14) { music.next() }
                }
            }

            Spacer(minLength: 0)

            // Tap to switch to the shortcut apps
            Button(action: { state.go(to: .apps) }) {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.8))
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.white.opacity(0.12)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .alignmentGuide(.top) { $0[.top] }
        }
        .padding(.horizontal, 24)
    }

    private var artwork: some View {
        Group {
            if let art = music.artwork {
                Image(nsImage: art)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Color.white.opacity(0.12)
                    Image(systemName: "music.note")
                        .font(.system(size: 20))
                        .foregroundColor(.white.opacity(0.7))
                }
            }
        }
        .frame(width: 60, height: 60)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func control(_ symbol: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size))
                .foregroundColor(.white)
                .frame(width: 28, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Messages

struct MessageBanner: View {
    let message: IncomingMessage

    var body: some View {
        Button(action: openWhatsApp) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(message.kind == .timer ? Color.orange : Color.green)
                    Image(systemName: message.kind == .timer ? "timer" : "message.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.white)
                }
                .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 3) {
                    Text(message.sender)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(message.text)
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.7))
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func openWhatsApp() {
        guard message.kind == .whatsapp else { return }
        if let url = URL(string: "whatsapp://") {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - Shortcuts

struct ShortcutSlot: View {
    @ObservedObject var state: NotchState
    let slot: Int

    private var path: String { state.shortcutPaths[slot] }

    private var appName: String {
        let name = FileManager.default.displayName(atPath: path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    var body: some View {
        Button(action: tap) {
            VStack(spacing: 5) {
                if path.isEmpty {
                    ZStack {
                        Circle().fill(Color.white.opacity(0.12))
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white.opacity(0.7))
                    }
                    .frame(width: 44, height: 44)
                    label("Add")
                } else {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                        .resizable()
                        .frame(width: 44, height: 44)
                    label(appName)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Change…") { state.chooseShortcut(slot) }
            if !path.isEmpty {
                Button("Remove") { state.clearShortcut(slot) }
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10))
            .foregroundColor(.white.opacity(0.6))
            .lineLimit(1)
            .frame(width: 64)
    }

    private func tap() {
        if path.isEmpty {
            state.chooseShortcut(slot)
        } else {
            state.launchShortcut(slot)
        }
    }
}
