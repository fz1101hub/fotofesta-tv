@testable import FotoFestaCore
import XCTest

/// I giochi con regole e stato loro: preferiresti, chi ci va più vicino, quanto mi conosci, dizionario, parole
/// vietate, lupi, sequenza. Sono le stesse prove dell'app Android (`PartyTableTest.kt`).
final class PartyTableTests: XCTestCase {
    /// Numeri a caso ma sempre gli stessi, a ogni esecuzione.
    private final class Dice: @unchecked Sendable {
        private let lock = NSLock()
        private var seed: UInt64 = 3
        func roll(_ count: Int) -> Int {
            lock.withLock {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Int((seed >> 33) % UInt64(count))
            }
        }
    }

    private let clock = TestClock()
    private let ids = (0..<12).map { "player-numero-\($0)" }
    private var hub: PartyHub!
    private var play: PartyPlay!

    override func setUp() {
        super.setUp()
        let clock = clock
        let dice = Dice()
        hub = PartyHub(now: { clock.now })
        play = PartyPlay(hub: hub, now: { clock.now }, random: { dice.roll($0) })
    }

    private func name(_ player: String) -> String { "Invitato \(ids.firstIndex(of: player) ?? -1)" }
    private func join(_ count: Int) { for id in ids.prefix(count) { hub.join(player: id, name: name(id)) } }
    private func open(_ count: Int) { for id in ids.prefix(count) { _ = play.phoneJSON(player: id) } }
    private func game(_ player: String) -> [String: Any] {
        let json = (try? JSONSerialization.jsonObject(with: Data(play.phoneJSON(player: player).utf8))) as? [String: Any]
        return json?["game"] as? [String: Any] ?? [:]
    }

    private func input(_ player: String) -> String? { game(player)["input"] as? String }
    private func options(_ player: String) -> [(id: String, text: String)] {
        (game(player)["options"] as? [[String: Any]] ?? []).map { ($0["id"] as? String ?? "", $0["text"] as? String ?? "") }
    }

    @discardableResult
    private func send(_ player: String, _ command: String?, _ target: String? = nil, text: String? = nil, wait: TimeInterval = 1) -> Int {
        clock.advance(wait)
        var form = ["player": player, "round": play.current()?.round ?? ""]
        form["command"] = command
        form["target"] = target
        form["text"] = text
        return play.handle(form).status
    }

    private func coins(_ count: Int) -> [Int] { ids.prefix(count).map { play.coins(of: $0) } }

    private func choice() throws -> ChoiceState {
        guard case let .choice(state)? = play.current()?.table else { throw NSError(domain: "choice", code: 0) }
        return state
    }

    private func number() throws -> NumberState {
        guard case let .number(state)? = play.current()?.table else { throw NSError(domain: "number", code: 0) }
        return state
    }

    private func taboo() throws -> TabooState {
        guard case let .taboo(state)? = play.current()?.table else { throw NSError(domain: "taboo", code: 0) }
        return state
    }

    private func wolves() throws -> WolvesState {
        guard case let .wolves(state)? = play.current()?.table else { throw NSError(domain: "wolves", code: 0) }
        return state
    }

    private func sequence() throws -> SequenceState {
        guard case let .sequence(state)? = play.current()?.table else { throw NSError(domain: "sequence", code: 0) }
        return state
    }

    func testWouldYouRatherSplitsTheRoomAndRewardsTheMajority() throws {
        join(3)
        let state = try XCTUnwrap(play.start(.rather, prompt: "Preferiresti…?", pool: ["Volare=Essere invisibile"]))
        XCTAssertTrue(state.voting)
        XCTAssertEqual(options(ids[0]).map(\.text), ["Volare", "Essere invisibile"])
        XCTAssertEqual(send(ids[0], "vote", "1"), 200)
        XCTAssertEqual(send(ids[1], "vote", "0"), 200)
        XCTAssertEqual(send(ids[1], "vote", "1"), 200, "si può cambiare idea")
        XCTAssertEqual(send(ids[2], "vote", "0"), 200)
        XCTAssertEqual(send(ids[2], "vote", "2"), 400)
        XCTAssertEqual(send(ids[2], "guessed"), 409)
        XCTAssertEqual(try choice().options.map(\.voters.count), [0, 0], "prima della fine non si sa chi ha scelto cosa")
        XCTAssertEqual(try choice().answered, 3)
        play.reveal()
        XCTAssertEqual(try choice().options.map(\.voters), [["Invitato 2"], ["Invitato 0", "Invitato 1"]])
        XCTAssertEqual(game(ids[0])["tally"] as? [Int], [1, 2])
        XCTAssertEqual(coins(3), [2, 2, 0])
        XCTAssertEqual(send(ids[2], "vote", "1"), 409)
    }

