import Foundation

/// "Lupi e villaggio": il villaggio come lo vede la TV; i ruoli si sanno solo di chi è fuori, o a partita finita.
public struct WolvesState: Equatable, Sendable {
    public enum Phase: String, Sendable { case roles, night, day, vote, verdict, over }
    public enum Role: String, CaseIterable, Sendable { case wolf, seer, guardian = "guard", villager }

    public struct Seat: Equatable, Sendable {
        public let name: String
        public let alive: Bool
        public let role: Role?
        public let votes: Int
    }

    public let phase: Phase
    /// Prima notte, seconda notte…
    public let night: Int
    public let deadline: Date
    public let seats: [Seat]
    /// Quanti di quelli in gioco hanno già toccato il telefono in questa fase.
    public let acted: Int
    /// Chi è uscito stanotte o con il voto; nil se nessuno.
    public let victim: Seat?
    /// Stanotte il guardiano ha salvato qualcuno.
    public let saved: Bool
    /// A partita finita: true se ha vinto il villaggio, false i lupi.
    public let villageWon: Bool?

    public var living: Int { seats.filter(\.alive).count }
}

/// "Lupi e villaggio": i ruoli sono segreti sui telefoni e la TV racconta. Di notte i lupi scelgono una
/// vittima, la veggente scopre un ruolo e il guardiano protegge qualcuno; anche gli altri toccano un nome,
/// così nessuno si fa scoprire. Di giorno si discute e si vota. Il villaggio vince quando non ci sono più
/// lupi, i lupi quando sono almeno quanti gli altri.
final class WolvesGame: TableGame {
    static let needed = 5
    static let maxSeats = 40
    static let nobody = -1
    static let rolesTime: TimeInterval = 45
    static let nightTime: TimeInterval = 45
    static let nightMinimum: TimeInterval = 12
    static let dayTime: TimeInterval = 180
    static let voteTime: TimeInterval = 45
    static let verdictTime: TimeInterval = 12

    private struct Seat {
        let who: PartyHub.Participant
        let role: WolvesState.Role
        var alive = true
        var wolf: Bool { role == .wolf }
    }

    private var seats: [Seat] = []
    private var phase = WolvesState.Phase.roles
    private var night = 0
    private var phaseAt: Date
    private var deadline: Date
    /// Il nome toccato da ognuno in questa fase: indice del posto, o `nobody`.
    private var acted: [String: Int] = [:]
    private var victim: Int?
    private var saved = false
    private var guarded = WolvesGame.nobody
    private var tally: [Int: Int] = [:]
    private var villageWon: Bool?

    init(table: GameTable, people: [PartyHub.Participant], now: Date) {
        phaseAt = now
        deadline = now.addingTimeInterval(Self.rolesTime)
        super.init(table: table)
        let chosen = Array(table.shuffled(people).prefix(Self.maxSeats))
        let roles = table.shuffled(Self.roles(for: chosen.count))
        // I posti restano mescolati: l'ordine non dice niente sui ruoli.
        seats = zip(chosen, roles).map { Seat(who: $0, role: $1) }
    }

    /// Un lupo fino a sei persone, poi uno ogni quattro o cinque; il guardiano arriva da sei in su.
    static func roles(for people: Int) -> [WolvesState.Role] {
        let wolves = people <= 6 ? 1 : (people + 1) / 4
        let special: [WolvesState.Role] = people >= 6 ? [.seer, .guardian] : [.seer]
        return Array(repeating: .wolf, count: wolves) + special + Array(repeating: .villager, count: people - wolves - special.count)
    }

    private var living: [Int] { seats.indices.filter { seats[$0].alive } }
    private func seat(of player: String) -> Int? { seats.firstIndex { $0.who.player == player } }

    override func advance(_ now: Date) -> Bool {
        switch phase {
        case .roles, .verdict: startNight(now)
        // Se la notte finisse appena i lupi hanno scelto, si capirebbe chi sono.
        case .night:
            let soonest = phaseAt.addingTimeInterval(Self.nightMinimum)
            if now >= soonest { dawn(now) } else if deadline == soonest { return false } else { deadline = soonest }
        case .day: enter(.vote, now, Self.voteTime)
        case .vote: verdict(now)
        case .over: return false
        }
        return true
    }

    override func tick(_ now: Date) -> Bool {
        guard open else { return false }
        let everyone = [.roles, .night, .vote].contains(phase) && living.allSatisfy { acted[seats[$0].who.player] != nil }
        return (now >= deadline || everyone) && advance(now)
    }

    private func enter(_ next: WolvesState.Phase, _ now: Date, _ time: TimeInterval) {
        phase = next
        phaseAt = now
        deadline = now.addingTimeInterval(time)
        acted = [:]
        voting = next == .vote
    }

    private func startNight(_ now: Date) {
        night += 1
        victim = nil
        saved = false
        tally = [:]
        enter(.night, now, Self.nightTime)
    }

