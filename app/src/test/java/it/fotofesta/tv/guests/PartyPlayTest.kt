package it.fotofesta.tv.guests

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random

class PartyPlayTest {
    private var now = 20_000_000L
    private val hub = PartyHub { now }
    private val play = PartyPlay(hub, { now }, Random(7))
    private val giulia = "player-giulia"
    private val marco = "player-marco"
    private val sara = "player-sara"
    private val anna = "player-anna"

    private fun join() {
        hub.join(giulia, "Giulia")
        hub.join(marco, "Marco")
        hub.join(sara, "Sara")
    }

    private fun send(player: String, vararg fields: Pair<String, String>): Pair<Int, String> {
        now += 3_000
        return play.handle(mapOf("type" to "play", "player" to player, "round" to (play.current()?.round ?: "")) + fields)
    }

    private fun phone(player: String) = JSONObject(play.phoneJson(player))

    @Test
    fun `games that need a guest wait for names`() {
        assertNull(play.start(PartyPlay.Kind.DRAW_GUESS, "Disegna", listOf("gatto")))
        assertNull(play.start(PartyPlay.Kind.MOLE, "Talpa", listOf("ananas")))
        hub.join(giulia, "Giulia")
        assertNull(play.start(PartyPlay.Kind.COMPLIMENTS, "Complimenti"))
        assertNotNull(play.start(PartyPlay.Kind.DRAW_GUESS, "Disegna", listOf("gatto")))
    }

    @Test
    fun `draw and guess`() {
        join()
        val state = play.start(PartyPlay.Kind.DRAW_GUESS, "Indovina il disegno", listOf("gatto"))!!
        val drawer = state.special!!.player
        val guesser = listOf(giulia, marco, sara).first { it != drawer }
        // Solo chi disegna vede la parola.
        assertEquals("gatto", phone(drawer).getJSONObject("game").getString("secret"))
        assertEquals("draw", phone(drawer).getJSONObject("game").getString("input"))
        assertFalse(phone(guesser).getJSONObject("game").has("secret"))
        assertEquals("text", phone(guesser).getJSONObject("game").getString("input"))

        assertEquals(200, send(drawer, "drawing" to "0,100,100,500,500;2,10,10,20,20").first)
        assertEquals(400, send(drawer, "drawing" to "0,100,1200").first)
        assertEquals(1, play.current()!!.entries.count { it.drawing != null })
        assertEquals("""{"status":"wrong"}""", send(guesser, "text" to "cane").second)
        assertEquals("""{"status":"correct"}""", send(guesser, "text" to "È un GATTO!").second)
        val done = play.current()!!
        assertTrue(done.revealed)
        assertEquals(guesser, done.winner!!.player)
        assertEquals(3, play.coinsOf(guesser))
        assertEquals(2, play.coinsOf(drawer))
        assertEquals(409, send(guesser, "text" to "gatto").first)
        assertEquals("gatto", phone(guesser).getJSONObject("game").getString("answer"))
    }

    @Test
    fun `guesses ignore case, accents and punctuation`() {
        assertTrue(PartyPlay.guessMatches("  il CAFFÈ!! ", "caffe"))
        assertTrue(PartyPlay.guessMatches("torta", "Torta"))
        assertFalse(PartyPlay.guessMatches("tortellini", "torta"))
        assertFalse(PartyPlay.guessMatches("qualcosa", ""))
    }

    @Test
    fun `drawings are checked and parsed`() {
        assertTrue(PartyPlay.validDrawing("1,0,0,1000,1000"))
        assertFalse(PartyPlay.validDrawing(""))
        assertFalse(PartyPlay.validDrawing("9,0,0"))
        assertFalse(PartyPlay.validDrawing("1,0"))
        assertFalse(PartyPlay.validDrawing("1,0,0,<b>"))
        assertFalse(PartyPlay.validDrawing("1," + "5,".repeat(11_000) + "5"))
        val strokes = PartyPlay.strokes("3,0,500,1000,250")
        assertEquals(3, strokes.single().first)
        assertEquals(0.5f, strokes.single().second[1], 0.001f)
    }

    @Test
    fun `the story shows only the last sentence and nobody writes twice in a row`() {
        join()
        play.start(PartyPlay.Kind.STORY, "Romanzo", listOf("C'era una volta una festa."))
        assertEquals("C'era una volta una festa.", phone(giulia).getJSONObject("game").getString("previous"))
        assertEquals(200, send(giulia, "text" to "Arrivò un drago.").first)
        assertEquals(409, send(giulia, "text" to "E ballò.").first)
        assertEquals("Arrivò un drago.", phone(marco).getJSONObject("game").getString("previous"))
        assertEquals(200, send(marco, "text" to "Il drago aveva fame.").first)
        play.reveal()
        assertEquals(listOf("Arrivò un drago.", "Il drago aveva fame."), play.current()!!.entries.map { it.text })
    }

    @Test
    fun `whisper passes the turn one phone at a time and alternates drawing and text`() {
        join()
        play.start(PartyPlay.Kind.WHISPER, "Telefono senza fili", listOf("Un elefante in bicicletta"))
        val first = phone(giulia).getJSONObject("game")
        assertTrue(first.getBoolean("turn"))
        assertEquals("draw", first.getString("input"))
        assertEquals("Un elefante in bicicletta", first.getString("previous"))
        assertFalse(phone(marco).getJSONObject("game").getBoolean("turn"))
        assertEquals(200, send(giulia, "drawing" to "0,1,1,2,2").first)
        val second = phone(marco).getJSONObject("game")
        assertTrue(second.getBoolean("turn"))
        assertEquals("text", second.getString("input"))
        assertEquals("0,1,1,2,2", second.getString("previousDrawing"))
        assertEquals(409, send(sara, "text" to "Non è il mio turno").first)
        // Chi non risponde in tempo perde il turno.
        now += PartyPlay.WHISPER_TURN_MS + 1
        assertTrue(phone(sara).getJSONObject("game").getBoolean("turn"))
    }

