import Foundation

/// "Parole vietate": il turno di una squadra, i punti di tutte e, a fine turno, le parole prese e quelle bruciate.
public struct TabooState: Equatable, Sendable {
    /// Squadra che gioca, e i punti di ognuna: con la sfida a squadre `names` sono i suoi nomi, altrimenti è vuota (A e B).
    public let side: Int
    public let names: [String]
    public let scores: [Int]
    public let deadline: Date
    public let guessed: [String]
    public let burned: [String]
    /// Parola che stava spiegando quando è finito il tempo.
    public let last: String?
}

/// Squadre e punti di "Parole vietate": restano da un turno all'altro.
final class TabooMemory {
    var sides: [String: Int] = [:]
    var names: [String] = []
    var scores = [0, 0]
    var side = -1
    var described: [Int: String] = [:]

    func reset() {
        sides = [:]
        names = []
        scores = [0, 0]
        side = -1
        described = [:]
    }
}

/// "Parole vietate": chi è di turno fa indovinare più parole che può alla sua squadra senza dire le cinque
/// proibite. Gli avversari le leggono sul telefono e segnalano il fallo: la parola brucia e il punto è loro.
/// Ogni carta di `pool` è "parola=vietata,vietata,…".
final class TabooGame: TableGame {
    static let turn: TimeInterval = 60
    static let needed = 4

    private let memory: TabooMemory
    private let teams: PartyTeams
    private let pool: [String]
    private let describer: PartyHub.Participant
    private let deadline: Date
    private var card: String?
    private var changedAt: Date
    private var skips = PartyPlay.mimeSkips
    private var guessed: [String] = []
    private var burned: [String] = []

    private init(table: GameTable, memory: TabooMemory, teams: PartyTeams, pool: [String], describer: PartyHub.Participant, now: Date) {
        self.memory = memory
        self.teams = teams
        self.pool = pool
        self.describer = describer
        deadline = now.addingTimeInterval(Self.turn)
        card = table.fresh(pool)
        changedAt = now
        super.init(table: table)
    }

    override var special: PartyHub.Participant? { describer }
    private var word: String? { card.map { Self.split($0).0 } }

    private func side(of player: String) -> Int? {
        if !memory.names.isEmpty { return teams.side(of: player) }
        return memory.sides[player] ?? Self.assign(memory, table.present(), player)
    }

    override func tick(_ now: Date) -> Bool {
        guard open, now >= deadline else { return false }
        close()
        return true
    }

    override func handle(_ player: String, _ form: [String: String], _ now: Date) -> PartyPlay.Result {
        guard open, let word else { return .closed }
        let command = form["command"]
        switch command {
        case "guessed": guard player == describer.player else { return .closed }
        case "skip": guard player == describer.player, skips > 0 else { return .closed }
        case "foul": guard let side = side(of: player), side != memory.side else { return .closed }
        default: return .closed
        }
        // Un doppio tocco, o due avversari insieme, non bruciano la parola appena arrivata; al secondo che
        // segnala lo stesso fallo non serve nessun avviso.
        if now.timeIntervalSince(changedAt) < PartyPlay.mimeGap { return command == "foul" ? .ok : .rateLimited }
        switch command {
        case "guessed":
            guessed.append(word)
            memory.scores[memory.side] += 1
            table.reward(player, 2)
        case "skip":
            skips -= 1
        default:
            burned.append(word)
            if let side = side(of: player) { memory.scores[side] += 1 }
            table.reward(player, 1)
        }
        card = table.fresh(pool)
        changedAt = now
        return .ok
    }

    override func phone(_ player: String, _ json: inout [String: Any], _ now: Date) -> String {
        let mine = side(of: player)
        if let mine { json["side"] = mine }
        json["turn"] = memory.side
        if !memory.names.isEmpty { json["names"] = memory.names }
        json["scores"] = memory.scores
        json["left"] = Self.milliseconds(deadline.timeIntervalSince(now))
        json["count"] = guessed.count
        if revealed {
            json["entries"] = guessed
            json["burned"] = burned
            return "none"
        }
        let describing = player == describer.player
        // La squadra che indovina non deve vedere la parola.
        guard describing || (mine != nil && mine != memory.side), let card else { return "none" }
        let (word, forbidden) = Self.split(card)
        json["secret"] = word
        json["forbidden"] = forbidden.components(separatedBy: ",")
        if describing { json["skips"] = skips }
        return describing ? "taboo" : "foul"
    }

    override func state() -> TableState {
        .taboo(TabooState(
            side: memory.side, names: memory.names, scores: memory.scores, deadline: deadline,
            guessed: guessed, burned: burned, last: revealed ? word : nil
        ))
    }

    /// Senza sfida a squadre la sala si divide in due: chi arriva va dove sono di meno.
    @discardableResult
    private static func assign(_ memory: TabooMemory, _ present: [PartyHub.Participant], _ player: String) -> Int {
        let sides = present.compactMap { memory.sides[$0.player] }
        let side = sides.filter { $0 == 1 }.count < sides.filter { $0 == 0 }.count ? 1 : 0
        memory.sides[player] = side
        return side
    }

    /// Nuovo turno: tocca all'altra squadra, e a chi non ha spiegato per ultimo. nil se non ci sono due squadre.
    static func start(table: GameTable, memory: TabooMemory, teams: PartyTeams, pool: [String], now: Date) -> TabooGame? {
        let present = table.present()
        guard present.count >= needed, !pool.isEmpty else { return nil }
        let challenge = teams.state().flatMap { $0.finished ? nil : $0.teams.map(\.name) } ?? []
        func squads(_ side: (String) -> Int?) -> [Int: [PartyHub.Participant]] {
            var squads: [Int: [PartyHub.Participant]] = [:]
            for person in present { if let side = side(person.player) { squads[side, default: []].append(person) } }
            return squads
        }
        // Con la sfida a squadre si gioca con quelle, se bastano le persone.
        let all = squads(teams.side(of:))
        let names = !challenge.isEmpty && all.count > 1 && all.values.contains { $0.count > 1 } ? challenge : []
        if names != memory.names {
            memory.reset()
            memory.names = names
            memory.scores = Array(repeating: 0, count: names.isEmpty ? 2 : names.count)
        }
        if names.isEmpty { for person in present where memory.sides[person.player] == nil { assign(memory, present, person.player) } }
        let playing = names.isEmpty ? squads { memory.sides[$0] } : all
        // Chi spiega ha bisogno di almeno un compagno che indovini.
        let count = memory.scores.count
        guard let side = (1...count).map({ (memory.side + $0 + count) % count }).first(where: { (playing[$0]?.count ?? 0) > 1 }),
              let describer = table.random((playing[side] ?? []).filter { $0.player != memory.described[side] }) else { return nil }
        memory.side = side
        memory.described[side] = describer.player
        return TabooGame(table: table, memory: memory, teams: teams, pool: pool, describer: describer, now: now)
    }
}
