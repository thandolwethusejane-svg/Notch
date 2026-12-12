import AppKit
import SwiftUI
import Combine

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Plain container that owns the tracking area (NSHostingView manages its own,
/// so we must not add one to it) and reports hover even when the app isn't active.
final class HoverContainerView: NSView {
    var onHoverChange: ((Bool) -> Void)?
    private var hoverArea: NSTrackingArea?

    init(content: NSView) {
        super.init(frame: .zero)
        content.frame = bounds
        content.autoresizingMask = [.width, .height]
        addSubview(content)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea = hoverArea {
            removeTrackingArea(hoverArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        onHoverChange?(true)
    }

    override func mouseExited(with event: NSEvent) {
        onHoverChange?(false)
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
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

        let container = HoverContainerView(content: NSHostingView(rootView: NotchView(state: state)))
        container.onHoverChange = { [weak state] hovering in
            DispatchQueue.main.async { state?.isHovering = hovering }
        }
        panel.contentView = container

        // Expand when hovering OR when a message is taking over the notch
        Publishers.CombineLatest(state.$isHovering, state.$incomingMessage.map { $0 != nil })
            .map { $0 || $1 }
            .removeDuplicates()
            .sink { [weak self] in self?.hoverChanged($0) }
            .store(in: &cancellables)

        state.$style
            .dropFirst()
            .sink { [weak self] _ in self?.styleChanged() }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.reposition() }
            .store(in: &cancellables)
    }

    func show() {
        panel.orderFrontRegardless()
    }

    // MARK: - Hover

    private func hoverChanged(_ hovering: Bool) {
        collapseWork?.cancel()
        if hovering {
            panel.setFrame(Self.frame(for: state.style, expanded: true), display: true)
            withAnimation(spring) { state.isExpanded = true }
        } else {
            let work = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                withAnimation(self.spring) { self.state.isExpanded = false }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    if !self.state.isHovering && self.state.incomingMessage == nil {
                        self.panel.setFrame(Self.frame(for: self.state.style, expanded: false), display: true)
                    }
                }
            }
            collapseWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
        }
    }

    private func styleChanged() {
        collapseWork?.cancel()
        state.isExpanded = false
        reposition()
    }

    private func reposition() {
        panel.setFrame(Self.frame(for: state.style, expanded: state.isExpanded), display: true)
    }

    // MARK: - Geometry

    static func frame(for style: NotchStyle, expanded: Bool) -> NSRect {
        guard let screen = NSScreen.screens.first else { return .zero }
        let sf = screen.frame
        let collapsed = style.collapsedSize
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