    @Test
    fun `secret compliments become anonymous messages`() {
        join()
        play.start(PartyPlay.Kind.COMPLIMENTS, "Complimenti segreti")
        val choices = phone(giulia).getJSONObject("game").getJSONArray("choices")
        assertEquals(listOf("Marco", "Sara"), (0 until choices.length()).map(choices::getString))
        assertEquals(400, send(giulia, "target" to "Giulia", "text" to "Sono bravissima").first)
        assertEquals(200, send(giulia, "target" to "Marco", "text" to "Balli benissimo").first)
        val message = hub.messages().single()
        assertEquals("💌 Marco: Balli benissimo", message.text)
        assertNull(message.name)
        assertEquals(1, play.coinsOf(giulia))
    }

    @Test
    fun `missions tag the photos that complete them`() {
        join()
        play.start(PartyPlay.Kind.MISSIONS, "Missioni", listOf("Una foto con gli occhiali", "Un brindisi"))
        val missionGiulia = phone(giulia).getJSONObject("game").getString("secret")
        val missionMarco = phone(marco).getJSONObject("game").getString("secret")
        assertTrue(missionGiulia != missionMarco)
        assertEquals(missionGiulia, play.photoArrived(giulia, "foto-1")!!.text)
        assertEquals(missionGiulia, play.tag("foto-1")!!.text)
        assertNull(play.photoArrived(null, "foto-2"))
        assertEquals(2, play.coinsOf(giulia))
        play.photoArrived(giulia, "foto-3")
        assertEquals(2, play.coinsOf(giulia))
        assertEquals(listOf("foto-1", "foto-3"), play.taggedPhotos(play.current()!!.round))
    }

    @Test
    fun `paparazzi reward the first three photographers but not the star`() {
        join()
        hub.join("player-luca", "Luca")
        hub.join("player-anna", "Anna")
        val star = play.start(PartyPlay.Kind.PAPARAZZI, "Paparazzi")!!.special!!
        val others = listOf(giulia, marco, sara, "player-luca", "player-anna").filter { it != star.player }
        assertNull(play.photoArrived(star.player, "selfie"))
        others.forEachIndexed { index, player -> play.photoArrived(player, "foto-$index") }
        assertEquals(listOf(3, 2, 1, 0), others.map(play::coinsOf))
        assertEquals(star.name, play.tag("foto-0")!!.text)
    }

    @Test
    fun `the same moment counts only photos in the minute after the signal`() {
        join()
        val state = play.start(PartyPlay.Kind.SAME_MOMENT, "Lo stesso istante")!!
        assertEquals(state.momentAtMillis, phone(giulia).getJSONObject("game").getLong("moment"))
        assertNull(play.photoArrived(giulia, "presto"))
        now = state.momentAtMillis + 5_000
        assertNotNull(play.photoArrived(giulia, "giusto"))
        now = state.momentAtMillis + PartyPlay.MOMENT_WINDOW_MS + 1
        assertNull(play.photoArrived(marco, "tardi"))
    }

    @Test
    fun `the mole wins unless most guests vote for them`() {
        join()
        val mole = play.start(PartyPlay.Kind.MOLE, "Chi è la talpa?", listOf("Fai dire «ananas» a tre persone"))!!.special!!
        assertEquals("Fai dire «ananas» a tre persone", phone(mole.player).getJSONObject("game").getString("secret"))
        val others = listOf(giulia, marco, sara).filter { it != mole.player }
        assertFalse(phone(others[0]).getJSONObject("game").has("secret"))
        assertEquals(409, send(others[0], "command" to "vote", "target" to mole.name).first)
        play.startVoting()
        assertEquals("choice", phone(others[0]).getJSONObject("game").getString("input"))
        others.forEach { assertEquals(200, send(it, "command" to "vote", "target" to mole.name).first) }
        play.reveal()
        assertTrue(play.moleCaught())
        assertTrue(phone(others[0]).getJSONObject("game").getBoolean("caught"))
        others.forEach { assertEquals(2, play.coinsOf(it)) }
        assertEquals(0, play.coinsOf(mole.player))
    }

    @Test
    fun `the time capsule stays hidden until it is opened`() {
        join()
        play.start(PartyPlay.Kind.CAPSULE, "Capsula del tempo")
        assertEquals(200, send(giulia, "text" to "Imparerò a ballare").first)
        assertFalse(phone(marco).getJSONObject("game").has("entries"))
        play.reveal()
        assertEquals("Giulia: Imparerò a ballare", phone(marco).getJSONObject("game").getJSONArray("entries").getString(0))
    }

    @Test
    fun `the QR treasure goes to the first three phones`() {
        join()
        hub.join("player-luca", "Luca")
        val token = play.startTreasure()
        assertEquals(400, send(giulia, "command" to "treasure", "token" to "sbagliato").first)
        assertEquals(200, send(giulia, "command" to "treasure", "token" to token).first)
        assertEquals(409, send(giulia, "command" to "treasure", "token" to token).first)
        assertEquals(200, send(marco, "command" to "treasure", "token" to token).first)
        assertEquals(200, send(sara, "command" to "treasure", "token" to token).first)
        assertNull(play.treasure())
        assertEquals(410, send("player-luca", "command" to "treasure", "token" to token).first)
        assertEquals(listOf(3, 2, 1), listOf(giulia, marco, sara).map(play::coinsOf))
        assertEquals(listOf("Giulia", "Marco", "Sara"), play.treasureFinders())
    }

