import AppKit
import ApplicationServices

/// Reads WhatsApp banners from macOS's notification UI using the Accessibility API.
/// Read-only: it never touches WhatsApp itself.
final class NotificationWatcher {
    private let onMessage: (String, String) -> Void
    private var observer: AXObserver?
    private var appElement: AXUIElement?
    private var timer: Timer?
    private var lastKey = ""
    private var lastTime = Date.distantPast
    private var lastDebug = ""

    /// Prints what it sees to the Xcode console (lines start with [Notch]).
    private let debug = true

    init(onMessage: @escaping (String, String) -> Void) {
        self.onMessage = onMessage
    }

    func start() {
        guard timer == nil else { return }

        print("[Notch] Accessibility trusted:", AXIsProcessTrusted())

        guard let app = NSRunningApplication
            .runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first else {
            print("[Notch] Notification Center process not found")
            return
        }
        let pid = app.processIdentifier
        let element = AXUIElementCreateApplication(pid)
        appElement = element

        // Fast path: get told when a banner appears
        let callback: AXObserverCallback = { _, _, _, refcon in
            guard let refcon = refcon else { return }
            let watcher = Unmanaged<NotificationWatcher>.fromOpaque(refcon).takeUnretainedValue()
            watcher.scanSoon()
        }
        var created: AXObserver?
        if AXObserverCreate(pid, callback, &created) == .success, let observer = created {
            let refcon = Unmanaged.passUnretained(self).toOpaque()
            for name in [kAXWindowCreatedNotification, kAXCreatedNotification] {
                let result = AXObserverAddNotification(observer, element, name as CFString, refcon)
                if result != .success {
                    print("[Notch] Could not listen for \(name): error \(result.rawValue)")
                }
            }
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
            self.observer = observer
        }

        // Safety net: also check every 0.4s, in case macOS doesn't send events for banners
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            self?.scan()
        }
        print("[Notch] Watching notifications")
    }

    // MARK: - Scanning

    private func scanSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.scan()
        }
    }

    private func scan() {
        guard let appElement = appElement else { return }

        var elements = value(appElement, kAXChildrenAttribute) as? [AXUIElement] ?? []
        if elements.isEmpty {
            elements = value(appElement, kAXWindowsAttribute) as? [AXUIElement] ?? []
        }

        for element in elements {
            var texts: [String] = []
            var all: [String] = []
            collect(element, depth: 0, texts: &texts, all: &all)
            guard !all.isEmpty else { continue }

            let summary = all.joined(separator: " | ")
            if debug && summary != lastDebug {
                lastDebug = summary
                print("[Notch] banner strings:", all)
            }

            guard all.contains(where: { $0.lowercased().contains("whatsapp") }) else { continue }

            let junk: Set<String> = ["whatsapp", "now", "close", "options", "reply", "show", "clear", "clear all"]
            let cleaned = texts.filter {
                let t = $0.lowercased()
                return !junk.contains(t) && !t.hasSuffix(" ago")
            }
            guard let sender = cleaned.first else { continue }
            let text = cleaned.dropFirst().joined(separator: " ")

            // Ignore repeats of the same banner
            let key = sender + "|" + text
            if key == lastKey && Date().timeIntervalSince(lastTime) < 3 { continue }
            lastKey = key
            lastTime = Date()

            onMessage(sender, text)
        }
    }

    private func collect(_ element: AXUIElement, depth: Int, texts: inout [String], all: inout [String]) {
        if depth > 10 { return }

        for attr in [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute] {
            if let s = value(element, attr) as? String, !s.isEmpty { all.append(s) }
        }
        if let role = value(element, kAXRoleAttribute) as? String, role == kAXStaticTextRole {
            if let s = value(element, kAXValueAttribute) as? String, !s.isEmpty { texts.append(s) }
        }
        if let children = value(element, kAXChildrenAttribute) as? [AXUIElement] {
            for child in children {
                collect(child, depth: depth + 1, texts: &texts, all: &all)
            }
        }
    }

    private func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var result: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(element, attribute as CFString, &result)
        return err == .success ? result : nil
    }
}
