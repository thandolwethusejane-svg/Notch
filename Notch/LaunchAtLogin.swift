import Foundation

/// Starts Notch automatically when you log in, using a small LaunchAgent file.
enum LaunchAtLogin {
    private static var label: String {
        (Bundle.main.bundleIdentifier ?? "com.notch.app") + ".launchatlogin"
    }

    private static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    static func setEnabled(_ enabled: Bool) {
        if enabled {
            write()
        } else {
            try? FileManager.default.removeItem(at: plistURL)
        }
    }

    /// Keeps the saved app location correct if the app was moved.
    static func refreshIfEnabled() {
        guard isEnabled, !Bundle.main.bundlePath.contains("/DerivedData/") else { return }
        write()
    }

    private static func write() {
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": ["/usr/bin/open", "-a", Bundle.main.bundlePath],
            "RunAtLoad": true
        ]
        do {
            let folder = plistURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: plistURL, options: .atomic)
        } catch {
            print("[Notch] Could not set launch at login:", error)
        }
    }
}
