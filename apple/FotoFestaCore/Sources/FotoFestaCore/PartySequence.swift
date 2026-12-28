import Foundation

/// "Ripeti la sequenza": cosa accendere sulla TV, a che punto si è e chi è ancora in gioco.
public struct SequenceState: Equatable, Sendable {
    public enum Phase: String, Sendable { case show, `repeat`, pause, over }

    public let phase: Phase
    public let level: Int
    /// Tasti da accendere, da 0 a 3, dal momento `showAt` e uno ogni `step`.
    public let sequence: [Int]
    public let showAt: Date
    public let step: TimeInterval
    /// Fino a quando si può rispondere.
    public let deadline: Date
    /// Chi ha già ripetuto giusto, chi deve ancora farlo e chi è fuori (dall'ultimo).
    public let passed: [String]
    public let waiting: [String]
    public let out: [String]
    public let winners: [String]
}

/// "Ripeti la sequenza": la TV accende quattro colori, i telefoni li ripetono e a ogni livello se ne aggiunge
/// uno. Chi sbaglia o non fa in tempo esce; vince chi resta, o tutti quelli che escono insieme per ultimi.
final class SequenceGame: TableGame {
    static let pads = 4
    static let firstLength = 3
    static let maxLevel = 20
    static let firstWait: TimeInterval = 4
    static let lead: TimeInterval = 1
    static let afterShow: TimeInterval = 0.2
    static let answerTime: TimeInterval = 5
    static let answerStep: TimeInterval = 1.2
    /// Un attimo in più per le risposte partite all'ultimo.
    static let grace: TimeInterval = 1.2
    static let pauseTime: TimeInterval = 2.5

    private var phase = SequenceState.Phase.show
    private var level = 0
    private var sequence: [Int] = []
    private var showAt = Date.distantPast
    private var step: TimeInterval = 0
    private var deadline = Date.distantPast
    private var nextAt = Date.distantPast
    /// Chi gioca questo livello, in ordine: al primo è dentro chiunque risponda.
    private var players: [String]?
    private var passed: [String] = []
    private var failed: [String] = []
    private var out: [String] = []
    private var winners: [String] = []
    private var started = 0

    init(table: GameTable, now: Date) {
        super.init(table: table)
        for _ in 1..<Self.firstLength { sequence.append(table.pick(Self.pads)) }
        nextLevel(now.addingTimeInterval(Self.firstWait))
    }

    private var repeatAt: Date { showAt.addingTimeInterval(Double(sequence.count) * step + Self.afterShow) }

    private func nextLevel(_ at: Date) {
        level += 1
        sequence.append(table.pick(Self.pads))
        passed = []
        failed = []
        // Un po' più svelta a ogni livello.
        step = max(0.8 - Double(level) * 0.03, 0.42)
        showAt = at.addingTimeInterval(Self.lead)
        deadline = repeatAt.addingTimeInterval(Self.answerTime + Double(sequence.count) * Self.answerStep)
        phase = .show
    }

    override func tick(_ now: Date) -> Bool {
        switch phase {
        case .show:
            guard now >= repeatAt else { return false }
            phase = .repeat
        case .repeat:
            guard now >= deadline.addingTimeInterval(Self.grace) || everyoneAnswered() else { return false }
            settle(now)
        case .pause:
            guard now >= nextAt else { return false }
            nextLevel(now)
        case .over:
            return false
        }
        return true
    }

    private func everyoneAnswered() -> Bool {
        let expected = players ?? table.present().map(\.player)
        return !(passed.isEmpty && failed.isEmpty) && expected.allSatisfy { passed.contains($0) || failed.contains($0) }
    }

    private func settle(_ now: Date) {
        let before = players ?? passed + failed
        if players == nil { started = before.count }
        let lost = before.filter { !passed.contains($0) }
        out = lost + out
        for player in passed { table.reward(player, 1) }
        players = passed
        if passed.isEmpty {
            // Fuori tutti insieme: pari merito tra chi era arrivato fin qui.
            winners = level > 1 ? lost : []
        } else if passed.count == 1 && started > 1 || level >= Self.maxLevel {
            winners = passed
        } else {
            phase = .pause
            nextAt = now.addingTimeInterval(Self.pauseTime)
            return
        }
        out.removeAll { winners.contains($0) }
        if started > 1 { for winner in winners { table.reward(winner, 5) } }
        phase = .over
        close()
    }

    override func handle(_ player: String, _ form: [String: String], _ now: Date) -> PartyPlay.Result {
        guard form["command"] == "sequence", phase == .repeat, players?.contains(player) != false else { return .closed }
        if passed.contains(player) || failed.contains(player) { return .already }
        if players == nil, passed.count + failed.count >= PartyPlay.maxPlayers { return .closed }
        guard let target = form["target"] else { return .invalid }
        let answer = target.map { $0.wholeNumberValue ?? -1 }
        guard answer.count == sequence.count, answer.allSatisfy({ (0..<Self.pads).contains($0) }) else { return .invalid }
        if answer == sequence {
            passed.append(player)
            return .correct
        }
        failed.append(player)
        return .wrong
    }

    override func phone(_ player: String, _ json: inout [String: Any], _ now: Date) -> String {
        let playing = players?.contains(player) ?? true
        json["phase"] = phase.rawValue
        json["level"] = level
        json["length"] = sequence.count
        json["playing"] = playing && !failed.contains(player)
        json["sent"] = passed.contains(player)
        json["opens"] = Self.milliseconds(repeatAt.timeIntervalSince(now))
        json["left"] = Self.milliseconds(deadline.timeIntervalSince(now))
        if revealed {
            json["winner"] = winners.map(table.nameOf).joined(separator: " · ")
            json["won"] = winners.contains(player) && started > 1
        }
        return phase == .repeat && playing && !passed.contains(player) && !failed.contains(player) ? "sequence" : "none"
    }

    override func state() -> TableState {
        var seen = Set<String>()
        return .sequence(SequenceState(
            phase: phase,
            level: level,
            sequence: sequence,
            showAt: showAt,
            step: step,
            deadline: deadline,
            passed: passed.map(table.nameOf),
            waiting: (players ?? []).filter { !passed.contains($0) && !failed.contains($0) }.map(table.nameOf),
            out: (failed + out).filter { seen.insert($0).inserted && !winners.contains($0) }.map(table.nameOf),
            winners: winners.map(table.nameOf)
        ))
    }
}
