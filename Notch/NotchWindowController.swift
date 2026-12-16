import AppKit
import SwiftUI
import Combine

final class NotchPanel: NSPanel {
    /// Only true while the Search page is showing, so you can type into it.
    var allowsKey = false
    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }
}

/// Plain container that owns the tracking area and reports hover even when the app isn't active.
/// It also turns scrolling (trackpad swipe or mouse wheel) into "next / previous page".
final class HoverContainerView: NSView {
    var onHoverChange: ((Bool) -> Void)?
    /// +1 = next page, -1 = previous page
    var onScroll: ((Int) -> Void)?
    /// A file drag entered (true) or left (false) the notch
    var onDragChange: ((Bool) -> Void)?
    /// Files or images were dropped on the notch
    var onDrop: (([URL], [NSImage]) -> Void)?

    private var hoverArea: NSTrackingArea?
    private var scrollTotal: CGFloat = 0
    private var scrollUsed = false          // this swipe already changed the page
    private var lastWheelTime: TimeInterval = 0

    init(content: NSView) {
        super.init(frame: .zero)
        content.frame = bounds
        content.autoresizingMask = [.width, .height]
        addSubview(content)
        registerForDraggedTypes([.fileURL, .tiff, .png])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea = hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) { onHoverChange?(true) }
    override func mouseExited(with event: NSEvent) { onHoverChange?(false) }

    // MARK: - Drag and drop (the shelf)

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        // Ignore drags that started inside the notch (a shelf item being dragged out)
        guard sender.draggingSource == nil else { return [] }
        onDragChange?(true)
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        sender.draggingSource == nil ? .copy : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        onDragChange?(false)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard sender.draggingSource == nil else { return false }
        let pasteboard = sender.draggingPasteboard
        let urls = pasteboard.readObjects(forClasses: [NSURL.self],
                                          options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        var images: [NSImage] = []
        if urls.isEmpty {
            images = pasteboard.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage] ?? []
        }
        guard !urls.isEmpty || !images.isEmpty else { return false }
        onDrop?(urls, images)
        return true
    }

    override func scrollWheel(with event: NSEvent) {
        // Use whichever direction the swipe is mostly going in.
        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY
        let delta = abs(dx) > abs(dy) ? dx : dy

        // Mouse wheel: one page per notch of the wheel
        if !event.hasPreciseScrollingDeltas {
            guard delta != 0, event.timestamp - lastWheelTime > 0.25 else { return }
            lastWheelTime = event.timestamp
            onScroll?(delta < 0 ? 1 : -1)
            return
        }

        // Trackpad: one page per swipe. Ignore the "coasting" tail after the fingers lift.
        if event.momentumPhase != [] { return }

        if event.phase == .began || event.phase == .mayBegin {
            scrollTotal = 0
            scrollUsed = false
        }

        if !scrollUsed {
            scrollTotal += delta
            if abs(scrollTotal) >= 25 {
                onScroll?(scrollTotal < 0 ? 1 : -1)
                scrollUsed = true
                scrollTotal = 0
            }
        }

        if event.phase == .ended || event.phase == .cancelled {
            scrollTotal = 0
            scrollUsed = false
        }
    }
}

final class NotchWindowController {
    private let state: NotchState
    private let panel: NotchPanel
    private var cancellables = Set<AnyCancellable>()
    private var collapseWork: DispatchWorkItem?

    private let spring = Animation.spring(response: 0.35, dampingFraction: 0.8)

