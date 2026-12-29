import Foundation

/// Una festa finita, tenuta sul dispositivo: foto approvate, dediche e classifiche.
public struct PastParty: Identifiable, Equatable, Sendable {
    public struct Shot: Equatable, Sendable {
        public let file: URL
        public let sender: String?
        public let receivedAt: Date
        public let reactions: Int
    }

    public struct Message: Codable, Equatable, Sendable {
        public let text: String
        public let name: String?

        public init(text: String, name: String?) {
            self.text = text
            self.name = name
        }
    }

    public struct Rank: Codable, Equatable, Sendable {
        public let name: String
        public let points: Int

        public init(name: String, points: Int) {
            self.name = name
            self.points = points
        }
    }

    public let id: String
    /// Nome dato alla festa nella preparazione; vuoto se non ne aveva uno.
    public let name: String
    public let startedAt: Date
    public let endedAt: Date
    public let shots: [Shot]
    public let messages: [Message]
    public let photographers: [Rank]
    public let quiz: [Rank]
    public let coins: [Rank]

    /// Foto come elementi dello slideshow, nell'ordine di arrivo.
    public var photos: [Photo] { shots.map(photo) }

    /// Copertina: la foto più amata, altrimenti la prima.
    public var cover: Photo? {
        guard let most = shots.map(\.reactions).max() else { return nil }
        return shots.first { $0.reactions == most }.map(photo)
    }

    private func photo(_ shot: Shot) -> Photo {
        Photo(id: "past:\(id):\(shot.file.lastPathComponent)", title: shot.sender ?? "", source: .local(file: shot.file),
              receivedAt: shot.receivedAt, sender: shot.sender)
    }
}

/// Storico delle feste, facoltativo e spento di base: a fine festa le foto approvate, le dediche e le
/// classifiche restano sul dispositivo, una cartella per festa, finché non le si cancella. Ha un limite
/// di feste e di spazio: per far posto alla nuova se ne va la più vecchia. Come `PartyHistory.kt`.
/// Thread-safe.
public final class PartyHistory: @unchecked Sendable {
    /// Foto della festa che finisce: `read` ne legge i byte solo quando serve.
    public struct Shot: Sendable {
        let sender: String?
        let receivedAt: Date
        let reactions: Int
        let size: Int
        let read: @Sendable () -> Data?

        public init(sender: String?, receivedAt: Date, reactions: Int, size: Int, read: @escaping @Sendable () -> Data?) {
            self.sender = sender
            self.receivedAt = receivedAt
            self.reactions = reactions
            self.size = size
            self.read = read
        }
    }

    /// La festa da conservare, già staccata dagli archivi della festa in corso.
    public struct Draft: Sendable {
        public var name = ""
        public var startedAt = Date()
        public var endedAt = Date()
        public var shots: [Shot] = []
        public var messages: [PastParty.Message] = []
        public var quiz: [PastParty.Rank] = []
        public var coins: [PastParty.Rank] = []

        public init() {}
    }

    private struct Info: Codable {
        struct Item: Codable {
            let file: String
            let sender: String?
            let at: TimeInterval
            let reactions: Int
        }

        let name: String
        let started: TimeInterval
        let ended: TimeInterval
        let photos: [Item]
        let messages: [PastParty.Message]
        let photographers: [PastParty.Rank]
        let quiz: [PastParty.Rank]
        let coins: [PastParty.Rank]
    }

    public static let maxParties = 10
    public static let maxPhotos = 300
    public static let maxMessages = 200
    public static let maxRanks = 10
    private static let partial = "tmp-"
    private static let info = "party.json"

    private let root: URL
    private let maxBytes: Int
    private let freeSpace: @Sendable () -> Int
    private let lock = NSLock()
    private var current: [PastParty] = []

    public init(directory: URL, maxBytes: Int = 1024 * 1024 * 1024, freeSpace: (@Sendable () -> Int)? = nil) {
        root = directory
        self.maxBytes = maxBytes
        self.freeSpace = freeSpace ?? { Int(clamping: GuestVideoStore.availableSpace(directory)) }
    }

    /// Feste passate, dalla più recente.
    public var parties: [PastParty] { lock.withLock { current } }

    /// All'avvio: rilegge le feste e toglie ciò che resta di un salvataggio interrotto.
    public func load() {
        lock.withLock {
            // Lo stesso vale per una festa senza un indice valido: non si vedrebbe, e le sue foto non si
            // potrebbero più cancellare.
            for item in contents() where item.lastPathComponent.hasPrefix(Self.partial) || Self.isBroken(item) {
                try? FileManager.default.removeItem(at: item)
            }
            reload()
        }
    }

    /// Cartella di passaggio per le foto della festa che finisce: `save` la svuota quando ha finito.
    public func handOverDirectory() -> URL {
        root.appendingPathComponent(Self.partial + UUID().uuidString, isDirectory: true)
    }

