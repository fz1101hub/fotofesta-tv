import Foundation

/// Tombola: la TV estrae i numeri da 1 a 90 e ogni telefono ha da una a tre cartelle, che si coprono da
/// sole. Ambo, terno, quaterna, cinquina e tombola li controlla la TV: vince la prima cartella che ci
/// arriva, o tutte quelle che ci arrivano con lo stesso numero. Resta aperta anche se si cambia schermata.
///
/// È la stessa logica dell'app Android (`PartyTombola.kt`). Thread-safe.
public final class PartyTombola: @unchecked Sendable {
    /// I premi in ordine: `count` numeri sulla stessa riga; per la tombola tutta la cartella.
    public enum Prize: String, CaseIterable, Sendable {
        case ambo, terno, quaterna, cinquina, tombola

        public var count: Int {
            switch self {
            case .ambo: 2
            case .terno: 3
            case .quaterna: 4
            case .cinquina: 5
            case .tombola: PartyTombola.numbersPerCard
            }
        }

        public var coins: Int { self == .tombola ? 10 : count }
    }

    /// Premio vinto, con il numero che lo ha deciso e chi ce l'ha fatta.
    public struct Win: Equatable, Sendable {
        public let prize: Prize
        public let number: Int
        public let names: [String]
    }

    public struct State: Equatable, Sendable {
        /// Numeri estratti, dal primo all'ultimo.
        public let drawn: [Int]
        public let wins: [Win]
        /// Telefoni e cartelle in gioco.
        public let players: Int
        public let cards: Int
        /// Premio in palio; nil quando la tombola è stata fatta.
        public let next: Prize?
        public var finished: Bool { next == nil }
    }

    /// Un'estrazione: il numero, il premio che ha fatto vincere (se c'è) e i telefoni che l'hanno vinto.
    public struct Draw: Equatable, Sendable {
        public let number: Int
        public let win: Win?
        public let winners: [String]
    }

    public static let numbers = 90
    public static let rows = 3
    public static let columns = 9
    public static let numbersPerCard = 15
    public static let maxCards = 3
    private static let perRow = 5
    private static let lateTries = 60

    /// Una cartella: 27 caselle, riga per riga; 0 è una casella vuota.
    private struct Card {
        let cells: [Int]

        func has(_ prize: Prize, _ drawn: Set<Int>) -> Bool {
            let rows = (0..<PartyTombola.rows).map { row in
                cells[row * PartyTombola.columns..<(row + 1) * PartyTombola.columns].filter { $0 > 0 }
            }
            if prize == .tombola { return rows.allSatisfy { $0.allSatisfy(drawn.contains) } }
            return rows.contains { row in row.filter(drawn.contains).count >= prize.count }
        }
    }

    private final class Seat {
        let order: Int
        var cards: [Card]
        var name = PhoneGame.defaultName
        var won: [Prize] = []

        init(order: Int, cards: [Card]) {
            self.order = order
            self.cards = cards
        }
    }

    private let random: @Sendable (Int) -> Int
    private let lock = NSLock()
    private var bag: [Int] = []
    private var drawn: [Int] = []
    private var seats: [String: Seat] = [:]
    private var wins: [Win] = []
    private var active = false
    private var caller: (@Sendable (Int) -> TombolaCalls.Call?)?

    public init(random: @escaping @Sendable (Int) -> Int = { Int.random(in: 0..<$0) }) {
        self.random = random
    }

    /// Come si chiama un numero, da scrivere sui telefoni accanto all'ultimo uscito.
    public func setCaller(_ caller: @escaping @Sendable (Int) -> TombolaCalls.Call?) {
        lock.withLock { self.caller = caller }
    }

    /// Nuova partita: numeri rimescolati e cartelle nuove; chi ne aveva più di una le ritrova nello stesso numero.
    public func start() {
        lock.withLock {
            let wanted = seats.mapValues { (order: $0.order, count: $0.cards.count) }
            clearLocked()
            active = true
            bag = Self.shuffled(Array(1...Self.numbers), random)
            for (player, seat) in wanted { seats[player] = Seat(order: seat.order, cards: (0..<seat.count).map { _ in newCard() }) }
        }
    }

    public func stop() {
        lock.withLock { clearLocked() }
    }

    private func clearLocked() {
        active = false
        bag = []
        drawn = []
        seats = [:]
        wins = []
    }

    public func state() -> State? {
        lock.withLock {
            guard active else { return nil }
            return State(drawn: drawn, wins: wins, players: seats.count, cards: seats.values.reduce(0) { $0 + $1.cards.count }, next: nextPrizeLocked())
        }
    }

    private func nextPrizeLocked() -> Prize? { wins.count < Prize.allCases.count ? Prize.allCases[wins.count] : nil }

