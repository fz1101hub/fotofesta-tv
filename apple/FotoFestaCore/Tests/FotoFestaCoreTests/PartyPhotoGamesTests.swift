@testable import FotoFestaCore
import XCTest

/// I giochi con le foto e quello che vale per tutti i giochi: turni, parole che non tornano, aiuti, sorpresa. Sono
/// le stesse prove dell'app Android (`PartyPhotoGamesTest.kt`).
final class PartyPhotoGamesTests: XCTestCase {
    private final class Dice: @unchecked Sendable {
        private let lock = NSLock()
        private var seed: UInt64 = 5
        func roll(_ count: Int) -> Int {
            lock.withLock {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Int((seed >> 33) % UInt64(count))
            }
        }
    }

    private let clock = TestClock()
    private let ids = (0..<40).map { "player-numero-\($0)" }
    private let photos = (0..<40).map { "file:///foto/a=\($0).jpg" }
    private var hub: PartyHub!
    private var play: PartyPlay!

    override func setUp() {
        super.setUp()
        let clock = clock
        let dice = Dice()
        hub = PartyHub(now: { clock.now })
        play = PartyPlay(hub: hub, now: { clock.now }, random: { dice.roll($0) })
    }

    private func open(_ count: Int) {
        for (index, id) in ids.prefix(count).enumerated() {
            hub.join(player: id, name: "Invitato \(index)")
            _ = play.phoneJSON(player: id)
        }
    }

    private func game(_ player: String) -> [String: Any] {
        let json = (try? JSONSerialization.jsonObject(with: Data(play.phoneJSON(player: player).utf8))) as? [String: Any]
        return json?["game"] as? [String: Any] ?? [:]
    }

    private func input(_ player: String) -> String? { game(player)["input"] as? String }

    @discardableResult
    private func send(_ player: String, _ command: String?, _ target: String? = nil, text: String? = nil) -> Int {
        var form = ["player": player, "round": play.current()?.round ?? ""]
        form["command"] = command
        form["target"] = target
        form["text"] = text
        return play.handle(form).status
    }

    private func pass(_ seconds: TimeInterval) {
        clock.advance(seconds)
        play.tick()
    }

    private func id(_ name: String) -> String { ids[Int(name.split(separator: " ").last ?? "0") ?? 0] }
    private func missing(_ what: String) -> NSError { NSError(domain: what, code: 0) }

    private func merchant() throws -> MerchantState {
        guard case let .merchant(state)? = play.current()?.table else { throw missing("merchant") }
        return state
    }

    private func stage() throws -> StageState {
        guard case let .stage(state)? = play.current()?.table else { throw missing("stage") }
        return state
    }

    private func timeline() throws -> TimelineState {
        guard case let .timeline(state)? = play.current()?.table else { throw missing("timeline") }
        return state
    }

    private func clue() throws -> ClueState {
        guard case let .clue(state)? = play.current()?.table else { throw missing("clue") }
        return state
    }

    private func comic() throws -> ComicState {
        guard case let .comic(state)? = play.current()?.table else { throw missing("comic") }
        return state
    }

    // MARK: - Mercante in fiera

    func testTheMerchantGivesACardToEveryoneAndAuctionsTheRest() throws {
        open(4)
        play.start(.merchant, prompt: "Mercante in fiera", more: photos)
        let state = try merchant()
        XCTAssertEqual(state.cards.count, 10)
        XCTAssertEqual(state.lots, 6)
        XCTAssertEqual(Set(state.cards.flatMap(\.owners)), Set((0..<4).map { "Invitato \($0)" }))
        XCTAssertEqual(state.cards.filter { $0.owners.count == 1 }.count, 4)
        XCTAssertEqual(Set(state.cards.map(\.photo)), Set(photos.prefix(10)))
        XCTAssertNil(play.start(.merchant, prompt: "", more: Array(photos.prefix(7))))
        play.start(.merchant, prompt: "", more: Array(photos.prefix(8)))
        XCTAssertEqual(try merchant().cards.count, 8)
    }

