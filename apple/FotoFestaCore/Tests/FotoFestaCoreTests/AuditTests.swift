import Foundation
import XCTest
@testable import FotoFestaCore

/// Prove dei difetti trovati dall'audit di dicembre 2026, perché non tornino.
final class AuditTests: XCTestCase {
    private var folder: URL!

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("audit-\(UUID().uuidString)")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    // MARK: Rete

    func testIPv4AddressesMayCarryTheNetworkInterface() {
        XCTAssertEqual(LANAddress.plain("192.168.1.5%en0"), "192.168.1.5")
        XCTAssertEqual(LANAddress.plain("fe80::1%en0"), "fe80::1%en0")
        XCTAssertTrue(LANAddress.isLocal("192.168.1.5%en0"))
        XCTAssertTrue(LANAddress.isLocal("fe80::1%en0"))
        XCTAssertFalse(LANAddress.isLocal("8.8.8.8%en0"))
    }

    // MARK: Video

    private func box(_ type: String, _ body: [UInt8]) -> [UInt8] {
        let size = UInt32(body.count + 8)
        return [UInt8(size >> 24), UInt8(size >> 16 & 0xFF), UInt8(size >> 8 & 0xFF), UInt8(size & 0xFF)] + Array(type.utf8) + body
    }

    func testTheVideoLosesPositionAndPhoneModel() {
        let place = Array("+45.4642+009.1900/".utf8)
        let track = box("trak", box("tkhd", [1, 2, 3]) + box("udta", place))
        let video = box("ftyp", Array("mp42".utf8)) + box("moov", box("mvhd", [9, 9]) + track + box("udta", place) + box("meta", place)) + box("mdat", [7, 7, 7])
        let clean = [UInt8](VideoPrivacy.scrubbed(Data(video)))
        XCTAssertEqual(clean.count, video.count)
        XCTAssertNil(Data(clean).range(of: Data(place)))
        XCTAssertNotNil(Data(clean).range(of: Data("tkhd".utf8)))
        XCTAssertEqual(Array(clean.suffix(3)), [7, 7, 7])
    }

    func testABrokenVideoIsLeftAlone() {
        let broken = box("ftyp", Array("mp42".utf8)) + [0xFF, 0xFF, 0xFF, 0xFF] + Array("moov".utf8) + [1, 2]
        XCTAssertEqual([UInt8](VideoPrivacy.scrubbed(Data(broken))), broken)
        XCTAssertEqual(VideoPrivacy.scrubbed(Data([1, 2, 3])), Data([1, 2, 3]))
        let huge = [0, 0, 0, 1] + Array("moov".utf8) + [UInt8](repeating: 0xFF, count: 8) + [5]
        XCTAssertEqual([UInt8](VideoPrivacy.scrubbed(Data(huge))), huge)
    }

    func testAVideoSurvivesARestartWhateverTheName() {
        // "Zoë?>?" in base64 per gli indirizzi contiene "_": prima il video andava perso al riavvio.
        for name in ["Anna", "Zoë?>?", "ÿÿÿ", "???"] {
            let store = GuestVideoStore(directory: folder, maxTotalBytes: 1_000_000, freeSpace: { 1_000_000_000 })
            guard case let .added(video) = store.add(Data(box("ftyp", Array("mp42isom".utf8))), sender: name) else { return XCTFail("video rifiutato") }
            let again = GuestVideoStore(directory: folder, maxTotalBytes: 1_000_000, freeSpace: { 1_000_000_000 })
            again.restore(maxAge: 60)
            XCTAssertEqual(again.videos.first { $0.id == video.id }?.sender, name)
        }
    }

    // MARK: Festa

    func testAPhoneThatLeftGivesItsPlaceAtTheWall() {
        let clock = TestClock()
        let wall = PhoneWall(now: { clock.now })
        wall.start()
        XCTAssertEqual(wall.handle(["player": "telefono-1", "command": "join"]).status, 200)
        XCTAssertEqual(wall.handle(["player": "telefono-2", "command": "join"]).status, 200)
        clock.advance(10)
        _ = wall.phoneJSON(player: "telefono-2")
        clock.advance(10)
        XCTAssertEqual(wall.state()?.players, ["telefono-2"])
        // A foto mandata i pezzi non si spostano più.
        XCTAssertTrue(wall.show("foto"))
        clock.advance(60)
        XCTAssertEqual(wall.state()?.players, ["telefono-2"])
        // Rimettendosi in fila ognuno ha di nuovo il tempo di farsi sentire.
        wall.rearrange()
        clock.advance(5)
        XCTAssertEqual(wall.state()?.players, ["telefono-2"])
    }

    func testSongsAndReactionsComeBackAfterAnInterruption() {
        let hub = PartyHub()
        XCTAssertEqual(hub.songRequest(player: "telefono-1", text: "Azzurro", name: "Anna"), .ok)
        hub.showing("foto")
        XCTAssertEqual(hub.react(player: "telefono-1", index: 0, name: nil), .ok)
        XCTAssertEqual(hub.reactionTotals().first, 1)
        let again = PartyHub()
        XCTAssertTrue(again.restore(hub.snapshot()))
        XCTAssertEqual(again.songRequests().map(\.text), ["Azzurro"])
        XCTAssertEqual(again.songRequests().first?.name, "Anna")
        XCTAssertEqual(again.reactionTotals(), hub.reactionTotals())
    }

