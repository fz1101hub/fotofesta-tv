import Foundation

/// Quello che un gioco può chiedere alla festa. Si usa solo con il lucchetto di `PartyPlay` già preso.
struct GameTable {
    /// Indice a caso in 0..<n.
    let pick: (Int) -> Int
    /// Invitati con il nome.
    let everyone: () -> [PartyHub.Participant]
    /// Quelli che hanno la pagina aperta adesso.
    let present: () -> [PartyHub.Participant]
    let nameOf: (String) -> String
    let reward: (_ player: String, _ amount: Int) -> Void
    /// Un testo che stasera non è ancora uscito.
    let fresh: ([String]) -> String?
    /// Frase da tenere sotto a una foto fino alla fine della festa.
    let caption: (_ photo: String, _ caption: PartyPlay.Caption) -> Void

    func shuffled<Element>(_ list: [Element]) -> [Element] {
        var result = list
        for index in stride(from: result.count - 1, to: 0, by: -1) { result.swapAt(index, pick(index + 1)) }
        return result
    }

    func random<Element>(_ list: [Element]) -> Element? { list.isEmpty ? nil : list[pick(list.count)] }
}

/// Valori per telefono, nell'ordine in cui sono arrivati; cambiare idea non fa cambiare posto.
struct ByPlayer<Value> {
    private(set) var entries: [(player: String, value: Value)] = []
    var count: Int { entries.count }
    var isEmpty: Bool { entries.isEmpty }
    var players: [String] { entries.map(\.player) }

    subscript(_ player: String) -> Value? {
        get { entries.first { $0.player == player }?.value }
        set {
            let index = entries.firstIndex { $0.player == player }
            switch (index, newValue) {
            case let (index?, value?): entries[index].value = value
            case let (nil, value?): entries.append((player, value))
            case let (index?, nil): entries.remove(at: index)
            case (nil, nil): break
            }
        }
    }

    mutating func removeAll() { entries.removeAll() }
}

/// Cosa mostra la TV di un gioco che ha uno stato suo.
public enum TableState: Equatable, Sendable {
    case choice(ChoiceState)
    case number(NumberState)
    case taboo(TabooState)
    case wolves(WolvesState)
    case sequence(SequenceState)
    case merchant(MerchantState)
    case stage(StageState)
    case timeline(TimelineState)
    case clue(ClueState)
    case comic(ComicState)
}

/// Una risposta tra cui scegliere: chi l'ha scritta e chi l'ha scelta si sanno solo alla fine.
public struct Choice: Equatable, Sendable, Identifiable {
    public let id: String
    public let text: String
    public var author: String?
    public var voters: [String] = []
    public var right = false
}

public struct Score: Equatable, Sendable {
    public let name: String
    public let points: Int
}

/// "Preferiresti…?", "Quanto mi conosci?" e "Dizionario pazzo": una domanda e le risposte.
public struct ChoiceState: Equatable, Sendable {
    /// Domanda o parola; nil se le due scelte bastano da sole.
    public let question: String?
    public let options: [Choice]
    /// Quanti hanno risposto, scritto o votato finora.
    public let answered: Int
    /// "Quanto mi conosci?": chi si fa indovinare, se ha già risposto e chi lo conosce meglio finora.
    public var person: String?
    public var personReady = false
    public var scores: [Score] = []
}

/// "Chi ci va più vicino?": le risposte in ordine di distanza dal numero giusto, solo alla fine.
public struct NumberState: Equatable, Sendable {
    public struct Guess: Equatable, Sendable {
        public let name: String
        public let value: Int64
        public let distance: Int64
    }

    /// nil finché l'invitato di turno non ha scritto la sua domanda.
    public let question: String?
    public let asker: String?
    public let answered: Int
    public let target: Int64?
    public let ranking: [Guess]
}

/// Un gioco con regole sue dentro a `PartyPlay`: riceve i comandi dei telefoni e dice che cosa mostrare.
class TableGame {
    let table: GameTable
    fileprivate(set) var open = true
    var voting = false
    fileprivate(set) var revealed = false

    init(table: GameTable) { self.table = table }

    /// Chi è di turno.
    var special: PartyHub.Participant? { nil }

    /// Il pulsante della TV che porta avanti il gioco; false se adesso non si può.
    func advance(_ now: Date) -> Bool { false }

    /// Il pulsante della TV che mostra il risultato: qui si danno le monete.
    func finish(_ now: Date) -> Bool { false }

    /// Tocca a questo telefono e non ha ancora risposto: la TV conta quelli che mancano.
    func waits(_ player: String) -> Bool { false }

    /// Il tempo che passa; true se è cambiato qualcosa.
    func tick(_ now: Date) -> Bool { false }