    init(state: NotchState) {
        self.state = state
        panel = NotchPanel(
            contentRect: Self.frame(for: state.style, expanded: false),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .mainMenu + 1
        panel.isMovable = false
        panel.ignoresMouseEvents = false
        panel.acceptsMouseMovedEvents = true
        panel.becomesKeyOnlyIfNeeded = true   // only grabs the keyboard when you click a text field
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

        let container = HoverContainerView(content: NSHostingView(rootView: NotchView(state: state)))
        container.onHoverChange = { [weak self] hovering in
            DispatchQueue.main.async { self?.state.isHovering = hovering }
        }
        container.onScroll = { [weak self] direction in
            DispatchQueue.main.async { self?.state.scroll(direction) }
        }
        container.onDragChange = { [weak self] inside in
            DispatchQueue.main.async { self?.state.dragChanged(inside) }
        }
        container.onDrop = { [weak self] urls, images in
            DispatchQueue.main.async { self?.state.dropped(urls: urls, images: images) }
        }
        panel.contentView = container

        // Expand when hovering, dragging a file over it, typing, OR when a message/timer alert is showing
        Publishers.CombineLatest4(state.$isHovering,
                                  state.$incomingMessage.map { $0 != nil },
                                  state.$isDropTargeted,
                                  state.$isEditing)
            .map { $0 || $1 || $2 || $3 }
            .removeDuplicates()
            .sink { [weak self] in self?.hoverChanged($0) }
            .store(in: &cancellables)

        // Resize the collapsed notch when music/timer starts or stops
        state.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateForLive()
                self?.updateKeyAbility()
            }
            .store(in: &cancellables)

        // Typing in the search box: stay open while the panel has the keyboard
        NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification, object: panel)
            .sink { [weak self] _ in self?.state.isEditing = true }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification, object: panel)
            .sink { [weak self] _ in self?.state.isEditing = false }
            .store(in: &cancellables)

        state.$style
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.styleChanged() }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.reposition() }
            .store(in: &cancellables)
    }

    func show() {
        panel.orderFrontRegardless()
    }

    // MARK: - Hotkey

    /// Called by the global hotkey (Option+Space by default).
    /// Opens the notch on the Search page and gives it the keyboard, or closes it again.
    func togglePanel() {
        let isOpenOnSearch = state.isExpanded
            && state.activePage == .search
            && panel.isKeyWindow

        if isOpenOnSearch {
            // Close: drop the keyboard and let the normal collapse logic shrink the notch
            state.isEditing = false
            state.isHovering = false
            panel.makeFirstResponder(nil)
            panel.allowsKey = false
            panel.resignKey()
        } else {
            // Open: jump to Search, allow the panel to take the keyboard, and focus it.
            // Becoming key sets isEditing, which expands the notch.
            state.go(to: .search)
            panel.allowsKey = true
            panel.orderFrontRegardless()
            panel.makeKeyAndOrderFront(nil)
        }
    }

    // MARK: - Hover

    private func hoverChanged(_ active: Bool) {
        collapseWork?.cancel()
        if active {
            applyFrame(Self.frame(for: state.style, expanded: true))
            withAnimation(spring) { state.isExpanded = true }
        } else {
            let work = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                withAnimation(self.spring) { self.state.isExpanded = false }
                // Shrink the window only after the close animation has finished
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    guard !self.state.isHovering, self.state.incomingMessage == nil else { return }
                    self.applyFrame(self.collapsedFrame())
                }
            }
            collapseWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
        }
    }

    private func updateForLive() {
        guard !state.isExpanded, !state.isHovering, state.incomingMessage == nil else { return }
        let target = collapsedFrame()
        if target.width > panel.frame.width {
            applyFrame(target)          // growing: make room right away
        } else if target != panel.frame {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                guard let self = self, !self.state.isExpanded, !self.state.isHovering else { return }
                self.applyFrame(self.collapsedFrame())
            }
        }
    }

    /// The panel can only take the keyboard while the Search page is on screen.
    private func updateKeyAbility() {
        let wants = state.isExpanded && state.activePage == .search
        guard panel.allowsKey != wants else { return }
        panel.allowsKey = wants
        if !wants && panel.isKeyWindow { panel.makeFirstResponder(nil) }
    }

    private func styleChanged() {
        collapseWork?.cancel()
        state.isExpanded = false
        reposition()
    }

    private func reposition() {
        applyFrame(state.isExpanded ? Self.frame(for: state.style, expanded: true)
                                    : collapsedFrame())
    }

    private func collapsedFrame() -> NSRect {
        Self.frame(for: state.style, expanded: false, live: state.isLive)
    }

    /// All window resizes go through here. They run on the next run-loop tick,
    /// never inside SwiftUI's layout pass, which is what caused the layout warning.
    private func applyFrame(_ frame: NSRect) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.panel.frame != frame else { return }
            self.panel.setFrame(frame, display: true)
        }
    }

    // MARK: - Geometry

    static func frame(for style: NotchStyle, expanded: Bool, live: Bool = false) -> NSRect {
        guard let screen = NSScreen.screens.first else { return .zero }
        let sf = screen.frame
        let collapsed = live ? style.liveSize : style.collapsedSize
        let size = expanded ? style.expandedSize : collapsed

        let top: CGFloat
        switch style {
        case .notch:
            top = sf.maxY
        case .island:
            let menuBarHeight = max(sf.maxY - screen.visibleFrame.maxY, 24)
            top = sf.maxY - max(0, (menuBarHeight - collapsed.height) / 2)
        }

        return NSRect(x: sf.midX - size.width / 2,
                      y: top - size.height,
                      width: size.width,
                      height: size.height)
    }
}