    @Test
    fun `coins make a leaderboard and lights reach every phone`() {
        join()
        play.award(marco, 5)
        play.award(giulia, 5)
        play.award(sara, 1)
        assertEquals(listOf("Marco", "Giulia", "Sara"), play.leaderboard().map { it.name })
        assertEquals(5, phone(marco).getInt("coins"))
        play.setLights(PartyPlay.Lights.WAVE)
        assertEquals("wave", phone(sara).getJSONObject("lights").getString("pattern"))
        play.clear()
        assertTrue(play.leaderboard().isEmpty())
        assertFalse(phone(sara).has("lights"))
    }

    private fun JSONObject.options() = getJSONArray("options").let { array -> (0 until array.length()).map { array.getJSONObject(it) } }

    @Test
    fun `the most voted caption wins and stays with the photo`() {
        join()
        play.start(PartyPlay.Kind.CAPTION, "Che cosa sta pensando?", listOf("foto-1"))
        play.startVoting()
        assertFalse("senza frasi non si vota", play.current()!!.voting)
        assertEquals(200, send(giulia, "text" to "Chi ha preso l'ultima fetta?").first)
        assertEquals(200, send(giulia, "text" to "Non sono stato io").first)
        assertEquals(200, send(marco, "text" to "x".repeat(300)).first)
        assertEquals(2, play.current()!!.entries.size)
        assertEquals(PartyPlay.MAX_CAPTION_LENGTH, play.current()!!.entries.first { it.player == marco }.text!!.length)
        assertEquals("Non sono stato io", phone(giulia).getJSONObject("game").getString("previous"))
        // Una moneta sola anche riscrivendo la frase.
        assertEquals(1, play.coinsOf(giulia))
        assertEquals(409, send(sara, "command" to "vote", "target" to play.current()!!.entries[0].id).first)

        play.startVoting()
        assertEquals("durante il voto non si scrive più", 409, send(sara, "text" to "Tardi").first)
        val mine = phone(giulia).getJSONObject("game")
        assertEquals("choice", mine.getString("input"))
        assertEquals("la propria non si vede tra le scelte", 1, mine.options().size)
        assertFalse(mine.has("winner"))
        val best = play.current()!!.entries.first { it.player == giulia }.id
        assertEquals(400, send(giulia, "command" to "vote", "target" to best).first)
        assertEquals(200, send(marco, "command" to "vote", "target" to best).first)
        assertEquals(200, send(sara, "command" to "vote", "target" to best).first)
        assertEquals(best, phone(sara).getJSONObject("game").getString("voted"))
        assertEquals(mapOf(best to 2), play.current()!!.entryVotes)
        assertNull(play.caption("foto-1"))

        play.reveal()
        assertEquals("Non sono stato io", play.current()!!.best!!.text)
        assertEquals(PartyPlay.Caption("Non sono stato io", "Giulia"), play.caption("foto-1"))
        assertEquals(6, play.coinsOf(giulia))
        assertTrue(phone(giulia).getJSONObject("game").getBoolean("won"))
        assertEquals("Giulia", phone(marco).getJSONObject("game").getString("winner"))
        // La didascalia resta anche dopo il gioco, fino alla fine della festa.
        play.stop()
        assertNotNull(play.caption("foto-1"))
        play.clear()
        assertNull(play.caption("foto-1"))
    }

    @Test
    fun `without votes no caption wins`() {
        join()
        play.start(PartyPlay.Kind.CAPTION, "Che cosa sta pensando?", listOf("foto-1"))
        send(giulia, "text" to "Boh")
        play.startVoting()
        play.reveal()
        assertNull(play.current()!!.best)
        assertNull(play.caption("foto-1"))
    }

    @Test
    fun `two truths and a lie`() {
        join()
        val teller = play.start(PartyPlay.Kind.TRUTHS, "Due verità e una bugia")!!.special!!.player
        val (first, second) = listOf(giulia, marco, sara).filter { it != teller }
        assertEquals("truths", phone(teller).getJSONObject("game").getString("input"))
        assertEquals("none", phone(first).getJSONObject("game").getString("input"))
        val lines = arrayOf("command" to "truths", "s1" to "Ho nuotato con i delfini", "s2" to "Parlo sei lingue", "s3" to "Sono nata in treno")
        assertEquals(409, send(first, *lines, "lie" to "2").first)
        assertEquals("manca la bugia", 400, send(teller, *lines).first)
        assertEquals("tre frasi diverse", 400, send(teller, "command" to "truths", "s1" to "a", "s2" to "a", "s3" to "b", "lie" to "1").first)
        assertEquals("tre frasi scritte", 400, send(teller, "command" to "truths", "s1" to "a", "s2" to " ", "s3" to "b", "lie" to "1").first)
        assertEquals(200, send(teller, *lines, "lie" to "2").first)
        assertEquals(409, send(teller, *lines, "lie" to "1").first)

        val state = play.current()!!
        assertTrue(state.voting)
        assertNull("la bugia non si sa prima della fine", state.lie)
        val lie = state.statements.indexOf("Parlo sei lingue")
        assertFalse(phone(first).getJSONObject("game").has("answer"))
        assertEquals("none", phone(teller).getJSONObject("game").getString("input"))
        assertEquals(400, send(teller, "command" to "vote", "target" to "$lie").first)
        assertEquals(400, send(first, "command" to "vote", "target" to "3").first)
        assertEquals(200, send(first, "command" to "vote", "target" to "$lie").first)
        assertEquals(200, send(second, "command" to "vote", "target" to "${(lie + 1) % 3}").first)
        assertEquals(1, play.current()!!.statementVotes[lie])

        play.reveal()
        assertEquals(lie, play.current()!!.lie)
        assertEquals("Parlo sei lingue", phone(second).getJSONObject("game").getString("answer"))
        assertTrue(phone(first).getJSONObject("game").getBoolean("right"))
        assertFalse(phone(second).getJSONObject("game").getBoolean("right"))
        assertEquals(2, play.coinsOf(first))
        assertEquals(0, play.coinsOf(second))
        assertEquals("una moneta per chi ci è cascato", 1, play.coinsOf(teller))
        // Al turno dopo racconta qualcun altro.
        repeat(5) {
            val before = play.current()!!.special!!.player
            assertTrue(play.start(PartyPlay.Kind.TRUTHS, "Due verità e una bugia")!!.special!!.player != before)
        }
    }

