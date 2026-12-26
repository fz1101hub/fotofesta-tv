import XCTest
@testable import FotoFestaCore

/// Video ricordo: scelta delle foto, musica e intervalli chiesti dal lettore del telefono. Stesse prove
/// di `RecapPlanTest.kt` e `RecapMusicTest.kt`.
final class RecapTests: XCTestCase {
    private func photo(_ index: Int, _ sender: String? = nil, _ reactions: Int = 0) -> RecapPlan.Photo {
        RecapPlan.Photo(id: String(format: "p%03d", index), sender: sender, receivedAt: Date(timeIntervalSince1970: Double(index)), reactions: reactions)
    }

    private func quotes(_ count: Int) -> [RecapPlan.Quote] {
        (0..<count).map { RecapPlan.Quote(id: "q\($0)", text: "Auguri \($0)", name: "Giulia") }
    }

    private func isPicture(_ scene: RecapPlan.Scene) -> Bool { if case .picture = scene { return true } else { return false } }
    private func isDedication(_ scene: RecapPlan.Scene) -> Bool { if case .dedication = scene { return true } else { return false } }

    func testAFullPartyFitsTheChosenLength() {
        let photos = (0..<300).map { photo($0, "Invitato \($0 % 40)", $0 % 5) }
        for length in RecapPlan.Length.allCases {
            let scenes = RecapPlan.scenes(photos: photos, quotes: quotes(30), names: ["Giulia"], length: length)
            let milliseconds = RecapPlan.milliseconds(scenes)
            XCTAssertLessThanOrEqual(milliseconds, length.seconds * 1000)
            XCTAssertGreaterThan(milliseconds, length.seconds * 1000 - 3_000)
            XCTAssertEqual(scenes.filter(isDedication).count, length.quotes)
        }
    }

    func testFewPhotosAreAllThereAndTheFilmIsShorter() {
        let scenes = RecapPlan.scenes(photos: (0..<3).map { photo($0) }, quotes: [], names: [], length: .long)
        XCTAssertEqual(scenes.filter(isPicture).count, 3)
        XCTAssertEqual(scenes.first, .title)
        XCTAssertEqual(scenes.last, .thanks([]))
    }

    func testMostVotedAreAlwaysInAndOrderIsByArrival() {
        let photos = (0..<100).map { photo($0, "Giulia", $0 == 13 || $0 == 77 ? 9 : 0) }
        let chosen = RecapPlan.choose(photos, room: 10)
        XCTAssertEqual(chosen.count, 10)
        XCTAssertTrue(chosen.contains(photos[13]) && chosen.contains(photos[77]))
        XCTAssertEqual(chosen.map(\.receivedAt), chosen.map(\.receivedAt).sorted())
    }

    func testWhoSentOnePhotoIsNotLeftOut() {
        let photos = (0..<100).map { photo($0, "Giulia", 3) } + [photo(200, "Marco"), photo(201, " marco "), photo(202, "Sara")]
        let chosen = RecapPlan.choose(photos, room: 12)
        XCTAssertEqual(chosen.count, 12)
        XCTAssertTrue(chosen.contains { $0.person == "marco" })
        XCTAssertTrue(chosen.contains { $0.person == "sara" })
    }

    func testQuotesSitBetweenPhotosNeverTwoInARow() {
        let scenes = RecapPlan.scenes(photos: (0..<8).map { photo($0) }, quotes: quotes(3), names: [], length: .short)
        let places = scenes.indices.filter { isDedication(scenes[$0]) }
        XCTAssertEqual(places.count, 3)
        for place in places {
            XCTAssertTrue(isPicture(scenes[place - 1]) && isPicture(scenes[place + 1]))
        }
    }

    func testThankedNamesDoNotRepeat() {
        let scenes = RecapPlan.scenes(photos: (0..<3).map { photo($0) }, quotes: [], names: ["Giulia", " giulia", "", "Marco"], length: .short)
        XCTAssertEqual(scenes.last, .thanks(["Giulia", "Marco"]))
    }

    func testMusicLastsAsLongAsTheFilmAndDoesNotClipOrClick() {
        var music = RecapMusic(milliseconds: 21_700, rate: 22_050)
        var samples: [Int16] = []
        while let bar = music.next() { samples += bar }
        XCTAssertEqual(samples.count, 21_700 * 22_050 / 1000)
        XCTAssertLessThan(abs(Int(samples[0])), 100)
        XCTAssertLessThan(abs(Int(samples[samples.count - 1])), 100)
        var peak = 0
        var jump = 0
        for index in 1..<samples.count {
            peak = max(peak, abs(Int(samples[index])))
            jump = max(jump, abs(Int(samples[index]) - Int(samples[index - 1])))
        }
        XCTAssertTrue((6_000...32_000).contains(peak), "\(peak)")
        XCTAssertLessThan(jump, 6_000)
    }

    func testThePlayerAsksForPartsOfTheFilm() {
        XCTAssertEqual(GuestUploadServer.byteRange(nil, size: 10, chunk: 4), 0..<10)
        XCTAssertEqual(GuestUploadServer.byteRange("bytes=2-5", size: 10, chunk: 100), 2..<6)
        XCTAssertEqual(GuestUploadServer.byteRange("bytes=2-500", size: 10, chunk: 100), 2..<10)
        XCTAssertEqual(GuestUploadServer.byteRange("bytes=4-", size: 10, chunk: 4), 4..<8)
        XCTAssertEqual(GuestUploadServer.byteRange("bytes=-3", size: 10, chunk: 100), 7..<10)
        XCTAssertNil(GuestUploadServer.byteRange("bytes=10-", size: 10, chunk: 4))
        XCTAssertNil(GuestUploadServer.byteRange("bytes=5-2", size: 10, chunk: 4))
        XCTAssertNil(GuestUploadServer.byteRange("bytes=-0", size: 10, chunk: 4))
        XCTAssertNil(GuestUploadServer.byteRange("bytes=0-1", size: 0, chunk: 4))
        // Più intervalli insieme, o altre unità: si manda il file intero, come permette HTTP.
        XCTAssertEqual(GuestUploadServer.byteRange("bytes=0-1,4-5", size: 10, chunk: 4), 0..<10)
    }
}