    func testClosestWinsWithTheSamePrizeForTheSameDistance() throws {
        join(5)
        play.start(.closest, prompt: "Chi ci va più vicino?", pool: ["Quante ossa ha un adulto?=206"])
        XCTAssertEqual(input(ids[0]), "number")
        for (index, value) in ["200", "1.206", "212", "ciao", "206"].enumerated() {
            XCTAssertEqual(send(ids[index], "number", value), value == "ciao" ? 400 : 200)
        }
        XCTAssertNil(try number().target, "il numero giusto si vede solo alla fine")
        XCTAssertNil(game(ids[0])["answer"])
        play.reveal()
        let state = try number()
        XCTAssertEqual(state.target, 206)
        XCTAssertEqual(state.ranking.map(\.value), [206, 200, 212, 1_206])
        XCTAssertEqual(coins(5), [3, 2, 3, 0, 5])
        XCTAssertEqual(game(ids[4])["place"] as? Int, 1)
        XCTAssertEqual(game(ids[2])["place"] as? Int, 2)
    }

    func testNumbersAreReadWithOrWithoutThousandsSeparators() {
        XCTAssertEqual(ClosestGame.parse("1.200"), 1200)
        XCTAssertEqual(ClosestGame.parse(" 1 200 "), 1200)
        XCTAssertEqual(ClosestGame.parse("1\u{202f}200"), 1200)
        XCTAssertEqual(ClosestGame.parse("86,400"), 86400)
        XCTAssertEqual(ClosestGame.parse("-5"), -5)
        XCTAssertNil(ClosestGame.parse("3,5"))
        XCTAssertNil(ClosestGame.parse("12.34"))
        XCTAssertNil(ClosestGame.parse(""))
        XCTAssertNil(ClosestGame.parse(nil))
        XCTAssertNil(ClosestGame.parse("99999999999999999999"))
    }

    func testAGuestCanWriteTheClosestQuestionAboutThePhotoOnTheScreen() throws {
        join(3)
        XCTAssertNil(play.start(.closest, prompt: "Domanda di un invitato"), "serve qualcuno con la pagina aperta")
        open(3)
        let asker = try XCTUnwrap(play.start(.closest, prompt: "Domanda di un invitato")?.special?.player)
        let others = ids.prefix(3).filter { $0 != asker }
        XCTAssertEqual(input(asker), "ask")
        XCTAssertEqual(input(others[0]), "none")
        XCTAssertEqual(send(others[0], "number", "7"), 409, "prima serve la domanda")
        play.reveal()
        XCTAssertEqual(play.current()?.revealed, false, "senza domanda non c'è niente da mostrare")
        XCTAssertEqual(send(asker, "ask", "tante", text: "Quante candeline ci sono?"), 400)
        XCTAssertEqual(send(asker, "ask", "18", text: "Quante candeline ci sono?"), 200)
        XCTAssertEqual(send(asker, "number", "18"), 409)
        XCTAssertEqual(send(others[0], "number", "20"), 200)
        XCTAssertEqual(game(others[1])["secret"] as? String, "Quante candeline ci sono?")
        play.reveal()
        XCTAssertEqual(try number().target, 18)
        XCTAssertEqual(play.coins(of: others[0]), 5)
        XCTAssertEqual(play.coins(of: asker), 2)
        XCTAssertNotEqual(play.start(.closest, prompt: "Domanda di un invitato")?.special?.player, asker, "la volta dopo tocca a un altro")
    }