    func testWithManyGuestsCardsAreShared() throws {
        open(40)
        play.start(.merchant, prompt: "", more: photos)
        let state = try merchant()
        XCTAssertEqual(state.cards.count, 24)
        XCTAssertEqual(state.cards.reduce(0) { $0 + $1.owners.count }, 40)
        XCTAssertEqual(Set(state.cards.map(\.owners.count)), [0, 2, 3])
    }

    func testBidsMustRiseAndStayInThePurse() throws {
        open(3)
        play.start(.merchant, prompt: "", more: photos)
        XCTAssertEqual(input(ids[0]), "auction")
        XCTAssertEqual(send(ids[0], "bid", "1"), 200)
        XCTAssertEqual(input(ids[0]), "none")
        XCTAssertEqual(send(ids[0], "bid", "2"), 409)
        XCTAssertEqual(send(ids[1], "bid", "1"), 410)
        XCTAssertEqual(send(ids[1], "bid", "11"), 400)
        XCTAssertEqual(send(ids[1], "bid", "4"), 200)
        let lot = try XCTUnwrap(merchant().lot)
        pass(MerchantGame.lotTime - 1)
        XCTAssertFalse(try merchant().sold)
        // Un'offerta all'ultimo secondo lascia il tempo di rispondere.
        XCTAssertEqual(send(ids[2], "bid", "5"), 200)
        pass(MerchantGame.againTime - 0.1)
        XCTAssertFalse(try merchant().sold)
        pass(0.2)
        let sold = try merchant()
        XCTAssertTrue(sold.sold)
        XCTAssertEqual(sold.cards[lot].owners, ["Invitato 2"])
        XCTAssertEqual(send(ids[0], "bid", "6"), 409)
        XCTAssertEqual(game(ids[2])["purse"] as? Int, 5)
        XCTAssertEqual(game(ids[1])["purse"] as? Int, 10)
        pass(MerchantGame.soldTime)
        XCTAssertNotEqual(try merchant().lot, lot)
        XCTAssertEqual(try merchant().bid, 0)
    }

    func testCardsLeaveOneAtATimeAndTheLastThreeWin() throws {
        open(5)
        play.start(.merchant, prompt: "", more: photos)
        for _ in 0..<12 { play.startVoting() }
        XCTAssertEqual(try merchant().phase, .draw)
        var steps = 0
        while try merchant().phase == .draw {
            pass(MerchantGame.finalTime)
            steps += 1
            XCTAssertEqual(try merchant().cards.filter { $0.out || $0.prize != nil }.count, steps)
        }
        let state = try merchant()
        XCTAssertEqual(steps, state.cards.count)
        XCTAssertEqual(state.cards.compactMap(\.prize).sorted(), [1, 2, 3])
        XCTAssertTrue(state.cards.filter { $0.prize != nil }.allSatisfy { !$0.owners.isEmpty })
        XCTAssertEqual(play.current()?.revealed, true)
        let first = try XCTUnwrap(state.cards.first { $0.prize == 1 }?.owners.first)
        XCTAssertEqual(play.coins(of: id(first)), 10)
        XCTAssertEqual(ids.prefix(5).reduce(0) { $0 + play.coins(of: $1) }, 20)
    }

    // MARK: - La conferenza e il doppiaggio

    func testTheSpeakerMovesThePhotosAndTheRoomJudges() throws {
        open(4)
        play.start(.talk, prompt: "La conferenza", pool: ["Perché i calzini spariscono"], more: photos)
        let speaker = try XCTUnwrap(play.current()?.special?.player)
        let others = ids.prefix(4).filter { $0 != speaker }
        XCTAssertEqual(input(speaker), "go")
        XCTAssertEqual(input(others[0]), "none")
        XCTAssertEqual(try stage().title, "Perché i calzini spariscono")
        pass(600)
        XCTAssertEqual(try stage().phase, .ready)
        open(4)
        XCTAssertEqual(send(others[0], "go", "0"), 409)
        XCTAssertEqual(send(speaker, "go", "0"), 200)
        XCTAssertEqual(send(speaker, "go", "0"), 409)
        XCTAssertEqual(send(speaker, "go", "1"), 200)
        XCTAssertEqual(try stage().index, 1)
        for _ in 0..<3 { pass(StageGame.photoTime) }
        XCTAssertEqual(try stage().index, 4)
        XCTAssertEqual(send(speaker, "go", "5"), 200)
        XCTAssertEqual(try stage().phase, .vote)
        open(4)
        XCTAssertEqual(send(speaker, "vote", "3"), 409)
        XCTAssertEqual(send(others[0], "vote", "3"), 200)
        XCTAssertEqual(send(others[1], "vote", "4"), 400)
        XCTAssertEqual(send(others[1], "vote", "2"), 200)
        play.tick()
        XCTAssertNil(try stage().average)
        XCTAssertEqual(send(others[2], "vote", "3"), 200)
        play.tick()
        XCTAssertEqual(try stage().phase, .over)
        XCTAssertEqual(try stage().marks, [0, 0, 1, 2])
        XCTAssertEqual(play.coins(of: speaker), 6)
        XCTAssertEqual(game(speaker)["mark"] as? Int, 3)
        XCTAssertEqual(play.coins(of: others[0]), 1)
    }

