import Foundation
import Combine

/// A single quick note saved from the notch.
struct QuickNote: Identifiable, Codable, Equatable {
    let id: UUID
    var text: String
    let createdAt: Date

    init(id: UUID = UUID(), text: String, createdAt: Date = Date()) {
        self.id = id
        self.text = text
        self.createdAt = createdAt
    }
}

/// Stores quick notes in memory and saves them to a JSON file in Application Support.
final class QuickNotesStore: ObservableObject {
    @Published private(set) var notes: [QuickNote] = []

    private let fileURL: URL

    init(fileURL: URL? = nil) {
        if let fileURL = fileURL {
            self.fileURL = fileURL
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                                in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let folder = base.appendingPathComponent("Notch", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder,
                                                     withIntermediateDirectories: true)
            self.fileURL = folder.appendingPathComponent("quick-notes.json")
        }
        load()
    }

    /// Adds a note. Empty or whitespace-only text is ignored.
    func add(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        notes.insert(QuickNote(text: trimmed), at: 0)
        save()
    }

    /// Removes a note by id.
    func delete(_ note: QuickNote) {
        notes.removeAll { $0.id == note.id }
        save()
    }

    /// Removes all notes.
    func clearAll() {
        notes.removeAll()
        save()
    }

    // MARK: - Persistence

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        notes = (try? decoder.decode([QuickNote].self, from: data)) ?? []
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        guard let data = try? encoder.encode(notes) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
