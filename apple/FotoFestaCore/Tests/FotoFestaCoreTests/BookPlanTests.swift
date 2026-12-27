import FotoFestaCore
import XCTest

/// Fotolibro: le stesse regole di `BookPlanTest.kt` e `PdfBookTest.kt`.
final class BookPlanTests: XCTestCase {
    private let ratios: [CGFloat] = [4 / 3, 3 / 4, 16 / 9, 9 / 16, 1]

    private func photos(_ count: Int, seed: Int = 1, reactions: (Int) -> Int = { _ in 0 }) -> [BookPlan.Photo] {
        (0..<count).map { index -> BookPlan.Photo in
            let shape = (index * 7 + seed * 3 + index / 4) % 5
            let caption: String? = index % 7 == 3 ? "Didascalia \(index)" : nil
            return BookPlan.Photo(id: "p\(index)", sender: index % 3 == 0 ? nil : "Giulia", receivedAt: Date(timeIntervalSince1970: Double(index)),
                                  reactions: reactions(index), ratio: ratios[shape], caption: caption)
        }
    }

    private func quotes(_ count: Int) -> [BookPlan.Quote] { (0..<count).map { BookPlan.Quote(id: "q\($0)", text: "Dedica \($0)", name: nil) } }

    private func prints(_ pages: [BookPlan.Page]) -> [[BookPlan.Print]] {
        pages.compactMap { if case let .photos(prints) = $0 { prints } else { nil } }
    }

    private func groups(_ pages: [BookPlan.Page]) -> [[BookPlan.Quote]] {
        pages.compactMap { if case let .quotes(quotes) = $0 { quotes } else { nil } }
    }

    func testEveryPhotoAppearsOnceInOrderInsideThePageAndWithoutOverlaps() {
        let inside = CGRect(x: 129, y: 109, width: BookPlan.size.width - 258, height: BookPlan.size.height - 238)
        for count in 4...60 {
            let pages = BookPlan.pages(photos: photos(count, seed: count).shuffled(), quotes: quotes(count % 14))
            XCTAssertTrue(pages.count.isMultiple(of: 2))
            guard case .cover? = pages.first else { return XCTFail("copertina") }
            XCTAssertEqual(pages.last, .thanks)
            let all = prints(pages)
            XCTAssertEqual(all.joined().count, count)
            XCTAssertEqual(Set(all.joined().map(\.photo.id)).count, count)
            var latest = Date.distantPast
            for page in all {
                XCTAssertGreaterThan(page.map(\.photo.receivedAt).min() ?? .distantPast, latest)
                latest = page.map(\.photo.receivedAt).max() ?? latest
                XCTAssertLessThanOrEqual(page.count, 4)
                let strip = page.contains { $0.photo.caption != nil } ? BookPlan.captionStrip : page.contains { $0.photo.sender != nil } ? BookPlan.senderStrip : 0
                let cards = page.map { CGRect(x: $0.box.minX, y: $0.box.minY, width: $0.box.width, height: $0.box.height + strip) }
                for (index, print) in page.enumerated() {
                    XCTAssertTrue(inside.contains(cards[index]), "\(cards[index])")
                    let shown = print.box.width / print.box.height
                    XCTAssertGreaterThanOrEqual(min(shown / print.photo.ratio, print.photo.ratio / shown), 1 - BookPlan.maxCrop - 0.001)
                    for other in cards[(index + 1)...] { XCTAssertFalse(cards[index].insetBy(dx: 1, dy: 1).intersects(other)) }
                }
            }
        }
    }

    func testDedicationsAreAllThereSpreadAmongThePhotosAndNeverAlone() {
        let pages = BookPlan.pages(photos: photos(40), quotes: quotes(13))
        XCTAssertEqual(groups(pages).map(\.count), [4, 4, 5])
        XCTAssertEqual(Array(groups(pages).joined()), quotes(13))
        let places = pages.indices.filter { if case .quotes = pages[$0] { true } else { false } }
        XCTAssertTrue(zip(places, places.dropFirst()).allSatisfy { $1 - $0 > 2 } && places[0] > 1 && places[2] < pages.count - 2, "\(places)")
        // Solo le ultime, se sono tantissime.
        XCTAssertEqual(Array(groups(BookPlan.pages(photos: photos(10), quotes: quotes(100))).joined()), Array(quotes(100).suffix(BookPlan.maxQuotes)))
        for count in 1...6 {
            let boxes = BookPlan.quoteBoxes(count)
            XCTAssertEqual(boxes.count, count)
            XCTAssertTrue(boxes.allSatisfy { $0.minX >= 129 && $0.maxX <= BookPlan.size.width - 129 && $0.maxY <= BookPlan.size.height - 129 })
        }
    }

