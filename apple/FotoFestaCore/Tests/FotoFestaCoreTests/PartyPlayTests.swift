import FotoFestaCore
import XCTest

final class PartyPlayTests: XCTestCase {
    private let clock = TestClock()
    private let giulia = "player-giulia"
    private let marco = "player-marco"
    private let sara = "player-sara"
    private let anna = "player-anna"
    private var hub: PartyHub!
    private var play: PartyPlay!

    override func setUp() {
        super.setUp()
        let clock = clock
        hub = PartyHub(now: { clock.now })
        play = PartyPlay(hub: hub, now: { clock.now }, random: { $0 - 1 })
    }

    private func join() {
        hub.join(player: giulia, name: "Giulia")
        hub.join(player: marco, name: "Marco")
        hub.join(player: sara, name: "Sara")
    }

    @discardableResult
    private func send(_ player: String, _ fields: [String: String]) -> (status: Int, json: String) {
        clock.advance(3)
        var form = ["type": "play", "player": player, "round": play.current()?.round ?? ""]
        form.merge(fields) { _, new in new }
        return play.handle(form)
    }

    private func phone(_ player: String) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: Data(play.phoneJSON(player: player).utf8))) as? [String: Any] ?? [:]
    }

    private func game(_ player: String) -> [String: Any] { phone(player)["game"] as? [String: Any] ?? [:] }

    func testGamesThatNeedAGuestWaitForNames() {
        XCTAssertNil(play.start(.drawGuess, prompt: "Disegna", pool: ["gatto"]))
        XCTAssertNil(play.start(.mole, prompt: "Talpa", pool: ["ananas"]))
        hub.join(player: giulia, name: "Giulia")
        XCTAssertNil(play.start(.compliments, prompt: "Complimenti"))
        XCTAssertNotNil(play.start(.drawGuess, prompt: "Disegna", pool: ["gatto"]))
    }

    func testDrawAndGuess() throws {
        join()
        let drawer = try XCTUnwrap(play.start(.drawGuess, prompt: "Indovina il disegno", pool: ["gatto"])?.special?.player)
        let guesser = try XCTUnwrap([giulia, marco, sara].first { $0 != drawer })
        // Solo chi disegna vede la parola.
        XCTAssertEqual(game(drawer)["secret"] as? String, "gatto")
        XCTAssertEqual(game(drawer)["input"] as? String, "draw")
        XCTAssertNil(game(guesser)["secret"])
        XCTAssertEqual(game(guesser)["input"] as? String, "text")

        XCTAssertEqual(send(drawer, ["drawing": "0,100,100,500,500;2,10,10,20,20"]).status, 200)
        XCTAssertEqual(send(drawer, ["drawing": "0,100,1200"]).status, 400)
        XCTAssertEqual(play.current()?.entries.filter { $0.drawing != nil }.count, 1)
        XCTAssertEqual(send(guesser, ["text": "cane"]).json, #"{"status":"wrong"}"#)
        XCTAssertEqual(send(guesser, ["text": "È un GATTO!"]).json, #"{"status":"correct"}"#)
        let done = try XCTUnwrap(play.current())
        XCTAssertTrue(done.revealed)
        XCTAssertEqual(done.winner?.player, guesser)
        XCTAssertEqual(play.coins(of: guesser), 3)
        XCTAssertEqual(play.coins(of: drawer), 2)
        XCTAssertEqual(send(guesser, ["text": "gatto"]).status, 409)
        XCTAssertEqual(game(guesser)["answer"] as? String, "gatto")
    }

    func testGuessesIgnoreCaseAccentsAndPunctuation() {
        XCTAssertTrue(PartyPlay.guessMatches("  il CAFFÈ!! ", word: "caffe"))
        XCTAssertTrue(PartyPlay.guessMatches("torta", word: "Torta"))
        XCTAssertFalse(PartyPlay.guessMatches("tortellini", word: "torta"))
        XCTAssertFalse(PartyPlay.guessMatches("qualcosa", word: ""))
    }

    func testDrawingsAreCheckedAndParsed() {
        XCTAssertTrue(PartyPlay.isValidDrawing("1,0,0,1000,1000"))
        XCTAssertFalse(PartyPlay.isValidDrawing(""))
        XCTAssertFalse(PartyPlay.isValidDrawing("9,0,0"))
        XCTAssertFalse(PartyPlay.isValidDrawing("1,0"))
        XCTAssertFalse(PartyPlay.isValidDrawing("1,0,0,<b>"))
        XCTAssertFalse(PartyPlay.isValidDrawing("1," + String(repeating: "5,", count: 11_000) + "5"))
        let strokes = PartyPlay.strokes("3,0,500,1000,250")
        XCTAssertEqual(strokes.first?.color, 3)
        XCTAssertEqual(strokes.first?.points.first?.y ?? 0, 0.5, accuracy: 0.001)
    }

    func testTheStoryShowsOnlyTheLastSentenceAndNobodyWritesTwiceInARow() {
        join()
        play.start(.story, prompt: "Romanzo", pool: ["C'era una volta una festa."])
        XCTAssertEqual(game(giulia)["previous"] as? String, "C'era una volta una festa.")
        XCTAssertEqual(send(giulia, ["text": "Arrivò un drago."]).status, 200)
        XCTAssertEqual(send(giulia, ["text": "E ballò."]).status, 409)
        XCTAssertEqual(game(marco)["previous"] as? String, "Arrivò un drago.")
        XCTAssertEqual(send(marco, ["text": "Il drago aveva fame."]).status, 200)
        play.reveal()
        XCTAssertEqual(play.current()?.entries.map(\.text), ["Arrivò un drago.", "Il drago aveva fame."])
    }

    func testWhisperPassesTheTurnOnePhoneAtATime() {
        join()
        play.start(.whisper, prompt: "Telefono senza fili", pool: ["Un elefante in bicicletta"])
        let first = game(giulia)
        XCTAssertEqual(first["turn"] as? Bool, true)
        XCTAssertEqual(first["input"] as? String, "draw")
        XCTAssertEqual(first["previous"] as? String, "Un elefante in bicicletta")
        XCTAssertEqual(game(marco)["turn"] as? Bool, false)
        XCTAssertEqual(send(giulia, ["drawing": "0,1,1,2,2"]).status, 200)
        let second = game(marco)
        XCTAssertEqual(second["turn"] as? Bool, true)
        XCTAssertEqual(second["input"] as? String, "text")
        XCTAssertEqual(second["previousDrawing"] as? String, "0,1,1,2,2")
        XCTAssertEqual(send(sara, ["text": "Non è il mio turno"]).status, 409)
        // Chi non risponde in tempo perde il turno.
        clock.advance(PartyPlay.whisperTurn + 1)
        XCTAssertEqual(game(sara)["turn"] as? Bool, true)
    }

    func testSecretComplimentsBecomeAnonymousMessages() {
        join()
        play.start(.compliments, prompt: "Complimenti segreti")
        XCTAssertEqual(game(giulia)["choices"] as? [String], ["Marco", "Sara"])
        XCTAssertEqual(send(giulia, ["target": "Giulia", "text": "Sono bravissima"]).status, 400)
        XCTAssertEqual(send(giulia, ["target": "Marco", "text": "Balli benissimo"]).status, 200)
        XCTAssertEqual(hub.approvedMessages().map(\.text), ["💌 Marco: Balli benissimo"])
        XCTAssertNil(hub.approvedMessages().first?.name)
        XCTAssertEqual(play.coins(of: giulia), 1)
    }

    func testMissionsTagThePhotosThatCompleteThem() throws {
        join()
        play.start(.missions, prompt: "Missioni", pool: ["Una foto con gli occhiali", "Un brindisi"])
        let missionGiulia = try XCTUnwrap(game(giulia)["secret"] as? String)
        let missionMarco = try XCTUnwrap(game(marco)["secret"] as? String)
        XCTAssertNotEqual(missionGiulia, missionMarco)
        XCTAssertEqual(play.photoArrived(player: giulia, photoID: "foto-1")?.text, missionGiulia)
        XCTAssertEqual(play.tag("foto-1")?.text, missionGiulia)
        XCTAssertNil(play.photoArrived(player: nil, photoID: "foto-2"))
        XCTAssertEqual(play.coins(of: giulia), 2)
        play.photoArrived(player: giulia, photoID: "foto-3")
        XCTAssertEqual(play.coins(of: giulia), 2)
        XCTAssertEqual(play.taggedPhotos(round: try XCTUnwrap(play.current()?.round)), ["foto-1", "foto-3"])
    }

    func testPaparazziRewardTheFirstThreePhotographersButNotTheStar() throws {
        join()
        hub.join(player: "player-luca", name: "Luca")
        hub.join(player: "player-anna", name: "Anna")
        let star = try XCTUnwrap(play.start(.paparazzi, prompt: "Paparazzi")?.special)
        let others = [giulia, marco, sara, "player-luca", "player-anna"].filter { $0 != star.player }
        XCTAssertNil(play.photoArrived(player: star.player, photoID: "selfie"))
        for (index, player) in others.enumerated() { play.photoArrived(player: player, photoID: "foto-\(index)") }
        XCTAssertEqual(others.map { play.coins(of: $0) }, [3, 2, 1, 0])
        XCTAssertEqual(play.tag("foto-0")?.text, star.name)
    }

    func testTheSameMomentCountsOnlyPhotosInTheMinuteAfterTheSignal() throws {
        join()
        let momentAt = try XCTUnwrap(play.start(.sameMoment, prompt: "Lo stesso istante")?.momentAt)
        XCTAssertEqual((game(giulia)["moment"] as? NSNumber)?.int64Value, Int64(momentAt.timeIntervalSince1970 * 1000))
        XCTAssertNil(play.photoArrived(player: giulia, photoID: "presto"))
        clock.advance(PartyPlay.momentDelay + 5)
        XCTAssertNotNil(play.photoArrived(player: giulia, photoID: "giusto"))
        clock.advance(PartyPlay.momentWindow)
        XCTAssertNil(play.photoArrived(player: marco, photoID: "tardi"))
    }

    func testTheMoleWinsUnlessMostGuestsVoteForThem() throws {
        join()
        let mole = try XCTUnwrap(play.start(.mole, prompt: "Chi è la talpa?", pool: ["Fai dire «ananas» a tre persone"])?.special)
        XCTAssertEqual(game(mole.player)["secret"] as? String, "Fai dire «ananas» a tre persone")
        let others = [giulia, marco, sara].filter { $0 != mole.player }
        XCTAssertNil(game(others[0])["secret"])
        XCTAssertEqual(send(others[0], ["command": "vote", "target": mole.name]).status, 409)
        play.startVoting()
        XCTAssertEqual(game(others[0])["input"] as? String, "choice")
        for player in others { XCTAssertEqual(send(player, ["command": "vote", "target": mole.name]).status, 200) }
        play.reveal()
        XCTAssertTrue(play.moleCaught())
        XCTAssertEqual(game(others[0])["caught"] as? Bool, true)
        XCTAssertEqual(others.map { play.coins(of: $0) }, [2, 2])
        XCTAssertEqual(play.coins(of: mole.player), 0)
        XCTAssertEqual(play.current()?.votes.first?.name, mole.name)
    }

    func testTheTimeCapsuleStaysHiddenUntilItIsOpened() {
        join()
        play.start(.capsule, prompt: "Capsula del tempo")
        XCTAssertEqual(send(giulia, ["text": "Imparerò a ballare"]).status, 200)
        XCTAssertNil(game(marco)["entries"])
        play.reveal()
        XCTAssertEqual(game(marco)["entries"] as? [String], ["Giulia: Imparerò a ballare"])
    }

    func testTheQRTreasureGoesToTheFirstThreePhones() {
        join()
        hub.join(player: "player-luca", name: "Luca")
        let token = play.startTreasure()
        XCTAssertEqual(send(giulia, ["command": "treasure", "token": "sbagliato"]).status, 400)
        XCTAssertEqual(send(giulia, ["command": "treasure", "token": token]).status, 200)
        XCTAssertEqual(send(giulia, ["command": "treasure", "token": token]).status, 409)
        XCTAssertEqual(send(marco, ["command": "treasure", "token": token]).status, 200)
        XCTAssertEqual(send(sara, ["command": "treasure", "token": token]).status, 200)
        XCTAssertNil(play.currentTreasure())
        XCTAssertEqual(send("player-luca", ["command": "treasure", "token": token]).status, 410)
        XCTAssertEqual([giulia, marco, sara].map { play.coins(of: $0) }, [3, 2, 1])
        XCTAssertEqual(play.treasureFinders(), ["Giulia", "Marco", "Sara"])
    }

    func testCoinsMakeALeaderboardAndLightsReachEveryPhone() {
        join()
        play.award(marco, amount: 5)
        play.award(giulia, amount: 5)
        play.award(sara, amount: 1)
        XCTAssertEqual(play.leaderboard().map(\.name), ["Marco", "Giulia", "Sara"])
        XCTAssertEqual(phone(marco)["coins"] as? Int, 5)
        play.setLights(.wave)
        XCTAssertEqual((phone(sara)["lights"] as? [String: Any])?["pattern"] as? String, "wave")
        play.clear()
        XCTAssertTrue(play.leaderboard().isEmpty)
        XCTAssertNil(phone(sara)["lights"])
    }

    // MARK: Didascalia, due verità, patata, squadre, bingo

    /// Come `setUp`, ma con numeri diversi a ogni chiamata: altrimenti le cartelle sarebbero tutte uguali.
    private func shuffled() {
        let clock = clock
        let numbers = Numbers()
        play = PartyPlay(hub: hub, now: { clock.now }, random: { numbers.next($0) })
    }

    private final class Numbers: @unchecked Sendable {
        private let lock = NSLock()
        private var state: UInt64 = 7

        func next(_ bound: Int) -> Int {
            lock.lock(); defer { lock.unlock() }
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(bound))
        }
    }

    private func options(_ player: String) -> [String] { (game(player)["options"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String } }

    func testTheMostVotedCaptionWinsAndStaysWithThePhoto() throws {
        join()
        play.start(.caption, prompt: "Che cosa sta pensando?", pool: ["foto-1"])
        play.startVoting()
        XCTAssertEqual(play.current()?.voting, false, "senza frasi non si vota")
        XCTAssertEqual(send(giulia, ["text": "Chi ha preso l'ultima fetta?"]).status, 200)
        XCTAssertEqual(send(giulia, ["text": "Non sono stato io"]).status, 200)
        XCTAssertEqual(send(marco, ["text": String(repeating: "x", count: 300)]).status, 200)
        XCTAssertEqual(play.current()?.entries.count, 2)
        XCTAssertEqual(play.current()?.entries.first { $0.player == marco }?.text?.count, PartyPlay.maxCaptionLength)
        XCTAssertEqual(game(giulia)["previous"] as? String, "Non sono stato io")
        XCTAssertEqual(play.coins(of: giulia), 1, "una moneta sola anche riscrivendo la frase")
        let early = try XCTUnwrap(play.current()?.entries.first?.id)
        XCTAssertEqual(send(sara, ["command": "vote", "target": early]).status, 409)

        play.startVoting()
        XCTAssertEqual(send(sara, ["text": "Tardi"]).status, 409, "durante il voto non si scrive più")
        XCTAssertEqual(game(giulia)["input"] as? String, "choice")
        XCTAssertEqual(options(giulia).count, 1, "la propria non si vede tra le scelte")
        XCTAssertNil(game(giulia)["winner"])
        let best = try XCTUnwrap(play.current()?.entries.first { $0.player == giulia }?.id)
        XCTAssertEqual(send(giulia, ["command": "vote", "target": best]).status, 400)
        XCTAssertEqual(send(marco, ["command": "vote", "target": best]).status, 200)
        XCTAssertEqual(send(sara, ["command": "vote", "target": best]).status, 200)
        XCTAssertEqual(game(sara)["voted"] as? String, best)
        XCTAssertEqual(play.current()?.entryVotes, [best: 2])
        XCTAssertNil(play.caption("foto-1"))

        play.reveal()
        XCTAssertEqual(play.current()?.best?.text, "Non sono stato io")
        XCTAssertEqual(play.caption("foto-1")?.text, "Non sono stato io")
        XCTAssertEqual(play.caption("foto-1")?.name, "Giulia")
        XCTAssertEqual(play.coins(of: giulia), 6)
        XCTAssertEqual(game(giulia)["won"] as? Bool, true)
        XCTAssertEqual(game(marco)["winner"] as? String, "Giulia")
        // La didascalia resta anche dopo il gioco, fino alla fine della festa.
        play.stop()
        XCTAssertNotNil(play.caption("foto-1"))
        play.clear()
        XCTAssertNil(play.caption("foto-1"))
    }

    func testWithoutVotesNoCaptionWins() {
        join()
        play.start(.caption, prompt: "Che cosa sta pensando?", pool: ["foto-1"])
        send(giulia, ["text": "Boh"])
        play.startVoting()
        play.reveal()
        XCTAssertNil(play.current()?.best)
        XCTAssertNil(play.caption("foto-1"))
    }

    func testTwoTruthsAndALie() throws {
        join()
        let teller = try XCTUnwrap(play.start(.truths, prompt: "Due verità e una bugia")?.special?.player)
        let others = [giulia, marco, sara].filter { $0 != teller }
        XCTAssertEqual(game(teller)["input"] as? String, "truths")
        XCTAssertEqual(game(others[0])["input"] as? String, "none")
        let lines = ["command": "truths", "s1": "Ho nuotato con i delfini", "s2": "Parlo sei lingue", "s3": "Sono nata in treno"]
        XCTAssertEqual(send(others[0], lines.merging(["lie": "2"]) { $1 }).status, 409)
        XCTAssertEqual(send(teller, lines).status, 400, "manca la bugia")
        XCTAssertEqual(send(teller, ["command": "truths", "s1": "a", "s2": "a", "s3": "b", "lie": "1"]).status, 400, "tre frasi diverse")
        XCTAssertEqual(send(teller, ["command": "truths", "s1": "a", "s2": " ", "s3": "b", "lie": "1"]).status, 400, "tre frasi scritte")
        XCTAssertEqual(send(teller, lines.merging(["lie": "2"]) { $1 }).status, 200)
        XCTAssertEqual(send(teller, lines.merging(["lie": "1"]) { $1 }).status, 409)

        let state = try XCTUnwrap(play.current())
        XCTAssertTrue(state.voting)
        XCTAssertNil(state.lie, "la bugia non si sa prima della fine")
        let lie = try XCTUnwrap(state.statements.firstIndex(of: "Parlo sei lingue"))
        XCTAssertNil(game(others[0])["answer"])
        XCTAssertEqual(game(teller)["input"] as? String, "none")
        XCTAssertEqual(send(teller, ["command": "vote", "target": "\(lie)"]).status, 400)
        XCTAssertEqual(send(others[0], ["command": "vote", "target": "3"]).status, 400)
        XCTAssertEqual(send(others[0], ["command": "vote", "target": "\(lie)"]).status, 200)
        XCTAssertEqual(send(others[1], ["command": "vote", "target": "\((lie + 1) % 3)"]).status, 200)
        XCTAssertEqual(play.current()?.statementVotes[lie], 1)

        play.reveal()
        XCTAssertEqual(play.current()?.lie, lie)
        XCTAssertEqual(game(others[1])["answer"] as? String, "Parlo sei lingue")
        XCTAssertEqual(game(others[0])["right"] as? Bool, true)
        XCTAssertEqual(game(others[1])["right"] as? Bool, false)
        XCTAssertEqual(play.coins(of: others[0]), 2)
        XCTAssertEqual(play.coins(of: others[1]), 0)
        XCTAssertEqual(play.coins(of: teller), 1, "una moneta per chi ci è cascato")
        // Al turno dopo racconta qualcun altro.
        for _ in 0..<5 {
            let before = play.current()?.special?.player
            XCTAssertNotEqual(play.start(.truths, prompt: "Due verità e una bugia")?.special?.player, before)
        }
    }

    func testTheHotPotatoNeedsTwoOpenPagesMovesAndBursts() throws {
        join()
        XCTAssertNil(play.start(.potato, prompt: "Passala!", pool: ["Balla"]), "nessuna pagina aperta")
        _ = phone(giulia)
        _ = phone(marco)
        let first = try XCTUnwrap(play.start(.potato, prompt: "Passala!", pool: ["Balla"])?.special)
        let second = try XCTUnwrap([giulia, marco].first { $0 != first.player })
        let secondName = try XCTUnwrap(hub.nameOf(second))
        XCTAssertEqual(game(first.player)["you"] as? Bool, true)
        XCTAssertNil(game(first.player)["secret"], "la penitenza è una sorpresa")
        // Sara non ha la pagina aperta: non si può passare a chi non può rispondere.
        XCTAssertEqual((game(first.player)["choices"] as? [String])?.count, 1)
        func pass(_ from: String, to name: String) -> Int {
            clock.advance(1)
            _ = phone(giulia)
            _ = phone(marco)
            return play.handle(["player": from, "round": play.current()?.round ?? "", "command": "pass", "target": name]).status
        }
        XCTAssertEqual(pass(second, to: first.name), 409, "non ce l'ha")
        XCTAssertEqual(pass(first.player, to: "Sara"), 400)
        XCTAssertEqual(pass(first.player, to: secondName), 200)
        XCTAssertEqual(play.current()?.special?.player, second)
        XCTAssertEqual(play.coins(of: first.player), 1, "una moneta a chi la passa")

        // Chi la tiene chiude la pagina: dopo qualche secondo salta a chi c'è.
        for _ in 0..<4 { clock.advance(2); _ = phone(first.player) }
        XCTAssertEqual(play.current()?.special?.player, first.player)
        XCTAssertEqual(play.current()?.open, true)

        clock.advance(PartyPlay.potatoMinimum + PartyPlay.potatoSpread)
        play.tick()
        let burst = try XCTUnwrap(play.current())
        XCTAssertTrue(burst.revealed)
        XCTAssertEqual(burst.special?.player, first.player)
        XCTAssertEqual(game(second)["secret"] as? String, "Balla")
        XCTAssertEqual(pass(first.player, to: secondName), 409)
    }

    func testWhoIsMostLikelyToEveryoneVotesAndTheMajorityWinsCoins() throws {
        hub.join(player: giulia, name: "Giulia")
        XCTAssertNil(play.start(.likely, prompt: "Chi è più probabile che…", pool: ["arrivi tardi"]))
        join()
        let questions = ["arrivi tardi", "canti a squarciagola", "pianga al film"]
        let seen = (0..<3).compactMap { _ in play.start(.likely, prompt: "Chi è più probabile che…", pool: questions)?.secret }
        XCTAssertEqual(Set(seen), Set(questions), "le domande non si ripetono finché non sono uscite tutte")
        XCTAssertEqual(game(giulia)["input"] as? String, "choice")
        XCTAssertEqual(game(giulia)["secret"] as? String, seen.last)
        XCTAssertEqual((game(giulia)["choices"] as? [String])?.count, 3)
        // Ci si può votare anche da soli; un nome sconosciuto non vale; si può cambiare idea.
        XCTAssertEqual(send(marco, ["command": "vote", "target": "Marco"]).status, 200)
        XCTAssertEqual(send(giulia, ["command": "vote", "target": "Nessuno"]).status, 400)
        XCTAssertEqual(send(giulia, ["command": "vote", "target": "Sara"]).status, 200)
        XCTAssertEqual(send(giulia, ["command": "vote", "target": "Marco"]).status, 200)
        XCTAssertEqual(send(sara, ["command": "vote", "target": "Giulia"]).status, 200)
        XCTAssertEqual(game(giulia)["voted"] as? String, "Marco")
        XCTAssertEqual(play.current()?.votes.map { "\($0.name) \($0.votes)" }, ["Marco 2", "Giulia 1"])
        play.reveal()
        XCTAssertEqual(play.current()?.special?.name, "Marco")
        XCTAssertEqual(game(marco)["you"] as? Bool, true)
        XCTAssertEqual([marco, giulia, sara].map { play.coins(of: $0) }, [2, 2, 0])
        XCTAssertEqual(send(sara, ["command": "vote", "target": "Marco"]).status, 409)
        // In parità vincono tutti i primi, senza sceglierne uno.
        play.start(.likely, prompt: "Chi è più probabile che…", pool: questions)
        XCTAssertEqual(send(giulia, ["command": "vote", "target": "Sara"]).status, 200)
        XCTAssertEqual(send(sara, ["command": "vote", "target": "Giulia"]).status, 200)
        play.reveal()
        XCTAssertNil(play.current()?.special)
        XCTAssertEqual(game(marco)["winner"] as? String, "Sara · Giulia")
        XCTAssertEqual([marco, giulia, sara].map { play.coins(of: $0) }, [2, 4, 2])
    }

    func testNamesThingsCitiesPointsForEachAnswer() {
        func points(_ sheets: [[String?]], contested: (Int, Int) -> Int = { _, _ in 0 }) -> [[Int]] {
            PartyPlay.score(letter: "S", sheets: sheets, contested: contested).map { $0.map(\.points) }
        }
        // Uguali 5, diverse 10, unica buona 20, lettera sbagliata o vuota 0.
        XCTAssertEqual(points([["Sara", "Sedia", "Siena"], ["sàra!", "Scopa", "Roma"]]), [[5, 10, 20], [5, 10, 0]])
        XCTAssertEqual(points([["Sara", nil]]), [[10, 0]])
        // Con o senza articolo è la stessa risposta.
        XCTAssertEqual(points([["la Spezia"], ["Spezia"], ["Siena"]]), [[5], [5], [10]])
        // Contestata da più della metà degli altri: non vale, e le altre salgono.
        XCTAssertEqual(points([["Sfogliatella"], ["Siena"]]) { sheet, _ in sheet == 0 ? 1 : 0 }, [[0], [20]])
        XCTAssertEqual(points([["Siena"], ["Savona"], ["Sassari"]]) { sheet, _ in sheet == 0 ? 1 : 0 }, [[10], [10], [10]])
        for (answer, letter) in [("la Spezia", "S"), ("L'Aquila", "A"), ("L’Aquila", "A"), ("Élite", "E")] {
            XCTAssertTrue(PartyPlay.startsWith(answer, letter: letter), answer)
        }
        for answer in ["Roma", "", "Grande Siena"] { XCTAssertFalse(PartyPlay.startsWith(answer, letter: "S"), answer) }
    }

    func testNamesThingsCitiesTheFirstToFinishShortensTheTimeThenDoubtfulAnswersAreChallenged() throws {
        join()
        XCTAssertNil(play.start(.cities, prompt: "Nomi, cose, città", pool: ["Nome", "Cosa"]))
        let start = try XCTUnwrap(play.start(.cities, prompt: "Nomi, cose, città", pool: ["Nome", "Cosa"], more: ["S"]))
        XCTAssertEqual(start.secret, "S")
        XCTAssertEqual(start.deadline, clock.now.addingTimeInterval(PartyPlay.citiesTime))
        XCTAssertEqual(game(giulia)["input"] as? String, "cities")
        XCTAssertEqual(game(giulia)["left"] as? Int, Int(PartyPlay.citiesTime * 1000))
        XCTAssertEqual(send(giulia, ["command": "cities"]).status, 400)
        // Un foglio a metà non ferma nessuno; quello completo sì.
        XCTAssertEqual(send(giulia, ["command": "cities", "c0": "Sara"]).status, 200)
        XCTAssertEqual(play.current()?.deadline, start.deadline)
        XCTAssertEqual(send(giulia, ["command": "cities", "c0": "Sara", "c1": "Sedia"]).status, 200)
        XCTAssertEqual(play.current()?.deadline, clock.now.addingTimeInterval(PartyPlay.citiesLast))
        XCTAssertEqual((game(giulia)["mine"] as? [String])?.last, "Sedia")
        XCTAssertEqual(send(marco, ["command": "cities", "c0": "Sara", "c1": "Sfizio"]).status, 200)

        // Lo stop dalla TV: i telefoni hanno ancora un attimo per consegnare.
        play.startVoting()
        XCTAssertEqual(play.current()?.voting, false)
        clock.advance(1)
        play.tick()
        XCTAssertEqual(play.handle(["player": sara, "command": "cities", "round": start.round, "c0": "Silvio", "c1": "Tavolo"]).status, 200)
        clock.advance(PartyPlay.citiesGrace)
        play.tick()
        XCTAssertEqual(play.current()?.voting, true)
        XCTAssertEqual(send(marco, ["command": "cities", "c0": "Sonia"]).status, 409)

        // Si contestano solo le risposte degli altri che cominciano con la lettera giusta.
        let cells = try XCTUnwrap(game(giulia)["cells"] as? [[String: Any]])
        XCTAssertEqual(cells.compactMap { $0["text"] as? String }, ["Sara", "Silvio", "Sfizio"])
        let doubtful = try XCTUnwrap(cells.last?["id"] as? String)
        XCTAssertEqual(send(marco, ["command": "contest", "target": doubtful]).status, 400)
        XCTAssertEqual(send(giulia, ["command": "contest", "target": "9-9"]).status, 400)
        XCTAssertEqual(send(giulia, ["command": "contest", "target": doubtful]).status, 200)
        XCTAssertEqual(send(sara, ["command": "contest", "target": doubtful]).status, 200)
        XCTAssertEqual(send(sara, ["command": "contest", "target": doubtful]).status, 200)
        XCTAssertEqual(play.current()?.sheets[1].answers[1].valid, true)
        XCTAssertEqual(send(sara, ["command": "contest", "target": doubtful]).status, 200)
        XCTAssertEqual(play.current()?.sheets[1].answers[1].valid, false)
        // Chi non ha consegnato guarda: la maggioranza si conta solo tra chi ha giocato.
        hub.join(player: anna, name: "Anna")
        XCTAssertEqual((game(anna)["cells"] as? [[String: Any]])?.count, 0)
        XCTAssertEqual(send(anna, ["command": "contest", "target": cells[0]["id"] as? String ?? ""]).status, 409)

        play.reveal()
        let sheets = try XCTUnwrap(play.current()?.sheets)
        XCTAssertEqual(sheets.map(\.name), ["Giulia", "Sara", "Marco"])
        XCTAssertEqual(sheets.map(\.points), [25, 10, 5])
        XCTAssertEqual([giulia, sara, marco].map { play.coins(of: $0) }, [5, 3, 2])
        XCTAssertEqual(game(giulia)["points"] as? Int, 25)
    }

    func testNamesThingsCitiesNobodyWritesTheRoundEndsByItself() {
        join()
        play.start(.cities, prompt: "Nomi, cose, città", pool: ["Nome"], more: ["S"])
        clock.advance(PartyPlay.citiesTime + PartyPlay.citiesGrace)
        play.tick()
        XCTAssertEqual(play.current()?.revealed, true)
        XCTAssertEqual(play.current()?.sheets.isEmpty, true)
    }

    func testTheMimeSeesTheWordAloneAndWordsChangeWhenGuessedOrSkipped() throws {
        join()
        let words = ["elefante", "sciare", "dentista", "pizza", "ladro", "surf", "violino"]
        XCTAssertNil(play.start(.mime, prompt: "Mimo", pool: words), "serve la pagina aperta: la parola arriva solo sul telefono")
        for player in [giulia, marco, sara] { _ = phone(player) }
        let start = try XCTUnwrap(play.start(.mime, prompt: "Mimo", pool: words))
        let mime = try XCTUnwrap(start.special?.player)
        let other = try XCTUnwrap([giulia, marco, sara].first { $0 != mime })
        let otherName = try XCTUnwrap(hub.nameOf(other))
        XCTAssertEqual(game(mime)["secret"] as? String, start.secret)
        XCTAssertNil(game(other)["secret"])
        XCTAssertEqual(send(other, ["command": "guessed", "target": hub.nameOf(mime) ?? ""]).status, 409)
        XCTAssertEqual(send(mime, ["command": "guessed", "target": otherName]).status, 200)
        // Il doppio tocco non brucia la parola nuova.
        XCTAssertEqual(play.handle(["player": mime, "command": "skip", "round": start.round]).status, 429)
        XCTAssertNotEqual(play.current()?.secret, start.secret)
        XCTAssertEqual(send(mime, ["command": "guessed", "target": ""]).status, 200)
        for _ in 0..<PartyPlay.mimeSkips { XCTAssertEqual(send(mime, ["command": "skip"]).status, 200) }
        XCTAssertEqual(send(mime, ["command": "skip"]).status, 409)
        XCTAssertEqual([mime, other].map { play.coins(of: $0) }, [4, 2])
        clock.advance(PartyPlay.mimeTime)
        play.tick()
        let done = try XCTUnwrap(play.current())
        XCTAssertTrue(done.revealed)
        XCTAssertEqual(done.entries.map(\.name), [otherName, nil])
        XCTAssertEqual(game(other)["answer"] as? String, done.secret)
        XCTAssertEqual(send(mime, ["command": "guessed", "target": ""]).status, 409)
        // Al turno dopo tocca a un altro.
        for player in [giulia, marco, sara] { _ = phone(player) }
        XCTAssertNotEqual(play.start(.mime, prompt: "Mimo", pool: words)?.special?.player, mime)
    }

    func testTheMimesListKeepsItsOrderAndCoinsGoToThePhoneInUse() throws {
        join()
        for player in [giulia, marco, sara] { _ = phone(player) }
        let mime = try XCTUnwrap(play.start(.mime, prompt: "Mimo", pool: ["pizza", "surf", "ladro"])?.special?.player)
        let others = [giulia, marco, sara].filter { $0 != mime }
        let names = try XCTUnwrap(game(mime)["choices"] as? [String])
        XCTAssertEqual(names, others.compactMap { hub.nameOf($0) })
        // Il primo blocca il telefono, e lo stesso nome torna da un'altra pagina: i pulsanti restano fermi.
        clock.advance(PartyPlay.presentTime + 1)
        _ = phone(others[1])
        hub.join(player: anna, name: names[0])
        _ = phone(anna)
        XCTAssertEqual(game(mime)["choices"] as? [String], names)
        XCTAssertEqual(send(mime, ["command": "guessed", "target": names[0]]).status, 200)
        XCTAssertEqual([anna, others[0]].map { play.coins(of: $0) }, [2, 0])
    }

    func testTruthOrDareChoiceJudgementAndCoins() throws {
        join()
        let start = try XCTUnwrap(play.start(.dare, prompt: "Obbligo o verità", pool: ["Hai mai mentito?"], more: ["Balla"]))
        let chosen = try XCTUnwrap(start.special?.player)
        let others = [giulia, marco, sara].filter { $0 != chosen }
        XCTAssertEqual(game(chosen)["input"] as? String, "dare")
        XCTAssertEqual(game(others[0])["input"] as? String, "none")
        XCTAssertEqual(send(others[0], ["command": "dare", "target": "dare"]).status, 409)
        XCTAssertEqual(send(chosen, ["command": "dare", "target": "boh"]).status, 400)
        XCTAssertEqual(send(chosen, ["command": "dare", "target": "dare"]).status, 200)
        XCTAssertEqual(play.current()?.secret, "Balla")
        XCTAssertFalse(play.chooseDare(false))
        XCTAssertEqual(game(others[0])["input"] as? String, "choice")
        XCTAssertEqual(send(chosen, ["command": "vote", "target": PartyPlay.aye]).status, 400)
        XCTAssertEqual(send(others[0], ["command": "vote", "target": PartyPlay.aye]).status, 200)
        XCTAssertEqual(send(others[1], ["command": "vote", "target": PartyPlay.nay]).status, 200)
        play.reveal()
        XCTAssertEqual(play.current()?.passed, false, "parità: non è superata")
        XCTAssertEqual(play.coins(of: chosen), 0)

        // Dalla TV, se il telefono di chi è di turno non c'è; senza voti ci si fida.
        let next = try XCTUnwrap(play.start(.dare, prompt: "Obbligo o verità", pool: ["Hai mai mentito?"], more: ["Balla"])?.special?.player)
        XCTAssertNotEqual(next, chosen)
        XCTAssertTrue(play.chooseDare(false))
        XCTAssertEqual(play.current()?.secret, "Hai mai mentito?")
        play.reveal()
        XCTAssertEqual(game(next)["passed"] as? Bool, true)
        XCTAssertEqual(play.coins(of: next), 3)
    }

    func testCoinsCountForTheTeamBeforeAndAfterChangingIt() throws {
        join()
        XCTAssertFalse(play.teams.start(["Sposa", "  ", "sposa"]))
        XCTAssertNil(phone(giulia)["teams"])
        XCTAssertTrue(play.teams.start(["Sposa", "Sposo", "Testimoni", "Zii", "In più"]))
        XCTAssertEqual(play.teams.state()?.teams.count, PartyTeams.maxTeams)
        func mine(_ player: String) -> Int? { (phone(player)["teams"] as? [String: Any])?["mine"] as? Int }
        XCTAssertEqual(mine(giulia), -1)
        play.award(giulia, amount: 9)
        XCTAssertEqual(play.teams.state()?.teams[0].points, 0, "prima di entrare non vale")
        XCTAssertEqual(send(giulia, ["command": "team", "target": "4"]).status, 400)
        XCTAssertEqual(send(giulia, ["command": "team", "target": "0"]).status, 200)
        XCTAssertEqual(send(marco, ["command": "team", "target": "1"]).status, 200)
        play.award(giulia, amount: 3)
        play.award(marco, amount: 5)
        XCTAssertEqual(send(giulia, ["command": "team", "target": "1"]).status, 200)
        play.award(giulia, amount: 1)
        XCTAssertEqual(play.teams.state()?.teams.map(\.points), [3, 6, 0, 0])
        XCTAssertEqual(play.teams.state()?.teams.map(\.members), [0, 2, 0, 0])
        play.teams.addToTeam(2, 6)
        play.teams.addToTeam(3, -4)
        XCTAssertEqual(play.teams.state()?.leaders.map(\.name), ["Sposo", "Testimoni"])
        play.teams.finish()
        play.award(marco, amount: 5)
        XCTAssertEqual(play.teams.state()?.teams[1].points, 6, "a sfida finita i punti sono quelli")
        XCTAssertEqual(send(sara, ["command": "team", "target": "0"]).status, 400)
        // Rivincita tra le stesse squadre: si resta dove si era, a zero punti.
        XCTAssertTrue(play.teams.start(["Sposa", "Sposo", "Testimoni", "Zii"]))
        XCTAssertEqual(mine(marco), 1)
        XCTAssertEqual(play.teams.state()?.leaders.isEmpty, true)
        play.clear()
        XCTAssertNil(play.teams.state())
    }

    private func seat(_ player: String) -> [String: Any] { phone(player)["tombola"] as? [String: Any] ?? [:] }
    private func cards(_ player: String) -> [[Int]] { seat(player)["cards"] as? [[Int]] ?? [] }
    private func rows(_ card: [Int]) -> [[Int]] { (0..<3).map { row in card[row * 9..<row * 9 + 9].filter { $0 > 0 } } }

    func testTombolaCardsLookLikeThePaperOnes() {
        shuffled()
        for index in 0..<300 { hub.join(player: "player-tombola-\(index)", name: "Invitato \(index)") }
        play.tombola.start()
        let all = (0..<300).flatMap { cards("player-tombola-\($0)") }
        XCTAssertEqual(all.count, 300)
        XCTAssertEqual(Set(all).count, all.count, "tutte diverse")
        for card in all {
            XCTAssertEqual(card.count, 27)
            for row in rows(card) { XCTAssertEqual(row.count, 5, "cinque numeri per riga") }
            for column in 0..<9 {
                let numbers = (0..<3).map { card[$0 * 9 + column] }.filter { $0 > 0 }
                XCTAssertTrue((1...3).contains(numbers.count), "da uno a tre per colonna")
                XCTAssertTrue(numbers.allSatisfy(PartyTombola.numbers(inColumn: column).contains), "nella colonna giusta")
                XCTAssertEqual(Set(numbers).sorted(), numbers, "in ordine e senza doppioni")
            }
        }
    }

    func testAPhoneThatOnlyChoseItsTombolaCardsStillWinsWithItsName() throws {
        shuffled()
        join()
        play.tombola.start()
        XCTAssertEqual(play.handle(["player": giulia, "command": "tombola", "target": "1"]).status, 200)
        var win: PartyTombola.Win?
        while win == nil, let draw = play.drawTombola() { win = draw.win }
        XCTAssertEqual(win?.names, ["Giulia"])
    }

    func testTombolaDrawsChecksThePrizesInOrderAndPaysThem() throws {
        shuffled()
        join()
        XCTAssertNil(play.drawTombola(), "prima di cominciare")
        play.tombola.start()
        XCTAssertNil(play.drawTombola(), "senza cartelle non si estrae")
        func choose(_ player: String, _ count: Int) -> Int { play.handle(["player": player, "command": "tombola", "target": "\(count)"]).status }
        let first = cards(giulia)
        XCTAssertEqual(cards(giulia), first, "la cartella non cambia")
        XCTAssertEqual(choose(marco, 3), 200)
        XCTAssertEqual(cards(marco).count, 3)
        XCTAssertEqual(choose(marco, 4), 400)
        XCTAssertEqual(choose(marco, 2), 200)
        _ = cards(sara)
        XCTAssertEqual(play.tombola.state()?.players, 3)
        XCTAssertEqual(play.tombola.state()?.cards, 4)
        XCTAssertEqual(play.tombola.state()?.next, .ambo)
        XCTAssertEqual(seat(giulia)["count"] as? Int, 2)

        let players = [giulia, marco, sara]
        let names = [giulia: "Giulia", marco: "Marco", sara: "Sara"]
        let hands = Dictionary(uniqueKeysWithValues: players.map { ($0, cards($0)) })
        var coins: [String: Int] = [:]
        var drawn: [Int] = []
        var prizes: [PartyTombola.Prize] = []
        while let draw = play.drawTombola() {
            drawn.append(draw.number)
            // Rifatto a mano: chi è arrivato al premio in palio con questo numero.
            let prize = PartyTombola.Prize.allCases[prizes.count]
            let expected = players.filter { player in
                (hands[player] ?? []).contains { card in
                    prize == .tombola ? rows(card).joined().allSatisfy(drawn.contains) : rows(card).contains { $0.filter(drawn.contains).count >= prize.count }
                }
            }
            XCTAssertEqual(Set(draw.winners), Set(expected))
            XCTAssertEqual(draw.win == nil, expected.isEmpty)
            if let win = draw.win {
                XCTAssertEqual(win.prize, prize)
                XCTAssertEqual(win.number, draw.number)
                XCTAssertEqual(win.names, draw.winners.compactMap { names[$0] })
                for player in expected { coins[player, default: 0] += prize.coins }
                prizes.append(prize)
            }
            if drawn.count == 1 { XCTAssertEqual(choose(giulia, 2), 409, "a gioco iniziato le cartelle non si cambiano") }
        }
        XCTAssertEqual(prizes, PartyTombola.Prize.allCases)
        XCTAssertEqual(Set(drawn).count, drawn.count, "nessun numero due volte")
        for player in players { XCTAssertEqual(play.coins(of: player), coins[player] ?? 0) }
        XCTAssertEqual(play.tombola.state()?.finished, true)
        XCTAssertEqual(seat(giulia)["finished"] as? Bool, true)

        // Un'altra partita: cartelle nuove, ma chi ne voleva due ne ha ancora due.
        play.tombola.start()
        XCTAssertEqual(cards(marco).count, 2)
        XCTAssertNotEqual(cards(giulia), first)
        play.clear()
        XCTAssertTrue(seat(giulia).isEmpty)
    }

    func testTombolaLetsLatePhonesInUntilTheFirstPrize() throws {
        shuffled()
        join()
        play.tombola.start()
        _ = phone(giulia)
        XCTAssertNil(try XCTUnwrap(play.drawTombola()).win, "il primo numero non fa vincere nessuno")
        XCTAssertEqual(cards(marco).count, 1)
        while play.tombola.state()?.wins.isEmpty == true { play.drawTombola() }
        XCTAssertTrue(cards(sara).isEmpty, "dopo l'ambo si guarda e basta")
        XCTAssertFalse(seat(sara).isEmpty)
        XCTAssertEqual(play.tombola.state()?.players, 2)
    }

    func testBingoCardsDifferALineWinsOnceAndTheNewsIsToldOnce() throws {
        shuffled()
        join()
        let things = (1...30).map { "Cosa \($0)" }
        XCTAssertFalse(play.bingo.start(Array(things.prefix(8))))
        XCTAssertTrue(play.bingo.start(things))
        func cells(_ player: String) -> [String] { (phone(player)["bingo"] as? [String: Any])?["cells"] as? [String] ?? [] }
        let card = cells(giulia)
        XCTAssertEqual(Set(card).count, PartyBingo.cells)
        XCTAssertEqual(cells(giulia), card, "la cartella non cambia")
        XCTAssertNotEqual(cells(marco), card)
        func mark(_ player: String, _ cell: Int, wait: TimeInterval = PartyBingo.markGap) -> (status: Int, json: String) {
            clock.advance(wait)
            return play.handle(["player": player, "command": "bingo", "target": "\(cell)"])
        }
        XCTAssertEqual(play.bingo.state()?.cards.isEmpty, true)
        XCTAssertEqual(mark(giulia, 9).status, 400)
        XCTAssertEqual(mark(giulia, 0).status, 200)
        XCTAssertEqual(mark(giulia, 4, wait: 0.1).status, 429, "una casella alla volta")
        XCTAssertEqual(mark(giulia, 4).json, #"{"status":"ok"}"#)
        XCTAssertEqual(mark(giulia, 8).json, #"{"status":"correct"}"#)
        XCTAssertEqual(play.coins(of: giulia), 5)
        let news = play.bingo.takeNews()
        XCTAssertEqual(news.map(\.name), ["Giulia"])
        XCTAssertEqual(news.map(\.full), [false])
        XCTAssertTrue(play.bingo.takeNews().isEmpty)
        // Togliere e rimettere non fa vincere di nuovo.
        XCTAssertEqual(mark(giulia, 8, wait: 0).status, 200)
        XCTAssertEqual(mark(giulia, 8).json, #"{"status":"ok"}"#)
        XCTAssertEqual(play.coins(of: giulia), 5)

        for cell in [3, 4, 5] { _ = mark(marco, cell) }
        XCTAssertEqual(play.coins(of: marco), 3, "chi arriva dopo vince meno")
        for cell in 0..<9 where ![3, 4, 5].contains(cell) { _ = mark(marco, cell) }
        XCTAssertEqual(play.coins(of: marco), 13)
        _ = mark(sara, 2)
        let state = try XCTUnwrap(play.bingo.state())
        XCTAssertEqual(state.cards.map(\.name), ["Marco", "Giulia", "Sara"])
        XCTAssertEqual(state.cards.map(\.full), [true, false, false])
        XCTAssertEqual(state.cards.map(\.line), [true, true, false])
        play.bingo.finish()
        XCTAssertEqual(mark(sara, 3).status, 409)
        XCTAssertNil(phone("player-tardi")["bingo"], "chi arriva a gioco finito non ha una cartella")
        play.clear()
        XCTAssertNil(phone(giulia)["bingo"])
    }

    func testRightAnswersInAQuizCountForTheTeam() {
        join()
        let quiz = PhoneGame()
        let teams = play.teams
        quiz.onPoint { teams.add($0, 1) }
        XCTAssertTrue(teams.start(["Sposa", "Sposo"]))
        XCTAssertTrue(teams.join(giulia, 0))
        XCTAssertTrue(teams.join(marco, 1))
        quiz.ask(question: "Chi?", choices: ["A", "B"], correct: 1)
        let round = quiz.current()?.round ?? ""
        quiz.answer(round: round, choice: 1, player: giulia, name: "Giulia")
        quiz.answer(round: round, choice: 0, player: marco, name: "Marco")
        quiz.reveal()
        quiz.reveal()
        XCTAssertEqual(teams.state()?.teams.map(\.points), [1, 0])
        quiz.askPoll(question: "Dolce?", choices: ["Torta", "Gelato"])
        quiz.answer(round: quiz.current()?.round ?? "", choice: 0, player: marco, name: "Marco")
        quiz.reveal()
        XCTAssertEqual(teams.state()?.teams.map(\.points), [1, 0], "un sondaggio non dà punti")
    }

    func testTheServerRoutesGamesAndWaitsDuringTheQuietMinutes() async throws {
        join()
        let play = self.play!
        let hub = self.hub!
        play.start(.capsule, prompt: "Capsula")
        let round = try XCTUnwrap(play.current()?.round)
        let server = GuestUploadServer(key: "test-key", page: { "<html></html>" }, onPhoto: { _, _, _ in .shown }, hub: hub, play: play)
        let port = try await server.start(host: "127.0.0.1", preferredPort: 0)
        defer { server.stop() }
        let session = URLSession(configuration: .ephemeral)
        func post(_ body: String) async throws -> Int {
            var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/party/action")!)
            request.httpMethod = "POST"
            request.setValue("test-key", forHTTPHeaderField: "X-FotoFesta-Key")
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            let (_, response) = try await session.upload(for: request, from: Data(body.utf8))
            return (response as? HTTPURLResponse)?.statusCode ?? 0
        }
        let sent = try await post("type=play&player=player-giulia&round=\(round)&text=Ciao")
        XCTAssertEqual(sent, 200)
        hub.startQuiet()
        let waiting = try await post("type=play&player=player-marco&round=\(round)&text=Ciao")
        XCTAssertEqual(waiting, 423)
        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/party?player=player-giulia")!)
        request.setValue("test-key", forHTTPHeaderField: "X-FotoFesta-Key")
        let (data, _) = try await session.data(for: request)
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let playJSON = try XCTUnwrap(json["play"] as? [String: Any])
        XCTAssertEqual((playJSON["game"] as? [String: Any])?["kind"] as? String, "capsule")
    }
}