    private func dawn(_ now: Date) {
        let target = mostWanted(living.filter { seats[$0].wolf })
        guarded = living.first { seats[$0].role == .guardian }.flatMap { acted[seats[$0].who.player] } ?? Self.nobody
        saved = target != nil && target == guarded
        victim = saved ? nil : target
        if let victim { seats[victim].alive = false }
        if !checkEnd() { enter(.day, now, Self.dayTime) }
    }

    /// Il più scelto da `voters`; tra pari merito uno a caso, nil se nessuno ha scelto.
    private func mostWanted(_ voters: [Int]) -> Int? {
        let choices = voters.compactMap { acted[seats[$0].who.player] }.filter { $0 != Self.nobody }
        let counts = Dictionary(choices.map { ($0, 1) }, uniquingKeysWith: +)
        return table.random(counts.filter { $0.value == counts.values.max() }.keys.sorted())
    }

    private func verdict(_ now: Date) {
        tally = Dictionary(acted.values.map { ($0, 1) }, uniquingKeysWith: +)
        let top = tally.filter { $0.value == tally.values.max() }.keys
        // In parità, o se i più non vogliono mandare via nessuno, restano tutti.
        victim = top.count == 1 && top.first != Self.nobody ? top.first : nil
        saved = false
        if let victim { seats[victim].alive = false }
        if !checkEnd() { enter(.verdict, now, Self.verdictTime) }
    }

    private func checkEnd() -> Bool {
        let wolves = living.filter { seats[$0].wolf }.count
        guard wolves == 0 || wolves >= living.count - wolves else { return false }
        let won = wolves == 0
        villageWon = won
        for seat in seats where seat.wolf != won { table.reward(seat.who.player, 5) }
        phase = .over
        close()
        return true
    }

    override func handle(_ player: String, _ form: [String: String], _ now: Date) -> PartyPlay.Result {
        guard open, let seat = seat(of: player), seats[seat].alive else { return .closed }
        switch form["command"] {
        case "seen":
            guard phase == .roles else { return .closed }
            acted[player] = Self.nobody
        case "wolves":
            guard phase == .night || phase == .vote else { return .closed }
            // La veggente vede subito il ruolo: una sola domanda per notte.
            if phase == .night, seats[seat].role == .seer, acted[player] != nil { return .already }
            guard let target = form["target"].flatMap({ Int($0) }), targets(seat).contains(target) else { return .invalid }
            acted[player] = target
        default:
            return .closed
        }
        return .ok
    }

    /// I posti che `seat` può toccare in questa fase.
    private func targets(_ seat: Int) -> [Int] {
        let others = living.filter { $0 != seat }
        if phase == .vote { return others + [Self.nobody] }
        switch seats[seat].role {
        case .wolf: return others.filter { !seats[$0].wolf }
        // Il guardiano può proteggere anche sé stesso, ma non la stessa persona due notti di fila.
        case .guardian: return living.filter { $0 != guarded }
        default: return others
        }
    }

    override func phone(_ player: String, _ json: inout [String: Any], _ now: Date) -> String {
        json["phase"] = phase.rawValue
        json["night"] = night
        json["left"] = Self.milliseconds(deadline.timeIntervalSince(now))
        if revealed {
            json["village"] = villageWon == true
            json["roles"] = seats.map { ["name": $0.who.name, "role": $0.role.rawValue, "alive": $0.alive] as [String: Any] }
        }
        guard let index = seat(of: player) else { return "none" }
        let seat = seats[index]
        json["role"] = seat.role.rawValue
        json["alive"] = seat.alive
        if revealed { json["won"] = seat.wolf != villageWon }
        if seat.wolf { json["mates"] = seats.indices.filter { $0 != index && seats[$0].wolf }.map { seats[$0].who.name } }
        guard seat.alive else { return "none" }
        json["sent"] = acted[player] != nil
        if phase == .roles { return "seen" }
        guard phase == .night || phase == .vote else { return "none" }
        let pack = phase == .night && seat.wolf ? living.filter { $0 != index && seats[$0].wolf }.compactMap { acted[seats[$0].who.player] } : []
        json["options"] = targets(index).map { target -> [String: Any] in
            var option: [String: Any] = ["id": "\(target)"]
            if target != Self.nobody { option["text"] = seats[target].who.name }
            // I lupi vedono che cosa hanno scelto gli altri lupi.
            let votes = pack.filter { $0 == target }.count
            if votes > 0 { option["votes"] = votes }
            return option
        }
        if let choice = acted[player] {
            json["voted"] = "\(choice)"
            if phase == .night, seat.role == .seer { json["seen"] = ["name": seats[choice].who.name, "wolf": seats[choice].wolf] as [String: Any] }
        }
        return "wolves"
    }

    private func view(_ index: Int) -> WolvesState.Seat {
        let seat = seats[index]
        return .init(name: seat.who.name, alive: seat.alive, role: !seat.alive || revealed ? seat.role : nil, votes: tally[index] ?? 0)
    }

    override func state() -> TableState {
        .wolves(WolvesState(
            phase: phase,
            night: night,
            deadline: deadline,
            seats: seats.indices.map(view),
            acted: living.filter { acted[seats[$0].who.player] != nil }.count,
            victim: victim.map(view),
            saved: saved,
            villageWon: villageWon
        ))
    }
}
