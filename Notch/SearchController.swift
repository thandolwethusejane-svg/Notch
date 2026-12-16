import AppKit
import Combine

struct SearchResult: Identifiable {
    let id: String          // full path
    let name: String
    let url: URL
    let isApp: Bool

    /// Folder it lives in, e.g. "Downloads"
    var folder: String {
        url.deletingLastPathComponent().lastPathComponent
    }
}

/// Searches apps and files using the Spotlight index.
final class SearchController: ObservableObject {
    @Published private(set) var results: [SearchResult] = []

    private let query = NSMetadataQuery()
    private var pending: DispatchWorkItem?
    private var text = ""
    private var observers: [NSObjectProtocol] = []

    init() {
        query.searchScopes = [NSMetadataQueryUserHomeScope, "/Applications", "/System/Applications"]

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .NSMetadataQueryDidFinishGathering,
                                            object: query, queue: .main) { [weak self] _ in
            self?.collect()
        })
        observers.append(center.addObserver(forName: .NSMetadataQueryDidUpdate,
                                            object: query, queue: .main) { [weak self] _ in
            self?.collect()
        })
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    // MARK: - Searching

    /// Call whenever the text changes. Waits a moment so it doesn't search on every keystroke.
    func update(_ newText: String) {
        pending?.cancel()
        query.stop()

        let trimmed = newText.trimmingCharacters(in: .whitespaces)
        text = trimmed
        guard trimmed.count >= 2 else {
            results = []
            return
        }

        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.query.predicate = NSPredicate(format: "%K CONTAINS[cd] %@",
                                               NSMetadataItemDisplayNameKey, trimmed)
            self.query.start()
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    private func collect() {
        query.disableUpdates()
        defer { query.enableUpdates() }

        let needle = text.lowercased()
        var found: [(result: SearchResult, score: Int)] = []

        for case let item as NSMetadataItem in query.results.prefix(3000) {
            guard let path = item.value(forAttribute: NSMetadataItemPathKey) as? String,
                  let name = item.value(forAttribute: NSMetadataItemDisplayNameKey) as? String
            else { continue }

            // Skip app internals, caches and hidden folders
            if path.contains("/Library/") || path.contains(".app/")
                || path.contains("/.") || path.contains("/node_modules/") { continue }

            let isApp = path.hasSuffix(".app")
            var score = name.count                       // shorter names are usually closer matches
            if isApp { score -= 100 }                    // apps first
            if name.lowercased().hasPrefix(needle) { score -= 50 }

            found.append((SearchResult(id: path, name: name, url: URL(fileURLWithPath: path), isApp: isApp),
                          score))
        }

        results = found.sorted { $0.score < $1.score }
            .prefix(20)
            .map { $0.result }
    }

    func clear() {
        pending?.cancel()
        query.stop()
        text = ""
        results = []
    }
}
