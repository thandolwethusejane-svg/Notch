import SwiftUI

struct NotchView: View {
    @ObservedObject var state: NotchState

    var body: some View {
        let style = state.style
        let size = state.isExpanded ? style.expandedSize : style.collapsedSize
        let radii = state.isExpanded ? style.expandedRadii : style.collapsedRadii

        ZStack {
            NotchShape(topRadius: radii.0, bottomRadius: radii.1)
                .fill(Color.black)

            if state.isExpanded {
                Group {
                    if let message = state.incomingMessage {
                        // A message takes over the notch for a few seconds
                        MessageBanner(message: message)
                    } else if state.showMusic {
                        MusicPanel(state: state, music: state.music)
                    } else {
                        AppsRow(state: state)
                    }
                }
                .padding(.top, style == .notch ? 34 : 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .animation(.easeInOut(duration: 0.2), value: state.incomingMessage)
                .animation(.easeInOut(duration: 0.2), value: state.showMusic)
                .transition(.opacity)
            }
        }
        .clipShape(NotchShape(topRadius: radii.0, bottomRadius: radii.1))
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .onHover { state.isHovering = $0 }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

// MARK: - Apps

struct AppsRow: View {
    @ObservedObject var state: NotchState

    var body: some View {
        ZStack(alignment: .topTrailing) {
            HStack(spacing: 26) {
                ForEach(0..<3, id: \.self) { slot in
                    ShortcutSlot(state: state, slot: slot)
                }
            }
            .frame(maxWidth: .infinity)

            // Way back to the music panel (only when we switched away from it)
            if state.showAppsInstead && state.music.hasTrack && state.music.isPlaying {
                Button(action: { state.showAppsInstead = false }) {
                    Image(systemName: "music.note")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.8))
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.white.opacity(0.12)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, 14)
            }
        }
    }
}

// MARK: - Music

struct MusicPanel: View {
    @ObservedObject var state: NotchState
    @ObservedObject var music: MusicController

    var body: some View {
        HStack(spacing: 14) {
            artwork

            VStack(alignment: .leading, spacing: 4) {
                Text(music.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(music.artist)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.6))
                    .lineLimit(1)

                HStack(spacing: 20) {
                    control("backward.fill", size: 14) { music.previous() }
                    control(music.isPlaying ? "pause.fill" : "play.fill", size: 18) { state.togglePlayPause() }
                    control("forward.fill", size: 14) { music.next() }
                }
            }

            Spacer(minLength: 0)

            // Tap to switch to the shortcut apps
            Button(action: { state.showAppsInstead = true }) {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.8))
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.white.opacity(0.12)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .alignmentGuide(.top) { $0[.top] }
        }
        .padding(.horizontal, 24)
    }

    private var artwork: some View {
        Group {
            if let art = music.artwork {
                Image(nsImage: art)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Color.white.opacity(0.12)
                    Image(systemName: "music.note")
                        .font(.system(size: 20))
                        .foregroundColor(.white.opacity(0.7))
                }
            }
        }
        .frame(width: 60, height: 60)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func control(_ symbol: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size))
                .foregroundColor(.white)
                .frame(width: 28, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Messages

struct MessageBanner: View {
    let message: IncomingMessage

    var body: some View {
        Button(action: openWhatsApp) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(Color.green)
                    Image(systemName: "message.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.white)
                }
                .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 3) {
                    Text(message.sender)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(message.text)
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.7))
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func openWhatsApp() {
        if let url = URL(string: "whatsapp://") {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - Shortcuts

struct ShortcutSlot: View {
    @ObservedObject var state: NotchState
    let slot: Int

    private var path: String { state.shortcutPaths[slot] }

    private var appName: String {
        let name = FileManager.default.displayName(atPath: path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    var body: some View {
        Button(action: tap) {
            VStack(spacing: 5) {
                if path.isEmpty {
                    ZStack {
                        Circle().fill(Color.white.opacity(0.12))
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white.opacity(0.7))
                    }
                    .frame(width: 44, height: 44)
                    label("Add")
                } else {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                        .resizable()
                        .frame(width: 44, height: 44)
                    label(appName)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Change…") { state.chooseShortcut(slot) }
            if !path.isEmpty {
                Button("Remove") { state.clearShortcut(slot) }
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10))
            .foregroundColor(.white.opacity(0.6))
            .lineLimit(1)
            .frame(width: 64)
    }

    private func tap() {
        if path.isEmpty {
            state.chooseShortcut(slot)
        } else {
            state.launchShortcut(slot)
        }
    }
}