    func testAPhoneThatOnlyTypedItsNameIsInTheGame() {
        open(5)
        XCTAssertNil(play.start(.wolves, prompt: "Lupi"), "senza nome non ci sono")
        for id in ids.prefix(5) { XCTAssertEqual(play.handle(["player": id, "command": "hello", "name": name(id)]).status, 200) }
        XCTAssertEqual(hub.participants().map(\.name), ids.prefix(5).map(name))
        XCTAssertNotNil(play.start(.wolves, prompt: "Lupi"))
        // Vale anche a gioco in corso, senza il codice della partita.
        XCTAssertEqual(play.handle(["player": ids[5], "command": "hello", "name": "Tardi"]).status, 200)
        XCTAssertEqual(hub.nameOf(ids[5]), "Tardi")
    }

    func testHowWellDoYouKnowMe() throws {
        join(1)
        let questions = ["Cosa porterei su un'isola?=Un libro/Il telefono/Una chitarra/Il gatto", "Il mio piatto preferito?=Pizza/Pasta/Sushi/Gelato"]
        XCTAssertNil(play.start(.know, prompt: "Quanto mi conosci?", pool: questions))
        join(3)
        play.start(.know, prompt: "Quanto mi conosci?", pool: questions)
        XCTAssertEqual(input(ids[1]), "volunteer")
        XCTAssertNil(game(ids[1])["secret"])
        XCTAssertEqual(send(ids[0], "vote", "0"), 409)
        XCTAssertEqual(send(ids[1], "me"), 200)
        XCTAssertEqual(send(ids[2], "me"), 409, "il posto è preso")
        XCTAssertEqual(try choice().person, "Invitato 1")
        XCTAssertEqual(send(ids[0], "vote", "2"), 200)
        play.reveal()
        XCTAssertEqual(play.current()?.revealed, false, "finché non ha risposto non si scopre niente")
        XCTAssertEqual(send(ids[1], "vote", "2"), 200)
        XCTAssertEqual(send(ids[2], "vote", "3"), 200)
        XCTAssertTrue(try choice().personReady)
        XCTAssertNil(game(ids[0])["answer"])
        XCTAssertFalse(try choice().options.contains(where: \.right))
        play.reveal()
        XCTAssertEqual(try choice().options.map(\.right), [false, false, true, false])
        XCTAssertEqual(try choice().scores, [Score(name: "Invitato 0", points: 1)])
        XCTAssertEqual(game(ids[0])["right"] as? Bool, true)
        XCTAssertEqual(game(ids[2])["right"] as? Bool, false)
        XCTAssertEqual(coins(3), [2, 0, 0])
        play.start(.know, prompt: "Quanto mi conosci?", pool: questions)
        XCTAssertEqual(try choice().person, "Invitato 1", "resta la stessa persona")
        XCTAssertEqual(try choice().scores, [Score(name: "Invitato 0", points: 1)])
        play.changePerson()
        play.start(.know, prompt: "Quanto mi conosci?", pool: questions)
        XCTAssertNil(try choice().person)
        XCTAssertTrue(try choice().scores.isEmpty)
    }

