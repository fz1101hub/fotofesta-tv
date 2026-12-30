import Foundation

// Giochi che partono dalle foto della raccolta: mercante in fiera, la conferenza, doppiaggio dal vivo, prima o
// dopo, foto e indizio, finisci il fumetto. Le foto si vedono solo sulla TV, ognuna con il suo numero: ai
// telefoni non ne arriva nemmeno una, perché sono quelle di casa e non solo quelle degli invitati. È la stessa
// logica dell'app Android (`PartyPhotoGames.kt`).

// MARK: - Mercante in fiera

public struct MerchantState: Equatable, Sendable {
    public enum Phase: String, Equatable, Sendable { case sale, draw, over }

    /// Una foto e di chi è; `prize` da 1 a 3 per le tre che vincono.
    public struct Card: Equatable, Sendable {
        public let photo: String
        public let owners: [String]
        public let out: Bool
        public let prize: Int?
    }

    public let phase: Phase
    public let cards: [Card]
    /// Vendita: la carta all'asta, l'offerta più alta e chi l'ha fatta; `sold` mentre si annuncia com'è andata.
    public let lot: Int?
    public let bid: Int
    public let bidder: String?
    public let sold: Bool
    /// Quante carte restano da mettere all'asta, compresa questa.
    public let lots: Int
    public let deadline: Date?
    /// Estrazione: l'ultima carta uscita.
    public let lastOut: Int?
}

/// "Mercante in fiera": le carte sono foto. Una a testa la regala il mercante (se gli invitati sono tanti si va in
/// società), le altre vanno all'asta con dieci gettoni ciascuno. Poi le carte escono a una a una, e le ultime tre
/// vincono.
final class MerchantGame: TableGame {
    private struct Card {
        let photo: String
        var owners: [String] = []
        var out = false
        var prize: Int?
    }

    static let needed = 2
    /// Con meno foto l'estrazione finisce prima di cominciare.
    static let minCards = 8
    /// Quante se ne riconoscono ancora sulla TV, dal divano.
    static let maxCards = 24
    static let purse = 10
    private static let maxGiven = 18
    private static let minLots = 2
    private static let maxLots = 6
    static let lotTime: TimeInterval = 15
    static let againTime: TimeInterval = 6
    static let soldTime: TimeInterval = 3.5
    static let outTime: TimeInterval = 3
    static let fastTime: TimeInterval = 2
    static let finalTime: TimeInterval = 5
    private static let manyLeft = 10
    /// Monete della prima, della seconda e della terza carta.
    private static let prizes = [10, 6, 4]

    private var cards: [Card]
    private var lots: [Int]
    private var purses: [String: Int] = [:]
    private var phase = MerchantState.Phase.sale
    private var bid = 0
    private var bidder: String?
    private var sold = false
    private var deadline: Date
    /// Le carte che devono ancora uscire, in ordine; le ultime tre sono quelle che vincono.
    private var queue: [Int] = []
    private var lastOut: Int?

    init(table: GameTable, people: [PartyHub.Participant], photos: [String], now: Date) {
        let total = min(photos.count, Self.maxCards)
        let given = min(people.count, Self.maxGiven, total - Self.minLots)
        let auction = min(max(Self.minCards - given, Self.maxLots), total - given)
        var deck = photos.prefix(given + auction).map { Card(photo: $0) }
        for (index, person) in table.shuffled(people).enumerated() { deck[index % given].owners.append(person.player) }
        cards = table.shuffled(deck)
        lots = cards.indices.filter { [cards] in cards[$0].owners.isEmpty }
        deadline = now.addingTimeInterval(Self.lotTime)
        super.init(table: table)
    }

    private func purse(_ player: String) -> Int { purses[player] ?? Self.purse }

    /// Il pulsante della TV: chiude l'asta di questa carta, o fa uscire subito la prossima.
    override func advance(_ now: Date) -> Bool {
        guard phase != .over else { return false }
        deadline = now
        return tick(now)
    }

