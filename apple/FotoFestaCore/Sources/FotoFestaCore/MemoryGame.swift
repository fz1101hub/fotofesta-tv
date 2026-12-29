import Foundation

/// Livelli di "Trova la coppia": quante coppie e quante carte per riga.
public enum MemoryLevel: String, CaseIterable, Sendable {
    case easy, medium, hard

    public var pairs: Int {
        switch self {
        case .easy: 4
        case .medium: 6
        case .hard: 9
        }
    }

    public var columns: Int { self == .hard ? 6 : 4 }
}

/// "Trova la coppia": le carte e di chi è il turno. In due squadre chi trova una coppia segna un punto e gioca
/// ancora, chi sbaglia passa la mano. La stessa logica è nell'app Android (`MemoryGame.kt`).
public struct MemoryGame: Sendable {
    public struct Card: Identifiable, Sendable {
        public let id: Int
        public let photo: Photo
        public fileprivate(set) var revealed = false
        public fileprivate(set) var matched = false
    }

    public private(set) var cards: [Card]
    public let columns: Int
    public let teams: Bool
    public private(set) var moves = 0
    public private(set) var turn = 0
    public private(set) var scores = [0, 0]

    public init(photos: [Photo], level: MemoryLevel, teams: Bool) {
        let chosen = photos.shuffled().prefix(level.pairs)
        cards = (chosen + chosen).shuffled().enumerated().map { Card(id: $0.offset, photo: $0.element) }
        columns = level.columns
        self.teams = teams
    }

    /// I livelli che si possono fare con `photos` foto; il primo sempre, anche con qualche coppia in meno.
    public static func levels(photos: Int) -> [MemoryLevel] { MemoryLevel.allCases.filter { $0 == .easy || photos >= $0.pairs } }

    public var complete: Bool { !cards.isEmpty && cards.allSatisfy(\.matched) }

    /// Le carte girate e non ancora abbinate: con due si aspetta un attimo e poi si chiama `settle`.
    public var open: [Int] { cards.indices.filter { cards[$0].revealed && !cards[$0].matched } }

    /// Partita non ancora cominciata: si possono cambiare livello e squadre.
    public var fresh: Bool { moves == 0 && open.isEmpty }

    /// Le due carte girate sono uguali?
    public var pair: Bool {
        let open = open
        return open.count == 2 && cards[open[0]].photo.id == cards[open[1]].photo.id
    }

    /// La squadra in testa a partita finita; nil se è pari.
    public var leader: Int? { scores[0] == scores[1] ? nil : scores[0] > scores[1] ? 0 : 1 }

    /// Gira la carta `index`; vero se con questa sono due.
    public mutating func reveal(_ index: Int) -> Bool {
        guard cards.indices.contains(index), !cards[index].revealed, !cards[index].matched, open.count < 2 else { return false }
        cards[index].revealed = true
        guard open.count == 2 else { return false }
        moves += 1
        return true
    }

    /// Due carte uguali restano scoperte, due diverse si coprono di nuovo.
    public mutating func settle() {
        let shown = open
        guard shown.count == 2 else { return }
        let same = pair
        for index in shown {
            if same { cards[index].matched = true } else { cards[index].revealed = false }
        }
        guard teams else { return }
        if same { scores[turn] += 1 } else { turn = 1 - turn }
    }
}