    /// Estrae un numero; nil se non si gioca, se la tombola è stata fatta o se nessuno ha una cartella.
    func draw() -> Draw? {
        lock.withLock {
            guard active, let prize = nextPrizeLocked(), !seats.isEmpty, !bag.isEmpty else { return nil }
            let number = bag.removeFirst()
            drawn.append(number)
            let out = Set(drawn)
            let winners = seats.filter { _, seat in seat.cards.contains { $0.has(prize, out) } }.sorted { $0.value.order < $1.value.order }
            guard !winners.isEmpty else { return Draw(number: number, win: nil, winners: []) }
            for (_, seat) in winners { seat.won.append(prize) }
            let win = Win(prize: prize, number: number, names: winners.map(\.value.name))
            wins.append(win)
            return Draw(number: number, win: win, winners: winners.map(\.key))
        }
    }

    /// Il telefono `player` gioca con `count` cartelle: si sceglie solo prima del primo numero.
    func choose(_ player: String, name: String, count: Int) -> PartyPlay.Result {
        lock.withLock {
            guard active, drawn.isEmpty else { return .closed }
            guard (1...Self.maxCards).contains(count) else { return .invalid }
            guard let seat = seatLocked(player) else { return .closed }
            seat.name = name
            if seat.cards.count > count { seat.cards.removeLast(seat.cards.count - count) }
            while seat.cards.count < count { seat.cards.append(newCard()) }
            return .ok
        }
    }

    /// Le cartelle del telefono `player`, date la prima volta che le chiede; nil se non si gioca.
    func phoneJSON(_ player: String, name: String) -> [String: Any]? {
        lock.withLock {
            guard active else { return nil }
            let seat = seatLocked(player)
            seat?.name = name
            let next = nextPrizeLocked()
            var json: [String: Any] = [
                "cards": (seat?.cards ?? []).map(\.cells),
                "drawn": drawn,
                "wins": wins.map { ["prize": $0.prize.rawValue, "names": $0.names] as [String: Any] },
                "won": (seat?.won ?? []).map(\.rawValue),
                "finished": next == nil,
                "choose": drawn.isEmpty,
            ]
            if let next {
                json["next"] = next.rawValue
                json["count"] = next.count
            }
            if let last = drawn.last, let call = caller?(last) {
                if let name = call.name { json["call"] = name }
                if let meaning = call.meaning { json["meaning"] = meaning }
            }
            return json
        }
    }

    /// Il posto di `player`: si entra finché nessuno ha vinto l'ambo, con una cartella che non lo abbia già.
    private func seatLocked(_ player: String) -> Seat? {
        if let seat = seats[player] { return seat }
        guard active, wins.isEmpty, seats.count < PartyPlay.maxPlayers else { return nil }
        let out = Set(drawn)
        for _ in 0..<Self.lateTries {
            let card = newCard()
            guard !card.has(.ambo, out) else { continue }
            let seat = Seat(order: seats.count, cards: [card])
            seats[player] = seat
            return seat
        }
        return nil
    }

    private func newCard() -> Card { Card(cells: Self.newCard(random)) }

    /// Numeri della colonna `column`: 1–9, 10–19 … 80–90.
    public static func numbers(inColumn column: Int) -> ClosedRange<Int> {
        switch column {
        case 0: 1...9
        case columns - 1: 80...numbers
        default: column * 10...column * 10 + 9
        }
    }

    /// Una cartella come quelle di carta: tre righe da nove caselle, cinque numeri per riga, almeno uno
    /// per colonna e in ordine dall'alto in basso.
    static func newCard(_ random: (Int) -> Int) -> [Int] {
        // Un numero per colonna, più altri sei dove c'è posto.
        var counts = Array(repeating: 1, count: columns)
        for _ in 0..<numbersPerCard - columns {
            let free = counts.indices.filter { counts[$0] < rows }
            counts[free[pick(free.count, random)]] += 1
        }
        var left = Array(repeating: perRow, count: rows)
        var cells = Array(repeating: 0, count: rows * columns)
        // Prima le colonne più piene, ognuna sulle righe con più posti liberi: così tornano sempre cinque per riga.
        for column in fullestFirst(counts, random) {
            let chosen = fullestFirst(left, random).prefix(counts[column]).sorted()
            let numbers = shuffled(Array(numbers(inColumn: column)), random).prefix(counts[column]).sorted()
            for (index, row) in chosen.enumerated() {
                cells[row * columns + column] = numbers[index]
                left[row] -= 1
            }
        }
        return cells
    }

    /// Gli indici di `values` dal valore più alto, a caso tra quelli uguali.
    private static func fullestFirst(_ values: [Int], _ random: (Int) -> Int) -> [Int] {
        shuffled(Array(values.indices), random).enumerated()
            .sorted { (values[$1.element], $0.offset) < (values[$0.element], $1.offset) }
            .map(\.element)
    }

    private static func pick(_ count: Int, _ random: (Int) -> Int) -> Int { min(max(random(count), 0), count - 1) }

    private static func shuffled(_ values: [Int], _ random: (Int) -> Int) -> [Int] {
        var values = values
        for index in values.indices.dropLast() { values.swapAt(index, index + pick(values.count - index, random)) }
        return values
    }
}