    func testTwoVoicesDubAVideo() throws {
        open(4)
        play.start(.dub, prompt: "", pool: ["Due vicini litigano"], more: ["video"])
        let names = try stage().performers
        XCTAssertEqual(Set(names).count, 2)
        for name in names { XCTAssertEqual(game(id(name))["you"] as? Bool, true) }
        XCTAssertEqual(game(ids[0])["special"] as? String, names.joined(separator: " + "))
        XCTAssertEqual(send(id(names[1]), "go", "0"), 200)
        XCTAssertEqual(input(id(names[0])), "go")
        pass(StageGame.dubTime)
        XCTAssertEqual(try stage().phase, .vote)
        pass(StageGame.voteTime)
        XCTAssertNil(try stage().average)
        XCTAssertEqual(play.coins(of: id(names[0])), 3)
        clock.advance(PartyPlay.presentTime + 1)
        open(2)
        play.start(.dub, prompt: "", pool: ["Scena"], more: ["video"])
        XCTAssertEqual(try stage().performers.count, 1)
    }

    // MARK: - Prima o dopo?

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    func testPhotosGoIntoTheTimelineOneAtATime() throws {
        open(3)
        let years = (2015...2022).map { date($0, 6, 1) }
        play.start(.timeline, prompt: "", more: years.enumerated().map { "uri=\($0.offset)=\(Int64($0.element.timeIntervalSince1970 * 1000))" })
        XCTAssertEqual(try timeline().grain, .month)
        for round in 1...TimelineGame.rounds {
            let state = try timeline()
            XCTAssertEqual(state.round, round)
            XCTAssertEqual(state.line.count, round)
            XCTAssertEqual(state.line.map(\.date), state.line.map(\.date).sorted())
            XCTAssertNil(state.photoDate)
            let gaps = game(ids[0])["gaps"] as? [[String: Any]] ?? []
            XCTAssertEqual(gaps.count, round + 1)
            XCTAssertNil(gaps.first?["after"])
            XCTAssertNil(gaps.last?["before"])
            let when = years[Int(state.photo.split(separator: "=").last ?? "") ?? 0]
            let right = state.line.filter { $0.date < when }.count
            XCTAssertEqual(send(ids[0], "vote", "\(round)-\(right)"), 200)
            XCTAssertEqual(send(ids[1], "vote", "\(round)-\(right == 0 ? 1 : 0)"), 200)
            play.tick()
            XCTAssertEqual(try timeline().phase, .guess)
            XCTAssertEqual(send(ids[2], "vote", "\(round)-9"), 400)
            XCTAssertEqual(send(ids[2], "vote", "9-0"), 410)
            XCTAssertEqual(send(ids[2], "vote", "ciao"), 400)
            pass(TimelineGame.guessTime)
            XCTAssertEqual(try timeline().gap, right)
            XCTAssertEqual(try timeline().photoDate, when)
            XCTAssertEqual(try timeline().right, ["Invitato 0"])
            pass(TimelineGame.resultTime)
            open(3)
        }
        let state = try timeline()
        XCTAssertEqual(state.phase, .over)
        XCTAssertEqual(state.line.count, TimelineGame.rounds + 1)
        XCTAssertEqual(state.line.map(\.date), state.line.map(\.date).sorted())
        XCTAssertEqual(state.scores, [Score(name: "Invitato 0", points: TimelineGame.rounds)])
        XCTAssertEqual(play.coins(of: ids[0]), 2 * TimelineGame.rounds + 3)
        XCTAssertEqual(play.coins(of: ids[1]), 0)
    }