    func testTheMysteryPhotoHasDifferentAnswers() {
        func photo(_ id: Int, _ title: String, at time: TimeInterval?) -> Photo {
            Photo(id: "\(id)", title: title, source: .bundled(fileName: "demo"), receivedAt: time.map(Date.init(timeIntervalSince1970:)))
        }
        let time: (Date) -> String = { "\(Int($0.timeIntervalSince1970))" }
        // Tutte "Foto di Anna": le risposte si distinguono dall'ora.
        let same = (1...5).map { photo($0, "Foto di Anna", at: TimeInterval($0)) }
        for _ in 0..<20 {
            let round = MysteryRound(photos: same, lastAnswer: "1", time: time)!
            XCTAssertNotEqual(round.answer.id, "1")
            XCTAssertEqual(Set(round.choices.map(\.label)).count, MysteryRound.choiceCount)
            XCTAssertTrue(round.choices.contains(round.answer))
        }
        let titled = (1...4).map { photo($0, "Foto \($0)", at: 5) }
        XCTAssertTrue(MysteryRound(photos: titled, lastAnswer: nil, time: time)!.choices.allSatisfy { !$0.label.contains("·") })
        XCTAssertNil(MysteryRound(photos: (1...4).map { photo($0, "Foto", at: nil) }, lastAnswer: nil, time: time))
        XCTAssertNil(MysteryRound(photos: [], lastAnswer: nil, time: time))
    }

    func testTheMidnightCountdownLeavesWithNewYear() {
        let before = SlideshowSettings()
        let newYear = PartyTemplate.newYear.apply(to: before)
        XCTAssertTrue(newYear.countdown)
        XCTAssertFalse(PartyTemplate.birthday.apply(to: newYear).countdown)
        XCTAssertTrue(PartyTemplate.newYear.apply(to: newYear).countdown)
    }

    func testHueAlwaysUsesItsPlainPort() {
        XCTAssertEqual(PartyLights.Kind.hue.port(announced: 443), 80)
        XCTAssertEqual(PartyLights.Kind.wled.port(announced: 8080), 8080)
        XCTAssertEqual(PartyLights.Kind.nanoleaf.port(announced: 0), 16021)
    }

    // MARK: Album

    func testPhonesAskingTogetherShareOneAlbum() {
        let queue = DispatchQueue(label: "prova")
        let reads = Counter()
        func entries(_ ids: [String]) -> [ZipStream.Entry] {
            ids.map { id in ZipStream.Entry(name: "foto.jpg", id: id) { reads.add(); return Data(id.utf8) } }
        }
        let share = AlbumShare()
        let ready = expectation(description: "due telefoni")
        ready.expectedFulfillmentCount = 2
        let files = Files()
        queue.async {
            for _ in 0..<2 { share.file(for: entries(["a", "b"]), on: queue) { files.add($0); ready.fulfill() } }
        }
        wait(for: [ready], timeout: 5)
        XCTAssertEqual(reads.value, 2)
        XCTAssertTrue(files.all[0] === files.all[1])
        let url = files.all[0]!.url
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))

        // Una foto tolta e una aggiunta: stesso numero e stessi nomi, ma l'archivio si rifà.
        let changed = expectation(description: "album nuovo")
        queue.async { share.file(for: entries(["a", "c"]), on: queue) { files.add($0); changed.fulfill() } }
        wait(for: [changed], timeout: 5)
        XCTAssertEqual(reads.value, 4)

        files.clear()
        queue.sync {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path), "il file sparisce con l'ultimo telefono")
    }

    // MARK: Pagine

    func testQueryValuesAreDecodedOnce() throws {
        let request = try GuestUploadServer.parseHead(Data("GET /party/host/upload?kind=kid&name=Anna%20%2B%20100%25 HTTP/1.1\r\nHost: x\r\n".utf8))
        XCTAssertEqual(request.query["name"], "Anna + 100%")
        XCTAssertEqual(request.query["kind"], "kid")
    }

    func testPagesMayUseTheirFontLogoAndVideos() {
        XCTAssertTrue(GuestUploadServer.pagePolicy.contains("img-src 'self' blob: data:"))
        XCTAssertTrue(GuestUploadServer.pagePolicy.contains("media-src 'self' blob:"))
        for policy in [GuestUploadServer.pagePolicy, GuestUploadServer.mediaPagePolicy] { XCTAssertTrue(policy.contains("font-src data:")) }
    }

    func testCachingIsSaidOnlyOnce() {
        func count(_ response: GuestHTTPResponse) -> Int {
            String(decoding: response.serialized, as: UTF8.self).components(separatedBy: "Cache-Control").count - 1
        }
        var photo = GuestHTTPResponse(status: 200, contentType: "image/jpeg", body: Data())
        XCTAssertEqual(count(photo), 1)
        photo.extraHeaders.append(("Cache-Control", "private, max-age=60"))
        XCTAssertEqual(count(photo), 1)
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func add() { lock.withLock { count += 1 } }
    var value: Int { lock.withLock { count } }
}

private final class Files: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [AlbumFile?] = []
    func add(_ file: AlbumFile?) { lock.withLock { items.append(file) } }
    func clear() { lock.withLock { items = [] } }
    var all: [AlbumFile?] { lock.withLock { items } }
}
