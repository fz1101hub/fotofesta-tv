import Foundation

/// Bingo della festa: ogni telefono ha una cartella diversa di nove cose da vedere ("qualcuno balla
/// scalzo") e le tocca quando succedono. Chi completa una riga, una colonna o una diagonale fa bingo;
/// chi le vede tutte fa tombola. Dura tutta la sera, anche mentre si fanno altri giochi.
///
/// È la stessa logica dell'app Android (`PartyBingo.kt`). Thread-safe.
public final class PartyBingo: @unchecked Sendable {
    /// Cartella di un invitato come la mostra la TV; `marks` sono le nove caselle, riga per riga.
    public struct Card: Equatable, Sendable {
        public let name: String
        public let marks: [Bool]
        public let line: Bool
        public let full: Bool
    }

    public struct State: Equatable, Sendable {
        public let cards: [Card]
        public let finished: Bool
    }

    /// Bingo o tombola appena fatti: la TV li annuncia una volta sola.
    public struct News: Equatable, Sendable {
        public let name: String
        public let full: Bool
    }

    public static let side = 3
    public static let cells = side * side
    public static let maxCellLength = 60
    public static let markGap: TimeInterval = 4
    /// Righe, colonne e diagonali.
    public static let lines: [[Int]] = {
        let range = 0..<side
        return range.map { row in range.map { row * side + $0 } }
            + range.map { column in range.map { $0 * side + column } }
            + [range.map { $0 * side + $0 }, range.map { $0 * side + side - 1 - $0 }]
    }()

    private final class Sheet {
        let cells: [Int]
        let order: Int
        var marks = Array(repeating: false, count: PartyBingo.cells)
        var name = PhoneGame.defaultName
        var lineRank = 0
        var fullRank = 0
        var lastMark = Date.distantPast

        init(cells: [Int], order: Int) {
            self.cells = cells
            self.order = order
        }

        /// Prima le tombole, poi i bingo (nell'ordine in cui sono arrivati), poi le più piene.
        var rank: (Int, Int, Int, Int) {
            (fullRank > 0 ? fullRank : .max, lineRank > 0 ? lineRank : .max, -marks.filter { $0 }.count, order)
        }
    }

    private let now: @Sendable () -> Date
    private let random: @Sendable (Int) -> Int
    private let lock = NSLock()
    private var pool: [String] = []
    private var sheets: [String: Sheet] = [:]
    private var news: [News] = []
    private var lineCount = 0
    private var fullCount = 0
    private var finished = false

    public init(now: @escaping @Sendable () -> Date = { Date() }, random: @escaping @Sendable (Int) -> Int = { Int.random(in: 0..<$0) }) {
        self.now = now
        self.random = random
    }

    /// Nuovo bingo con le cose da vedere `things`; false se non bastano per una cartella.
    @discardableResult
    public func start(_ things: [String]) -> Bool {
        var seen: Set<String> = []
        let clean = things.compactMap { GuestSender.clean($0, maxLength: Self.maxCellLength) }.filter { seen.insert($0).inserted }
        guard clean.count >= Self.cells else { return false }
        lock.withLock {
            clearLocked()
            pool = clean
        }
        return true
    }

    /// Fine del gioco: le cartelle non cambiano più e la TV mostra la classifica.
    public func finish() {
        lock.withLock { if !pool.isEmpty { finished = true } }
    }

    public func stop() {
        lock.withLock { clearLocked() }
    }

    private func clearLocked() {
        pool = []
        sheets = [:]
        news = []
        lineCount = 0
        fullCount = 0
        finished = false
    }

    /// Cartelle con almeno una casella, dalla migliore.
    public func state() -> State? {
        lock.withLock {
            guard !pool.isEmpty else { return nil }
            let cards = sheets.values.filter { $0.marks.contains(true) }
                .sorted { $0.rank < $1.rank }
                .map { Card(name: $0.name, marks: $0.marks, line: $0.lineRank > 0, full: $0.fullRank > 0) }
            return State(cards: cards, finished: finished)
        }
    }

    /// Bingo e tombole non ancora annunciati; chi li legge li annuncia.
    public func takeNews() -> [News] {
        lock.withLock {
            defer { news = [] }
            return news
        }
    }

    /// Il telefono `player` segna (o toglie) la casella `cell`. Tra una casella e l'altra passa qualche
    /// secondo: chi le tocca tutte di fila non sta guardando la festa.
    func mark(_ player: String, cell: Int, name: String) -> (result: PartyPlay.Result, coins: Int) {
        lock.withLock {
            guard !pool.isEmpty, !finished else { return (.closed, 0) }
            guard (0..<Self.cells).contains(cell), let sheet = sheetLocked(player) else { return (.invalid, 0) }
            sheet.name = name
            if sheet.marks[cell] {
                sheet.marks[cell] = false
                return (.ok, 0)
            }
            let time = now()
            guard time.timeIntervalSince(sheet.lastMark) >= Self.markGap else { return (.rateLimited, 0) }
            sheet.lastMark = time
            sheet.marks[cell] = true
            var coins = 0
            // Bingo e tombola valgono una volta sola, anche togliendo e rimettendo una casella.
            if sheet.fullRank == 0, !sheet.marks.contains(false) {
                fullCount += 1
                sheet.fullRank = fullCount
                coins = fullCount == 1 ? 10 : 5
                news.append(News(name: name, full: true))
            } else if sheet.lineRank == 0, Self.lines.contains(where: { line in line.allSatisfy { sheet.marks[$0] } }) {
                lineCount += 1
                sheet.lineRank = lineCount
                coins = lineCount == 1 ? 5 : 3
                news.append(News(name: name, full: false))
            }
            return (coins > 0 ? .correct : .ok, coins)
        }
    }

    /// Cartella del telefono `player`, creata la prima volta che la chiede; nil se non si gioca.
    func phoneJSON(_ player: String) -> [String: Any]? {
        lock.withLock {
            guard !pool.isEmpty, let sheet = sheetLocked(player) else { return nil }
            return [
                "cells": sheet.cells.map { pool[$0] },
                "marks": sheet.marks,
                "line": sheet.lineRank > 0,
                "full": sheet.fullRank > 0,
                "finished": finished,
            ]
        }
    }

    private func sheetLocked(_ player: String) -> Sheet? {
        if let sheet = sheets[player] { return sheet }
        guard !finished, sheets.count < PartyPlay.maxPlayers else { return nil }
        // Nove cose diverse a caso tra tutte.
        var indices = Array(pool.indices)
        for index in 0..<Self.cells {
            let left = indices.count - index
            indices.swapAt(index, index + min(max(random(left), 0), left - 1))
        }
        let sheet = Sheet(cells: Array(indices.prefix(Self.cells)), order: sheets.count)
        sheets[player] = sheet
        return sheet
    }
}