    override func tick(_ now: Date) -> Bool {
        guard now >= deadline else { return false }
        switch phase {
        case .sale: if sold { nextLot(now) } else { sell(now) }
        case .draw: drawNext(now)
        case .over: return false
        }
        return true
    }

    private func sell(_ now: Date) {
        if let bidder {
            cards[lots[0]].owners.append(bidder)
            purses[bidder] = purse(bidder) - bid
        }
        sold = true
        deadline = now.addingTimeInterval(Self.soldTime)
    }

    private func nextLot(_ now: Date) {
        lots.removeFirst()
        sold = false
        bid = 0
        bidder = nil
        if !lots.isEmpty {
            deadline = now.addingTimeInterval(Self.lotTime)
            return
        }
        phase = .draw
        // Vincono carte di qualcuno: una rimasta al mercante farebbe festa da sola.
        let mixed = table.shuffled(Array(cards.indices))
        let winners = Array((mixed.filter { !cards[$0].owners.isEmpty } + mixed.filter { cards[$0].owners.isEmpty }).prefix(Self.prizes.count))
        queue = table.shuffled(cards.indices.filter { !winners.contains($0) }) + winners
        deadline = now.addingTimeInterval(Self.soldTime)
    }

    private func drawNext(_ now: Date) {
        let place = queue.count
        let index = queue.removeFirst()
        lastOut = index
        if place <= Self.prizes.count {
            cards[index].prize = place
            for owner in cards[index].owners { table.reward(owner, Self.prizes[place - 1]) }
        } else {
            cards[index].out = true
        }
        if queue.isEmpty {
            phase = .over
            close()
        }
        deadline = now.addingTimeInterval(queue.count <= Self.prizes.count ? Self.finalTime : queue.count > Self.manyLeft ? Self.fastTime : Self.outTime)
    }

    override func handle(_ player: String, _ form: [String: String], _ now: Date) -> PartyPlay.Result {
        guard form["command"] == "bid", phase == .sale, !sold else { return .closed }
        guard let offer = form["target"].flatMap({ Int($0) }) else { return .invalid }
        // Il telefono manda la cifra intera: due tocchi insieme non si sommano, vale il primo.
        if offer <= bid { return .tooLate }
        if offer > purse(player) { return .invalid }
        if player == bidder { return .already }
        if purses[player] == nil {
            guard purses.count < PartyPlay.maxPlayers else { return .closed }
            purses[player] = Self.purse
        }
        bid = offer
        bidder = player
        deadline = max(deadline, now.addingTimeInterval(Self.againTime))
        return .ok
    }

    override func phone(_ player: String, _ json: inout [String: Any], _ now: Date) -> String {
        json["phase"] = phase.rawValue
        json["cards"] = cards.enumerated().filter { $0.element.owners.contains(player) }.map { index, card in
            var row: [String: Any] = ["n": index + 1, "out": card.out]
            if let prize = card.prize { row["prize"] = prize }
            return row
        }
        guard phase == .sale else { return "none" }
        json["lot"] = lots[0] + 1
        json["bid"] = bid
        json["purse"] = purse(player)
        json["sold"] = sold
        json["top"] = player == bidder
        if let bidder { json["bidder"] = table.nameOf(bidder) }
        if !sold { json["left"] = Self.milliseconds(deadline.timeIntervalSince(now)) }
        return !sold && player != bidder && purse(player) > bid ? "auction" : "none"
    }

    override func state() -> TableState {
        .merchant(MerchantState(
            phase: phase,
            cards: cards.map { .init(photo: $0.photo, owners: $0.owners.map(table.nameOf), out: $0.out, prize: $0.prize) },
            lot: lots.first,
            bid: bid,
            bidder: bidder.map(table.nameOf),
            sold: sold,
            lots: lots.count,
            deadline: phase == .sale && !sold ? deadline : nil,
            lastOut: lastOut
        ))
    }
}

// MARK: - La conferenza e il doppiaggio dal vivo: qualcuno si alza in piedi, gli altri giudicano

public struct StageState: Equatable, Sendable {
    public enum Phase: String, Equatable, Sendable { case ready, show, vote, over }

