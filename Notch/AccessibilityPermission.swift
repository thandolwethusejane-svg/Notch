import ApplicationServices

enum AccessibilityPermission {
    /// Returns true if Notch is allowed to use the Accessibility API.
    /// If not, macOS shows its prompt and adds Notch to the Accessibility list.
    @discardableResult
    static func requestIfNeeded() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }
}