    func testTheCrazyDictionaryHidesTheTruthAmongTheMadeUpDefinitions() throws {
        join(3)
        play.start(.dictionary, prompt: "Dizionario pazzo", pool: ["Zimarra=Lunga sopravveste con le maniche"])
        play.startVoting()
        XCTAssertEqual(play.current()?.voting, false, "senza definizioni non si vota")
        XCTAssertEqual(game(ids[0])["secret"] as? String, "Zimarra")
        XCTAssertEqual(send(ids[0], nil, text: "Una zia di Zamarra"), 200)
        XCTAssertEqual(send(ids[1], nil, text: "Chitarra scordata"), 200)
        XCTAssertEqual(send(ids[1], nil, text: "Chitarra senza corde"), 200, "si può correggere")
        XCTAssertEqual(send(ids[2], nil, text: "  "), 400)
        play.startVoting()
        XCTAssertEqual(Set(options(ids[0]).map(\.text)), ["Chitarra senza corde", "Lunga sopravveste con le maniche"], "la propria non c'è")
        let all = Dictionary(uniqueKeysWithValues: options(ids[2]).map { ($0.text, $0.id) })
        XCTAssertEqual(all.count, 3)
        XCTAssertEqual(send(ids[0], "vote", all["Una zia di Zamarra"]), 400)
        XCTAssertEqual(send(ids[0], "vote", all["Chitarra senza corde"]), 200)
        XCTAssertEqual(send(ids[1], "vote", all["Lunga sopravveste con le maniche"]), 200)
        XCTAssertEqual(send(ids[2], "vote", all["Chitarra senza corde"]), 200)
        XCTAssertTrue(try choice().options.allSatisfy { $0.author == nil && !$0.right && $0.voters.isEmpty }, "autori e verità restano nascosti")
        play.reveal()
        let truth = try XCTUnwrap(try choice().options.first(where: \.right))
        XCTAssertEqual(truth.text, "Lunga sopravveste con le maniche")
        XCTAssertEqual(truth.voters, ["Invitato 1"])
        XCTAssertEqual(try choice().options.first { $0.voters.count == 2 }?.author, "Invitato 1")
        // Una per aver scritto, due per aver indovinato, una per ogni ingannato.
        XCTAssertEqual(coins(3), [1, 5, 0])
        XCTAssertEqual(game(ids[1])["points"] as? Int, 2)
    }

    func testWithManyDefinitionsOnlyAFewAreReadOut() throws {
        join(12)
        play.start(.dictionary, prompt: "Dizionario pazzo", pool: ["Zimarra=Sopravveste"])
        for (index, player) in ids.enumerated() { send(player, nil, text: "Definizione numero \(index)") }
        play.startVoting()
        XCTAssertEqual(try choice().options.count, 8)
    }

    func testTabooSidesAlternateAndOpponentsBurnTheWords() throws {
        let cards = (1...30).map { "Parola \($0)=a\($0),b\($0),c\($0),d\($0),e\($0)" }
        join(6)
        open(3)
        XCTAssertNil(play.start(.taboo, prompt: "Parole vietate", pool: cards), "servono quattro telefoni")
        open(6)
        play.start(.taboo, prompt: "Parole vietate", pool: cards)
        let describer = try XCTUnwrap(play.current()?.special?.player)
        let side = try taboo().side
        let mates = ids.prefix(6).filter { $0 != describer && game($0)["side"] as? Int == side }
        let rivals = ids.prefix(6).filter { game($0)["side"] as? Int != side }
        XCTAssertEqual(rivals.count, 3)
        XCTAssertEqual(input(describer), "taboo")
        XCTAssertEqual((game(describer)["forbidden"] as? [String])?.count, 5)
        XCTAssertNil(game(mates[0])["secret"], "chi indovina non vede la parola")
        XCTAssertEqual(game(describer)["secret"] as? String, game(rivals[0])["secret"] as? String)
        XCTAssertEqual(input(rivals[0]), "foul")
        XCTAssertNil(try taboo().last, "sulla TV la parola non c'è")

        let first = try XCTUnwrap(game(describer)["secret"] as? String)
        XCTAssertEqual(send(mates[0], "guessed"), 409)
        XCTAssertEqual(send(mates[0], "foul"), 409)
        XCTAssertEqual(send(describer, "guessed"), 200)
        let second = try XCTUnwrap(game(describer)["secret"] as? String)
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(send(rivals[0], "foul"), 200)
        let third = try XCTUnwrap(game(describer)["secret"] as? String)
        XCTAssertEqual(send(rivals[1], "foul", wait: 0.1), 200, "il secondo avversario non brucia la parola dopo")
        XCTAssertEqual(game(describer)["secret"] as? String, third)
        XCTAssertEqual(send(describer, "guessed", wait: 0.1), 429, "un doppio tocco non conta")
        for _ in 0..<3 { XCTAssertEqual(send(describer, "skip"), 200) }
        XCTAssertEqual(send(describer, "skip"), 409, "i passo sono finiti")
        XCTAssertEqual(try taboo().guessed, [first])
        XCTAssertEqual(try taboo().burned, [second])
        XCTAssertEqual(try taboo().scores, [1, 1])
        XCTAssertEqual(play.coins(of: describer), 2)
        XCTAssertEqual(play.coins(of: rivals[0]), 1)
        clock.advance(TabooGame.turn)
        play.tick()
        XCTAssertEqual(play.current()?.revealed, true)
        XCTAssertNotNil(try taboo().last)
        XCTAssertEqual(send(describer, "guessed"), 409)

        open(6)
        play.start(.taboo, prompt: "Parole vietate", pool: cards)
        XCTAssertEqual(try taboo().side, 1 - side, "tocca agli altri")
        XCTAssertEqual(try taboo().scores, [1, 1], "i punti restano")
    }

