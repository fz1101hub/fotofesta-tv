import XCTest
@testable import FotoFestaCore

/// Il server della festa vero, su loopback: album, risposte grandi, limiti. Gira solo su macOS (Network).
final class PartyServerTests: XCTestCase {
    private final class Extras: PartyExtras, @unchecked Sendable {
        let photos: [Data]
        let photo = Data((0..<900_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })

        init(photos: Int) {
            self.photos = (0..<photos).map { Data(repeating: UInt8(truncatingIfNeeded: $0), count: 200_000) }
        }

        func doorPage() -> String { "ingresso" }
        func wallPage() -> String { "parete" }
        func wallState() -> String { "{}" }
        func wallPhoto(_ id: String) -> Data? { id == "grande" ? photo : nil }
        var film: URL?
        func recapPage() -> String { "video ricordo" }
        func recapVideo() -> URL? { film }
        var souvenir: Data?
        func souvenirPage() -> String { "ricordo in carta" }
        func souvenirImage() -> Data? { souvenir }
        var book: URL?
        func bookPage() -> String { "fotolibro" }
        func bookFile() -> URL? { book }
        func bookCover() -> Data? { book == nil ? nil : Data("copertina".utf8) }
        func album() -> [ZipStream.Entry]? {
            photos.enumerated().map { index, data in ZipStream.Entry(name: "foto-\(index).jpg") { data } }
        }
    }

    private let session = URLSession(configuration: .ephemeral)

    private func start(_ extras: Extras, hub: PartyHub? = nil) async throws -> (GuestUploadServer, String) {
        let server = GuestUploadServer(key: "chiave", page: { "pagina" }, onFailure: {}, hub: hub, extras: extras)
        let port = try await server.start(host: "127.0.0.1", preferredPort: 0)
        return (server, "http://127.0.0.1:\(port)")
    }