    /// Conserva la festa appena finita; false se non c'era niente da tenere o non c'è posto.
    @discardableResult
    public func save(_ draft: Draft, handedOver: URL? = nil) -> Bool {
        lock.withLock {
            defer { if let handedOver { try? FileManager.default.removeItem(at: handedOver) } }
            guard !draft.shots.isEmpty || !draft.messages.isEmpty else { return false }
            let id = "p\(Int(draft.endedAt.timeIntervalSince1970 * 1000))"
            let folder = root.appendingPathComponent(Self.partial + id, isDirectory: true)
            try? FileManager.default.removeItem(at: folder)
            // Mai più di un quinto dello spazio libero: il dispositivo deve continuare a funzionare.
            let budget = min(maxBytes / 2, freeSpace() / 5)
            var used = 0
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                excludeFromBackup()
                var items: [Info.Item] = []
                for index in Self.choose(draft.shots.map(\.reactions)) {
                    let shot = draft.shots[index]
                    guard used + shot.size <= budget, let data = shot.read() else { continue }
                    let file = String(format: "%04d.jpg", index + 1)
                    try data.write(to: folder.appendingPathComponent(file))
                    used += data.count
                    items.append(Info.Item(file: file, sender: shot.sender, at: shot.receivedAt.timeIntervalSince1970, reactions: shot.reactions))
                }
                guard !items.isEmpty || !draft.messages.isEmpty else { throw CocoaError(.fileWriteOutOfSpace) }
                let info = Info(
                    name: draft.name, started: draft.startedAt.timeIntervalSince1970, ended: draft.endedAt.timeIntervalSince1970,
                    photos: items, messages: Array(draft.messages.suffix(Self.maxMessages)),
                    photographers: Self.photographers(draft.shots.compactMap(\.sender)),
                    quiz: Array(draft.quiz.prefix(Self.maxRanks)), coins: Array(draft.coins.prefix(Self.maxRanks))
                )
                try JSONEncoder().encode(info).write(to: folder.appendingPathComponent(Self.info))
                try FileManager.default.moveItem(at: folder, to: root.appendingPathComponent(id, isDirectory: true))
            } catch {
                try? FileManager.default.removeItem(at: folder)
                return false
            }
            reload()
            makeRoom()
            return true
        }
    }

    public func delete(_ id: String) {
        lock.withLock {
            guard current.contains(where: { $0.id == id }) else { return }
            try? FileManager.default.removeItem(at: root.appendingPathComponent(id, isDirectory: true))
            reload()
        }
    }

    // MARK: - Interni (chiamati con il lock acquisito)

    private func contents() -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
    }

    private func reload() {
        current = contents().filter { !$0.lastPathComponent.hasPrefix(Self.partial) }.compactMap(Self.read).sorted { $0.endedAt > $1.endedAt }
    }

    /// Le feste più vecchie lasciano il posto quando sono troppe o pesano troppo.
    private func makeRoom() {
        var total = 0
        var removed = false
        for (index, party) in current.enumerated() {
            total += party.shots.reduce(0) { $0 + ((try? $1.file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
            guard index > 0, index >= Self.maxParties || total > maxBytes else { continue }
            try? FileManager.default.removeItem(at: root.appendingPathComponent(party.id, isDirectory: true))
            removed = true
        }
        if removed { reload() }
    }

    /// Le foto degli invitati restano qui: non vanno nei backup del Mac.
    private func excludeFromBackup() {
        var folder = root
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
    }

    /// Un errore di lettura non basta: si butta solo un indice che manca o che non è una festa.
    private static func isBroken(_ directory: URL) -> Bool {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue else { return false }
        let file = directory.appendingPathComponent(info)
        guard FileManager.default.fileExists(atPath: file.path) else { return true }
        guard let data = try? Data(contentsOf: file) else { return false }
        return (try? JSONDecoder().decode(Info.self, from: data)) == nil
    }

    private static func read(_ directory: URL) -> PastParty? {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(info)),
              let info = try? JSONDecoder().decode(Info.self, from: data) else { return nil }
        return PastParty(
            id: directory.lastPathComponent,
            name: info.name,
            startedAt: Date(timeIntervalSince1970: info.started),
            endedAt: Date(timeIntervalSince1970: info.ended),
            shots: info.photos.compactMap { item in
                // Solo il nome del file: niente percorsi che escono dalla cartella della festa.
                let file = directory.appendingPathComponent((item.file as NSString).lastPathComponent)
                guard FileManager.default.fileExists(atPath: file.path) else { return nil }
                return PastParty.Shot(file: file, sender: item.sender, receivedAt: Date(timeIntervalSince1970: item.at), reactions: item.reactions)
            },
            messages: info.messages, photographers: info.photographers, quiz: info.quiz, coins: info.coins
        )
    }

    /// Quali foto tenere, per posizione e in ordine: tutte se ci stanno in `limit`; altrimenti prima
    /// quelle con più reazioni (metà dei posti) e poi le altre prese a distanza regolare nella serata.
    static func choose(_ reactions: [Int], limit: Int = maxPhotos) -> [Int] {
        guard reactions.count > limit else { return Array(reactions.indices) }
        let loved = reactions.indices.filter { reactions[$0] > 0 }
            .sorted { (reactions[$0], -$0) > (reactions[$1], -$1) }.prefix(limit / 2)
        let chosen = Set(loved)
        let others = reactions.indices.filter { !chosen.contains($0) }
        let places = limit - loved.count
        return (Array(loved) + (0..<places).map { others[$0 * others.count / places] }).sorted()
    }

    /// Chi ha mandato più foto, senza badare a maiuscole e spazi; a parità, chi ha cominciato prima.
    static func photographers(_ senders: [String]) -> [PastParty.Rank] {
        var order: [String] = []
        var names: [String: (name: String, count: Int)] = [:]
        for sender in senders {
            let name = sender.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let key = name.lowercased()
            if names[key] == nil { order.append(key) }
            names[key] = (names[key]?.name ?? name, (names[key]?.count ?? 0) + 1)
        }
        return order.enumerated().compactMap { index, key in names[key].map { (index, $0) } }
            .sorted { ($0.1.count, -$0.0) > ($1.1.count, -$1.0) }
            .prefix(maxRanks)
            .map { PastParty.Rank(name: $0.1.name, points: $0.1.count) }
    }
}