    public let phase: Phase
    public let performers: [String]
    /// Titolo della conferenza o situazione da doppiare.
    public let title: String
    /// Foto della conferenza, o il video da doppiare.
    public let media: [String]
    public let index: Int
    public let deadline: Date?
    public let answered: Int
    /// Alla fine: quanti hanno dato ogni voto, dal peggiore al migliore, e la media da 0 a 3.
    public let marks: [Int]
    public let average: Double?
}

/// "La conferenza" (uno solo, cinque foto mai viste e un titolo assurdo) e "Doppiaggio dal vivo" (due voci sopra a
/// un video senza audio). Manda avanti chi è sul palco con il suo telefono, la TV o il tempo.
final class StageGame: TableGame {
    static let photos = 5
    static let minPhotos = 3
    /// Quanto resta ogni foto della conferenza.
    static let photoTime: TimeInterval = 20
    /// Quanto dura il doppiaggio: il video ricomincia se è più corto.
    static let dubTime: TimeInterval = 45
    static let voteTime: TimeInterval = 30
    /// Da dormire, quasi, convincente, da premio.
    static let marks = 4
    static let dubNeeded = 2
    private static let courage = 3

    private let performers: [PartyHub.Participant]
    private let title: String
    private let media: [String]
    private let showTime: TimeInterval
    private var votes = ByPlayer<Int>()
    private var phase = StageState.Phase.ready
    private var index = 0
    private var deadline = Date.distantFuture

    init(table: GameTable, performers: [PartyHub.Participant], title: String, media: [String], showTime: TimeInterval) {
        self.performers = performers
        self.title = title
        self.media = media
        self.showTime = showTime
        super.init(table: table)
    }

    override var special: PartyHub.Participant? { performers.first }

    private func onStage(_ player: String) -> Bool { performers.contains { $0.player == player } }

    override func waits(_ player: String) -> Bool { phase == .vote && !onStage(player) && votes[player] == nil }

    override func advance(_ now: Date) -> Bool {
        switch phase {
        case .ready:
            phase = .show
            deadline = now.addingTimeInterval(showTime)
        case .show where index < media.count - 1:
            index += 1
            deadline = now.addingTimeInterval(showTime)
        case .show:
            phase = .vote
            voting = true
            deadline = now.addingTimeInterval(Self.voteTime)
        case .vote: return finish(now)
        case .over: return false
        }
        return true
    }

    override func finish(_ now: Date) -> Bool {
        guard phase == .vote else { return false }
        phase = .over
        // Salire sul palco vale già tre monete, il resto lo decide la sala.
        let prize = Self.courage + Int((average ?? 0).rounded())
        for performer in performers { table.reward(performer.player, prize) }
        for player in votes.players { table.reward(player, 1) }
        close()
        return true
    }

    override func tick(_ now: Date) -> Bool {
        guard phase == .show || phase == .vote else { return false }
        // Quando hanno giudicato tutti non c'è motivo di aspettare.
        let everyone = phase == .vote && !votes.isEmpty && !table.present().contains { waits($0.player) }
        return now >= deadline || everyone ? advance(now) : false
    }

    private var average: Double? {
        votes.isEmpty ? nil : Double(votes.entries.reduce(0) { $0 + $1.value }) / Double(votes.count)
    }

    private var step: Int { phase == .ready ? 0 : index + 1 }

    override func handle(_ player: String, _ form: [String: String], _ now: Date) -> PartyPlay.Result {
        let target = form["target"].flatMap { Int($0) }
        switch form["command"] {
        case "go":
            // L'indice evita che un doppio tocco salti una foto. All'ultima vuol dire "ho finito": si vota.
            guard onStage(player), phase == .ready || phase == .show, target == step else { return .closed }
            _ = advance(now)
        case "vote":
            guard phase == .vote, !onStage(player) else { return .closed }
            guard votes[player] != nil || votes.count < PartyPlay.maxPlayers else { return .closed }
            guard let target, (0..<Self.marks).contains(target) else { return .invalid }
            votes[player] = target
        default:
            return .closed
        }
        return .ok
    }

