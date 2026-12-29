import Foundation

/// Sfida a squadre: chi organizza sceglie da due a quattro squadre (sposo e sposa, i tavoli), ogni
/// invitato entra nella sua dal telefono e da lì in poi le monete e i punti che vince in qualunque gioco
/// valgono anche per la squadra. Chi conduce può aggiungerne a mano ("il tavolo che urla di più").
///
/// È la stessa logica dell'app Android (`PartyTeams.kt`). Thread-safe.
public final class PartyTeams: @unchecked Sendable {
    public struct Team: Equatable, Sendable {
        public let name: String
        public let points: Int
        public let members: Int
    }

    /// Sfida come la vede la TV; `finished` quando chi conduce l'ha chiusa.
    public struct State: Equatable, Sendable {
        public let teams: [Team]
        public let finished: Bool

        /// Squadre in testa: più di una se sono pari, nessuna se nessuno ha ancora punti.
        public var leaders: [Team] {
            let best = teams.map(\.points).max() ?? 0
            return best > 0 ? teams.filter { $0.points == best } : []
        }
    }

    public static let maxTeams = 4
    public static let maxNameLength = 24
    public static let maxPoints = 99_999

    private let lock = NSLock()
    private var names: [String] = []
    private var points: [Int] = []
    private var members: [String: Int] = [:]
    private var finished = false

    public init() {}

    /// Nomi di squadra puliti: senza righe vuote, senza ripetizioni, al massimo `maxTeams`.
    public static func clean(_ names: [String]) -> [String] {
        var seen: Set<String> = []
        let clean = names.compactMap { GuestSender.clean($0, maxLength: maxNameLength) }.filter { seen.insert($0.lowercased()).inserted }
        return Array(clean.prefix(maxTeams))
    }

    /// Nuova sfida tra le squadre `names` (da 2 a `maxTeams`, senza ripetizioni); false se non bastano.
    @discardableResult
    public func start(_ names: [String]) -> Bool {
        let clean = Self.clean(names)
        guard clean.count >= 2 else { return false }
        lock.withLock {
            // Stesse squadre di prima: chi c'era resta al suo posto e si riparte solo dai punti.
            if clean != self.names { members = [:] }
            self.names = clean
            points = Array(repeating: 0, count: clean.count)
            finished = false
        }
        return true
    }

    /// Fine della sfida: i punti non cambiano più e i telefoni vedono chi ha vinto.
    public func finish() {
        lock.withLock { if !names.isEmpty { finished = true } }
    }

    public func stop() {
        lock.withLock {
            names = []
            points = []
            members = [:]
            finished = false
        }
    }

    public func state() -> State? {
        lock.withLock {
            guard !names.isEmpty else { return nil }
            var sizes = Array(repeating: 0, count: names.count)
            for team in members.values where sizes.indices.contains(team) { sizes[team] += 1 }
            return State(teams: names.indices.map { Team(name: names[$0], points: points[$0], members: sizes[$0]) }, finished: finished)
        }
    }

    /// Il telefono `player` entra nella squadra `index`; può cambiare idea, i punti già dati restano dove sono.
    public func join(_ player: String, _ index: Int) -> Bool {
        lock.withLock {
            guard !finished, names.indices.contains(index), members[player] != nil || members.count < PartyPlay.maxPlayers else { return false }
            members[player] = index
            return true
        }
    }

    /// La squadra di `player`; nil se non ne ha scelta una.
    public func side(of player: String) -> Int? { lock.withLock { members[player] } }

    /// Punti vinti da `player` in un gioco: valgono per la sua squadra.
    public func add(_ player: String, _ amount: Int) {
        lock.withLock {
            guard !finished, amount > 0, let team = members[player], points.indices.contains(team) else { return }
            points[team] += amount
        }
    }

    /// Punti dati a mano dalla TV; mai sotto lo zero.
    public func addToTeam(_ index: Int, _ amount: Int) {
        lock.withLock {
            guard !finished, points.indices.contains(index) else { return }
            points[index] = min(max(points[index] + amount, 0), Self.maxPoints)
        }
    }

    /// Cosa vede il telefono `player`; nil se non c'è una sfida.
    func phoneJSON(_ player: String) -> [String: Any]? {
        lock.withLock {
            guard !names.isEmpty else { return nil }
            return ["names": names, "points": points, "mine": members[player] ?? -1, "finished": finished]
        }
    }
}
