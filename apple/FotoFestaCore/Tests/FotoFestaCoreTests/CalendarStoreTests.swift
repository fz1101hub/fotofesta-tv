import XCTest
@testable import FotoFestaCore

/// Stessi casi di `CalendarStoreTest.kt` e `CalendarPageServerTest.kt`.
final class CalendarStoreTests: XCTestCase {
    private let suite = "calendar-tests-\(UUID().uuidString)"
    private lazy var defaults = UserDefaults(suiteName: suite)!
    private lazy var root = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
    private var directory: URL { root.appendingPathComponent("calendario", isDirectory: true) }
    private let last = CalendarDay(year: 2026, month: 12, day: 24)

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    private func store(maxBytes: Int = 1_000_000, free: Int = 1_000_000_000) -> CalendarStore {
        CalendarStore(directory: directory, defaults: defaults, maxBytes: maxBytes, freeSpace: { free })
    }

    private func photo(_ store: CalendarStore, _ text: String = "foto") throws -> URL {
        let file = store.newFile(video: false)
        try Data(text.utf8).write(to: file)
        return file
    }

    private func text(_ url: URL?) -> String? { url.flatMap { try? Data(contentsOf: $0) }.map { String(decoding: $0, as: UTF8.self) } }

    private var files: [String] { (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [] }

    func testTheCalendarSurvivesARestart() throws {
        let store = store()
        XCTAssertNil(store.calendar)
        store.plan(occasion: .advent, title: "  Il nostro\nAvvento ", lastDay: last, boxes: 24)
        XCTAssertTrue(store.put(3, file: try photo(store), video: false, origin: "usb:1", chosen: true))
        store.setNote(3, "  Ricordi  la neve? ")
        XCTAssertTrue(store.put(4, reference: .google(mediaID: "media-4"), video: true, origin: "google:4", chosen: false))
        store.open(4)
        let again = self.store()
        XCTAssertEqual(again.calendar, store.calendar)
        let calendar = try XCTUnwrap(again.calendar)
        XCTAssertEqual(calendar.title, "Il nostro Avvento")
        XCTAssertEqual(calendar.lastDay, last)
        XCTAssertEqual(calendar.box(3)?.note, "Ricordi la neve?")
        XCTAssertEqual(text(again.file(try XCTUnwrap(calendar.box(3)?.media))), "foto")
        XCTAssertEqual(calendar.box(4)?.media?.reference, .google(mediaID: "media-4"))
        XCTAssertEqual(calendar.box(4)?.opened, true)
    }

    /// L'aspetto scelto resta; quello di una versione più nuova vale come automatico, senza perdere il calendario.
    func testTheChosenLookSurvivesARestart() throws {
        let store = store()
        store.plan(occasion: .birthday, title: "", lastDay: last, boxes: 7, theme: .holiday)
        XCTAssertEqual(self.store().calendar?.look, .holiday)
        store.plan(occasion: .birthday, title: "", lastDay: last, boxes: 7)
        XCTAssertNil(self.store().calendar?.theme)
        XCTAssertEqual(self.store().calendar?.look, .birthday)
        let calendar = SurpriseCalendar(occasion: .trip, title: "", lastDay: last, boxes: 2, theme: .halloween)
        let newer = String(decoding: try JSONEncoder().encode(calendar), as: UTF8.self).replacingOccurrences(of: "halloween", with: "carnival")
        XCTAssertEqual(try JSONDecoder().decode(SurpriseCalendar.self, from: Data(newer.utf8)).look, .trip)
        // I calendari salvati prima dei temi.
        let older = newer.replacingOccurrences(of: #"\,?"themeKey":"carnival""#, with: "", options: .regularExpression)
        XCTAssertFalse(older.contains("themeKey"))
        let fixed = older.replacingOccurrences(of: "{,", with: "{")
        XCTAssertEqual(try JSONDecoder().decode(SurpriseCalendar.self, from: Data(fixed.utf8)).look, .trip)
    }

    func testASurpriseNeverReplacesAChoice() throws {
        let store = store()
        store.plan(occasion: .birthday, title: "", lastDay: last, boxes: 7)
        XCTAssertTrue(store.put(1, file: try photo(store, "scelta"), video: false, origin: nil, chosen: true))
        XCTAssertFalse(store.put(1, file: try photo(store, "sorpresa"), video: false, origin: "x", chosen: false))
        XCTAssertFalse(store.put(1, reference: .google(mediaID: "m"), video: false, origin: "x", chosen: false))
        XCTAssertFalse(store.put(8, file: try photo(store, "fuori"), video: false, origin: nil, chosen: true))
        XCTAssertEqual(files.count, 1)
        XCTAssertEqual(text(store.file(try XCTUnwrap(store.calendar?.box(1)?.media))), "scelta")
    }

    func testFilesLeaveWithTheirBox() throws {
        let store = store()
        store.plan(occasion: .other, title: "", lastDay: last, boxes: 5)
        let video = store.newFile(video: true)
        try Data("video".utf8).write(to: video)
        store.put(5, file: video, video: true, origin: nil, chosen: true, poster: try photo(store, "fotogramma"))
        XCTAssertEqual(text(store.picture(try XCTUnwrap(store.calendar?.box(5)?.media))), "fotogramma")
        store.put(1, file: try photo(store, "a"), video: false, origin: "a", chosen: false)
        store.put(2, file: try photo(store, "b"), video: false, origin: "b", chosen: false)
        store.open(2)
        XCTAssertEqual(files.count, 4)
        // Pescare di nuovo lascia stare le caselle aperte e quelle scelte.
        store.emptySurprises()
        XCTAssertEqual(files.count, 3)
        XCTAssertNil(store.calendar?.box(1)?.media)
        XCTAssertNotNil(store.calendar?.box(2)?.media)
        store.empty(5)
        XCTAssertEqual(store.calendar?.box(5)?.chosen, false)
        XCTAssertEqual(files.count, 1)
        // Meno caselle: quello che c'era in quelle tolte se ne va.
        store.plan(occasion: .other, title: "", lastDay: last, boxes: 1)
        XCTAssertTrue(files.isEmpty)
        store.delete()
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
        XCTAssertNil(self.store().calendar)
    }

    func testTheRoomIsWhatIsLeftForTheCalendar() throws {
        let store = store(maxBytes: 10_000)
        store.plan(occasion: .other, title: "", lastDay: last, boxes: 5)
        XCTAssertEqual(store.room(), 10_000)
        store.put(1, file: try photo(store, "0123456789"), video: false, origin: nil, chosen: true)
        XCTAssertEqual(store.room(), 9_990)
        XCTAssertEqual(self.store(free: 30).room(), 10)
    }

    /// tvOS può svuotare la cache: le caselle restano, senza la loro foto.
    func testBoxesOutliveTheirFiles() throws {
        let store = store()
        store.plan(occasion: .other, title: "", lastDay: last, boxes: 5)
        store.put(1, file: try photo(store), video: false, origin: nil, chosen: true)
        store.setNote(1, "Ciao")
        try FileManager.default.removeItem(at: directory)
        let again = self.store()
        let media = try XCTUnwrap(again.calendar?.box(1)?.media)
        XCTAssertNil(again.file(media))
        XCTAssertEqual(again.calendar?.box(1)?.note, "Ciao")
        XCTAssertTrue(again.put(2, file: try photo(again), video: false, origin: nil, chosen: false))
    }

    func testDamagedDataStartsFromScratchWithoutEscapingTheFolder() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let outside = root.appendingPathComponent("importante.jpg")
        try Data("x".utf8).write(to: outside)
        var calendar = SurpriseCalendar(occasion: .advent, title: "", lastDay: last, boxes: 1)
        calendar.boxes[0].media = .init(file: "../importante.jpg", reference: nil, video: false, origin: nil)
        defaults.set(try JSONEncoder().encode(calendar), forKey: "surpriseCalendar")
        let store = store()
        XCTAssertNil(store.file(try XCTUnwrap(store.calendar?.box(1)?.media)))
        store.empty(1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: outside.path))
        defaults.set(Data("{rotto".utf8), forKey: "surpriseCalendar")
        XCTAssertNil(self.store().calendar)
    }