    override func phone(_ player: String, _ json: inout [String: Any], _ now: Date) -> String {
        let you = onStage(player)
        json["you"] = you
        json["special"] = performers.map(\.name).joined(separator: " + ")
        json["phase"] = phase.rawValue
        json["secret"] = title
        json["step"] = step
        json["count"] = media.count
        if let vote = votes[player] { json["voted"] = "\(vote)" }
        if phase == .show || phase == .vote { json["left"] = Self.milliseconds(deadline.timeIntervalSince(now)) }
        if revealed, let average { json["mark"] = Int(average.rounded()) }
        switch phase {
        case .ready, .show: return you ? "go" : "none"
        case .vote: return you ? "none" : "choice"
        case .over: return "none"
        }
    }

    override func state() -> TableState {
        .stage(StageState(
            phase: phase,
            performers: performers.map(\.name),
            title: title,
            media: media,
            index: index,
            deadline: phase == .show || phase == .vote ? deadline : nil,
            answered: votes.count,
            marks: revealed ? (0..<Self.marks).map { mark in votes.entries.filter { $0.value == mark }.count } : [],
            average: revealed ? average : nil
        ))
    }
}

// MARK: - Prima o dopo?

public struct TimelineState: Equatable, Sendable {
    public enum Phase: String, Equatable, Sendable { case guess, result, over }
    /// Mese e anno, giorno, ora, oppure giorno e ora se la serata è finita dopo mezzanotte.
    public enum Grain: String, Equatable, Sendable { case month, day, time, moment }

    public struct Placed: Equatable, Sendable {
        public let photo: String
        public let date: Date

        public init(photo: String, date: Date) {
            self.photo = photo
            self.date = date
        }
    }

    public let phase: Phase
    /// Quanto è precisa la data da mostrare.
    public let grain: Grain
    /// Le foto già al loro posto, dalla più vecchia.
    public let line: [Placed]
    /// La foto da collocare; la data si sa solo con il risultato.
    public let photo: String
    public let photoDate: Date?
    /// Con il risultato: dove andava (0 = prima di tutte).
    public let gap: Int?
    public let answered: Int
    /// Con il risultato: chi ha indovinato.
    public let right: [String]
    public let scores: [Score]
    public let round: Int
    public let rounds: Int
    public let deadline: Date?
}

/// "Prima o dopo?": si mettono in fila le foto della raccolta secondo la data di scatto, una alla volta.
final class TimelineGame: TableGame {
    struct Picked {
        let grain: TimelineState.Grain
        let photos: [TimelineState.Placed]
    }

    static let rounds = 5
    /// Con due foto si gioca una volta sola: poco.
    static let minPhotos = 3
    static let guessTime: TimeInterval = 25
    static let resultTime: TimeInterval = 7
    private static let top = 6
    private static let apart: TimeInterval = 10 * 60

    private let picked: Picked
    private var line: [TimelineState.Placed]
    private var votes = ByPlayer<Int>()
    private var scores = ByPlayer<Int>()
    private var phase = TimelineState.Phase.guess
    private var round = 1
    private var deadline: Date

    init(table: GameTable, picked: Picked, now: Date) {
        self.picked = picked
        line = [picked.photos[0]]
        deadline = now.addingTimeInterval(Self.guessTime)
        super.init(table: table)
    }

    private var current: TimelineState.Placed { picked.photos[round] }
    private var gap: Int { line.filter { $0.date < current.date }.count }
    private var rounds: Int { picked.photos.count - 1 }

    override func waits(_ player: String) -> Bool { phase == .guess && votes[player] == nil }

    override func advance(_ now: Date) -> Bool {
        switch phase {
        case .guess:
            phase = .result
            deadline = now.addingTimeInterval(Self.resultTime)
            for vote in votes.entries where vote.value == gap {
                table.reward(vote.player, 2)
                scores[vote.player] = (scores[vote.player] ?? 0) + 1
            }
        case .result where round < rounds:
            line.insert(current, at: gap)
            round += 1
            votes.removeAll()
            phase = .guess
            deadline = now.addingTimeInterval(Self.guessTime)
        case .result:
            phase = .over
            // Chi ne ha prese di più ne riceve altre tre.
            let best = scores.entries.map(\.value).max()
            for score in scores.entries where score.value == best { table.reward(score.player, 3) }
            close()
        case .over: return false
        }
        return true
    }

