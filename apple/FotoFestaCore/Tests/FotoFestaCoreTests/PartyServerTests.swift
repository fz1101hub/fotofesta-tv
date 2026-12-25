import XCTest
@testable import FotoFestaCore

/// Il server della festa vero, su loopback: album, risposte grandi, limiti. Gira solo su macOS (Network).
final class PartyServerTests: XCTestCase {
    private final class Extras: PartyExtras {
        let photos: [Data]
        let photo = Data((0..<900_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })

        init(photos: Int) {
            self.photos = (0..<photos).map { Data(repeating: UInt8(truncatingIfNeeded: $0), count: 200_000) }
        }

        func doorPage() -> String { "ingresso" }
        func wallPage() -> String { "parete" }
        func wallState() -> String { "{}" }
        func wallPhoto(_ id: String) -> Data? { id == "grande" ? photo : nil }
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