    func testTabooUsesTheSquadsOfTheTeamChallenge() throws {
        let cards = (1...30).map { "Parola \($0)=a,b,c,d,e" }
        join(5)
        play.teams.start(["Sposa", "Sposo"])
        for (index, team) in [0, 0, 1, 1].enumerated() { _ = play.teams.join(ids[index], team) }
        open(5)
        play.start(.taboo, prompt: "Parole vietate", pool: cards)
        XCTAssertEqual(try taboo().names, ["Sposa", "Sposo"])
        let describer = try XCTUnwrap(play.current()?.special?.player)
        XCTAssertTrue(ids.prefix(2).contains(describer))
        XCTAssertEqual(input(ids[4]), "none", "chi non ha squadra guarda")
        XCTAssertNil(game(ids[4])["secret"])
        send(describer, "guessed")
        XCTAssertEqual(play.teams.state()?.teams[0].points, 2)
    }

    private func startWolves(_ count: Int) throws -> [String: String] {
        join(count)
        open(count)
        XCTAssertNotNil(play.start(.wolves, prompt: "Lupi e villaggio"))
        return Dictionary(uniqueKeysWithValues: ids.prefix(count).map { ($0, game($0)["role"] as? String ?? "") })
    }

    private func option(_ player: String, _ target: String) -> String { options(player).first { $0.text == name(target) }?.id ?? "?" }

    func testWolvesRolesDependOnHowManyPlay() {
        func count(_ people: Int) -> [WolvesState.Role: Int] { Dictionary(WolvesGame.roles(for: people).map { ($0, 1) }, uniquingKeysWith: +) }
        XCTAssertEqual(count(5), [.wolf: 1, .seer: 1, .villager: 3])
        for people in 5...40 {
            XCTAssertEqual(count(people).values.reduce(0, +), people)
            XCTAssertLessThan((count(people)[.wolf] ?? 0) * 2, people, "i lupi sono in minoranza")
        }
        XCTAssertEqual(count(8)[.wolf], 2)
        XCTAssertEqual(count(8)[.guardian], 1)
    }