    func handle(_ player: String, _ form: [String: String], _ now: Date) -> PartyPlay.Result { .closed }

    /// Aggiunge a `json` quello che serve al telefono di `player` e dice che comandi mostrare.
    func phone(_ player: String, _ json: inout [String: Any], _ now: Date) -> String { "none" }

    func state() -> TableState { fatalError("ogni gioco ha il suo stato") }

    func close() {
        open = false
        voting = false
        revealed = true
    }

    static func options(_ list: [(id: String, text: String)]) -> [[String: Any]] {
        list.map { ["id": $0.id, "text": $0.text] }
    }

    /// "domanda=risposta": la parte prima e quella dopo l'uguale.
    static func split(_ line: String) -> (String, String) {
        guard let index = line.firstIndex(of: "=") else { return (line, "") }
        return (String(line[..<index]), String(line[line.index(after: index)...]))
    }

    static func milliseconds(_ interval: TimeInterval) -> Int { max(Int((interval * 1000).rounded()), 0) }
}

/// "Preferiresti…?": due scelte ("una=l'altra") e la sala che si divide; vince le monete chi sta con i più.
final class RatherGame: TableGame {
    private let sides: [String]
    private var votes = ByPlayer<Int>()

    init(table: GameTable, line: String) {
        let (first, second) = Self.split(line)
        sides = [first, second]
        super.init(table: table)
        voting = true
    }

    override func waits(_ player: String) -> Bool { open && votes[player] == nil }

    private var counts: [Int] { sides.indices.map { side in votes.entries.filter { $0.value == side }.count } }

    override func finish(_ now: Date) -> Bool {
        let counts = counts
        for vote in votes.entries where counts[vote.value] == counts.max() { table.reward(vote.player, 2) }
        close()
        return true
    }

    override func handle(_ player: String, _ form: [String: String], _ now: Date) -> PartyPlay.Result {
        guard form["command"] == "vote", voting else { return .closed }
        guard let side = form["target"].flatMap({ Int($0) }), sides.indices.contains(side) else { return .invalid }
        votes[player] = side
        return .ok
    }

    override func phone(_ player: String, _ json: inout [String: Any], _ now: Date) -> String {
        json["options"] = Self.options(sides.enumerated().map { ("\($0.offset)", $0.element) })
        if let side = votes[player] { json["voted"] = "\(side)" }
        if revealed { json["tally"] = counts }
        return "choice"
    }

    override func state() -> TableState {
        .choice(ChoiceState(
            question: nil,
            options: sides.enumerated().map { side in
                Choice(id: "\(side.offset)", text: side.element, voters: revealed ? votes.entries.filter { $0.value == side.offset }.map { table.nameOf($0.player) } : [])
            },
            answered: votes.count
        ))
    }
}

/// Chi si fa indovinare in "Quanto mi conosci?" e quante ne ha prese ognuno: restano da una domanda all'altra.
final class KnowMemory {
    var person: PartyHub.Participant?
    var scores = ByPlayer<Int>()

    func reset() {
        person = nil
        scores.removeAll()
    }
}

/// "Quanto mi conosci?": uno risponde in segreto a "domanda=a/b/c/d", gli altri indovinano che cosa ha detto.
final class KnowGame: TableGame {
    private static let top = 5
    private let memory: KnowMemory
    private let question: String
    private let answers: [String]
    private var votes = ByPlayer<Int>()

    init(table: GameTable, memory: KnowMemory, line: String) {
        self.memory = memory
        let (question, answers) = Self.split(line)
        self.question = question
        self.answers = answers.components(separatedBy: "/")
        super.init(table: table)
        voting = true
        // Chi ha lasciato la festa non può più rispondere.
        if let person = memory.person, !table.everyone().contains(where: { $0.player == person.player }) { memory.reset() }
    }

    override var special: PartyHub.Participant? { memory.person }
    override func waits(_ player: String) -> Bool {
        open && memory.person != nil && player != memory.person?.player && votes[player] == nil
    }

    private var truth: Int? { memory.person.flatMap { votes[$0.player] } }

    override func finish(_ now: Date) -> Bool {
        guard let truth else { return false }
        for vote in votes.entries where vote.player != memory.person?.player && vote.value == truth {
            table.reward(vote.player, 2)
            memory.scores[vote.player] = (memory.scores[vote.player] ?? 0) + 1
        }
        close()
        return true
    }