    @Test
    fun `the hot potato needs two open pages, moves and bursts`() {
        join()
        assertNull("nessuna pagina aperta", play.start(PartyPlay.Kind.POTATO, "Passala!", listOf("Balla")))
        phone(giulia)
        phone(marco)
        val first = play.start(PartyPlay.Kind.POTATO, "Passala!", listOf("Balla"))!!.special!!
        val second = listOf(giulia, marco).first { it != first.player }
        val hot = phone(first.player).getJSONObject("game")
        assertTrue(hot.getBoolean("you"))
        assertFalse("la penitenza è una sorpresa", hot.has("secret"))
        // Sara non ha la pagina aperta: non si può passare a chi non può rispondere.
        assertEquals(1, hot.getJSONArray("choices").length())
        fun pass(from: String, to: String): Int {
            now += 1_000
            phone(giulia)
            phone(marco)
            return play.handle(mapOf("player" to from, "round" to play.current()!!.round, "command" to "pass", "target" to to)).first
        }
        assertEquals("non ce l'ha", 409, pass(second, first.name))
        assertEquals(400, pass(first.player, "Sara"))
        assertEquals(200, pass(first.player, hub.nameOf(second)!!))
        assertEquals(second, play.current()!!.special!!.player)
        assertEquals("una moneta a chi la passa", 1, play.coinsOf(first.player))

        // Chi la tiene chiude la pagina: dopo qualche secondo salta a chi c'è.
        repeat(4) { now += 2_000; phone(first.player) }
        assertEquals(first.player, play.current()!!.special!!.player)
        assertTrue(play.current()!!.open)

        now += PartyPlay.POTATO_MIN_MS + PartyPlay.POTATO_SPREAD_MS
        play.tick()
        val burst = play.current()!!
        assertTrue(burst.revealed)
        assertEquals(first.player, burst.special!!.player)
        assertEquals("Balla", phone(second).getJSONObject("game").getString("secret"))
        assertEquals(409, pass(first.player, hub.nameOf(second)!!))
    }

    @Test
    fun `coins count for the team, before and after changing it`() {
        join()
        assertFalse(play.teams.start(listOf("Sposa", "  ", "sposa")))
        assertFalse(phone(giulia).has("teams"))
        assertTrue(play.teams.start(listOf("Sposa", "Sposo", "Testimoni", "Zii", "In più")))
        assertEquals(PartyTeams.MAX_TEAMS, play.teams.state()!!.teams.size)
        assertEquals(-1, phone(giulia).getJSONObject("teams").getInt("mine"))
        play.award(giulia, 9)
        assertEquals("prima di entrare non vale", 0, play.teams.state()!!.teams[0].points)
        assertEquals(400, send(giulia, "command" to "team", "target" to "4").first)
        assertEquals(200, send(giulia, "command" to "team", "target" to "0").first)
        assertEquals(200, send(marco, "command" to "team", "target" to "1").first)
        play.award(giulia, 3)
        play.award(marco, 5)
        assertEquals(200, send(giulia, "command" to "team", "target" to "1").first)
        play.award(giulia, 1)
        assertEquals(listOf(3, 6, 0, 0), play.teams.state()!!.teams.map { it.points })
        assertEquals(listOf(0, 2, 0, 0), play.teams.state()!!.teams.map { it.members })
        play.teams.addToTeam(2, 6)
        play.teams.addToTeam(3, -4)
        assertEquals(listOf("Sposo", "Testimoni"), play.teams.state()!!.leaders.map { it.name })
        play.teams.finish()
        play.award(marco, 5)
        assertEquals("a sfida finita i punti sono quelli", 6, play.teams.state()!!.teams[1].points)
        assertEquals(400, send(sara, "command" to "team", "target" to "0").first)
        assertTrue(phone(sara).getJSONObject("teams").getBoolean("finished"))
        // Rivincita tra le stesse squadre: si resta dove si era, a zero punti.
        play.teams.start(listOf("Sposa", "Sposo", "Testimoni", "Zii"))
        assertEquals(1, phone(marco).getJSONObject("teams").getInt("mine"))
        assertTrue(play.teams.state()!!.leaders.isEmpty())
        play.clear()
        assertNull(play.teams.state())
    }