    func testWolvesANightAVoteAndTheVillageWins() throws {
        join(4)
        open(4)
        XCTAssertNil(play.start(.wolves, prompt: "Lupi e villaggio"), "in quattro non si gioca")
        let roles = try startWolves(6)
        let six = ids.prefix(6)
        let wolf = try XCTUnwrap(six.first { roles[$0] == "wolf" })
        let seer = try XCTUnwrap(six.first { roles[$0] == "seer" })
        let guardian = try XCTUnwrap(six.first { roles[$0] == "guard" })
        let villagers = six.filter { roles[$0] == "villager" }
        let victim = villagers[0]
        XCTAssertTrue(try wolves().seats.allSatisfy { $0.role == nil }, "la TV non sa i ruoli")
        XCTAssertEqual(input(wolf), "seen")
        for id in six { XCTAssertEqual(send(id, "seen", wait: 0.1), 200) }
        play.tick()
        XCTAssertEqual(try wolves().phase, .night)
        XCTAssertEqual(try wolves().night, 1)
        XCTAssertTrue(six.allSatisfy { input($0) == "wolves" }, "tutti toccano un nome: nessuno si fa scoprire")

        XCTAssertEqual(send(wolf, "wolves", "99"), 400)
        XCTAssertEqual(send(wolf, "wolves", option(wolf, victim)), 200)
        XCTAssertEqual(send(seer, "wolves", option(seer, wolf)), 200)
        XCTAssertEqual((game(seer)["seen"] as? [String: Any])?["wolf"] as? Bool, true)
        XCTAssertEqual(send(seer, "wolves", option(seer, victim)), 409, "una domanda per notte")
        XCTAssertEqual(send(guardian, "wolves", option(guardian, victim)), 200)
        for id in villagers { XCTAssertEqual(send(id, "wolves", option(id, wolf)), 200) }
        play.tick()
        XCTAssertEqual(try wolves().phase, .night, "la notte dura almeno un po'")
        clock.advance(WolvesGame.nightMinimum)
        play.tick()
        XCTAssertEqual(try wolves().phase, .day)
        XCTAssertTrue(try wolves().saved, "il guardiano l'ha salvato")
        XCTAssertEqual(try wolves().living, 6)

        play.startVoting()
        XCTAssertEqual(try wolves().phase, .vote)
        for id in six where id != wolf { XCTAssertEqual(send(id, "wolves", option(id, wolf)), 200) }
        XCTAssertEqual(send(wolf, "wolves", "\(WolvesGame.nobody)"), 200, "ci si può astenere")
        play.tick()
        let end = try wolves()
        XCTAssertEqual(end.phase, .over)
        XCTAssertEqual(end.villageWon, true)
        XCTAssertEqual(end.victim?.name, name(wolf))
        XCTAssertEqual(end.victim?.votes, 5)
        XCTAssertEqual(play.current()?.revealed, true)
        XCTAssertEqual(play.coins(of: wolf), 0)
        XCTAssertEqual(play.coins(of: victim), 5)
        XCTAssertEqual(game(victim)["won"] as? Bool, true)
        XCTAssertEqual((game(victim)["roles"] as? [[String: Any]])?.count, 6)
    }

    func testWolvesTheHostCanShortenTheNightButNotBelowTheMinimum() throws {
        _ = try startWolves(6)
        play.startVoting()
        XCTAssertEqual(try wolves().phase, .night)
        play.startVoting()
        XCTAssertEqual(try wolves().phase, .night)
        XCTAssertEqual(try wolves().deadline.timeIntervalSince(clock.now), WolvesGame.nightMinimum, accuracy: 0.01)
        clock.advance(WolvesGame.nightMinimum)
        play.tick()
        XCTAssertEqual(try wolves().phase, .day)
    }

    func testWolvesWinWhenTheyAreAsManyAsTheOthers() throws {
        let roles = try startWolves(5)
        let wolf = try XCTUnwrap(ids.first { roles[$0] == "wolf" })
        var prey = ids.prefix(5).filter { $0 != wolf }
        play.startVoting()
        // Il guardiano non c'è in cinque: ogni notte ne sparisce uno, e di giorno nessuno si mette d'accordo.
        for night in 0..<3 {
            XCTAssertEqual(try wolves().phase, .night)
            let victim = prey.removeFirst()
            send(wolf, "wolves", option(wolf, victim))
            clock.advance(WolvesGame.nightTime)
            play.tick()
            XCTAssertEqual(try wolves().victim?.name, name(victim))
            XCTAssertEqual(try wolves().victim?.role?.rawValue, roles[victim], "chi è uscito si scopre")
            XCTAssertEqual(send(victim, "wolves", "0"), 409)
            if night < 2 {
                play.startVoting()
                clock.advance(WolvesGame.voteTime)
                play.tick()
                XCTAssertEqual(try wolves().phase, .verdict)
                XCTAssertNil(try wolves().victim)
                clock.advance(WolvesGame.verdictTime)
                play.tick()
            }
        }
        XCTAssertEqual(try wolves().villageWon, false)
        XCTAssertEqual(play.coins(of: wolf), 5)
        XCTAssertEqual(play.coins(of: prey[0]), 0)
    }

    /// Porta avanti l'orologio finché la sequenza arriva alla fase `phase`.
    private func until(_ phase: SequenceState.Phase, line: UInt = #line) throws {
        for _ in 0..<600 {
            if try sequence().phase == phase { return }
            clock.advance(0.1)
            play.tick()
        }
        XCTFail("la fase \(phase) non arriva", line: line)
    }