    func testDatesAreAsPreciseAsTheCollectionNeeds() {
        func pick(_ dates: Date...) -> TimelineGame.Picked? {
            TimelineGame.pick(dates.enumerated().map { TimelineState.Placed(photo: "\($0.offset)", date: $0.element) })
        }
        XCTAssertEqual(pick(date(2024, 8, 1), date(2024, 8, 2), date(2024, 8, 2, 18), date(2024, 8, 9))?.grain, .day)
        let evening = pick(date(2024, 8, 1, 21, 0), date(2024, 8, 1, 21, 4), date(2024, 8, 1, 22, 30), date(2024, 8, 2, 0, 20))
        XCTAssertEqual(evening?.grain, .moment)
        XCTAssertEqual(evening?.photos.count, 3)
        XCTAssertEqual(pick(date(2024, 8, 1, 21), date(2024, 8, 1, 22), date(2024, 8, 1, 23))?.grain, .time)
        XCTAssertNil(pick(date(2024, 8, 1), date(2024, 8, 1, 12, 5), date(2024, 8, 1, 12, 9)))
        open(1)
        XCTAssertNil(play.start(.timeline, prompt: "", more: photos))
        XCTAssertFalse(PartyPlay.canOrder(photos))
    }

    // MARK: - Foto e indizio

    func testAClueIsWorthSomethingOnlyWhenSomeGetIt() throws {
        open(4)
        play.start(.clue, prompt: "", more: photos)
        let narrator = try XCTUnwrap(play.current()?.special?.player)
        let others = ids.prefix(4).filter { $0 != narrator }
        XCTAssertEqual(game(narrator)["count"] as? Int, ClueGame.photos)
        XCTAssertEqual(input(narrator), "clue")
        XCTAssertEqual(input(others[0]), "none")
        play.reveal()
        XCTAssertEqual(play.current()?.revealed, false)
        XCTAssertEqual(send(narrator, "clue", "8", text: "Fuori posto"), 400)
        XCTAssertEqual(send(narrator, "clue", "2", text: "  "), 400)
        XCTAssertEqual(send(others[0], "clue", "2", text: "Io"), 409)
        XCTAssertEqual(send(narrator, "clue", "2", text: "Il silenzio"), 200)
        XCTAssertEqual(send(narrator, "clue", "3", text: "Ci ripenso"), 409)
        XCTAssertEqual(game(others[0])["secret"] as? String, "Il silenzio")
        XCTAssertEqual(play.current()?.waiting, 3)
        for (player, photo) in zip(others, ["2", "2", "5"]) { XCTAssertEqual(send(player, "vote", photo), 200) }
        XCTAssertNil(try clue().right)
        play.reveal()
        XCTAssertEqual(try clue().right, 2)
        XCTAssertEqual(try clue().voters[2].count, 2)
        XCTAssertEqual(([narrator] + others).map(play.coins(of:)), [4, 3, 3, 0])
        XCTAssertEqual(game(others[2])["answer"] as? Int, 3)
    }

    func testTooEasyAClueRewardsEveryoneElse() throws {
        open(4)
        play.start(.clue, prompt: "", more: photos)
        let narrator = try XCTUnwrap(play.current()?.special?.player)
        let others = ids.prefix(4).filter { $0 != narrator }
        send(narrator, "clue", "0", text: "La torta")
        for player in others { send(player, "vote", "0") }
        play.reveal()
        XCTAssertEqual(([narrator] + others).map(play.coins(of:)), [0, 2, 2, 2])
    }

    // MARK: - Finisci il fumetto

