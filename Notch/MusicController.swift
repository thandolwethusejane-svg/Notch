import AppKit
import Combine

/// Reads "now playing" info and sends play/pause/next/previous to whatever app is playing
/// (Spotify, Apple Music, browsers...). Uses Apple's private MediaRemote framework,
/// which is fine for an app distributed outside the App Store.
final class MusicController: ObservableObject {
    @Published var title = ""
    @Published var artist = ""
    @Published var artwork: NSImage?
    @Published var isPlaying = false

    var hasTrack: Bool { !title.isEmpty }

    private typealias GetInfoFn = @convention(c) (DispatchQueue, @escaping (CFDictionary?) -> Void) -> Void
    private typealias GetPlayingFn = @convention(c) (DispatchQueue, @escaping (Bool) -> Void) -> Void
    private typealias SendCommandFn = @convention(c) (UInt32, CFDictionary?) -> Bool
    private typealias RegisterFn = @convention(c) (DispatchQueue) -> Void

    private var getInfo: GetInfoFn?
    private var getPlaying: GetPlayingFn?
    private var sendCommand: SendCommandFn?

    private var lastArtworkData: Data?
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()

    init() {
        let path = "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote"
        guard let handle = dlopen(path, RTLD_NOW) else {
            print("[Notch] Could not load MediaRemote")
            return
        }
        getInfo = load(handle, "MRMediaRemoteGetNowPlayingInfo")
        getPlaying = load(handle, "MRMediaRemoteGetNowPlayingApplicationIsPlaying")
        sendCommand = load(handle, "MRMediaRemoteSendCommand")
        let register: RegisterFn? = load(handle, "MRMediaRemoteRegisterForNowPlayingNotifications")
        register?(DispatchQueue.main)

        let names = [
            "kMRMediaRemoteNowPlayingInfoDidChangeNotification",
            "kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
            "kMRMediaRemoteNowPlayingApplicationDidChangeNotification"
        ]
        for name in names {
            NotificationCenter.default.publisher(for: Notification.Name(name))
                .sink { [weak self] _ in self?.refresh() }
                .store(in: &cancellables)
        }

        // Safety net in case a notification is missed
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        refresh()
    }

    private func load<T>(_ handle: UnsafeMutableRawPointer, _ name: String) -> T? {
        guard let symbol = dlsym(handle, name) else { return nil }
        return unsafeBitCast(symbol, to: T.self)
    }

    // MARK: - Reading

    func refresh() {
        getInfo?(DispatchQueue.main) { [weak self] cfInfo in
            guard let self = self else { return }
            let info = (cfInfo as NSDictionary?) as? [String: Any] ?? [:]

            self.title = info["kMRMediaRemoteNowPlayingInfoTitle"] as? String ?? ""
            self.artist = info["kMRMediaRemoteNowPlayingInfoArtist"] as? String ?? ""

            let data = info["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data
            if data != self.lastArtworkData {
                self.lastArtworkData = data
                self.artwork = data.flatMap { NSImage(data: $0) }
            }
        }
        getPlaying?(DispatchQueue.main) { [weak self] playing in
            self?.isPlaying = playing
        }
    }

    // MARK: - Controls

    func togglePlayPause() {
        _ = sendCommand?(2, nil)
        isPlaying.toggle()
        refreshSoon()
    }

    func next() {
        _ = sendCommand?(4, nil)
        refreshSoon()
    }

    func previous() {
        _ = sendCommand?(5, nil)
        refreshSoon()
    }

    private func refreshSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.refresh()
        }
    }
}