    // MARK: - Pagina per il telefono

    private struct Reply {
        let status: Int
        let type: String
        let body: Data
        var text: String { String(decoding: body, as: UTF8.self) }
        var object: [String: Any] { (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:] }
    }

    private let session = URLSession(configuration: .ephemeral)

    private func openPage(_ store: CalendarStore) async throws -> (pages: CalendarPages, base: String) {
        let pages = CalendarPages(key: "chiave", store: store, maxSide: 2560, page: { "<html>pagina</html>" }, title: { "Avvento" })
        let url = try await pages.start(host: "127.0.0.1")
        XCTAssertTrue(url.hasSuffix("/?k=chiave"), url)
        return (pages, String(url.prefix { $0 != "?" }))
    }

    private func send(_ url: String, post body: Data? = nil) async throws -> Reply {
        var request = URLRequest(url: try XCTUnwrap(URL(string: url)))
        if let body {
            request.httpMethod = "POST"
            request.httpBody = body
        }
        let (data, response) = try await session.data(for: request)
        let http = try XCTUnwrap(response as? HTTPURLResponse)
        return Reply(status: http.statusCode, type: http.value(forHTTPHeaderField: "Content-Type") ?? "", body: data)
    }

    private func jpeg(_ size: Int) -> Data { Data([0xFF, 0xD8, 0xFF]) + Data(repeating: 7, count: size - 3) }