    @Test
    fun `bingo cards differ, a line wins once and the news is told once`() {
        join()
        val things = (1..30).map { "Cosa $it" }
        assertFalse(play.bingo.start(things.take(8)))
        assertTrue(play.bingo.start(things))
        val cells = phone(giulia).getJSONObject("bingo").getJSONArray("cells")
        assertEquals(PartyBingo.CELLS, (0 until cells.length()).map(cells::getString).toSet().size)
        assertEquals("la cartella non cambia", cells.toString(), phone(giulia).getJSONObject("bingo").getJSONArray("cells").toString())
        assertFalse(cells.toString() == phone(marco).getJSONObject("bingo").getJSONArray("cells").toString())
        fun mark(player: String, cell: Int, wait: Long = PartyBingo.MARK_GAP_MS): Pair<Int, String> {
            now += wait
            return play.handle(mapOf("player" to player, "command" to "bingo", "target" to "$cell"))
        }
        assertTrue(play.bingo.state()!!.cards.isEmpty())
        assertEquals(400, mark(giulia, 9).first)
        assertEquals(200, mark(giulia, 0).first)
        assertEquals("una casella alla volta", 429, mark(giulia, 4, wait = 100).first)
        assertEquals("""{"status":"ok"}""", mark(giulia, 4).second)
        assertEquals("""{"status":"correct"}""", mark(giulia, 8).second)
        assertEquals(5, play.coinsOf(giulia))
        assertEquals(listOf(PartyBingo.News("Giulia", full = false)), play.bingo.takeNews())
        assertTrue(play.bingo.takeNews().isEmpty())
        // Togliere e rimettere non fa vincere di nuovo.
        assertEquals(200, mark(giulia, 8, wait = 0).first)
        assertEquals("""{"status":"ok"}""", mark(giulia, 8).second)
        assertEquals(5, play.coinsOf(giulia))

        listOf(3, 4, 5).forEach { mark(marco, it) }
        assertEquals("chi arriva dopo vince meno", 3, play.coinsOf(marco))
        (0 until 9).filter { it !in listOf(3, 4, 5) }.forEach { mark(marco, it) }
        assertEquals(13, play.coinsOf(marco))
        mark(sara, 2)
        val state = play.bingo.state()!!
        assertEquals(listOf("Marco", "Giulia", "Sara"), state.cards.map { it.name })
        assertEquals(listOf(true, false, false), state.cards.map { it.full })
        assertEquals(listOf(true, true, false), state.cards.map { it.line })
        play.bingo.finish()
        assertEquals(409, mark(sara, 3).first)
        assertTrue(phone(sara).getJSONObject("bingo").getBoolean("finished"))
        assertFalse("chi arriva a gioco finito non ha una cartella", phone("player-tardi").has("bingo"))
        play.clear()
        assertFalse(phone(giulia).has("bingo"))
    }

    @Test
    fun `tombola cards look like the paper ones`() {
        val random = Random(7)
        val cards = List(400) { PartyTombola.newCard(random) }
        assertEquals("tutte diverse", cards.size, cards.toSet().size)
        cards.forEach { cells ->
            val rows = cells.chunked(PartyTombola.COLUMNS)
            assertEquals(PartyTombola.ROWS, rows.size)
            rows.forEach { row -> assertEquals("cinque numeri per riga", 5, row.count { it > 0 }) }
            (0 until PartyTombola.COLUMNS).forEach { column ->
                val numbers = rows.map { it[column] }.filter { it > 0 }
                assertTrue("da uno a tre per colonna", numbers.size in 1..3)
                assertTrue("nella colonna giusta", numbers.all { it in PartyTombola.column(column) })
                assertEquals("in ordine e senza doppioni", numbers.toSortedSet().toList(), numbers)
            }
        }
    }

    @Test
    fun `tombola - a phone that only chose its cards still wins with its name`() {
        join()
        play.tombola.start()
        assertEquals(200, play.handle(mapOf("player" to giulia, "command" to "tombola", "target" to "1")).first)
        val win = generateSequence { play.drawTombola() }.firstNotNullOf { it.win }
        assertEquals(listOf("Giulia"), win.names)
    }

    @Test
    fun `tombola - the TV draws, checks the prizes in order and pays them`() {
        join()
        assertNull("prima di cominciare", play.drawTombola())
        play.tombola.start()
        assertNull("senza cartelle non si estrae", play.drawTombola())
        fun seat(player: String) = phone(player).getJSONObject("tombola")
        fun cards(player: String) = seat(player).getJSONArray("cards").let { all -> (0 until all.length()).map { all.getJSONArray(it).let { card -> List(card.length(), card::getInt) } } }
        fun choose(player: String, count: Int) = play.handle(mapOf("player" to player, "command" to "tombola", "target" to "$count")).first
        val first = cards(giulia).single()
        assertEquals("la cartella non cambia", first, cards(giulia).single())
        assertEquals(200, choose(marco, 3))
        assertEquals(3, cards(marco).size)
        assertEquals(400, choose(marco, 4))
        assertEquals(200, choose(marco, 2))
        cards(sara)
        assertEquals(PartyTombola.State(emptyList(), emptyList(), players = 3, cards = 4, next = PartyTombola.Prize.AMBO), play.tombola.state())
        assertEquals(2, seat(giulia).getInt("count"))

        val hands = listOf(giulia, marco, sara).associateWith { cards(it) }
        val names = mapOf(giulia to "Giulia", marco to "Marco", sara to "Sara")
        val coins = HashMap<String, Int>()
        val drawn = ArrayList<Int>()
        val prizes = ArrayList<PartyTombola.Prize>()
        while (true) {
            val draw = play.drawTombola() ?: break
            drawn += draw.number
            // Rifatto a mano: chi è arrivato al premio in palio con questo numero.
            val prize = PartyTombola.Prize.entries[prizes.size]
            val expected = hands.filterValues { mine ->
                mine.any { card ->
                    val rows = card.chunked(9).map { row -> row.filter { it > 0 } }
                    if (prize == PartyTombola.Prize.TOMBOLA) rows.flatten().all { it in drawn } else rows.any { row -> row.count { it in drawn } >= prize.count }
                }
            }.keys
            assertEquals(expected, draw.winners.toSet())
            if (expected.isEmpty()) {
                assertNull(draw.win)
            } else {
                assertEquals(PartyTombola.Win(prize, draw.number, draw.winners.map(names::getValue)), draw.win)
                expected.forEach { coins[it] = (coins[it] ?: 0) + prize.coins }
                prizes += prize
            }
            if (drawn.size == 1) {
                assertEquals("a gioco iniziato le cartelle non si cambiano", 409, choose(giulia, 2))
                assertFalse(seat(giulia).getBoolean("choose"))
            }
        }
        assertEquals(PartyTombola.Prize.entries.toList(), prizes)
        assertEquals("nessun numero due volte", drawn.size, drawn.toSet().size)
        assertTrue(drawn.all { it in 1..90 })
        listOf(giulia, marco, sara).forEach { assertEquals(coins[it] ?: 0, play.coinsOf(it)) }
        assertTrue(play.tombola.state()!!.finished)
        assertTrue(seat(giulia).getBoolean("finished"))
        assertEquals(drawn.size, seat(giulia).getJSONArray("drawn").length())

        // Un'altra partita: cartelle nuove, ma chi ne voleva due ne ha ancora due.
        play.tombola.start()
        assertEquals(2, cards(marco).size)
        assertNotEquals(first, cards(giulia).single())
        play.clear()
        assertFalse(phone(giulia).has("tombola"))
    }

