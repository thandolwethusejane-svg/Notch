import AppKit
import Combine

struct ClipboardItem: Identifiable {
    let id = UUID()
    let text: String
}

/// Keeps a short history of text you copy. Kept in memory only, so it clears when the app quits.
final class ClipboardController: ObservableObject {
    @Published private(set) var items: [ClipboardItem] = []   // newest first

    private let pasteboard = NSPasteboard.general
    private var lastChangeCount: Int
    private var timer: Timer?
    private let maxItems = 10

    init() {
        lastChangeCount = pasteboard.changeCount
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.check()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    deinit {
        timer?.invalidate()
    }

    private func check() {
        guard pasteboard.changeCount != lastChangeCount else { return }
        lastChangeCount = pasteboard.changeCount

        // Skip anything a password manager marks as secret
        let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
        if pasteboard.types?.contains(concealed) == true { return }

        guard let text = pasteboard.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        items.removeAll { $0.text == text }
        items.insert(ClipboardItem(text: text), at: 0)
        if items.count > maxItems { items.removeLast(items.count - maxItems) }
    }

    /// Puts an item back on the clipboard (without reordering the list).
    func copy(_ item: ClipboardItem) {
        pasteboard.clearContents()
        pasteboard.setString(item.text, forType: .string)
        lastChangeCount = pasteboard.changeCount
    }

    func clear() {
        items = []
    }
}