    private func media(_ base: String, _ number: Int, _ bytes: Data, at: Int = 0, total: Int? = nil, id: String = "invio0001", kind: String = "photo") async throws -> Reply {
        try await send("\(base)media?k=chiave&n=\(number)&kind=\(kind)&id=\(id)&at=\(at)&total=\(total ?? bytes.count)", post: bytes)
    }

    private func planned() -> CalendarStore {
        let store = store(maxBytes: 400_000)
        store.plan(occasion: .advent, title: "", lastDay: last, boxes: 24)
        return store
    }

    func testOnlyWithTheKeyAndWithoutSpoilers() async throws {
        let store = planned()
        let (pages, base) = try await openPage(store)
        defer { pages.stop() }
        let page = try await send(base + "?k=chiave")
        XCTAssertEqual(page.status, 200)
        XCTAssertEqual(page.text, "<html>pagina</html>")
        let wrong = try await send(base + "?k=altra").status
        XCTAssertEqual(wrong, 403)
        let without = try await send(base + "state").status
        XCTAssertEqual(without, 403)
        for (number, chosen) in [(2, false), (3, true)] {
            let file = store.newFile(video: false)
            try jpeg(10).write(to: file)
            store.put(number, file: file, video: false, origin: "usb:\(number)", chosen: chosen)
        }
        let state = try await send(base + "state?k=chiave").object
        XCTAssertEqual(state["title"] as? String, "Avvento")
        XCTAssertEqual(state["maxSide"] as? Int, 2560)
        let boxes = try XCTUnwrap(state["boxes"] as? [[String: Any]])
        XCTAssertEqual(boxes.count, 24)
        XCTAssertEqual(boxes[0]["day"] as? String, "2026-12-01")
        // La sorpresa già pescata non si distingue da una casella vuota, nemmeno chiedendo la foto.
        XCTAssertEqual(boxes[1]["kind"] as? String, "surprise")
        XCTAssertEqual(boxes[1]["picture"] as? Bool, false)
        let hidden = try await send(base + "photo?k=chiave&n=2").status
        XCTAssertEqual(hidden, 404)
        XCTAssertEqual(boxes[2]["kind"] as? String, "photo")
        let shown = try await send(base + "photo?k=chiave&n=3")
        XCTAssertEqual(shown.type, "image/jpeg")
        XCTAssertEqual(shown.body, jpeg(10))
    }