    @Test
    fun `tombola - late phones get in until the first prize`() {
        join()
        play.tombola.start()
        phone(giulia)
        assertEquals("il primo numero non fa vincere nessuno", null, play.drawTombola()!!.win)
        val late = phone(marco).getJSONObject("tombola")
        assertEquals(1, late.getJSONArray("cards").length())
        while (play.tombola.state()!!.wins.isEmpty()) play.drawTombola()
        val tooLate = phone(sara).getJSONObject("tombola")
        assertEquals("dopo l'ambo si guarda e basta", 0, tooLate.getJSONArray("cards").length())
        assertEquals(2, play.tombola.state()!!.players)
    }

    @Test
    fun `who is most likely to - everyone votes and the majority wins coins`() {
        hub.join(giulia, "Giulia")
        assertNull(play.start(PartyPlay.Kind.LIKELY, "Chi è più probabile che…", listOf("arrivi tardi")))
        join()
        val questions = listOf("arrivi tardi", "canti a squarciagola", "pianga al film")
        val seen = (1..3).map { play.start(PartyPlay.Kind.LIKELY, "Chi è più probabile che…", questions)!!.secret }
        // Le domande non si ripetono finché non sono uscite tutte.
        assertEquals(questions.toSet(), seen.toSet())
        val game = phone(giulia).getJSONObject("game")
        assertEquals("choice", game.getString("input"))
        assertEquals(seen.last(), game.getString("secret"))
        assertEquals(3, game.getJSONArray("choices").length())
        // Ci si può votare anche da soli; un nome sconosciuto non vale; si può cambiare idea.
        assertEquals(200, send(marco, "command" to "vote", "target" to "Marco").first)
        assertEquals(400, send(giulia, "command" to "vote", "target" to "Nessuno").first)
        assertEquals(200, send(giulia, "command" to "vote", "target" to "Sara").first)
        assertEquals(200, send(giulia, "command" to "vote", "target" to "Marco").first)
        assertEquals(200, send(sara, "command" to "vote", "target" to "Giulia").first)
        assertEquals("Marco", phone(giulia).getJSONObject("game").getString("voted"))
        assertEquals(mapOf("Marco" to 2, "Giulia" to 1), play.current()!!.votes)
        play.reveal()
        assertEquals("Marco", play.current()!!.special!!.name)
        assertTrue(phone(marco).getJSONObject("game").getBoolean("you"))
        assertEquals(listOf(2, 2, 0), listOf(marco, giulia, sara).map(play::coinsOf))
        assertEquals(409, send(sara, "command" to "vote", "target" to "Marco").first)
        // In parità vincono tutti i primi, senza sceglierne uno.
        play.start(PartyPlay.Kind.LIKELY, "Chi è più probabile che…", questions)
        assertEquals(200, send(giulia, "command" to "vote", "target" to "Sara").first)
        assertEquals(200, send(sara, "command" to "vote", "target" to "Giulia").first)
        play.reveal()
        assertNull(play.current()!!.special)
        assertEquals(setOf("Sara", "Giulia"), phone(marco).getJSONObject("game").getString("winner").split(" · ").toSet())
        assertEquals(listOf(2, 4, 2), listOf(marco, giulia, sara).map(play::coinsOf))
    }

