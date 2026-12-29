#if os(macOS)
import AppKit
import AVFoundation
import FotoFestaCore
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// Musica di sottofondo dello slideshow, solo sul Mac: una cartella o dei brani scelti dall'utente, che
/// restano dove sono (su tvOS le app non possono aprire i file dell'utente).
@MainActor
@Observable
final class MacMusic: NSObject {
    /// Nome della cartella o del primo brano scelto; nil senza musica.
    private(set) var name: String?
    private(set) var count = 0
    private(set) var nowPlaying: String?
    private(set) var volume: Double
    private(set) var shuffle: Bool
    /// Nessuno dei brani scelti si può suonare.
    @ObservationIgnored var onFailure: (() -> Void)?

    /// Cartelle e brani con il permesso di lettura aperto, da chiudere quando la musica cambia.
    @ObservationIgnored private var opened: [URL] = []
    @ObservationIgnored private var queue: MusicQueue?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var wanted = false
    @ObservationIgnored private var speaking = false
    @ObservationIgnored private var pausing: Task<Void, Never>?
    @ObservationIgnored private var loading: Task<Void, Never>?

    private static let bookmarksKey = "music.bookmarks"
    private static let volumeKey = "music.volume"
    private static let shuffleKey = "music.shuffle"
    private static let fade: TimeInterval = 0.8

    override init() {
        let defaults = UserDefaults.standard
        volume = defaults.object(forKey: Self.volumeKey) as? Double ?? 0.5
        shuffle = defaults.object(forKey: Self.shuffleKey) as? Bool ?? true
        super.init()
        use(Self.resolve(defaults.array(forKey: Self.bookmarksKey) as? [Data] ?? []))
    }

    private static func resolve(_ bookmarks: [Data]) -> [URL] {
        bookmarks.compactMap { data -> URL? in
            var stale = false
            return try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale)
        }
    }

    /// Finestra di scelta: una cartella oppure uno o più brani.
    func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.audio]
        panel.prompt = L("settings.music_use")
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        let bookmarks = panel.urls.prefix(MusicQueue.maxTracks).compactMap { url -> Data? in
            try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess], includingResourceValuesForKeys: nil, relativeTo: nil)
        }
        UserDefaults.standard.set(bookmarks, forKey: Self.bookmarksKey)
        use(Self.resolve(bookmarks))
    }

    func forget() {
        UserDefaults.standard.removeObject(forKey: Self.bookmarksKey)
        use([])
    }

    func setVolume(_ value: Double) {
        volume = value
        UserDefaults.standard.set(value, forKey: Self.volumeKey)
        if player?.isPlaying == true, pausing == nil { player?.setVolume(level, fadeDuration: 0.1) }
    }

    func setShuffle(_ value: Bool) {
        shuffle = value
        UserDefaults.standard.set(value, forKey: Self.shuffleKey)
        queue?.setShuffle(value)
    }

    /// La musica suona mentre lo slideshow va avanti; si ferma in pausa e durante i video con l'audio.
    func setPlaying(_ playing: Bool) {
        guard wanted != playing else { return }
        wanted = playing
        playing ? resume() : fadeOut()
    }

    /// Mentre la voce legge un annuncio la musica si abbassa.
    func setSpeaking(_ value: Bool) {
        guard speaking != value else { return }
        speaking = value
        if pausing == nil { player?.setVolume(level, fadeDuration: 0.4) }
    }

    private var level: Float { Float(volume) * (speaking ? 0.25 : 1) }

    private func use(_ urls: [URL]) {
        loading?.cancel()
        pausing?.cancel()
        pausing = nil
        player?.stop()
        player = nil
        queue = nil
        nowPlaying = nil
        count = 0
        opened.forEach { $0.stopAccessingSecurityScopedResource() }
        // Il permesso resta aperto finché questa musica è scelta: i brani si leggono uno alla volta.
        opened = urls.filter { $0.startAccessingSecurityScopedResource() }
        name = urls.first?.lastPathComponent
        guard !urls.isEmpty else { return }
        // Una raccolta grande su un disco di rete si legge in qualche secondo.
        loading = Task { [weak self] in
            let tracks = await Task.detached(priority: .userInitiated) { MusicQueue.tracks(in: urls) }.value
            guard let self, !Task.isCancelled else { return }
            self.count = tracks.count
            self.queue = MusicQueue(tracks, shuffle: self.shuffle)
            if self.wanted { self.resume() }
        }
    }

    private func resume() {
        pausing?.cancel()
        pausing = nil
        guard queue != nil else { return }
        guard let player else { return playNext() }
        player.play()
        player.setVolume(level, fadeDuration: Self.fade)
    }

    private func fadeOut() {
        guard let player, player.isPlaying else { return }
        player.setVolume(0, fadeDuration: Self.fade)
        pausing = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.fade))
            guard !Task.isCancelled else { return }
            player.pause()
            self?.pausing = nil
        }
    }

    private func playNext() {
        player = nil
        nowPlaying = nil
        guard let queue else { return }
        while let track = queue.next() {
            guard let next = try? AVAudioPlayer(contentsOf: track) else {
                queue.markBroken()
                continue
            }
            next.delegate = self
            next.volume = 0
            guard next.play() else {
                queue.markBroken()
                continue
            }
            next.setVolume(level, fadeDuration: Self.fade)
            player = next
            nowPlaying = PartyGames.songTitle(track.lastPathComponent)
            return
        }
        onFailure?()
    }

    /// Fine del brano, o un errore a metà: si passa al prossimo.
    private func ended(_ finished: ObjectIdentifier, broken: Bool) {
        guard let player, ObjectIdentifier(player) == finished else { return }
        if broken { queue?.markBroken() }
        self.player = nil
        if wanted { playNext() }
    }
}

extension MacMusic: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let finished = ObjectIdentifier(player)
        Task { @MainActor [weak self] in self?.ended(finished, broken: !flag) }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?) {
        let finished = ObjectIdentifier(player)
        Task { @MainActor [weak self] in self?.ended(finished, broken: true) }
    }
}

/// Musica di sottofondo nelle impostazioni del Mac.
struct MusicSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let music = model.music
        Section(L("settings.music")) {
            VStack(alignment: .leading, spacing: 8) {
                Text(L("settings.music_body")).font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button(music.name ?? L("settings.music_choose")) { music.choose() }
                    if music.name != nil {
                        Button(L("settings.music_remove"), role: .destructive) { music.forget() }
                    }
                }
                if music.count > 0 {
                    Text(LP("settings.music_tracks", music.count)).font(.caption).foregroundStyle(.secondary)
                }
                if let playing = music.nowPlaying {
                    Text(L("settings.music_now", playing)).font(.caption).foregroundStyle(.secondary)
                }
            }
            if music.name != nil {
                Toggle(L("settings.music_shuffle"), isOn: Binding(get: { music.shuffle }, set: { music.setShuffle($0) }))
                Slider(value: Binding(get: { music.volume }, set: { music.setVolume($0) }), in: 0...1) {
                    Text(L("settings.music_volume"))
                }
            }
        }
    }
}
#endif
