import SwiftUI
import AppKit

/// Quick notes panel shown inside the expanded notch.
struct QuickNotesView: View {
    @ObservedObject var store: QuickNotesStore
    @State private var draft: String = ""
    @FocusState private var inputFocused: Bool

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .none
        f.timeStyle = .short
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                TextField("Jot a note…", text: $draft, onCommit: submit)
                    .textFieldStyle(.plain)
                    .focused($inputFocused)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(6)

                Button(action: submit) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 16))
                }
                .buttonStyle(.plain)
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if store.notes.isEmpty {
                Text("No notes yet")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 8)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 6) {
                        ForEach(store.notes) { note in
                            noteRow(note)
                        }
                    }
                }

                HStack {
                    Spacer()
                    Button("Clear all") { store.clearAll() }
                        .buttonStyle(.plain)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(10)
        .onAppear { inputFocused = true }
    }

    private func noteRow(_ note: QuickNote) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(note.text)
                    .font(.system(size: 12))
                    .foregroundColor(.white)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(Self.timeFormatter.string(from: note.createdAt))
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }

            Button(action: { copy(note) }) {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)
            .help("Copy note")

            Button(action: { store.delete(note) }) {
                Image(systemName: "trash")
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)
            .help("Delete note")
        }
        .padding(8)
        .background(Color.white.opacity(0.06))
        .cornerRadius(8)
    }

    private func submit() {
        store.add(draft)
        draft = ""
        inputFocused = true
    }

    private func copy(_ note: QuickNote) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(note.text, forType: .string)
    }
}