    override func handle(_ player: String, _ form: [String: String], _ now: Date) -> PartyPlay.Result {
        guard open else { return .closed }
        switch form["command"] {
        // "Tocca a me": il festeggiato, o chi ha voglia di farsi indovinare.
        case "me":
            guard memory.person == nil else { return .closed }
            guard let person = table.everyone().first(where: { $0.player == player }) else { return .invalid }
            memory.person = person
        case "vote":
            guard memory.person != nil else { return .closed }
            guard let answer = form["target"].flatMap({ Int($0) }), answers.indices.contains(answer) else { return .invalid }
            votes[player] = answer
        default:
            return .closed
        }
        return .ok
    }

    override func phone(_ player: String, _ json: inout [String: Any], _ now: Date) -> String {
        guard memory.person != nil else { return table.everyone().contains { $0.player == player } ? "volunteer" : "none" }
        json["secret"] = question
        json["options"] = Self.options(answers.enumerated().map { ("\($0.offset)", $0.element) })
        if let answer = votes[player] { json["voted"] = "\(answer)" }
        if revealed, let truth {
            json["answer"] = answers[truth]
            json["right"] = votes[player] == truth
        }
        return "choice"
    }

    override func state() -> TableState {
        let person = memory.person
        let others = votes.entries.filter { $0.player != person?.player }
        let ranking = memory.scores.entries.enumerated().sorted { ($0.element.value, -$0.offset) > ($1.element.value, -$1.offset) }.prefix(Self.top)
        return .choice(ChoiceState(
            question: person == nil ? nil : question,
            options: person == nil ? [] : answers.enumerated().map { answer in
                Choice(
                    id: "\(answer.offset)", text: answer.element,
                    voters: revealed ? others.filter { $0.value == answer.offset }.map { table.nameOf($0.player) } : [],
                    right: revealed && answer.offset == truth
                )
            },
            answered: others.count,
            person: person?.name,
            personReady: truth != nil,
            scores: ranking.map { Score(name: table.nameOf($0.element.player), points: $0.element.value) }
        ))
    }
}

/// "Dizionario pazzo": una parola vera con la sua definizione ("parola=definizione") nascosta tra quelle inventate.
final class DictionaryGame: TableGame {
    private struct Ballot {
        let id: String
        let player: String?
        let text: String
    }

    private static let maxLength = 100
    private static let maxFakes = 7
    private static let maxWriters = 200
    private let word: String
    private let definition: String
    private var written = ByPlayer<String>()
    private var ballot: [Ballot] = []
    private var votes = ByPlayer<String>()

    init(table: GameTable, line: String) {
        (word, definition) = Self.split(line)
        super.init(table: table)
    }

    override func waits(_ player: String) -> Bool { open && (voting ? votes[player] == nil : written[player] == nil) }

    /// Si vota: con tante definizioni se ne pescano poche, altrimenti nessuno le legge tutte.
    override func advance(_ now: Date) -> Bool {
        guard !voting, !revealed, !written.isEmpty else { return false }
        let fakes: [(String?, String)] = table.shuffled(written.entries).prefix(Self.maxFakes).map { ($0.player, $0.value) }
        ballot = table.shuffled(fakes + [(nil, definition)]).enumerated().map { Ballot(id: "\($0.offset)", player: $0.element.0, text: $0.element.1) }
        voting = true
        return true
    }

    override func finish(_ now: Date) -> Bool {
        guard voting else { return false }
        for vote in votes.entries {
            // Chi la riconosce ne prende due; chi ha ingannato qualcuno una per ogni ingannato.
            if let author = ballot.first(where: { $0.id == vote.value })?.player { table.reward(author, 1) } else { table.reward(vote.player, 2) }
        }
        close()
        return true
    }

    override func handle(_ player: String, _ form: [String: String], _ now: Date) -> PartyPlay.Result {
        guard open else { return .closed }
        if form["command"] == "vote" {
            guard voting else { return .closed }
            guard let line = ballot.first(where: { $0.id == form["target"] && $0.player != player }) else { return .invalid }
            votes[player] = line.id
            return .ok
        }
        guard !voting else { return .closed }
        guard let text = GuestSender.clean(form["text"], maxLength: Self.maxLength) else { return .invalid }
        let first = written[player] == nil
        if first, written.count >= Self.maxWriters { return .closed }
        written[player] = text
        if first { table.reward(player, 1) }
        return .ok
    }

    override func phone(_ player: String, _ json: inout [String: Any], _ now: Date) -> String {
        json["secret"] = word
        if let mine = written[player] { json["previous"] = mine }
        json["sent"] = written[player] != nil
        let choice = votes[player]
        if revealed {
            json["answer"] = definition
            json["right"] = choice.map { id in ballot.contains { $0.id == id && $0.player == nil } } ?? false
            let mine = ballot.first { $0.player == player }?.id
            json["points"] = mine == nil ? 0 : votes.entries.filter { $0.value == mine }.count
        }
        guard voting else { return "text" }
        json["options"] = Self.options(ballot.filter { $0.player != player }.map { ($0.id, $0.text) })
        if let choice { json["voted"] = choice }
        return "choice"
    }