    override func tick(_ now: Date) -> Bool {
        guard phase != .over else { return false }
        let everyone = phase == .guess && !votes.isEmpty && !table.present().contains { waits($0.player) }
        return now >= deadline || everyone ? advance(now) : false
    }

    override func handle(_ player: String, _ form: [String: String], _ now: Date) -> PartyPlay.Result {
        guard form["command"] == "vote", phase == .guess else { return .closed }
        guard votes[player] != nil || votes.count < PartyPlay.maxPlayers else { return .closed }
        // "turno-posto": una risposta arrivata tardi non finisce sulla foto dopo.
        let parts = (form["target"] ?? "").components(separatedBy: "-").map { Int($0) ?? -1 }
        guard parts.count == 2 else { return .invalid }
        guard parts[0] == round else { return .tooLate }
        guard (0...line.count).contains(parts[1]) else { return .invalid }
        votes[player] = parts[1]
        return .ok
    }

    override func phone(_ player: String, _ json: inout [String: Any], _ now: Date) -> String {
        json["phase"] = phase.rawValue
        json["grain"] = picked.grain.rawValue
        json["level"] = round
        json["count"] = rounds
        json["points"] = scores[player] ?? 0
        if let vote = votes[player] { json["voted"] = "\(round)-\(vote)" }
        if phase == .over { return "none" }
        if phase == .result {
            json["date"] = Self.wall(current.date)
            json["right"] = votes[player] == gap
            return "none"
        }
        json["left"] = Self.milliseconds(deadline.timeIntervalSince(now))
        json["gaps"] = (0...line.count).map { place in
            var gap: [String: Any] = ["id": "\(round)-\(place)"]
            if place > 0 { gap["after"] = Self.wall(line[place - 1].date) }
            if place < line.count { gap["before"] = Self.wall(line[place].date) }
            return gap
        }
        return "choice"
    }

    override func state() -> TableState {
        let shown = phase != .guess
        // Alla fine anche l'ultima foto è al suo posto.
        var placed = line
        if phase == .over { placed.insert(current, at: gap) }
        let ranking = scores.entries.enumerated().sorted { ($0.element.value, -$0.offset) > ($1.element.value, -$1.offset) }
        return .timeline(TimelineState(
            phase: phase,
            grain: picked.grain,
            line: placed,
            photo: current.photo,
            photoDate: shown ? current.date : nil,
            gap: shown ? gap : nil,
            answered: votes.count,
            right: shown ? votes.entries.filter { $0.value == gap }.map { table.nameOf($0.player) } : [],
            scores: ranking.prefix(phase == .over ? Self.top : 3).map { Score(name: table.nameOf($0.element.player), points: $0.element.value) },
            round: round,
            rounds: rounds,
            deadline: phase == .guess ? deadline : nil
        ))
    }

    /// L'ora che si legge sull'orologio della TV, come se fosse UTC: un telefono con un altro fuso mostra la stessa.
    private static func wall(_ date: Date) -> Int64 {
        Int64(((date.timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT(for: date))) * 1000).rounded())
    }

    /// "foto=millisecondi"; il nome della foto può contenere altri uguali.
    static func read(_ photos: [String]) -> [TimelineState.Placed] {
        photos.compactMap { photo in
            guard let index = photo.lastIndex(of: "="), let millis = Double(photo[photo.index(after: index)...]) else { return nil }
            return TimelineState.Placed(photo: String(photo[..<index]), date: Date(timeIntervalSince1970: millis / 1000))
        }
    }

    /// Le foto da mettere in fila, già mescolate, con date che si distinguono: mesi diversi se la raccolta ne ha
    /// abbastanza, altrimenti giorni diversi, altrimenti (le foto della serata) almeno dieci minuti una dall'altra.
    /// nil se non ce ne sono tre.
    static func pick(_ photos: [TimelineState.Placed]) -> Picked? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        func distinct(_ units: Set<Calendar.Component>) -> [TimelineState.Placed] {
            var seen = Set<DateComponents>()
            return photos.filter { seen.insert(calendar.dateComponents(units, from: $0.date)).inserted }
        }
        let months = distinct([.year, .month])
        if months.count >= rounds { return Picked(grain: .month, photos: Array(months.prefix(rounds + 1))) }
        let days = distinct([.year, .month, .day])
        if days.count >= minPhotos { return Picked(grain: .day, photos: Array(days.prefix(rounds + 1))) }
        var times: [TimelineState.Placed] = []
        for photo in photos where !times.contains(where: { abs($0.date.timeIntervalSince(photo.date)) < apart }) { times.append(photo) }
        guard times.count >= minPhotos else { return nil }
        return Picked(grain: days.count > 1 ? .moment : .time, photos: Array(times.prefix(rounds + 1)))
    }
}