    @discardableResult
    private func answer(_ player: String, right: Bool) throws -> (status: Int, json: String) {
        let pads = try sequence().sequence.map { right ? $0 : ($0 + 1) % 4 }
        return play.handle(["player": player, "round": play.current()?.round ?? "", "command": "sequence", "target": pads.map(String.init).joined()])
    }

    func testSequenceWhoIsWrongOrLateIsOutAndTheLastOneWins() throws {
        join(3)
        XCTAssertNil(play.start(.sequence, prompt: "Ripeti la sequenza"))
        open(3)
        play.start(.sequence, prompt: "Ripeti la sequenza")
        XCTAssertEqual(try answer(ids[0], right: true).status, 409, "mentre la TV mostra non si risponde")
        XCTAssertEqual(input(ids[0]), "none")
        try until(.repeat)
        XCTAssertEqual(input(ids[0]), "sequence")
        XCTAssertEqual(try sequence().sequence.count, 3)
        XCTAssertEqual(try answer(ids[0], right: true).json, #"{"status":"correct"}"#)
        XCTAssertEqual(try answer(ids[0], right: true).status, 409)
        XCTAssertEqual(try answer(ids[1], right: true).status, 200)
        XCTAssertEqual(try answer(ids[2], right: false).json, #"{"status":"wrong"}"#)
        play.tick()
        XCTAssertEqual(try sequence().phase, .pause, "hanno risposto tutti: si va avanti senza aspettare")
        XCTAssertEqual(try sequence().out, ["Invitato 2"])
        try until(.repeat)
        XCTAssertEqual(try sequence().sequence.count, 4)
        XCTAssertEqual(try answer(ids[2], right: true).status, 409, "chi è fuori guarda")
        try answer(ids[0], right: true)
        try until(.over)
        XCTAssertEqual(try sequence().winners, ["Invitato 0"], "l'altro non ha risposto in tempo")
        XCTAssertEqual(try sequence().out, ["Invitato 1", "Invitato 2"])
        XCTAssertEqual(play.current()?.revealed, true)
        XCTAssertEqual(coins(3), [7, 1, 0])
        XCTAssertEqual(game(ids[0])["won"] as? Bool, true)
    }

    func testSequenceAllOutTogetherIsATieAndOneCanPlayAlone() throws {
        join(2)
        open(2)
        play.start(.sequence, prompt: "Ripeti la sequenza")
        try until(.repeat)
        for id in ids.prefix(2) { try answer(id, right: true) }
        play.tick()
        try until(.repeat)
        for id in ids.prefix(2) { try answer(id, right: false) }
        play.tick()
        XCTAssertEqual(try sequence().winners.sorted(), ["Invitato 0", "Invitato 1"])

        open(2)
        play.start(.sequence, prompt: "Ripeti la sequenza")
        clock.advance(60)
        // Nessuno risponde al primo livello.
        for _ in 0..<3 { play.tick() }
        XCTAssertTrue(try sequence().winners.isEmpty)
        XCTAssertEqual(play.current()?.revealed, true)

        clock.advance(20)
        open(1)
        play.start(.sequence, prompt: "Ripeti la sequenza")
        for _ in 0..<4 {
            try until(.repeat)
            try answer(ids[0], right: true)
            play.tick()
        }
        XCTAssertEqual(try sequence().level, 4, "da soli si continua")
        XCTAssertEqual(play.current()?.revealed, false)
    }

    func testOtherPartyCommandsStillWorkAndClearForgetsEverything() {
        join(6)
        play.teams.start(["Uno", "Due"])
        play.bingo.start((1...30).map { "Cosa \($0)" })
        play.start(.rather, prompt: "Preferiresti…?", pool: ["a=b"])
        XCTAssertEqual(send(ids[0], "team", "1"), 200)
        XCTAssertEqual(send(ids[0], "bingo", "1"), 200)
        XCTAssertEqual(play.handle(["player": ids[0], "round": "vecchio", "command": "vote", "target": "0"]).status, 409, "un giro vecchio non vale")
        play.clear()
        XCTAssertNil(play.current())
    }
}
