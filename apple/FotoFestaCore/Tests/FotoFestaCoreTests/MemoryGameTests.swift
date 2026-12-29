import XCTest
@testable import FotoFestaCore

final class MemoryGameTests: XCTestCase {
    private let photos = (0..<12).map { Photo(id: "foto-\($0)", title: "Foto \($0)", source: .bundled(fileName: "\($0).jpg")) }

    private func twin(_ game: MemoryGame, _ index: Int) -> Int {
        game.cards.indices.first { $0 != index && game.cards[$0].photo.id == game.cards[index].photo.id }!
    }

    private func stranger(_ game: MemoryGame, _ index: Int) -> Int {
        game.cards.indices.first { game.cards[$0].photo.id != game.cards[index].photo.id && !game.cards[$0].matched }!
    }

    private func play(_ game: inout MemoryGame, _ first: Int, _ second: Int) {
        XCTAssertFalse(game.reveal(first))
        XCTAssertTrue(game.reveal(second))
        game.settle()
    }

    private func finish(_ game: inout MemoryGame) {
        while let next = game.cards.indices.first(where: { !game.cards[$0].matched }) { play(&game, next, twin(game, next)) }
    }

    func testEveryLevelHasItsPairs() {
        for level in MemoryLevel.allCases {
            let game = MemoryGame(photos: photos, level: level, teams: false)
            XCTAssertEqual(game.cards.count, level.pairs * 2)
            XCTAssertEqual(game.cards.count % level.columns, 0)
            XCTAssertTrue(Dictionary(grouping: game.cards, by: \.photo.id).values.allSatisfy { $0.count == 2 })
        }
        XCTAssertEqual(MemoryGame.levels(photos: 3), [.easy])
        XCTAssertEqual(MemoryGame.levels(photos: 8), [.easy, .medium])
        XCTAssertEqual(MemoryGame.levels(photos: 9), [.easy, .medium, .hard])
        XCTAssertEqual(MemoryGame(photos: Array(photos.prefix(2)), level: .easy, teams: false).cards.count, 4)
    }

    func testPairsStayAndDifferentCardsTurnBack() {
        var game = MemoryGame(photos: photos, level: .easy, teams: false)
        XCTAssertTrue(game.fresh)
        play(&game, 0, stranger(game, 0))
        XCTAssertTrue(game.cards.allSatisfy { !$0.revealed && !$0.matched })
        XCTAssertFalse(game.fresh)
        play(&game, 0, twin(game, 0))
        XCTAssertTrue(game.cards[0].matched)
        XCTAssertEqual(game.moves, 2)
        finish(&game)
        XCTAssertTrue(game.complete)
        XCTAssertEqual(game.scores, [0, 0])
        XCTAssertNil(game.leader)
    }

    func testThirdCardAndOpenCardsDoNothing() {
        var game = MemoryGame(photos: photos, level: .easy, teams: false)
        XCTAssertFalse(game.reveal(0))
        XCTAssertFalse(game.reveal(0))
        XCTAssertFalse(game.reveal(99))
        game.settle()
        XCTAssertEqual(game.open, [0])
        XCTAssertTrue(game.reveal(stranger(game, 0)))
        XCTAssertFalse(game.reveal(game.cards.indices.first { !game.cards[$0].revealed }!))
        XCTAssertEqual(game.open.count, 2)
        XCTAssertEqual(game.moves, 1)
    }

    func testTeamsScoreAndPassTheTurn() {
        var game = MemoryGame(photos: photos, level: .easy, teams: true)
        play(&game, 0, twin(game, 0))
        XCTAssertEqual(game.scores, [1, 0])
        XCTAssertEqual(game.turn, 0)
        let next = game.cards.indices.first { !game.cards[$0].matched }!
        play(&game, next, stranger(game, next))
        XCTAssertEqual(game.turn, 1)
        finish(&game)
        XCTAssertEqual(game.scores, [1, 3])
        XCTAssertEqual(game.leader, 1)
    }
}