    func testAPhotoArrivesInPieces() async throws {
        let store = planned()
        let (pages, base) = try await openPage(store)
        defer { pages.stop() }
        let photo = jpeg(3000)
        let first = try await media(base, 5, photo[0..<1000], at: 0, total: 3000).text
        XCTAssertTrue(first.contains("more"), first)
        let second = try await media(base, 5, photo[1000..<2000], at: 1000, total: 3000).text
        XCTAssertTrue(second.contains("2000"), second)
        // La risposta si è persa e il telefono rimanda lo stesso pezzo.
        let again = try await media(base, 5, photo[1000..<2000], at: 1000, total: 3000).text
        XCTAssertTrue(again.contains("2000"), again)
        let jump = try await media(base, 5, photo[2500..<3000], at: 2500, total: 3000).status
        XCTAssertEqual(jump, 409)
        let end = try await media(base, 5, photo[2000..<3000], at: 2000, total: 3000).text
        XCTAssertTrue(end.contains("ok"), end)
        let box = try XCTUnwrap(store.calendar?.box(5))
        XCTAssertTrue(box.chosen)
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(store.file(try XCTUnwrap(box.media)))), photo)
    }

    func testWhatCannotGoInTheCalendarIsRefused() async throws {
        let store = planned()
        let (pages, base) = try await openPage(store)
        defer { pages.stop() }
        let text = try await media(base, 1, Data("ciao a tutti".utf8)).status
        XCTAssertEqual(text, 415)
        let notVideo = try await media(base, 1, jpeg(100), id: "invio0002", kind: "video").status
        XCTAssertEqual(notVideo, 415)
        let full = try await media(base, 1, jpeg(100), total: 500_000, id: "invio0003").status
        XCTAssertEqual(full, 507)
        let big = try await media(base, 1, jpeg(100), total: 200_000_000, id: "invio0004", kind: "video").status
        XCTAssertEqual(big, 413)
        let middle = try await media(base, 1, jpeg(100), at: 100, total: 300, id: "invio0005").status
        XCTAssertEqual(middle, 409)
        let path = try await media(base, 1, jpeg(100), id: "..%2F..%2Fxxxx").status
        XCTAssertEqual(path, 400)
        let outside = try await media(base, 25, jpeg(100)).status
        XCTAssertEqual(outside, 404)
        store.open(1)
        let opened = try await media(base, 1, jpeg(100), id: "invio0006")
        XCTAssertEqual(opened.object["error"] as? String, "opened")
        let late = try await send(base + "note?k=chiave&n=1", post: Data("tardi".utf8)).status
        XCTAssertEqual(late, 409)
        XCTAssertEqual(store.calendar?.boxes.allSatisfy { $0.media == nil }, true)
        pages.stop()
        XCTAssertTrue(files.isEmpty, "niente pezzi rimasti a metà")
    }

    func testMessagesAndSurprises() async throws {
        let store = planned()
        let (pages, base) = try await openPage(store)
        defer { pages.stop() }
        let note = try await send(base + "note?k=chiave&n=7", post: Data("Buon compleanno, zia ❤".utf8)).status
        XCTAssertEqual(note, 200)
        XCTAssertEqual(store.calendar?.box(7)?.note, "Buon compleanno, zia ❤")
        _ = try await media(base, 7, jpeg(50))
        XCTAssertEqual(store.calendar?.box(7)?.chosen, true)
        let clear = try await send(base + "clear?k=chiave&n=7", post: Data()).status
        XCTAssertEqual(clear, 200)
        XCTAssertEqual(store.calendar?.box(7)?.chosen, false)
        XCTAssertEqual(store.calendar?.box(7)?.note, "Buon compleanno, zia ❤")
        _ = try await send(base + "note?k=chiave&n=7", post: Data())
        XCTAssertNil(store.calendar?.box(7)?.note)
        store.delete()
        let gone = try await send(base + "state?k=chiave").status
        XCTAssertEqual(gone, 410)
    }
}
