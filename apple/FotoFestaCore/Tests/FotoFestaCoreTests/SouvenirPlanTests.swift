import FotoFestaCore
import XCTest

/// Fumetto e copertina: le stesse regole di `SouvenirPlanTest.kt`.
final class SouvenirPlanTests: XCTestCase {
    private struct Seeded: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state = state &+ 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    private func photos(_ count: Int, caption: (Int) -> String? = { _ in nil }) -> [SouvenirPlan.Photo] {
        (0..<count).map {
            SouvenirPlan.Photo(id: "p\($0)", sender: "Giulia", receivedAt: Date(timeIntervalSince1970: Double(count - $0)), reactions: $0, caption: caption($0))
        }
    }

    private let lines = (1...20).map { "Battuta \($0)" }
    private let narrations = ["Inizio", "Intanto", "Dopo", "Fine"]

    func testTheComicTellsTheEveningInOrderInsideThePageAndWithoutOverlaps() throws {
        for seed in 0..<200 {
            var random = Seeded(state: UInt64(seed))
            let pool = photos(3 + seed % 9)
            let panels = SouvenirPlan.comic(photos: pool, lines: lines, narrations: narrations, using: &random)
            XCTAssertTrue((SouvenirPlan.minComic...SouvenirPlan.maxComic).contains(panels.count))
            XCTAssertEqual(Set(panels.map(\.photoID)).count, panels.count, "ogni foto una volta")
            let times = panels.compactMap { panel in pool.first { $0.id == panel.photoID }?.receivedAt }
            XCTAssertEqual(times, times.sorted())
            XCTAssertEqual(Set(panels.compactMap(\.balloon)).count, panels.count, "ogni battuta una volta")
            XCTAssertEqual(panels.first?.narration, "Inizio")
            XCTAssertEqual(panels.last?.narration, "Fine")
            let page = CGRect(x: 0, y: 0.1, width: 1, height: 0.9)
            for (index, panel) in panels.enumerated() {
                XCTAssertTrue(page.contains(panel.box))
                XCTAssertTrue(panel.box.width > 0.25 && panel.box.height > 0.3, "vignetta troppo stretta")
                for other in panels.dropFirst(index + 1) { XCTAssertFalse(panel.box.intersects(other.box), "vignette sovrapposte") }
            }
        }
    }

    func testWinningCaptionsAlwaysEnterTheComicInTheirOwnBalloon() {
        let pool = photos(30) { $0 == 4 ? "Chi ha preso la torta?" : $0 == 9 ? " " : nil }
        for seed in 0..<50 {
            var random = Seeded(state: UInt64(seed))
            let panels = SouvenirPlan.comic(photos: pool, lines: lines, narrations: narrations, using: &random)
            XCTAssertEqual(panels.first { $0.photoID == "p4" }?.balloon, "Chi ha preso la torta?")
            XCTAssertFalse(panels.contains { ($0.balloon ?? "").trimmingCharacters(in: .whitespaces).isEmpty })
        }
        var random = Seeded(state: 1)
        XCTAssertTrue(SouvenirPlan.comic(photos: photos(2), lines: lines, narrations: narrations, using: &random).isEmpty, "troppo poche foto")
        // Senza battute né narrazioni la pagina resta, solo muta.
        XCTAssertTrue(SouvenirPlan.comic(photos: photos(4), lines: [], narrations: [], using: &random).allSatisfy { $0.balloon == nil && $0.narration == nil })
    }

    func testBlurryPhotosStayOutUnlessTheyAreNeeded() {
        let pool = photos(8)
        for seed in 0..<30 {
            var random = Seeded(state: UInt64(seed))
            XCTAssertFalse(SouvenirPlan.comic(photos: pool, lines: lines, narrations: narrations, skipped: ["p7", "p6"], using: &random).contains { ["p7", "p6"].contains($0.photoID) })
            XCTAssertNotEqual(SouvenirPlan.cover(photos: pool, skipped: ["p7"], using: &random)?.id, "p7")
        }
        var random = Seeded(state: 1)
        XCTAssertEqual(SouvenirPlan.comic(photos: photos(3), lines: lines, narrations: narrations, skipped: ["p0"], using: &random).count, 3)
    }

    func testTheCoverChangesPhotoAndNeverUsesTheSameLineTwice() throws {
        let pool = photos(12)
        var previous: String?
        var random = Seeded(state: 5)
        for _ in 0..<40 {
            let cover = try XCTUnwrap(SouvenirPlan.cover(photos: pool, previous: previous, using: &random))
            XCTAssertGreaterThanOrEqual(cover.reactions, 6, "una delle più amate")
            XCTAssertNotEqual(cover.id, previous)
            previous = cover.id
        }
        XCTAssertNotNil(SouvenirPlan.cover(photos: photos(1), previous: "p0", using: &random))
        XCTAssertNil(SouvenirPlan.cover(photos: [], using: &random))

        let named = ["{name} si racconta", "Il ballo di {name}", "{name}: la verità sulla torta"]
        let plain = ["Dieci modi per finire il buffet", "Speciale scarpe comode", "L'oroscopo del brindisi"]
        let titles = SouvenirPlan.coverLines(named: named, plain: plain, names: ["Giulia", " ", "Marco", "Giulia"], using: &random)
        XCTAssertEqual(Set(titles).count, SouvenirPlan.coverLineCount)
        XCTAssertEqual(titles.filter { $0.contains("Giulia") || $0.contains("Marco") }.count, 2, "due con un nome")
        XCTAssertFalse(titles.contains { $0.contains(SouvenirPlan.name) })
        XCTAssertEqual(Set(SouvenirPlan.coverLines(named: named, plain: plain, names: [], using: &random)), Set(plain), "nessun invitato, nessun nome")
    }
}
