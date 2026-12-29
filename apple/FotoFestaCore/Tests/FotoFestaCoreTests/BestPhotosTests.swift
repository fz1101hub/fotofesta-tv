import XCTest
@testable import FotoFestaCore

/// Stesse prove di `BestPhotosTest.kt`.
final class BestPhotosTests: XCTestCase {
    private let width = 320
    private let height = 240

    /// Numeri a caso sempre uguali a ogni prova.
    private struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    /// Una "foto" con forme a contrasto netto: rettangoli di colori diversi.
    private func scene(_ seed: UInt64, shift: Int = 0) -> [UInt8] {
        var dice = Dice(state: seed)
        var pixels = [UInt8](repeating: 128, count: width * height * 4)
        for _ in 0..<160 {
            let left = Int.random(in: -20..<width, using: &dice)
            let top = Int.random(in: -20..<height, using: &dice)
            let right = left + Int.random(in: 8..<60, using: &dice)
            let bottom = top + Int.random(in: 8..<60, using: &dice)
            let color = (0..<3).map { _ in UInt8.random(in: 0...255, using: &dice) }
            for y in max(top, 0)..<max(min(bottom, height), max(top, 0)) {
                for x in max(left + shift, 0)..<max(min(right + shift, width), max(left + shift, 0)) {
                    for channel in 0..<3 { pixels[(y * width + x) * 4 + channel] = color[channel] }
                }
            }
        }
        return pixels
    }

    /// Sfocatura: media su un quadrato, ripetuta. In orizzontale soltanto è una foto mossa.
    private func blur(_ pixels: [UInt8], _ radius: Int, vertical: Bool = true) -> [UInt8] {
        func pass(_ source: [UInt8], _ stepX: Int, _ stepY: Int) -> [UInt8] {
            var result = source
            for y in 0..<height {
                for x in 0..<width {
                    for channel in 0..<3 {
                        var sum = 0
                        for offset in -radius...radius {
                            let row = min(max(y + offset * stepY, 0), height - 1)
                            let column = min(max(x + offset * stepX, 0), width - 1)
                            sum += Int(source[(row * width + column) * 4 + channel])
                        }
                        result[(y * width + x) * 4 + channel] = UInt8(sum / (2 * radius + 1))
                    }
                }
            }
            return result
        }
        var result = pixels
        for _ in 0..<2 {
            result = pass(result, 1, 0)
            if vertical { result = pass(result, 0, 1) }
        }
        return result
    }

    private func shot(_ id: String, _ seconds: Double, _ pixels: [UInt8], reactions: Int = 0) -> BestPhotos.Shot {
        BestPhotos.Shot(id: id, receivedAt: Date(timeIntervalSince1970: seconds), reactions: reactions,
                        look: BestPhotos.look(rgba: pixels, width: width, height: height))
    }

    private func others(_ count: Int = 6) -> [BestPhotos.Shot] {
        (0..<count).map { shot("altra\($0)", 10_000 + Double($0) * 1_000, scene(100 + UInt64($0))) }
    }

    func testBlurredAndShakenPhotosAreSkippedSharpOnesStay() {
        let shots = others() + [shot("nitida", 0, scene(1)), shot("sfocata", 1_000, blur(scene(2), 4)),
                                shot("mossa", 2_000, blur(scene(3), 7, vertical: false))]
        XCTAssertEqual(BestPhotos.skipped(shots), ["sfocata", "mossa"])
    }

    func testABlurredBackgroundIsNotABlurredPhoto() {
        // Ritratto: nitido solo un quarto della foto, al centro.
        let sharp = scene(4)
        var portrait = blur(sharp, 5)
        for y in (height / 4)..<(height * 3 / 4) {
            for at in ((y * width + width / 4) * 4)..<((y * width + width * 3 / 4) * 4) { portrait[at] = sharp[at] }
        }
        XCTAssertEqual(BestPhotos.skipped(others() + [shot("ritratto", 0, portrait)]), [])
    }

    func testOfABurstOnlyTheBestStays() {
        let soft = blur(scene(5, shift: 1), 2)
        let burst = [shot("a", 0, scene(5)), shot("b", 2, scene(5, shift: 2)), shot("c", 4, soft)]
        let skipped = BestPhotos.skipped(others() + burst)
        XCTAssertEqual(skipped.count, 2)
        XCTAssertTrue(skipped.contains("c"))
        // Con una reazione resta quella votata, anche se meno nitida.
        let voted = [burst[0], burst[1], shot("c", 4, soft, reactions: 1)]
        XCTAssertEqual(BestPhotos.skipped(others() + voted), ["a", "b"])
    }

    func testTheSamePoseMuchLaterIsAnotherPhoto() {
        XCTAssertEqual(BestPhotos.skipped(others() + [shot("prima", 0, scene(6)), shot("dopo", 3_600, scene(6))]), [])
    }

    func testWithFewPhotosNothingIsSkipped() {
        XCTAssertEqual(BestPhotos.skipped([shot("sfocata", 0, blur(scene(7), 4))] + others(4)), [])
    }

    func testPlainAndTinyPicturesAreNotJudged() {
        let plain = [UInt8](repeating: 60, count: width * height * 4)
        XCTAssertNotNil(BestPhotos.look(rgba: plain, width: width, height: height))
        XCTAssertNil(BestPhotos.look(rgba: plain, width: width, height: height)?.sharpness)
        XCTAssertNil(BestPhotos.look(rgba: [UInt8](repeating: 0, count: 16), width: 2, height: 2)?.sharpness)
        XCTAssertNil(BestPhotos.look(rgba: [], width: 2, height: 2))
    }

    func testTheSlideshowSkipsThemButNeverStops() {
        for shuffle in [false, true] {
            let order = PlaybackOrder()
            order.reset(count: 6, shuffle: shuffle)
            order.skip = { $0 == 2 || $0 == 5 }
            var current = 0
            var seen = Set<Int>()
            for _ in 0..<40 {
                let expected = order.peekNext(after: current)
                current = order.next(after: current)
                if let expected { XCTAssertEqual(expected, current) }
                seen.insert(current)
            }
            XCTAssertEqual(seen, [0, 1, 3, 4])
            for _ in 0..<10 {
                current = order.previous(before: current)
                XCTAssertTrue([0, 1, 3, 4].contains(current))
            }
            order.skip = { _ in true }
            XCTAssertTrue((0..<6).contains(order.next(after: 0)))
        }
    }

    func testTheFilmUsesSkippedPhotosOnlyForGuestsWithoutOthers() {
        func photo(_ id: String, _ sender: String?, _ second: Double) -> RecapPlan.Photo {
            RecapPlan.Photo(id: id, sender: sender, receivedAt: Date(timeIntervalSince1970: second), reactions: 0)
        }
        let photos = [photo("a", "Giulia", 0), photo("b", "Giulia", 1), photo("c", "Marco", 2), photo("d", "Anna", 3)]
        XCTAssertEqual(Set(RecapPlan.withoutSkipped(photos, ["b", "c"]).map(\.id)), ["a", "c", "d"])
        XCTAssertEqual(RecapPlan.withoutSkipped(photos, ["a", "b"]).count, 3)
        XCTAssertEqual(RecapPlan.withoutSkipped(Array(photos.prefix(3)), ["b"]).count, 3)
    }
}
