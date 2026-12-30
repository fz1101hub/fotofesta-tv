import XCTest
@testable import FotoFestaCore

/// Stessi casi di `SurpriseCalendarTest.kt`.
final class SurpriseCalendarTests: XCTestCase {
    private func day(_ year: Int, _ month: Int, _ day: Int) -> CalendarDay { CalendarDay(year: year, month: month, day: day) }

    private func advent(opened: [Int] = []) -> SurpriseCalendar {
        var calendar = SurpriseCalendar(occasion: .advent, title: "", lastDay: day(2026, 12, 24), boxes: 24)
        for number in opened { calendar.boxes[number - 1].opened = true }
        return calendar
    }

    func testDaysAreCountedWithoutTimeZones() throws {
        XCTAssertEqual(day(1970, 1, 1).number, 0)
        XCTAssertEqual((day(2026, 12, 31) + 1).iso, "2027-01-01")
        XCTAssertEqual((day(2028, 3, 1) - 1).iso, "2028-02-29")
        XCTAssertEqual(day(2026, 12, 24).year, 2026)
        // Le 23:30 del 7 a Roma sono ancora il 7, anche se a Greenwich manca poco e a Tokyo è già l'8.
        let evening = Date(timeIntervalSince1970: TimeInterval(day(2026, 12, 7).number) * 86_400 + 22.5 * 3600)
        XCTAssertEqual(CalendarDay(evening, timeZone: try XCTUnwrap(TimeZone(identifier: "Europe/Rome"))), day(2026, 12, 7))
        XCTAssertEqual(CalendarDay(evening, timeZone: try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))), day(2026, 12, 8))
        XCTAssertEqual(CalendarDay(day(2026, 12, 24).date), day(2026, 12, 24))
    }

    func testOneBoxADayUntilTheLast() {
        let calendar = advent()
        XCTAssertEqual(calendar.firstDay, day(2026, 12, 1))
        XCTAssertEqual(calendar.day(of: 24), day(2026, 12, 24))
        let eighth = day(2026, 12, 8)
        XCTAssertTrue(calendar.canOpen(8, on: eighth))
        XCTAssertFalse(calendar.canOpen(9, on: eighth))
        // I giorni saltati restano da aprire.
        XCTAssertEqual(calendar.waiting(on: eighth), Array(1...8))
        XCTAssertEqual(calendar.upcoming(after: eighth), 9)
        XCTAssertTrue(calendar.waiting(on: day(2026, 11, 30)).isEmpty)
        XCTAssertNil(calendar.upcoming(after: day(2026, 12, 24)))
    }

    func testTheFocusGoesToTodayThenToTheOldOnesThenToTheNext() {
        let eighth = day(2026, 12, 8)
        XCTAssertEqual(advent().focus(on: eighth), 8)
        XCTAssertEqual(advent(opened: [1, 2, 8]).focus(on: eighth), 3)
        XCTAssertEqual(advent(opened: Array(1...8)).focus(on: eighth), 9)
        XCTAssertEqual(advent(opened: Array(1...24)).focus(on: eighth), 24)
        XCTAssertTrue(advent(opened: Array(1...24)).isFinished)
    }

    func testChangingThePlanKeepsWhatIsInTheBoxes() {
        let photo = SurpriseCalendar.Media(file: "a.jpg", reference: nil, video: false, origin: "id")
        var calendar = advent()
        calendar.boxes[4].media = photo
        calendar.boxes[4].chosen = true
        calendar.boxes[4].note = "Ciao"
        let shorter = calendar.replanned(occasion: .trip, title: "Lisbona", lastDay: day(2027, 3, 1), boxes: 7)
        XCTAssertEqual(shorter.boxes.count, 7)
        XCTAssertEqual(shorter.box(5)?.media, photo)
        XCTAssertEqual(shorter.box(5)?.note, "Ciao")
        XCTAssertEqual(shorter.firstDay, day(2027, 2, 23))
        XCTAssertEqual(calendar.replanned(occasion: .other, title: "", lastDay: day(2027, 3, 1), boxes: 90).boxes.count, 31)
        XCTAssertEqual(calendar.replanned(occasion: .other, title: "", lastDay: day(2027, 3, 1), boxes: 0).boxes.count, 1)
    }

    /// L'aspetto segue l'occasione finché non se ne sceglie un altro a mano.
    func testTheLookFollowsTheOccasion() {
        XCTAssertEqual(CalendarOccasion.allCases.map(\.theme), CalendarTheme.allCases)
        let calendar = SurpriseCalendar(occasion: .birth, title: "", lastDay: day(2027, 3, 1), boxes: 21)
        XCTAssertNil(calendar.theme)
        XCTAssertEqual(calendar.look, .birth)
        XCTAssertEqual(calendar.replanned(occasion: .holiday, title: "", lastDay: day(2027, 3, 1), boxes: 14).look, .holiday)
        let chosen = calendar.replanned(occasion: .holiday, title: "", lastDay: day(2027, 3, 1), boxes: 14, theme: .classic)
        XCTAssertEqual(chosen.look, .classic)
        XCTAssertEqual(chosen.replanned(occasion: .trip, title: "", lastDay: day(2027, 3, 1), boxes: 14).look, .trip)
    }

    func testHalloweenEndsOnTheThirtyFirstOfOctober() {
        XCTAssertEqual(CalendarOccasion.halloween.suggestedLastDay(from: day(2026, 10, 31)), day(2026, 10, 31))
        XCTAssertEqual(CalendarOccasion.halloween.suggestedLastDay(from: day(2026, 11, 1)), day(2027, 10, 31))
        XCTAssertEqual(CalendarOccasion.birth.suggestedLastDay(from: day(2026, 11, 1)), day(2026, 11, 22))
    }

    /// Ogni tema ha i suoi colori, tutti chiari quanto basta per scriverci sopra in scuro.
    func testEveryThemeHasItsOwnReadableColors() {
        XCTAssertEqual(Set(CalendarTheme.allCases.map(\.party.colors)).count, CalendarTheme.allCases.count)
        for theme in CalendarTheme.allCases {
            XCTAssertEqual(theme.party.colors.count, 3)
            XCTAssertEqual(theme.party.symbols.count, 4)
            for color in theme.party.colors {
                let channels = [16, 8, 0].map { shift -> Double in
                    let value = Double((color >> UInt32(shift)) & 255) / 255
                    return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
                }
                let luminance = 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
                // Il testo delle caselle è 0x14171F, con luminanza circa 0,0085.
                XCTAssertGreaterThan((luminance + 0.05) / 0.0585, 4.5, "\(theme): \(String(color, radix: 16))")
            }
        }
    }

    func testSuggestedDays() {
        XCTAssertEqual(CalendarOccasion.advent.suggestedLastDay(from: day(2026, 11, 20)), day(2026, 12, 24))
        XCTAssertEqual(CalendarOccasion.advent.suggestedLastDay(from: day(2026, 12, 24)), day(2026, 12, 24))
        XCTAssertEqual(CalendarOccasion.advent.suggestedLastDay(from: day(2026, 12, 29)), day(2027, 12, 24))
        // Sette caselle: la prima domani, l'ultima tra una settimana.
        XCTAssertEqual(CalendarOccasion.birthday.suggestedLastDay(from: day(2026, 6, 1)), day(2026, 6, 8))
    }

    func testTheGridIsAlwaysFullEnough() {
        for count in 1...31 {
            let columns = SurpriseCalendar.columns(count)
            let rows = (count + columns - 1) / columns
            XCTAssertTrue((1...8).contains(columns) && rows <= 4, "\(count) caselle: \(columns) colonne, \(rows) righe")
        }
        XCTAssertEqual(SurpriseCalendar.columns(24), 8)
        XCTAssertEqual(SurpriseCalendar.columns(7), 4)
    }

    // MARK: - Pesca a caso

    private func photo(_ id: String, video: Bool = false) -> Photo {
        Photo(id: id, title: id, source: .bundled(fileName: id), isVideo: video)
    }

    /// Impronta diversa per ogni numero, abbastanza da non sembrare la stessa foto.
    private func look(_ seed: UInt64, sharpness: Float = 1) -> BestPhotos.Look {
        var value = seed &* 0x9E37_79B9_7F4A_7C15 &+ 0x1234_5678_9ABC_DEF1
        func next() -> UInt64 {
            value ^= value << 13
            value ^= value >> 7
            value ^= value << 17
            return value
        }
        let print = (0..<4).map { _ in next() }.last ?? 0
        return BestPhotos.Look(sharpness: sharpness, print: print, colors: (0..<48).map { _ in Int(next() % 256) })
    }

    private final class Discarded: @unchecked Sendable { var ids: [String] = [] }

    private func draw(
        _ photos: [Photo], _ looks: [String: BestPhotos.Look], boxes: Int, used: Set<String> = [],
        discarded: Discarded = Discarded(), broken: Set<String> = []
    ) -> SurpriseDraw<String> {
        SurpriseDraw(photos, used: used, boxes: boxes, load: { photo in
            broken.contains(photo.id) ? nil : .init(photo: photo, look: looks[photo.id], content: photo.id)
        }, discard: { discarded.ids.append($0) })
    }

    private func take(_ count: Int, from draw: SurpriseDraw<String>) async throws -> [Photo] {
        var drawn: [Photo] = []
        for _ in 0..<count {
            let loaded = await draw.draw()
            drawn.append(try XCTUnwrap(loaded).photo)
        }
        return drawn
    }

    func testDrawsDifferentPhotosWithoutBlurredOrRepeatedOnes() async throws {
        let good = (1...10).map { photo("buona\($0)") }
        var looks = Dictionary(uniqueKeysWithValues: good.enumerated().map { ($1.id, look(UInt64($0))) })
        looks["mossa"] = look(50, sharpness: 0.1)
        looks["gemella"] = look(0)
        let discarded = Discarded()
        let draw = draw(good + [photo("mossa"), photo("gemella"), photo("rotta")], looks, boxes: 10, discarded: discarded, broken: ["rotta"])
        let drawn = try await take(10, from: draw).map(\.id)
        XCTAssertEqual(Set(drawn).count, 10)
        XCTAssertFalse(drawn.contains("mossa"))
        XCTAssertFalse(drawn.contains("rotta"))
        // Delle due quasi uguali ne esce una sola.
        XCTAssertEqual(drawn.filter { $0 == "gemella" || $0 == "buona1" }.count, 1)
        XCTAssertTrue(discarded.ids.allSatisfy { !drawn.contains($0) })
    }

    func testASmallCollectionStartsAgain() async throws {
        let looks = ["a": look(1), "b": look(2), "mossa": look(3, sharpness: 0.1)]
        let draw = draw([photo("a"), photo("b"), photo("mossa")], looks, boxes: 7)
        let drawn = try await take(6, from: draw).map(\.id)
        XCTAssertEqual(Set(drawn.prefix(2)), ["a", "b"])
        XCTAssertEqual(drawn[2], "mossa")
        XCTAssertEqual(Set(drawn.dropFirst(3)), ["a", "b", "mossa"])
    }

    func testNotTooManyVideosAndNoneAlreadyInside() async throws {
        let photos = (1...20).map { photo("video\($0)", video: true) } + (1...20).map { photo("foto\($0)") }
        let looks = Dictionary(uniqueKeysWithValues: (1...20).map { ("foto\($0)", look(UInt64($0))) })
        let drawn = try await take(12, from: draw(photos, looks, boxes: 12, used: ["foto1", "foto2"]))
        XCTAssertLessThanOrEqual(drawn.filter(\.isVideo).count, 4)
        XCTAssertFalse(drawn.contains { $0.id == "foto1" || $0.id == "foto2" })
    }

    func testACollectionThatDoesNotAnswerIsNotTriedToTheEnd() async {
        let tries = Discarded()
        let draw = SurpriseDraw<String>((1...500).map { photo("nas\($0)") }, used: [], boxes: 24, load: { photo in
            tries.ids.append(photo.id)
            return nil
        })
        let first = await draw.draw()
        let second = await draw.draw()
        XCTAssertNil(first)
        XCTAssertNil(second)
        XCTAssertLessThanOrEqual(tries.ids.count, 12)
    }
}
