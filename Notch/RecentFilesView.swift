import SwiftUI
import AppKit

/// Loads recently opened documents from macOS and lets the user reopen them from the notch.
final class RecentFilesStore: ObservableObject {
    @Published private(set) var files: [URL] = []

    /// How many recent items to show in the notch.
    var limit: Int = 8

    init() {
        refresh()
    }

    /// Re-reads the system's recent documents list.
    func refresh() {
        let urls = NSDocumentController.shared.recentDocumentURLs
        // Keep only files that still exist, so the list never shows dead links.
        let existing = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        files = Array(existing.prefix(limit))
    }

    /// Opens a file in its default app.
    func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    /// Reveals a file in Finder.
    func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}

/// Recent files panel shown as one of the notch's scrollable sections.
struct RecentFilesView: View {
    @ObservedObject var store: RecentFilesStore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Recent")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Button(action: store.refresh) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10))
                }
                .buttonStyle(.plain)
                .help("Refresh")
            }

            if store.files.isEmpty {
                Text("No recent files")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 8)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(store.files, id: \.self) { url in
                            fileRow(url)
                        }
                    }
                }
            }
        }
        .padding(10)
        .onAppear { store.refresh() }
    }

    private func fileRow(_ url: URL) -> some View {
        Button(action: { store.open(url) }) {
            HStack(spacing: 8) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .frame(width: 18, height: 18)

                VStack(alignment: .leading, spacing: 1) {
                    Text(url.lastPathComponent)
                        .font(.system(size: 12))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(url.deletingLastPathComponent().lastPathComponent)
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.06))
            .cornerRadius(6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Open") { store.open(url) }
            Button("Show in Finder") { store.reveal(url) }
        }
    }
}
