@testable import FotoFestaCore
import XCTest

/// Le stesse prove di `TombolaCallsTest.kt`.
final class TombolaCallsTests: XCTestCase {
    private typealias Settings = TombolaCalls.Settings
    private typealias Style = TombolaCalls.Style

    private let tradition = "1=L’Italia|7=Il vaso|77=I diavoli"
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    func testEveryNumberHasANameInTheSmorfiaAndInTheEnglishBingo() {
        for style in [Style.smorfia, .bingo] {
            let names = (1...90).map { TombolaCalls.name($0, style: style, tradition: "-") ?? "" }
            XCTAssertTrue(names.allSatisfy { !$0.isEmpty && $0.count <= TombolaCalls.maxName })
            XCTAssertNil(TombolaCalls.name(0, style: style, tradition: "-"))
            XCTAssertNil(TombolaCalls.name(91, style: style, tradition: "-"))
        }
        XCTAssertEqual(TombolaCalls.name(77, style: .smorfia, tradition: tradition), "’E riavulille")
        XCTAssertEqual(TombolaCalls.name(90, style: .smorfia, tradition: tradition), "’A paura")
        XCTAssertEqual(TombolaCalls.name(90, style: .bingo, tradition: tradition), "Top of the shop")
    }

    func testEachStyleCallsANumberItsOwnWayWithTheRightVoice() {
        func call(_ number: Int, _ style: Style?) -> TombolaCalls.Call { TombolaCalls.call(number, settings: Settings(style: style), tradition: tradition) }
        XCTAssertEqual(call(77, nil).spoken, "77. I diavoli")
        XCTAssertEqual(call(7, .tradition).spoken, "7. Il vaso")
        XCTAssertEqual(call(8, .tradition).spoken, "8")
        XCTAssertEqual(call(77, .digits).spoken, "77. 7, 7")
        XCTAssertEqual(call(5, .digits).spoken, "5")
        XCTAssertEqual(call(77, .number).spoken, "77")
        XCTAssertEqual(Style.allCases.map { call(77, $0).voice }, [nil, "it", "en", nil, nil])
    }

    func testWithoutTraditionalNamesThatStyleIsNotOffered() {
        XCTAssertEqual(TombolaCalls.styles(tradition), Style.allCases)
        XCTAssertFalse(TombolaCalls.styles("-").contains(.tradition))
        XCTAssertEqual(TombolaCalls.style(Settings(style: .tradition), tradition: "-"), .smorfia)
        XCTAssertEqual(TombolaCalls.style(Settings(), tradition: tradition), .tradition)
    }

    func testOwnDescriptionsComeFirstUnlessTheyAreSwitchedOff() {
        var settings = Settings(style: .smorfia, names: [77: "Le gambe della zia"])
        XCTAssertEqual(TombolaCalls.call(77, settings: settings, tradition: tradition), TombolaCalls.Call(number: 77, name: "Le gambe della zia", voice: nil))
        XCTAssertEqual(TombolaCalls.call(90, settings: settings, tradition: tradition).name, "’A paura")
        settings.custom = false
        XCTAssertEqual(TombolaCalls.call(77, settings: settings, tradition: tradition).name, "’E riavulille")
    }

    func testDescriptionsAreWrittenOnePerLine() {
        let long = String(repeating: "a", count: 80)
        let names = TombolaCalls.parse("77 Le gambe  della zia\n 90: La paura\n5) La mano\n100 Cento\n0 Zero\n91 Fuori\nsenza numero\n12\n13-\n07 Sette\n77 - Le gambe\r\n33. \(long)")
        XCTAssertEqual(names.keys.sorted(), [5, 7, 33, 77, 90])
        XCTAssertEqual(names[77], "Le gambe")
        XCTAssertEqual(names[90], "La paura")
        XCTAssertEqual(names[33]?.count, TombolaCalls.maxName)
        XCTAssertEqual(TombolaCalls.parse(TombolaCalls.text(names)), names)
        let full = Dictionary(uniqueKeysWithValues: (1...90).map { ($0, String(repeating: "x", count: TombolaCalls.maxName)) })
        XCTAssertLessThanOrEqual(TombolaCalls.text(full).count, HostRemote.maxSetupText)
    }

    func testStyleAndDescriptionsSurviveARestartAndTravelWithThePartyFile() throws {
        let setup = PartySetup(directory: folder)
        setup.setTombolaStyle(.smorfia)
        setup.setTombolaCustom(false)
        setup.setTombolaName(77, "  Le gambe della zia ")
        setup.setTombolaName(90, "La paura del conto")
        setup.setTombolaName(91, "Non esiste")
        XCTAssertTrue(setup.state.tombola.custom)
        setup.setTombolaName(90, " ")
        setup.setTombolaCustom(false)
        let expected = Settings(style: .smorfia, custom: false, names: [77: "Le gambe della zia"])
        XCTAssertEqual(PartySetup(directory: folder).state.tombola, expected)
        XCTAssertTrue(setup.json().contains(#""tombola":"77 Le gambe della zia""#))
        XCTAssertFalse(setup.publicJSON().contains("gambe"))
        let copy = PartySetup(directory: folder.appendingPathComponent("copia"))
        XCTAssertTrue(copy.importJSON(try XCTUnwrap(setup.exportJSON())))
        XCTAssertEqual(copy.state.tombola, expected)
        copy.setTombolaNames(nil)
        XCTAssertEqual(copy.state.tombola, Settings(style: .smorfia, custom: false))
    }

    func testPhonesReadHowTheLastNumberIsCalled() throws {
        let tombola = PartyTombola()
        tombola.setCaller { TombolaCalls.Call(number: $0, name: $0 == 90 ? nil : "nome del \($0)", voice: nil, meaning: $0 < 10 ? "vuol dire \($0)" : nil) }
        tombola.start()
        XCTAssertNil(tombola.phoneJSON("telefono-prova-1", name: "Giulia")?["call"])
        for _ in 0..<5 {
            let number = try XCTUnwrap(tombola.draw()).number
            XCTAssertEqual(tombola.phoneJSON("telefono-prova-1", name: "Giulia")?["call"] as? String, number == 90 ? nil : "nome del \(number)")
            XCTAssertEqual(tombola.phoneJSON("telefono-prova-1", name: "Giulia")?["meaning"] as? String, number < 10 ? "vuol dire \(number)" : nil)
        }
    }

    func testANeapolitanNameComesWithItsTranslation() {
        func call(_ number: Int, _ settings: Settings) -> TombolaCalls.Call {
            TombolaCalls.call(number, settings: settings, tradition: "8=Altro", meanings: "8=La Madonna|25=Natale|77=I diavoli")
        }
        XCTAssertEqual(call(8, Settings(style: .smorfia)), TombolaCalls.Call(number: 8, name: "’A Maronna", voice: "it", meaning: "La Madonna"))
        XCTAssertEqual(call(8, Settings(style: .smorfia)).spoken, "8. ’A Maronna")
        XCTAssertNil(call(25, Settings(style: .smorfia)).meaning)
        XCTAssertNil(call(77, Settings(style: .smorfia, names: [77: "Le gambe"])).meaning)
        for style in Style.allCases where style != .smorfia { XCTAssertNil(call(8, Settings(style: style)).meaning) }
    }
}
