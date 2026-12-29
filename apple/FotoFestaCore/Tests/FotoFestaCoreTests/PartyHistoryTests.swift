import XCTest
@testable import FotoFestaCore

final class PartyHistoryTests: XCTestCase {
    private var root: URL!

    override func setUp() {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("storico-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    private func history(maxBytes: Int = 10_000, free: Int = 1_000_000) -> PartyHistory {
        PartyHistory(directory: root, maxBytes: maxBytes, freeSpace: { free })
    }

    private func shot(_ sender: String?, _ at: TimeInterval, reactions: Int = 0, size: Int = 10) -> PartyHistory.Shot {
        PartyHistory.Shot(sender: sender, receivedAt: Date(timeIntervalSince1970: at), reactions: reactions, size: size) { Data(count: size) }
    }

    private func draft(_ end: TimeInterval, _ shots: [PartyHistory.Shot], _ messages: [PastParty.Message] = []) -> PartyHistory.Draft {
        var draft = PartyHistory.Draft()
        draft.name = "Festa"
        draft.startedAt = Date(timeIntervalSince1970: end - 100)
        draft.endedAt = Date(timeIntervalSince1970: end)
        draft.shots = shots
        draft.messages = messages
        draft.quiz = [PastParty.Rank(name: "Sara", points: 5)]
        draft.coins = [PastParty.Rank(name: "Luca", points: 30)]
        return draft
    }

    func testSavesAndReadsBack() throws {
        let messages = [PastParty.Message(text: "Auguri \"a tutti\"", name: "Anna"), PastParty.Message(text: "Evviva", name: nil)]
        XCTAssertTrue(history().save(draft(1_000, [shot("Anna", 1), shot("Marco", 2, reactions: 4), shot("anna ", 3), shot(nil, 4)], messages)))
        let again = history()
        again.load()
        let party = try XCTUnwrap(again.parties.first)
        XCTAssertEqual(again.parties.count, 1)
        XCTAssertEqual(party.name, "Festa")
        XCTAssertEqual(party.photos.map(\.sender), ["Anna", "Marco", "anna ", nil])
        XCTAssertEqual(party.cover?.sender, "Marco")
        XCTAssertEqual(party.messages, messages)
        XCTAssertEqual(party.photographers, [PastParty.Rank(name: "Anna", points: 2), PastParty.Rank(name: "Marco", points: 1)])
        XCTAssertEqual(party.quiz, [PastParty.Rank(name: "Sara", points: 5)])
        XCTAssertEqual(party.coins, [PastParty.Rank(name: "Luca", points: 30)])
        guard case let .local(file) = party.photos[0].source else { return XCTFail("sorgente") }
        XCTAssertEqual(try Data(contentsOf: file).count, 10)
    }

    func testAnEmptyPartyLeavesNothing() {
        let history = history()
        XCTAssertFalse(history.save(draft(1_000, [])))
        XCTAssertTrue(history.parties.isEmpty)
    }

    func testOldPartiesMakeRoom() {
        let history = history()
        for end in 1...12 { history.save(draft(TimeInterval(end), [shot("Anna", 1)])) }
        XCTAssertEqual(history.parties.map { Int($0.endedAt.timeIntervalSince1970) }, Array((3...12).reversed()))
        for end in 20...22 { history.save(draft(TimeInterval(end), (0..<5).map { _ in shot("Anna", 1, size: 990) })) }
        XCTAssertEqual(history.parties.map { Int($0.endedAt.timeIntervalSince1970) }, [22, 21])
    }

    func testWithLittleSpaceItKeepsWhatFits() {
        let history = history(free: 125)
        history.save(draft(1_000, (0..<5).map { shot("Anna", TimeInterval($0)) }))
        XCTAssertEqual(history.parties.first?.shots.count, 2)
    }

    func testDeletingAndLeftovers() throws {
        let history = history()
        history.save(draft(1, [shot("Anna", 1)]))
        try FileManager.default.createDirectory(at: root.appendingPathComponent("tmp-x"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("rotta"), withIntermediateDirectories: true)
        // Corrente mancata durante la scrittura: le foto ci sono, l'indice è vuoto.
        let broken = root.appendingPathComponent("p7")
        try FileManager.default.createDirectory(at: broken, withIntermediateDirectories: true)
        try Data([1]).write(to: broken.appendingPathComponent("0001.jpg"))
        try Data().write(to: broken.appendingPathComponent("party.json"))
        history.load()
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["p1000"])
        XCTAssertEqual(history.parties.count, 1)
        history.delete("p1000")
        XCTAssertTrue(history.parties.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("p1000").path))
    }

    func testChoosesLovedPhotosAndASample() {
        XCTAssertEqual(PartyHistory.choose([0, 0, 0], limit: 5), [0, 1, 2])
        var reactions = [Int](repeating: 0, count: 1_000)
        reactions[7] = 3
        reactions[8] = 9
        reactions[999] = 1
        let kept = PartyHistory.choose(reactions, limit: 10)
        XCTAssertEqual(Set(kept).count, 10)
        XCTAssertEqual(kept, kept.sorted())
        XCTAssertTrue(Set(kept).isSuperset(of: [7, 8, 999]))
        XCTAssertTrue(kept.contains { (300...700).contains($0) })
    }

    /// Le foto passano dall'archivio della festa allo storico senza restare nell'archivio.
    func testPhotosAreHandedOver() throws {
        let photos = root.appendingPathComponent("foto", isDirectory: true)
        let store = GuestPhotoStore(directory: photos, memoryBudget: 60, maxDiskBytes: 10_000, freeSpace: { 1_000_000 })
        for index in 0..<3 {
            XCTAssertNotNil(store.add(Data(repeating: UInt8(index), count: 40), sender: "Anna", approved: index != 1))
        }
        let history = history()
        let folder = history.handOverDirectory()
        let handed = store.handOver(to: folder)
        XCTAssertTrue(store.photos.isEmpty)
        XCTAssertEqual(handed.map { $0.read()?.first }, [0, 2])
        var party = draft(5, handed.map { PartyHistory.Shot(sender: $0.photo.sender, receivedAt: $0.photo.receivedAt, reactions: 0, size: $0.photo.sizeBytes, read: $0.read) })
        party.name = ""
        XCTAssertTrue(history.save(party, handedOver: folder))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
        XCTAssertEqual(history.parties.first?.shots.count, 2)
    }
}
