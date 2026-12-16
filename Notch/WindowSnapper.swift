import AppKit
import ApplicationServices
import SwiftUI

/// Where a window can be snapped on the current screen.
enum SnapPosition: CaseIterable {
    case left, right, full

    var title: String {
        switch self {
        case .left: return "Left half"
        case .right: return "Right half"
        case .full: return "Full screen"
        }
    }

    var symbol: String {
        switch self {
        case .left: return "rectangle.lefthalf.filled"
        case .right: return "rectangle.righthalf.filled"
        case .full: return "rectangle.fill"
        }
    }
}

/// Moves and resizes the focused window of the frontmost app.
/// Requires Accessibility permission (System Settings > Privacy & Security > Accessibility).
enum WindowSnapper {

    /// True if the app has Accessibility permission.
    static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Shows the system prompt asking the user to grant Accessibility access.
    @discardableResult
    static func requestTrust() -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// Snaps the focused window of the frontmost app. Returns false if it couldn't.
    @discardableResult
    static func snap(_ position: SnapPosition) -> Bool {
        guard isTrusted,
              let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier != Bundle.main.bundleIdentifier else {
            return false
        }

        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString,
                                            &focusedRef) == .success,
              let window = focusedRef else {
            return false
        }
        let axWindow = window as! AXUIElement

        // Use the screen the mouse is on, or the main screen as a fallback.
        guard let screen = NSScreen.screens.first(where: {
            NSMouseInRect(NSEvent.mouseLocation, $0.frame, false)
        }) ?? NSScreen.main else {
            return false
        }

        let visible = screen.visibleFrame
        let halfWidth = visible.width / 2

        let target: CGRect
        switch position {
        case .left:
            target = CGRect(x: visible.minX, y: visible.minY, width: halfWidth, height: visible.height)
        case .right:
            target = CGRect(x: visible.minX + halfWidth, y: visible.minY, width: halfWidth, height: visible.height)
        case .full:
            target = visible
        }

        // Accessibility uses a top-left origin on the main screen, while AppKit uses bottom-left.
        // Convert the target rect to Accessibility coordinates.
        let mainHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        let axOrigin = CGPoint(x: target.minX, y: mainHeight - target.maxY)
        let axSize = CGSize(width: target.width, height: target.height)

        return setPosition(axOrigin, on: axWindow) && setSize(axSize, on: axWindow)
    }

    private static func setPosition(_ point: CGPoint, on window: AXUIElement) -> Bool {
        var p = point
        guard let value = AXValueCreate(.cgPoint, &p) else { return false }
        return AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value) == .success
    }

    private static func setSize(_ size: CGSize, on window: AXUIElement) -> Bool {
        var s = size
        guard let value = AXValueCreate(.cgSize, &s) else { return false }
        return AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value) == .success
    }
}

/// Three buttons for the notch's window snapping section.
struct WindowSnapView: View {
    @State private var needsPermission = !WindowSnapper.isTrusted

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Snap window")
                .font(.caption)
                .foregroundColor(.secondary)

            HStack(spacing: 8) {
                ForEach(SnapPosition.allCases, id: \.self) { position in
                    Button(action: { WindowSnapper.snap(position) }) {
                        VStack(spacing: 4) {
                            Image(systemName: position.symbol)
                                .font(.system(size: 16))
                            Text(position.title)
                                .font(.system(size: 9))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.08))
                        .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                }
            }

            if needsPermission {
                Button("Grant Accessibility access") {
                    WindowSnapper.requestTrust()
                    needsPermission = !WindowSnapper.isTrusted
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundColor(.orange)
            }
        }
        .padding(10)
    }
}
