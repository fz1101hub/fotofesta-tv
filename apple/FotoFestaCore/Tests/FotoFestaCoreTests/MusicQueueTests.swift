import XCTest
@testable import FotoFestaCore

final class MusicQueueTests: XCTestCase {
    private let songs = (0..<5).map { URL(fileURLWithPath: "/musica/\($0).mp3") }

    func testInOrderAndThenFromTheStart() {
        let queue = MusicQueue(songs, shuffle: false)
        XCTAssertEqual((0..<7).map { _ in queue.next() }, songs + [songs[0], songs[1]])
    }

    func testShuffledEverySongPlaysOncePerRound() {
        let queue = MusicQueue(songs, shuffle: true)
        XCTAssertEqual(Set((0..<5).compactMap { _ in queue.next() }), Set(songs))
    }

    func testBrokenSongsAreSkippedAndWithNoneLeftItStops() {
        let queue = MusicQueue(songs, shuffle: false)
        XCTAssertEqual(queue.next(), songs[0])
        queue.markBroken()
        XCTAssertEqual(queue.next(), songs[1])
        XCTAssertEqual((0..<4).map { _ in queue.next() }, [songs[2], songs[3], songs[4], songs[1]])
        for _ in 0..<4 {
            queue.markBroken()
            _ = queue.next()
        }
        XCTAssertNil(queue.next())
        XCTAssertNil(MusicQueue([], shuffle: true).next())
    }

    func testChangingTheOrderKeepsTheCurrentSong() {
        let queue = MusicQueue(songs, shuffle: false)
        _ = queue.next()
        _ = queue.next()
        queue.setShuffle(true)
        queue.setShuffle(false)
        XCTAssertEqual(queue.next(), songs[2])
    }

    func testFoldersGiveTheirAudioFilesByName() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("musica-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("Balli"), withIntermediateDirectories: true)
        for name in ["10 Fine.mp3", "2 Inizio.M4A", "copertina.jpg", "Balli/1 Lento.flac", ".nascosto.mp3", "protetto.m4p"] {
            try Data([1]).write(to: folder.appendingPathComponent(name))
        }
        let single = folder.appendingPathComponent("10 Fine.mp3")
        XCTAssertEqual(MusicQueue.tracks(in: [folder]).map(\.lastPathComponent), ["2 Inizio.M4A", "10 Fine.mp3", "1 Lento.flac"])
        XCTAssertEqual(MusicQueue.tracks(in: [single, folder.appendingPathComponent("copertina.jpg"), folder.appendingPathComponent("manca.mp3")]), [single])
    }
}