// MARK: - Foto e indizio

public struct ClueState: Equatable, Sendable {
    public let photos: [String]
    public let narrator: String
    /// nil finché chi racconta non ha scelto la foto e scritto l'indizio.
    public let clue: String?
    public let answered: Int
    /// Alla fine: la foto giusta e chi ha scelto ognuna.
    public let right: Int?
    public let voters: [[String]]
}

/// "Foto e indizio": uno sceglie in segreto una foto e scrive una frase, chiara ma non troppo; gli altri indovinano quale.
final class ClueGame: TableGame {
    static let needed = 2
    static let photos = 8
    static let minPhotos = 4
    static let maxClue = 80
    private static let crowd = 3

    private let narrator: PartyHub.Participant
    private let photos: [String]
    private var clue: String?
    private var right = -1
    private var votes = ByPlayer<Int>()

    init(table: GameTable, narrator: PartyHub.Participant, photos: [String]) {
        self.narrator = narrator
        self.photos = Array(photos.prefix(Self.photos))
        super.init(table: table)
    }

    override var special: PartyHub.Participant? { narrator }

    override func waits(_ player: String) -> Bool { open && clue != nil && player != narrator.player && votes[player] == nil }

    override func finish(_ now: Date) -> Bool {
        guard clue != nil else { return false }
        let found = votes.entries.filter { $0.value == right }.map(\.player)
        // Indizio troppo facile o troppo oscuro: chi l'ha scritto non prende niente e gli altri si consolano. In
        // due soli non c'è via di mezzo, quindi basta farsi capire.
        if votes.count >= Self.crowd, found.isEmpty || found.count == votes.count {
            for player in votes.players { table.reward(player, 2) }
        } else if !found.isEmpty {
            table.reward(narrator.player, 4)
            for player in found { table.reward(player, 3) }
        }
        close()
        return true
    }

    override func handle(_ player: String, _ form: [String: String], _ now: Date) -> PartyPlay.Result {
        guard open else { return .closed }
        let chosen = form["target"].flatMap { Int($0) }.flatMap { photos.indices.contains($0) ? $0 : nil }
        switch form["command"] {
        case "clue":
            guard player == narrator.player, clue == nil else { return .closed }
            guard let text = GuestSender.clean(form["text"], maxLength: Self.maxClue), let chosen else { return .invalid }
            clue = text
            right = chosen
            voting = true
        case "vote":
            guard clue != nil, player != narrator.player else { return .closed }
            guard votes[player] != nil || votes.count < PartyPlay.maxPlayers else { return .closed }
            guard let chosen else { return .invalid }
            votes[player] = chosen
        default:
            return .closed
        }
        return .ok
    }

    override func phone(_ player: String, _ json: inout [String: Any], _ now: Date) -> String {
        json["count"] = photos.count
        if let clue { json["secret"] = clue }
        if let vote = votes[player] { json["voted"] = "\(vote)" }
        if revealed {
            json["answer"] = right + 1
            json["right"] = votes[player] == right
            json["found"] = votes.entries.filter { $0.value == right }.count
            json["votes"] = votes.count
        }
        if player == narrator.player { return clue == nil ? "clue" : "none" }
        return clue == nil ? "none" : "choice"
    }

