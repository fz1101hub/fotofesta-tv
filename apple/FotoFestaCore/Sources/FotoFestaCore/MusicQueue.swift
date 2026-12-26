import Foundation

/// Musica di sottofondo scelta sul Mac: i brani di una cartella (o scelti a mano), in ordine o mescolati,
/// senza fermarsi su quelli che non si possono suonare.
public final class MusicQueue {
    public static let maxTracks = 2_000
    /// Formati che il lettore del Mac sa aprire. I brani comprati con protezione (m4p) restano fuori.
    static let extensions: Set<String> = ["mp3", "m4a", "aac", "wav", "aif", "aiff", "flac", "caf", "alac"]

    public private(set) var tracks: [URL]
    private var current = 0
    private var started = false
    private var broken: Set<Int> = []
    private let order: PlaybackOrder

    public init(_ tracks: [URL], shuffle: Bool, order: PlaybackOrder = PlaybackOrder()) {
        self.tracks = tracks
        self.order = order
        order.skip = { [weak self] in self?.broken.contains($0) ?? false }
        reset(shuffle: shuffle)
    }

    private func reset(shuffle: Bool) {
        if !started, shuffle, !tracks.isEmpty { current = Int.random(in: tracks.indices) }
        order.reset(count: tracks.count, shuffle: shuffle, current: current)
    }

    /// Il brano in corso continua: cambia solo quello che viene dopo.
    public func setShuffle(_ shuffle: Bool) { reset(shuffle: shuffle) }

    /// Il prossimo brano da suonare; nil se non ce n'è nessuno che si possa suonare.
    public func next() -> URL? {
        guard broken.count < tracks.count else { return nil }
        if started || broken.contains(current) { current = order.next(after: current) }
        started = true
        return tracks[current]
    }

    /// Il brano appena dato da `next` non si apre: non si riprova.
    public func markBroken() { broken.insert(current) }

    /// Brani scelti: i file così come sono, le cartelle con tutto quello che contengono, in ordine di nome.
    public static func tracks(in chosen: [URL], fileManager: FileManager = .default) -> [URL] {
        var found: [URL] = []
        for url in chosen {
            var isFolder: ObjCBool = false
            guard fileManager.fileExists(atPath: url.path, isDirectory: &isFolder) else { continue }
            guard isFolder.boolValue else {
                if isAudio(url) { found.append(url) }
                continue
            }
            var inside: [URL] = []
            let files = fileManager.enumerator(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles, .skipsPackageDescendants])
            while let file = files?.nextObject() as? URL, inside.count < maxTracks {
                if isAudio(file) { inside.append(file) }
            }
            found += inside.sorted { $0.path.compare($1.path, options: [.caseInsensitive, .numeric]) == .orderedAscending }
        }
        return Array(found.prefix(maxTracks))
    }

    static func isAudio(_ url: URL) -> Bool { extensions.contains(url.pathExtension.lowercased()) }
}