    func testTheBestLastLineStaysUnderItsPhoto() throws {
        open(3)
        play.start(.comic, prompt: "", pool: ["Tutto tranquillo…=Poi è arrivato lui."], more: photos)
        XCTAssertEqual(try comic().photos.count, 3)
        XCTAssertEqual(try comic().opening, "Tutto tranquillo…")
        XCTAssertEqual(game(ids[0])["lines"] as? [String], ["Tutto tranquillo…", "Poi è arrivato lui."])
        play.startVoting()
        XCTAssertEqual(play.current()?.voting, false)
        XCTAssertEqual(send(ids[0], nil, text: "E la torta?"), 200)
        XCTAssertEqual(send(ids[0], nil, text: "E la torta? Sparita."), 200)
        XCTAssertEqual(send(ids[1], nil, text: "Scappiamo!"), 200)
        play.startVoting()
        XCTAssertEqual(send(ids[2], nil, text: "Tardi"), 409)
        let options = game(ids[2])["options"] as? [[String: Any]] ?? []
        XCTAssertEqual(options.count, 2)
        let cake = options.first { $0["text"] as? String == "E la torta? Sparita." }?["id"] as? String
        XCTAssertEqual(send(ids[0], "vote", cake), 400)
        XCTAssertEqual(send(ids[1], "vote", cake), 200)
        XCTAssertEqual(send(ids[2], "vote", cake), 200)
        XCTAssertNil(try comic().options.first?.author)
        play.reveal()
        XCTAssertEqual(try comic().best?.author, "Invitato 0")
        XCTAssertEqual(play.coins(of: ids[0]), 6)
        XCTAssertEqual(play.caption(photos[2]), PartyPlay.Caption(text: "E la torta? Sparita.", name: "Invitato 0"))
        XCTAssertEqual(game(ids[0])["won"] as? Bool, true)
    }

    // MARK: - Quello che vale per tutti i giochi

    func testTheTVKnowsHowManyStillHaveToAnswer() {
        open(4)
        play.start(.rather, prompt: "", pool: ["Mare=Montagna"])
        XCTAssertEqual(play.current()?.waiting, 4)
        send(ids[0], "vote", "1")
        XCTAssertEqual(play.current()?.waiting, 3)
        clock.advance(PartyPlay.presentTime + 1)
        _ = play.phoneJSON(player: ids[0])
        XCTAssertEqual(play.current()?.waiting, 0)
        play.start(.drawingWall, prompt: "")
        XCTAssertNil(play.current()?.waiting)
        open(3)
        play.start(.caption, prompt: "", pool: ["foto"])
        XCTAssertEqual(play.current()?.waiting, 3)
        send(ids[1], nil, text: "Una battuta")
        XCTAssertEqual(play.current()?.waiting, 2)
    }

    func testTheDrawingGetsEasierAsTimeGoesBy() throws {
        XCTAssertNil(PartyPlay.hint("gatto", elapsed: PartyPlay.hintLengthTime - 1))
        XCTAssertEqual(PartyPlay.hint("gatto", elapsed: PartyPlay.hintLengthTime), "_ _ _ _ _")
        XCTAssertEqual(PartyPlay.hint("gatto", elapsed: PartyPlay.hintLetterTime), "G _ _ _ _")
        XCTAssertEqual(PartyPlay.hint("pan di", elapsed: PartyPlay.hintLetterTime), "P _ _   _ _")
        open(2)
        play.start(.drawGuess, prompt: "", pool: ["gatto"])
        let drawer = try XCTUnwrap(play.current()?.special?.player)
        let other = try XCTUnwrap(ids.first { $0 != drawer })
        XCTAssertNil(game(other)["hint"])
        clock.advance(PartyPlay.hintLetterTime)
        XCTAssertEqual(game(other)["hint"] as? String, "G _ _ _ _")
        XCTAssertNil(game(drawer)["hint"])
    }

    func testTheSurpriseIsAGameNobodyHasPlayedYet() {
        let all = PartyPlay.surprises(played: [])
        XCTAssertFalse(all.contains(.capsule))
        let left = PartyPlay.surprises(played: Array(all.dropFirst(3)))
        XCTAssertEqual(Set(left.prefix(3)), Set(all.prefix(3)))
        XCTAssertEqual(Array(left.dropFirst(3)), Array(all.dropFirst(3)))
    }