    func testTheMostLovedPhotoIsOnTheCoverAndGetsAPageOfItsOwn() {
        let pages = BookPlan.pages(photos: photos(30) { $0 == 11 ? 9 : 0 }, quotes: [])
        guard case let .cover(photo)? = pages.first else { return XCTFail("copertina") }
        XCTAssertEqual(photo.id, "p11")
        XCTAssertEqual(prints(pages).first { $0.contains { $0.photo.id == "p11" } }?.map(\.photo.id), ["p11"])
    }

    func testABigPartyKeepsTheBestPhotosAndAReasonableNumberOfPages() {
        let pages = BookPlan.pages(photos: photos(400) { $0 % 40 == 5 ? 3 : 0 }, quotes: [])
        let ids = Set(prints(pages).joined().map(\.photo.id))
        XCTAssertEqual(ids.count, BookPlan.maxPhotos)
        XCTAssertTrue((0..<400).filter { $0 % 40 == 5 || $0 % 7 == 3 }.allSatisfy { ids.contains("p\($0)") })
        // Anche le altre vengono da tutta la serata, non solo dall'inizio.
        XCTAssertGreaterThan(ids.compactMap { Int($0.dropFirst()) }.filter { $0 % 7 != 3 && $0 % 40 != 5 }.max() ?? 0, 380)
        XCTAssertTrue((40...70).contains(pages.count), "\(pages.count)")
        // Pagine diverse tra loro, non sempre la stessa griglia.
        XCTAssertGreaterThanOrEqual(Set(prints(pages).map(\.count)).count, 3)
    }

    func testAFewPhotosAreEnoughButNotLess() {
        XCTAssertTrue(BookPlan.pages(photos: photos(3), quotes: quotes(2)).isEmpty)
        let small = BookPlan.pages(photos: photos(4), quotes: [])
        XCTAssertGreaterThanOrEqual(small.count, 4)
        XCTAssertEqual(small, BookPlan.pages(photos: photos(4), quotes: []))
    }

    func testThePdfIndexPointsToEveryObjectAndThePagesHoldTheirPictures() throws {
        let pictures = [Data([0xFF, 0xD8, 1, 2, 3, 0xFF, 0xD9]), Data([0xFF, 0xD8, 9, 10, 13, 0, 0xFF, 0xD9])]
        var file = Data()
        let book = try PdfBook(title: "Festa di Zoë (18) 🎂") { file.append($0) }
        for picture in pictures { try book.page(picture, width: 2480, height: 1754) }
        try book.finish()
        let text = String(decoding: file, as: Unicode.ASCII.self)
        XCTAssertTrue(text.hasPrefix("%PDF-1.4\n") && text.hasSuffix("%%EOF\n"))
        func piece(_ offset: Int, _ length: Int) -> String { String(decoding: file[offset..<(offset + length)], as: UTF8.self) }
        let start = try XCTUnwrap(text.components(separatedBy: "startxref\n").last?.split(separator: "\n").first.flatMap { Int($0) })
        let lines = piece(start, file.count - start).components(separatedBy: "\n")
        XCTAssertEqual(Array(lines.prefix(3)), ["xref", "0 10", "0000000000 65535 f "])
        for number in 1...9 {
            let line = lines[2 + number]
            // Ogni riga dell'indice è lunga venti byte, a capo compreso.
            XCTAssertEqual(line.count, 19)
            let head = "\(number) 0 obj\n"
            XCTAssertEqual(piece(try XCTUnwrap(Int(line.prefix(10))), head.count), head)
        }
        XCTAssertEqual(book.pages.map { file.subdata(in: $0.offset..<($0.offset + $0.length)) }, pictures)
        for slice in book.pages { XCTAssertEqual(piece(slice.offset + slice.length, 10), "\nendstream") }
        XCTAssertTrue(text.contains("/Count 2/Kids[4 0 R 7 0 R]"))
        // Titolo con accenti, parentesi ed emoji.
        XCTAssertTrue(text.contains("/Title<FEFF004600650073007400610020006400690020005A006F00EB002000280031003800290020D83CDF82>"))
    }
}
