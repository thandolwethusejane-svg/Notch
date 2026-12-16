import AppKit
import Combine
import UniformTypeIdentifiers

struct ShelfItem: Identifiable {
    let id = UUID()
    let url: URL
    let thumbnail: NSImage
    var name: String { url.lastPathComponent }
}

/// Holds files you drop on the notch until you drag them out (or remove them).
/// Dropped files are copied into the app's own folder, so they stay even if the original goes away.
final class ShelfController: ObservableObject {
    @Published private(set) var items: [ShelfItem] = []   // newest first

    private let folder: URL
    private let defaultsKey = "shelfFiles"

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = base.appendingPathComponent("Notch/Shelf", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let names = UserDefaults.standard.stringArray(forKey: defaultsKey) ?? []
        items = names.compactMap { name in
            let url = folder.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            return ShelfItem(url: url, thumbnail: Self.thumbnail(for: url))
        }
    }

    // MARK: - Adding

    func add(_ urls: [URL]) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let copies = urls.compactMap { self.copyIn($0) }
            DispatchQueue.main.async { self.insert(copies) }
        }
    }

    /// For drops that are an image rather than a file (e.g. dragged from a web page).
    func addImage(_ image: NSImage) {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let url = uniqueURL(for: "Image \(formatter.string(from: Date())).png")
        do {
            try png.write(to: url)
            insert([url])
        } catch {
            return
        }
    }

    private func copyIn(_ source: URL) -> URL? {
        let target = uniqueURL(for: source.lastPathComponent)
        do {
            try FileManager.default.copyItem(at: source, to: target)
            return target
        } catch {
            return nil
        }
    }

    private func uniqueURL(for fileName: String) -> URL {
        let fm = FileManager.default
        var target = folder.appendingPathComponent(fileName)
        let base = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension
        var n = 2
        while fm.fileExists(atPath: target.path) {
            let name = ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"
            target = folder.appendingPathComponent(name)
            n += 1
        }
        return target
    }

    private func insert(_ urls: [URL]) {
        let new = urls.map { ShelfItem(url: $0, thumbnail: Self.thumbnail(for: $0)) }
        items.insert(contentsOf: new.reversed(), at: 0)
        save()
    }

    // MARK: - Removing

    func remove(_ item: ShelfItem) {
        try? FileManager.default.removeItem(at: item.url)
        items.removeAll { $0.id == item.id }
        save()
    }

    func clear() {
        for item in items { try? FileManager.default.removeItem(at: item.url) }
        items = []
        save()
    }

    private func save() {
        UserDefaults.standard.set(items.map { $0.name }, forKey: defaultsKey)
    }

    // MARK: - Thumbnails

    private static func thumbnail(for url: URL) -> NSImage {
        if let type = UTType(filenameExtension: url.pathExtension),
           type.conforms(to: .image),
           let image = NSImage(contentsOf: url) {
            return downscaled(image, to: 96)
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    private static func downscaled(_ image: NSImage, to side: CGFloat) -> NSImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }
        let scale = min(side / size.width, side / size.height, 1)
        let newSize = NSSize(width: size.width * scale, height: size.height * scale)
        let result = NSImage(size: newSize)
        result.lockFocus()
        image.draw(in: NSRect(origin: .zero, size: newSize),
                   from: .zero, operation: .copy, fraction: 1)
        result.unlockFocus()
        return result
    }
}