    func testTurnsGoAroundEveryoneAcrossGames() {
        open(4)
        let chosen = (0..<8).compactMap { play.start($0 % 2 == 0 ? .mime : .truths, prompt: "", pool: ["gatto", "cane", "topo"])?.special?.player }
        XCTAssertEqual(Set(Dictionary(grouping: chosen) { $0 }.values.map(\.count)), [2])
        XCTAssertTrue(zip(chosen, chosen.dropFirst()).allSatisfy { $0 != $1 })
        clock.advance(PartyPlay.presentTime + 1)
        _ = play.phoneJSON(player: ids[1])
        for _ in 0..<5 { XCTAssertEqual(play.start(.drawGuess, prompt: "", pool: ["gatto"])?.special?.player, ids[1]) }
    }

    func testWordsDoNotComeBackUntilTheyAreAllUsed() {
        open(2)
        let words = (1...6).map { "parola \($0)" }
        for kind in [PartyPlay.Kind.drawGuess, .whisper, .story, .mole] {
            XCTAssertEqual(Set(words.compactMap { _ in play.start(kind, prompt: "", pool: words)?.secret }), Set(words))
        }
    }

    func testASlipOfTheKeyboardIsForgivenInLongWordsOnly() {
        for guess in ["chittarra", "chitara", "chitrara", "la chitarrs!"] { XCTAssertTrue(PartyPlay.guessMatches(guess, word: "chitarra"), guess) }
        for guess in ["ghetto", "matto"] { XCTAssertFalse(PartyPlay.guessMatches(guess, word: "gatto"), guess) }
        XCTAssertFalse(PartyPlay.guessMatches("chitttarraa", word: "chitarra"))
        XCTAssertTrue(PartyPlay.guessMatches("una torta gigante", word: "torta"))
        XCTAssertTrue(PartyPlay.guessMatches("il pupazzo di neve", word: "pupazzo di neve"))
        XCTAssertFalse(PartyPlay.guessMatches("pupazzo", word: "pupazzo di neve"))
        XCTAssertFalse(PartyPlay.guessMatches("", word: "torta"))
    }

    func testNobodyHasToReadFortyLinesToVote() {
        let lines = Array(0..<40)
        let ballots = ids.map { PartyPlay.ballot(for: $0, lines) }
        XCTAssertTrue(ballots.allSatisfy { Set($0).count == PartyPlay.maxBallot })
        XCTAssertEqual(Set(ballots.flatMap { $0 }), Set(lines))
        XCTAssertEqual(PartyPlay.ballot(for: ids[0], Array(0..<6)), Array(0..<6))
    }

    func testPhonesNeverLearnWhichPhotoIsOnTheTV() {
        open(4)
        let dated = photos.prefix(12).enumerated().map { "\($1)=\(1_500_000_000_000 + Int64($0) * 40_000_000_000)" }
        for kind in [PartyPlay.Kind.merchant, .talk, .dub, .clue, .comic, .timeline] {
            let more = switch kind {
            case .timeline: dated
            case .dub: Array(photos.prefix(1))
            case .comic: Array(photos.prefix(3))
            default: photos
            }
            XCTAssertNotNil(play.start(kind, prompt: "titolo", pool: ["Una battuta=Un'altra"], more: more), kind.rawValue)
            // Le barre possono arrivare scritte "\\/": si cerca solo la fine del nome.
            for step in 0..<12 {
                for id in ids.prefix(4) { XCTAssertFalse(play.phoneJSON(player: id).contains("jpg"), "\(kind.rawValue), passo \(step)") }
                play.startVoting()
                pass(5)
            }
            play.reveal()
            for id in ids.prefix(4) { XCTAssertFalse(play.phoneJSON(player: id).contains("jpg"), kind.rawValue) }
        }
    }

    func testNobodyWaitsForTheAuthorOfTheOnlyLineToVote() {
        open(3)
        for kind in [PartyPlay.Kind.comic, .caption] {
            play.start(kind, prompt: "titolo", pool: ["Una battuta=Un'altra"], more: Array(photos.prefix(3)))
            XCTAssertEqual(send(ids[0], nil, text: "L'unica battuta"), 200)
            play.startVoting()
            XCTAssertEqual(play.current()?.waiting, 2, kind.rawValue)
        }
    }
}