    @Test
    fun `names, things, cities - points for each answer`() {
        val none = { _: Int, _: Int -> 0 }
        fun points(vararg sheets: List<String?>, contested: (Int, Int) -> Int = none) =
            PartyPlay.score("S", sheets.toList(), contested).map { row -> row.map { it.points } }
        // Uguali 5, diverse 10, unica buona 20, lettera sbagliata o vuota 0.
        assertEquals(listOf(listOf(5, 10, 20), listOf(5, 10, 0)), points(listOf("Sara", "Sedia", "Siena"), listOf("sàra!", "Scopa", "Roma")))
        assertEquals(listOf(listOf(10), listOf(0)).flatten(), points(listOf("Sara", null)).flatten())
        // Con o senza articolo è la stessa risposta.
        assertEquals(listOf(listOf(5), listOf(5), listOf(10)), points(listOf("la Spezia"), listOf("Spezia"), listOf("Siena")))
        // Contestata da più della metà degli altri: non vale, e le altre salgono.
        assertEquals(
            listOf(listOf(0), listOf(20)),
            points(listOf("Sfogliatella"), listOf("Siena")) { sheet, _ -> if (sheet == 0) 1 else 0 },
        )
        assertEquals(listOf(listOf(10), listOf(10), listOf(10)), points(listOf("Siena"), listOf("Savona"), listOf("Sassari")) { sheet, _ -> if (sheet == 0) 1 else 0 })
        assertTrue(PartyPlay.startsWith("la Spezia", "S") && PartyPlay.startsWith("L'Aquila", "A") && PartyPlay.startsWith("Élite", "E"))
        assertFalse(PartyPlay.startsWith("Roma", "S") || PartyPlay.startsWith("", "S") || PartyPlay.startsWith("Grande Siena", "S"))
    }

    @Test
    fun `names, things, cities - the first to finish shortens the time, then doubtful answers are challenged`() {
        join()
        assertNull(play.start(PartyPlay.Kind.CITIES, "Nomi, cose, città", listOf("Nome", "Cosa")))
        val start = play.start(PartyPlay.Kind.CITIES, "Nomi, cose, città", listOf("Nome", "Cosa"), listOf("S"))!!
        assertEquals("S", start.secret)
        assertEquals(now + PartyPlay.CITIES_MS, start.deadlineMillis)
        val game = phone(giulia).getJSONObject("game")
        assertEquals("cities", game.getString("input"))
        assertEquals(PartyPlay.CITIES_MS, game.getLong("left"))
        assertEquals(400, send(giulia, "command" to "cities").first)
        // Un foglio a metà non ferma nessuno; quello completo sì.
        assertEquals(200, send(giulia, "command" to "cities", "c0" to "Sara").first)
        assertEquals(start.deadlineMillis, play.current()!!.deadlineMillis)
        assertEquals(200, send(giulia, "command" to "cities", "c0" to "Sara", "c1" to "Sedia").first)
        assertEquals(now + PartyPlay.CITIES_LAST_MS, play.current()!!.deadlineMillis)
        assertEquals("Sedia", phone(giulia).getJSONObject("game").getJSONArray("mine").getString(1))
        assertEquals(200, send(marco, "command" to "cities", "c0" to "Sara", "c1" to "Sfizio").first)

        // Lo stop dalla TV: i telefoni hanno ancora un attimo per consegnare.
        play.startVoting()
        assertFalse(play.current()!!.voting)
        now += 1_000
        play.tick()
        assertEquals(200, play.handle(mapOf("player" to sara, "command" to "cities", "round" to start.round, "c0" to "Silvio", "c1" to "Tavolo")).first)
        now += PartyPlay.CITIES_GRACE_MS
        play.tick()
        assertTrue(play.current()!!.voting)
        assertEquals(409, send(marco, "command" to "cities", "c0" to "Sonia").first)

        // Si contestano solo le risposte degli altri che cominciano con la lettera giusta.
        val cells = phone(giulia).getJSONObject("game").getJSONArray("cells").let { all -> (0 until all.length()).map { all.getJSONObject(it) } }
        assertEquals(listOf("Sara", "Silvio", "Sfizio"), cells.map { it.getString("text") })
        val doubtful = cells.last().getString("id")
        assertEquals(400, send(marco, "command" to "contest", "target" to doubtful).first)
        assertEquals(400, send(giulia, "command" to "contest", "target" to "9-9").first)
        assertEquals(200, send(giulia, "command" to "contest", "target" to doubtful).first)
        assertEquals(200, send(sara, "command" to "contest", "target" to doubtful).first)
        assertEquals(200, send(sara, "command" to "contest", "target" to doubtful).first)
        assertTrue(play.current()!!.sheets[1].answers[1].valid)
        assertEquals(200, send(sara, "command" to "contest", "target" to doubtful).first)
        assertFalse(play.current()!!.sheets[1].answers[1].valid)
        // Chi non ha consegnato guarda: la maggioranza si conta solo tra chi ha giocato.
        hub.join(anna, "Anna")
        assertEquals(0, phone(anna).getJSONObject("game").getJSONArray("cells").length())
        assertEquals(409, send(anna, "command" to "contest", "target" to cells.first().getString("id")).first)

        play.reveal()
        val sheets = play.current()!!.sheets
        assertEquals(listOf("Giulia" to 25, "Sara" to 10, "Marco" to 5), sheets.map { it.name to it.points })
        assertEquals(listOf(5, 3, 2), listOf(giulia, sara, marco).map(play::coinsOf))
        assertEquals(25, phone(giulia).getJSONObject("game").getInt("points"))
    }

    @Test
    fun `names, things, cities - nobody writes, the round ends by itself`() {
        join()
        play.start(PartyPlay.Kind.CITIES, "Nomi, cose, città", listOf("Nome"), listOf("S"))
        now += PartyPlay.CITIES_MS + PartyPlay.CITIES_GRACE_MS
        play.tick()
        assertTrue(play.current()!!.revealed)
        assertTrue(play.current()!!.sheets.isEmpty())
    }