    private func get(_ url: String, method: String = "GET") async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: URL(string: url)!)
        request.httpMethod = method
        let (data, response) = try await session.data(for: request)
        return (data, try XCTUnwrap(response as? HTTPURLResponse))
    }

    func testPhonesDownloadTheAlbumTogetherWhileThePartyGoesOn() async throws {
        let extras = Extras(photos: 40)
        let (server, base) = try await start(extras)
        defer { server.stop() }
        async let first = get(base + "/party/album.zip?k=chiave")
        async let second = get(base + "/party/album.zip?k=chiave")
        let (page, pageResponse) = try await get(base + "/wall?k=chiave")
        XCTAssertEqual(pageResponse.statusCode, 200)
        XCTAssertEqual(String(decoding: page, as: UTF8.self), "parete")
        let (a, b) = try await (first, second)
        XCTAssertEqual(a.1.statusCode, 200)
        XCTAssertEqual(a.0, b.0)
        XCTAssertEqual(a.0.prefix(2), Data("PK".utf8))
        XCTAssertEqual(a.1.value(forHTTPHeaderField: "Content-Length"), String(a.0.count))
        // 40 foto da 200 000 byte più le intestazioni dell'archivio.
        XCTAssertGreaterThan(a.0.count, 8_000_000)
        let (head, headResponse) = try await get(base + "/party/album.zip?k=chiave", method: "HEAD")
        XCTAssertEqual(headResponse.statusCode, 200)
        XCTAssertTrue(head.isEmpty)
    }

    func testPhonesWatchAndDownloadThePartyFilm() async throws {
        let extras = Extras(photos: 0)
        let (server, base) = try await start(extras)
        defer { server.stop() }
        let missing = try await get(base + "/party/recap.mp4?k=chiave")
        XCTAssertEqual(missing.1.statusCode, 404)
        let film = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        let content = Data((0..<700_000).map { UInt8(truncatingIfNeeded: $0 &* 7) })
        try content.write(to: film)
        defer { try? FileManager.default.removeItem(at: film) }
        extras.film = film
        let page = try await get(base + "/recap?k=chiave")
        XCTAssertEqual(String(decoding: page.0, as: UTF8.self), "video ricordo")
        let refused = try await get(base + "/party/recap.mp4")
        XCTAssertEqual(refused.1.statusCode, 401)
        let whole = try await get(base + "/party/recap.mp4?dl=1&k=chiave")
        XCTAssertEqual(whole.1.statusCode, 200)
        XCTAssertEqual(whole.0, content)
        XCTAssertTrue(whole.1.value(forHTTPHeaderField: "Content-Disposition")?.contains("FotoFesta.mp4") ?? false)
        // Il lettore del telefono (Safari per primo) chiede il video a pezzi.
        var request = URLRequest(url: URL(string: base + "/party/recap.mp4?k=chiave")!)
        request.setValue("bytes=300000-600000", forHTTPHeaderField: "Range")
        let (part, response) = try await session.data(for: request)
        let partial = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(partial.statusCode, 206)
        XCTAssertEqual(part, content[300_000...600_000])
        XCTAssertEqual(partial.value(forHTTPHeaderField: "Content-Range"), "bytes 300000-600000/700000")
        let (head, headResponse) = try await get(base + "/party/recap.mp4?dl=1&k=chiave", method: "HEAD")
        XCTAssertEqual(headResponse.statusCode, 200)
        XCTAssertTrue(head.isEmpty)
        // Il file è della TV: mandarlo non lo cancella.
        XCTAssertTrue(FileManager.default.fileExists(atPath: film.path))
    }

    func testPhonesSaveTheComicOrTheCover() async throws {
        let extras = Extras(photos: 0)
        let (server, base) = try await start(extras)
        defer { server.stop() }
        let page = try await get(base + "/souvenir?k=chiave")
        XCTAssertEqual(String(decoding: page.0, as: UTF8.self), "ricordo in carta")
        let expired = try await get(base + "/souvenir?k=sbagliata")
        XCTAssertEqual(expired.1.statusCode, 403)
        let missing = try await get(base + "/party/souvenir.jpg?k=chiave")
        XCTAssertEqual(missing.1.statusCode, 404)
        extras.souvenir = Data("immagine".utf8)
        let refused = try await get(base + "/party/souvenir.jpg")
        XCTAssertEqual(refused.1.statusCode, 401)
        let shown = try await get(base + "/party/souvenir.jpg?k=chiave")
        XCTAssertEqual(shown.0, extras.souvenir)
        XCTAssertEqual(shown.1.value(forHTTPHeaderField: "Content-Type"), "image/jpeg")
        XCTAssertEqual(shown.1.value(forHTTPHeaderField: "Cache-Control"), "no-store")
        XCTAssertNil(shown.1.value(forHTTPHeaderField: "Content-Disposition"))
        let saved = try await get(base + "/party/souvenir.jpg?dl=1&k=chiave")
        XCTAssertTrue(saved.1.value(forHTTPHeaderField: "Content-Disposition")?.contains("FotoFesta.jpg") ?? false)
        let (head, headResponse) = try await get(base + "/party/souvenir.jpg?k=chiave", method: "HEAD")
        XCTAssertEqual(headResponse.statusCode, 200)
        XCTAssertTrue(head.isEmpty)
    }

    func testPhonesDownloadThePhotoBook() async throws {
        let extras = Extras(photos: 0)
        let (server, base) = try await start(extras)
        defer { server.stop() }
        let page = try await get(base + "/book?k=chiave")
        XCTAssertEqual(String(decoding: page.0, as: UTF8.self), "fotolibro")
        let expired = try await get(base + "/book?k=sbagliata")
        XCTAssertEqual(expired.1.statusCode, 403)
        for path in ["/party/book.pdf", "/party/book.jpg"] {
            let missing = try await get(base + path + "?k=chiave")
            XCTAssertEqual(missing.1.statusCode, 404)
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
        try Data("%PDF-1.4 libro".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        extras.book = file
        for path in ["/party/book.pdf", "/party/book.jpg"] {
            let refused = try await get(base + path)
            XCTAssertEqual(refused.1.statusCode, 401)
        }
        let opened = try await get(base + "/party/book.pdf?k=chiave")
        XCTAssertEqual(String(decoding: opened.0, as: UTF8.self), "%PDF-1.4 libro")
        XCTAssertEqual(opened.1.value(forHTTPHeaderField: "Content-Type"), "application/pdf")
        XCTAssertEqual(opened.1.value(forHTTPHeaderField: "Cache-Control"), "no-store")
        XCTAssertNil(opened.1.value(forHTTPHeaderField: "Content-Disposition"))
        let saved = try await get(base + "/party/book.pdf?dl=1&k=chiave")
        XCTAssertTrue(saved.1.value(forHTTPHeaderField: "Content-Disposition")?.contains("FotoFesta.pdf") ?? false)
        let cover = try await get(base + "/party/book.jpg?k=chiave")
        XCTAssertEqual(String(decoding: cover.0, as: UTF8.self), "copertina")
    }

    func testABigPhotoArrivesWholeAndIsCachedOnce() async throws {
        let extras = Extras(photos: 0)
        let (server, base) = try await start(extras)
        defer { server.stop() }
        let (data, response) = try await get(base + "/wall/photo?k=chiave&id=grande")
        XCTAssertEqual(response.statusCode, 200)
        XCTAssertEqual(data, extras.photo)
        XCTAssertFalse(response.value(forHTTPHeaderField: "Cache-Control")?.contains("no-store") ?? true)
    }

    func testOneAddressCannotFillTheGuestbookChangingName() async throws {
        let hub = PartyHub()
        let (server, base) = try await start(Extras(photos: 0), hub: hub)
        defer { server.stop() }
        var last = 0
        for index in 0...GuestUploadServer.maxTextsPerMinute {
            var request = URLRequest(url: URL(string: base + "/party/action")!)
            request.httpMethod = "POST"
            request.setValue("chiave", forHTTPHeaderField: "X-FotoFesta-Key")
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data("type=message&player=telefono-\(1000 + index)&text=Auguri".utf8)
            let (_, response) = try await session.data(for: request)
            last = (response as? HTTPURLResponse)?.statusCode ?? 0
            if index < GuestUploadServer.maxTextsPerMinute { XCTAssertEqual(last, 200) }
        }
        XCTAssertEqual(last, 429)
        XCTAssertEqual(hub.approvedMessages().count, GuestUploadServer.maxTextsPerMinute)
    }
}