    override func state() -> TableState {
        .choice(ChoiceState(
            question: word,
            options: ballot.map { line in
                Choice(
                    id: line.id, text: line.text,
                    author: revealed ? line.player.map(table.nameOf) : nil,
                    voters: revealed ? votes.entries.filter { $0.value == line.id }.map { table.nameOf($0.player) } : [],
                    right: revealed && line.player == nil
                )
            },
            answered: voting || revealed ? votes.count : written.count
        ))
    }
}

/// "Chi ci va più vicino?": una domanda con un numero ("domanda=numero"), oppure, senza `line`, la domanda
/// la scrive `asker` dal telefono guardando la foto sulla TV ("Quante candeline ci sono?").
final class ClosestGame: TableGame {
    private static let maxQuestion = 120
    private static let prizes = [5, 3, 2]
    private let asker: PartyHub.Participant?
    private var question: String?
    private var target: Int64?
    private var guesses = ByPlayer<Int64>()

    init(table: GameTable, line: String?, asker: PartyHub.Participant?) {
        self.asker = asker
        if let line, let index = line.lastIndex(of: "=") {
            question = String(line[..<index])
            target = Int64(line[line.index(after: index)...])
        }
        super.init(table: table)
    }

    override var special: PartyHub.Participant? { asker }

    override func waits(_ player: String) -> Bool { open && question != nil && player != asker?.player && guesses[player] == nil }

    private func ranking() -> [(player: String, value: Int64, distance: Int64)] {
        guard let target else { return [] }
        return guesses.entries.enumerated()
            .map { (offset: $0.offset, player: $0.element.player, value: $0.element.value, distance: abs($0.element.value - target)) }
            .sorted { ($0.distance, $0.offset) < ($1.distance, $1.offset) }
            .map { ($0.player, $0.value, $0.distance) }
    }

    /// A pari distanza stesso posto.
    private func place(_ distance: Int64) -> Int { Set(ranking().map(\.distance)).filter { $0 < distance }.count }

    override func finish(_ now: Date) -> Bool {
        guard target != nil else { return false }
        for guess in ranking() {
            let place = place(guess.distance)
            if place < Self.prizes.count { table.reward(guess.player, Self.prizes[place]) }
        }
        close()
        return true
    }

    override func handle(_ player: String, _ form: [String: String], _ now: Date) -> PartyPlay.Result {
        guard open else { return .closed }
        let number = Self.parse(form["target"])
        switch form["command"] {
        case "ask":
            guard player == asker?.player, question == nil else { return .closed }
            guard let text = GuestSender.clean(form["text"], maxLength: Self.maxQuestion), let number else { return .invalid }
            question = text
            target = number
            table.reward(player, 2)
        case "number":
            // Chi ha scritto la domanda sa già la risposta.
            guard question != nil, player != asker?.player else { return .closed }
            guard guesses[player] != nil || guesses.count < PartyPlay.maxPlayers else { return .closed }
            guard let number else { return .invalid }
            guesses[player] = number
        default:
            return .closed
        }
        return .ok
    }

    override func phone(_ player: String, _ json: inout [String: Any], _ now: Date) -> String {
        guard let question else { return player == asker?.player ? "ask" : "none" }
        json["secret"] = question
        if let mine = guesses[player] { json["mine"] = mine }
        if revealed {
            json["answer"] = target
            if let mine = ranking().first(where: { $0.player == player }) {
                json["place"] = place(mine.distance) + 1
                json["distance"] = mine.distance
            }
        }
        return player == asker?.player ? "none" : "number"
    }

    override func state() -> TableState {
        .number(NumberState(
            question: question,
            asker: asker?.name,
            answered: guesses.count,
            target: revealed ? target : nil,
            ranking: revealed ? ranking().map { .init(name: table.nameOf($0.player), value: $0.value, distance: $0.distance) } : []
        ))
    }

    /// "1200", "1.200" e "1 200" sono lo stesso numero; con la virgola dei decimali non vale.
    static func parse(_ value: String?) -> Int64? {
        guard var text = value?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        for space in ["\u{a0}", "\u{202f}"] { text = text.replacingOccurrences(of: space, with: " ") }
        if text.range(of: #"^-?\d{1,3}([., '’]\d{3})+$"#, options: .regularExpression) != nil { text = text.filter { $0.isNumber || $0 == "-" } }
        return text.count <= 13 ? Int64(text) : nil
    }
}