    override func state() -> TableState {
        .clue(ClueState(
            photos: photos,
            narrator: narrator.name,
            clue: clue,
            answered: votes.count,
            right: revealed ? right : nil,
            voters: photos.indices.map { index in revealed ? votes.entries.filter { $0.value == index }.map { table.nameOf($0.player) } : [] }
        ))
    }
}

// MARK: - Finisci il fumetto

public struct ComicState: Equatable, Sendable {
    /// Tre foto: nelle prime due la battuta c'è già.
    public let photos: [String]
    public let opening: String
    public let middle: String
    /// Le battute finali tra cui si vota.
    public let options: [Choice]
    public let answered: Int
    public let best: Choice?
}

/// "Finisci il fumetto": tre foto della raccolta, due battute già scritte ("prima=seconda") e l'ultima la scrivono gli invitati.
final class ComicGame: TableGame {
    private struct Ballot: Equatable {
        let id: String
        let player: String
        let text: String
    }

    static let photos = 3
    private static let maxWriters = 200

    private let photos: [String]
    private let opening: String
    private let middle: String
    private var written = ByPlayer<String>()
    private var ballot: [Ballot] = []
    private var votes = ByPlayer<String>()
    private var best: Ballot?

    init(table: GameTable, photos: [String], line: String) {
        self.photos = photos
        (opening, middle) = Self.split(line)
        super.init(table: table)
    }

    /// Chi ha scritto l'unica battuta non può votarla: non lo si aspetta.
    override func waits(_ player: String) -> Bool {
        open && (voting ? votes[player] == nil && ballot.contains { $0.player != player } : written[player] == nil)
    }

    override func advance(_ now: Date) -> Bool {
        guard !voting, !revealed, !written.isEmpty else { return false }
        // Mescolate: l'ordine di arrivo farebbe capire chi le ha scritte.
        ballot = table.shuffled(written.entries).enumerated().map { Ballot(id: "\($0.offset)", player: $0.element.player, text: $0.element.value) }
        voting = true
        return true
    }

    override func finish(_ now: Date) -> Bool {
        guard voting else { return false }
        var most = 0
        for line in ballot {
            let count = votes.entries.filter { $0.value == line.id }.count
            if count > most { (best, most) = (line, count) }
        }
        if let best, let photo = photos.last {
            table.reward(best.player, 5)
            // La battuta resta sotto alla sua foto, nello slideshow e nel fumetto della festa.
            table.caption(photo, PartyPlay.Caption(text: best.text, name: table.nameOf(best.player)))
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
        guard let text = GuestSender.clean(form["text"], maxLength: PartyPlay.maxCaptionLength) else { return .invalid }
        let first = written[player] == nil
        if first, written.count >= Self.maxWriters { return .closed }
        written[player] = text
        if first { table.reward(player, 1) }
        return .ok
    }

    override func phone(_ player: String, _ json: inout [String: Any], _ now: Date) -> String {
        if let mine = written[player] { json["previous"] = mine }
        json["sent"] = written[player] != nil
        if revealed, let best {
            json["answer"] = best.text
            json["winner"] = table.nameOf(best.player)
            json["won"] = best.player == player
        }
        guard voting else {
            json["lines"] = [opening, middle]
            return "text"
        }
        json["options"] = Self.options(PartyPlay.ballot(for: player, ballot.filter { $0.player != player }).map { ($0.id, $0.text) })
        if let vote = votes[player] { json["voted"] = vote }
        return "choice"
    }

    private func choice(_ line: Ballot) -> Choice {
        Choice(
            id: line.id, text: line.text,
            author: revealed ? table.nameOf(line.player) : nil,
            voters: revealed ? votes.entries.filter { $0.value == line.id }.map { table.nameOf($0.player) } : [],
            right: revealed && line == best
        )
    }

    override func state() -> TableState {
        .comic(ComicState(
            photos: photos,
            opening: opening,
            middle: middle,
            options: ballot.map(choice),
            answered: voting || revealed ? votes.count : written.count,
            best: best.map(choice)
        ))
    }
}