    @Test
    fun `the mime sees the word alone and words change when guessed or skipped`() {
        join()
        val words = listOf("elefante", "sciare", "dentista", "pizza", "ladro", "surf", "violino")
        // Serve la pagina aperta: la parola arriva solo sul telefono.
        assertNull(play.start(PartyPlay.Kind.MIME, "Mimo", words))
        listOf(giulia, marco, sara).forEach(::phone)
        val start = play.start(PartyPlay.Kind.MIME, "Mimo", words)!!
        val mime = start.special!!.player
        val other = listOf(giulia, marco, sara).first { it != mime }
        assertEquals(start.secret, phone(mime).getJSONObject("game").getString("secret"))
        assertFalse(phone(other).getJSONObject("game").has("secret"))
        assertEquals(409, send(other, "command" to "guessed", "target" to hub.nameOf(mime)!!).first)
        assertEquals(200, send(mime, "command" to "guessed", "target" to hub.nameOf(other)!!).first)
        // Il doppio tocco non brucia la parola nuova.
        assertEquals(429, play.handle(mapOf("player" to mime, "command" to "skip", "round" to start.round)).first)
        assertTrue(play.current()!!.secret != start.secret)
        assertEquals(200, send(mime, "command" to "guessed", "target" to "").first)
        repeat(PartyPlay.MIME_SKIPS) { assertEquals(200, send(mime, "command" to "skip").first) }
        assertEquals(409, send(mime, "command" to "skip").first)
        assertEquals(listOf(4, 2), listOf(mime, other).map(play::coinsOf))
        now += PartyPlay.MIME_MS
        play.tick()
        val done = play.current()!!
        assertTrue(done.revealed)
        assertEquals(listOf(hub.nameOf(other), null), done.entries.map { it.name })
        assertEquals(done.secret, phone(other).getJSONObject("game").getString("answer"))
        assertEquals(409, send(mime, "command" to "guessed", "target" to "").first)
        // Al turno dopo tocca a un altro.
        listOf(giulia, marco, sara).forEach(::phone)
        assertTrue(play.start(PartyPlay.Kind.MIME, "Mimo", words)!!.special!!.player != mime)
    }

    @Test
    fun `the mime's list keeps its order and coins go to the phone in use`() {
        join()
        listOf(giulia, marco, sara).forEach(::phone)
        val mime = play.start(PartyPlay.Kind.MIME, "Mimo", listOf("pizza", "surf", "ladro"))!!.special!!.player
        val others = listOf(giulia, marco, sara).filter { it != mime }
        fun choices() = phone(mime).getJSONObject("game").getJSONArray("choices").let { all -> (0 until all.length()).map(all::getString) }
        val names = choices()
        assertEquals(others.map { hub.nameOf(it) }, names)
        // Il primo blocca il telefono, e lo stesso nome torna da un'altra pagina: i pulsanti restano fermi.
        now += PartyPlay.PRESENT_MS + 1_000
        phone(others[1])
        hub.join(anna, hub.nameOf(others[0]))
        phone(anna)
        assertEquals(names, choices())
        assertEquals(200, send(mime, "command" to "guessed", "target" to names[0]).first)
        assertEquals(listOf(2, 0), listOf(anna, others[0]).map(play::coinsOf))
    }

    @Test
    fun `the TV hears that the time is over even from a refused tap`() {
        join()
        listOf(giulia, marco, sara).forEach(::phone)
        val start = play.start(PartyPlay.Kind.MIME, "Mimo", listOf("pizza", "surf"))!!
        var changes = 0
        play.onChange = { changes++ }
        now += PartyPlay.MIME_MS + 1
        assertEquals(409, play.handle(mapOf("player" to start.special!!.player, "command" to "guessed", "round" to start.round, "target" to "")).first)
        assertTrue(play.current()!!.revealed)
        assertEquals(1, changes)
    }

    @Test
    fun `truth or dare - choice, judgement and coins`() {
        join()
        val start = play.start(PartyPlay.Kind.DARE, "Obbligo o verità", listOf("Hai mai mentito?"), listOf("Balla"))!!
        val chosen = start.special!!.player
        val others = listOf(giulia, marco, sara).filter { it != chosen }
        assertEquals("dare", phone(chosen).getJSONObject("game").getString("input"))
        assertEquals("none", phone(others[0]).getJSONObject("game").getString("input"))
        assertEquals(409, send(others[0], "command" to "dare", "target" to "dare").first)
        assertEquals(400, send(chosen, "command" to "dare", "target" to "boh").first)
        assertEquals(200, send(chosen, "command" to "dare", "target" to "dare").first)
        assertEquals("Balla", play.current()!!.secret)
        assertFalse(play.chooseDare(false))
        assertEquals("choice", phone(others[0]).getJSONObject("game").getString("input"))
        assertEquals(400, send(chosen, "command" to "vote", "target" to PartyPlay.AYE).first)
        assertEquals(200, send(others[0], "command" to "vote", "target" to PartyPlay.AYE).first)
        assertEquals(200, send(others[1], "command" to "vote", "target" to PartyPlay.NAY).first)
        play.reveal()
        // Parità: non è superata.
        assertEquals(false, play.current()!!.passed)
        assertEquals(0, play.coinsOf(chosen))

        // Dalla TV, se il telefono di chi è di turno non c'è; senza voti ci si fida.
        val next = play.start(PartyPlay.Kind.DARE, "Obbligo o verità", listOf("Hai mai mentito?"), listOf("Balla"))!!.special!!.player
        assertTrue(next != chosen)
        assertTrue(play.chooseDare(false))
        assertEquals("Hai mai mentito?", play.current()!!.secret)
        play.reveal()
        assertEquals(true, phone(next).getJSONObject("game").getBoolean("passed"))
        assertEquals(3, play.coinsOf(next))
    }
}
