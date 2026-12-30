package it.fotofesta.tv.guests

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import kotlin.random.Random

/** I giochi con le foto: mercante in fiera, la conferenza, doppiaggio, prima o dopo, foto e indizio, finisci il fumetto. */
class PartyPhotoGamesTest {
    private var now = 1_000_000L
    private val hub = PartyHub(nowMillis = { now })
    private val play = PartyPlay(hub, nowMillis = { now }, random = Random(3))
    private val ids = (0..39).map { "player-numero-$it" }
    private val photos = (0..39).map { "file:///foto/a=$it.jpg" }

    private fun open(count: Int) = ids.take(count).forEachIndexed { index, id ->
        hub.join(id, "Invitato $index")
        play.phoneJson(id)
    }
    private fun game(player: String): JSONObject = JSONObject(play.phoneJson(player)).getJSONObject("game")
    private fun send(player: String, command: String?, target: Any? = null, text: String? = null): Int {
        val form = mutableMapOf("player" to player, "round" to (play.current()?.round ?: ""))
        command?.let { form["command"] = it }
        target?.let { form["target"] = "$it" }
        text?.let { form["text"] = it }
        return play.handle(form).first
    }
    private fun pass(millis: Long) {
        now += millis
        play.tick()
    }
    private fun JSONArray.objects() = (0 until length()).map(::getJSONObject)
    private inline fun <reified T : TableState> table(): T = play.current()!!.table as T
    private fun id(name: String) = ids[name.substringAfter(' ').toInt()]

    // Mercante in fiera

    private fun merchant(people: Int, cards: Int = 40): MerchantState {
        open(people)
        assertNotNull(play.start(PartyPlay.Kind.MERCHANT, "Mercante in fiera", more = photos.take(cards)))
        return table()
    }

    @Test
    fun `the merchant gives a card to everyone and auctions the rest`() {
        val state = merchant(4)
        assertEquals(10, state.cards.size)
        assertEquals(6, state.lots)
        assertEquals("una carta a testa", setOf(1), state.cards.filter { it.owners.isNotEmpty() }.map { it.owners.size }.toSet())
        assertEquals((0..3).map { "Invitato $it" }.toSet(), state.cards.flatMap { it.owners }.toSet())
        assertEquals(photos.take(10).toSet(), state.cards.map { it.photo }.toSet())
        assertEquals("due invitati bastano", 8, PartyPlay(hub, { now }, Random(1)).run {
            ids.take(2).forEach(::phoneJson)
            (start(PartyPlay.Kind.MERCHANT, "", more = photos)!!.table as MerchantState).cards.size
        })
    }

    @Test
    fun `with many guests cards are shared`() {
        val state = merchant(40)
        assertEquals(24, state.cards.size)
        assertEquals(40, state.cards.sumOf { it.owners.size })
        assertEquals(setOf(0, 2, 3), state.cards.map { it.owners.size }.toSet())
    }

    @Test
    fun `few photos still leave something to auction`() {
        val state = merchant(20, cards = 8)
        assertEquals(8, state.cards.size)
        assertEquals(2, state.lots)
        assertNull(play.start(PartyPlay.Kind.MERCHANT, "", more = photos.take(7)))
    }

    @Test
    fun `bids must rise and stay in the purse`() {
        merchant(3)
        assertEquals("auction", game(ids[0]).getString("input"))
        assertEquals(200, send(ids[0], "bid", 1))
        assertTrue(game(ids[0]).getBoolean("top"))
        assertEquals("chi è in testa aspetta", "none", game(ids[0]).getString("input"))
        assertEquals(409, send(ids[0], "bid", 2))
        assertEquals("due tocchi insieme: vale il primo", 410, send(ids[1], "bid", 1))
        assertEquals(400, send(ids[1], "bid", 11))
        assertEquals(200, send(ids[1], "bid", 4))
        val lot = table<MerchantState>().lot!!
        now += MerchantGame.LOT_MS - 1_000
        play.tick()
        assertFalse(table<MerchantState>().sold)
        assertEquals("un'offerta all'ultimo secondo lascia il tempo di rispondere", 200, send(ids[2], "bid", 5))
        pass(MerchantGame.AGAIN_MS - 1)
        assertFalse(table<MerchantState>().sold)
        pass(1)
        val sold = table<MerchantState>()
        assertTrue(sold.sold)
        assertEquals(listOf("Invitato 2"), sold.cards[lot].owners)
        assertEquals(5, sold.bid)
        assertEquals(409, send(ids[0], "bid", 6))
        assertEquals(5, game(ids[2]).getInt("purse"))
        assertEquals(10, game(ids[1]).getInt("purse"))
        pass(MerchantGame.SOLD_MS)
        assertNotEquals(lot, table<MerchantState>().lot)
        assertEquals("di nuovo da zero", 0, table<MerchantState>().bid)
    }

    @Test
    fun `cards leave one at a time and the last three win`() {
        merchant(5)
        repeat(12) { play.startVoting() }
        assertEquals(MerchantState.Phase.DRAW, table<MerchantState>().phase)
        assertEquals("none", game(ids[0]).getString("input"))
        var steps = 0
        while (table<MerchantState>().phase == MerchantState.Phase.DRAW) {
            pass(MerchantGame.FINAL_MS)
            steps++
            val state = table<MerchantState>()
            assertEquals(steps, state.cards.count { it.out || it.prize != null })
        }
        val state = table<MerchantState>()
        assertEquals(state.cards.size, steps)
        assertEquals(listOf(1, 2, 3), state.cards.mapNotNull { it.prize }.sorted())
        assertTrue("vincono solo carte di qualcuno", state.cards.filter { it.prize != null }.all { it.owners.isNotEmpty() })
        assertTrue(play.current()!!.revealed)
        val first = state.cards.single { it.prize == 1 }.owners.single()
        assertEquals(10, play.coinsOf(id(first)))
        assertEquals(1, game(id(first)).getJSONArray("cards").objects().single().getInt("prize"))
        assertEquals(20, ids.take(5).sumOf(play::coinsOf))
    }

    // La conferenza e il doppiaggio

    @Test
    fun `the lecture goes photo by photo and the room gives a mark`() {
        open(4)
        play.start(PartyPlay.Kind.TALK, "La conferenza", listOf("Perché i calzini spariscono"), photos)
        val speaker = play.current()!!.special!!.player
        val others = ids.take(4) - speaker
        assertEquals("go", game(speaker).getString("input"))
        assertEquals("none", game(others[0]).getString("input"))
        assertEquals("Perché i calzini spariscono", table<StageState>().title)
        pass(600_000)
        assertEquals("si aspetta che si alzi in piedi", StageState.Phase.READY, table<StageState>().phase)
        open(4)
        assertEquals(409, send(others[0], "go", 0))
        assertEquals(200, send(speaker, "go", 0))
        assertEquals("un doppio tocco non salta una foto", 409, send(speaker, "go", 0))
        assertEquals(200, send(speaker, "go", 1))
        assertEquals(1, table<StageState>().index)
        repeat(3) { pass(StageGame.PHOTO_MS) }
        assertEquals(4, table<StageState>().index)
        assertEquals(409, send(others[0], "go", 5))
        assertEquals("all'ultima foto si dice di aver finito", 200, send(speaker, "go", 5))
        assertEquals("none", game(speaker).getString("input"))
        assertEquals(StageState.Phase.VOTE, table<StageState>().phase)
        open(4)
        assertEquals("nessuno si vota da solo", 409, send(speaker, "vote", 3))
        assertEquals(200, send(others[0], "vote", 3))
        assertEquals(400, send(others[1], "vote", 4))
        assertEquals(200, send(others[1], "vote", 2))
        play.tick()
        assertNull("manca ancora un voto", table<StageState>().average)
        assertEquals(200, send(others[2], "vote", 3))
        play.tick()
        val state = table<StageState>()
        assertEquals(StageState.Phase.OVER, state.phase)
        assertEquals(listOf(0, 0, 1, 2), state.marks)
        assertEquals(6, play.coinsOf(speaker))
        assertEquals(3, game(speaker).getInt("mark"))
        assertEquals(1, play.coinsOf(others[0]))
    }

    @Test
    fun `without votes the speaker still gets something`() {
        open(1)
        play.start(PartyPlay.Kind.TALK, "", listOf("Titolo"), photos.take(3))
        repeat(4) { play.startVoting() }
        assertEquals(StageState.Phase.VOTE, table<StageState>().phase)
        pass(StageGame.VOTE_MS)
        assertEquals(StageState.Phase.OVER, table<StageState>().phase)
        assertNull(table<StageState>().average)
        assertEquals(3, play.coinsOf(ids[0]))
        assertNull(play.start(PartyPlay.Kind.TALK, "", listOf("Titolo"), photos.take(2)))
    }

    @Test
    fun `two voices dub a video and both are on stage`() {
        open(4)
        play.start(PartyPlay.Kind.DUB, "Doppiaggio", listOf("Due vicini litigano"), listOf("video"))
        val names = table<StageState>().performers
        assertEquals(2, names.toSet().size)
        names.forEach { assertTrue(game(id(it)).getBoolean("you")) }
        assertEquals(names.joinToString(" + "), game(ids[0]).getString("special"))
        assertEquals(200, send(id(names[1]), "go", 0))
        assertEquals("possono finire prima", "go", game(id(names[0])).getString("input"))
        pass(StageGame.DUB_MS)
        assertEquals(StageState.Phase.VOTE, table<StageState>().phase)
        assertEquals(409, send(id(names[1]), "vote", 3))
    }

    @Test
    fun `in two only one dubs and the other judges`() {
        open(2)
        play.start(PartyPlay.Kind.DUB, "", listOf("Scena"), listOf("video"))
        assertEquals(1, table<StageState>().performers.size)
        val alone = PartyPlay(hub, { now }, Random(1))
        alone.phoneJson(ids[0])
        assertNull(alone.start(PartyPlay.Kind.DUB, "", listOf("Scena"), listOf("video")))
    }

    // Prima o dopo?

    private fun date(year: Int, month: Int, day: Int, hour: Int = 12, minute: Int = 0): Long =
        Calendar.getInstance().apply { clear(); set(year, month, day, hour, minute) }.timeInMillis
    private fun dated(vararg dates: Long) = dates.mapIndexed { index, millis -> "uri=$index=$millis" }

    @Test
    fun `photos go into the timeline one at a time`() {
        open(3)
        val years = (2015..2022).map { date(it, 5, 1) }.toLongArray()
        play.start(PartyPlay.Kind.TIMELINE, "Prima o dopo?", more = dated(*years))
        assertEquals(TimelineState.Grain.MONTH, table<TimelineState>().grain)
        repeat(TimelineGame.ROUNDS) { index ->
            val state = table<TimelineState>()
            assertEquals(index + 1, state.round)
            assertEquals(index + 1, state.line.size)
            assertEquals(state.line.map { it.millis }.sorted(), state.line.map { it.millis })
            assertNull("la data non si vede prima", state.photoMillis)
            val gaps = game(ids[0]).getJSONArray("gaps").objects()
            assertEquals(index + 2, gaps.size)
            assertFalse(gaps.first().has("after"))
            assertFalse(gaps.last().has("before"))
            // Il posto giusto si ricava dalla data nell'identificativo di prova.
            val year = 2015 + state.photo.substringAfterLast('=').toInt()
            val right = state.line.count { it.millis < date(year, 5, 1) }
            assertEquals(200, send(ids[0], "vote", "${index + 1}-$right"))
            assertEquals(200, send(ids[1], "vote", "${index + 1}-${if (right == 0) 1 else 0}"))
            play.tick()
            assertEquals("manca una risposta", TimelineState.Phase.GUESS, table<TimelineState>().phase)
            assertEquals(400, send(ids[2], "vote", "${index + 1}-9"))
            assertEquals(410, send(ids[2], "vote", "9-0"))
            pass(TimelineGame.GUESS_MS)
            val result = table<TimelineState>()
            assertEquals(right, result.gap)
            assertEquals(date(year, 5, 1), result.photoMillis)
            assertEquals(listOf("Invitato 0"), result.right)
            assertTrue(game(ids[0]).getBoolean("right"))
            assertFalse(game(ids[1]).getBoolean("right"))
            pass(TimelineGame.RESULT_MS)
            open(3)
        }
        val state = table<TimelineState>()
        assertEquals(TimelineState.Phase.OVER, state.phase)
        assertEquals(TimelineGame.ROUNDS + 1, state.line.size)
        assertEquals(listOf("Invitato 0" to TimelineGame.ROUNDS), state.scores)
        assertEquals(2 * TimelineGame.ROUNDS + 3, play.coinsOf(ids[0]))
        assertEquals(0, play.coinsOf(ids[1]))
    }

    @Test
    fun `dates are as precise as the collection needs`() {
        fun pick(vararg dates: Long) = TimelineGame.pick(dates.mapIndexed { index, millis -> TimelineState.Placed("$index", millis) }, Random(5))
        assertEquals(TimelineState.Grain.DAY, pick(date(2024, 7, 1), date(2024, 7, 2), date(2024, 7, 2, 18), date(2024, 7, 9))?.grain)
        val evening = pick(date(2024, 7, 1, 21, 0), date(2024, 7, 1, 21, 4), date(2024, 7, 1, 22, 30), date(2024, 7, 2, 0, 20))!!
        assertEquals("dopo mezzanotte l'ora da sola confonde", TimelineState.Grain.MOMENT, evening.grain)
        assertEquals(TimelineState.Grain.TIME, pick(date(2024, 7, 1, 21), date(2024, 7, 1, 22), date(2024, 7, 1, 23))?.grain)
        assertEquals("due foto dello stesso momento non si distinguono", 3, evening.photos.size)
        assertNull(pick(date(2024, 7, 1), date(2024, 7, 1, 12, 5), date(2024, 7, 1, 12, 9)))
        open(1)
        assertNull("senza date non si gioca", play.start(PartyPlay.Kind.TIMELINE, "", more = photos))
    }

    // Foto e indizio

    private fun clue(people: Int): Pair<String, List<String>> {
        open(people)
        play.start(PartyPlay.Kind.CLUE, "Foto e indizio", more = photos)
        val narrator = play.current()!!.special!!.player
        return narrator to ids.take(people) - narrator
    }

    @Test
    fun `a clue is worth something only when some get it and some do not`() {
        val (narrator, others) = clue(4)
        assertEquals(ClueGame.PHOTOS, game(narrator).getInt("count"))
        assertEquals("clue", game(narrator).getString("input"))
        assertEquals("none", game(others[0]).getString("input"))
        play.reveal()
        assertFalse("senza indizio non c'è risultato", play.current()!!.revealed)
        assertEquals(400, send(narrator, "clue", 8, "Fuori posto"))
        assertEquals(400, send(narrator, "clue", 2, "   "))
        assertEquals(409, send(others[0], "clue", 2, "Io"))
        assertEquals(200, send(narrator, "clue", 2, "Il silenzio"))
        assertEquals(409, send(narrator, "clue", 3, "Ci ripenso"))
        assertEquals("Il silenzio", game(others[0]).getString("secret"))
        assertEquals(409, send(narrator, "vote", 2))
        others.zip(listOf(2, 2, 5)).forEach { (player, photo) -> assertEquals(200, send(player, "vote", photo)) }
        assertNull(table<ClueState>().right)
        play.reveal()
        assertEquals(2, table<ClueState>().right)
        assertEquals(2, table<ClueState>().voters[2].size)
        assertEquals(listOf(4, 3, 3, 0), (listOf(narrator) + others).map(play::coinsOf))
        assertTrue(game(others[0]).getBoolean("right"))
        assertEquals(3, game(others[2]).getInt("answer"))
    }

    @Test
    fun `too easy a clue rewards everyone else`() {
        val (narrator, others) = clue(4)
        send(narrator, "clue", 0, "La torta")
        others.forEach { send(it, "vote", 0) }
        play.reveal()
        assertEquals(listOf(0, 2, 2, 2), (listOf(narrator) + others).map(play::coinsOf))
    }

    @Test
    fun `in two it is enough to be understood`() {
        val (narrator, others) = clue(2)
        send(narrator, "clue", 0, "La torta")
        send(others[0], "vote", 0)
        play.reveal()
        assertEquals(listOf(4, 3), listOf(narrator, others[0]).map(play::coinsOf))
    }

    // Finisci il fumetto

    @Test
    fun `the best last line stays under its photo`() {
        open(3)
        play.start(PartyPlay.Kind.COMIC, "Finisci il fumetto", listOf("Tutto tranquillo…=Poi è arrivato lui."), photos)
        assertEquals(3, table<ComicState>().photos.size)
        assertEquals("Tutto tranquillo…", table<ComicState>().opening)
        assertEquals("Poi è arrivato lui.", game(ids[0]).getJSONArray("lines").getString(1))
        play.startVoting()
        assertFalse("senza battute non si vota", play.current()!!.voting)
        assertEquals(200, send(ids[0], null, text = "E la torta?"))
        assertEquals(200, send(ids[0], null, text = "E la torta? Sparita."))
        assertEquals(200, send(ids[1], null, text = "Scappiamo!"))
        play.startVoting()
        assertEquals(409, send(ids[2], null, text = "Tardi"))
        val options = game(ids[2]).getJSONArray("options").objects()
        assertEquals(2, options.size)
        val cake = options.single { it.getString("text") == "E la torta? Sparita." }.getString("id")
        assertEquals("non ci si vota da soli", 400, send(ids[0], "vote", cake))
        assertEquals(200, send(ids[1], "vote", cake))
        assertEquals(200, send(ids[2], "vote", cake))
        assertNull(table<ComicState>().options.first().author)
        play.reveal()
        assertEquals("Invitato 0", table<ComicState>().best?.author)
        assertEquals(6, play.coinsOf(ids[0]))
        assertEquals("E la torta? Sparita.", play.caption(photos[2])?.text)
        assertEquals("Invitato 0", play.caption(photos[2])?.name)
        assertTrue(game(ids[0]).getBoolean("won"))
    }

    // Quello che vale per tutti i giochi

    @Test
    fun `the TV knows how many still have to answer`() {
        open(4)
        play.start(PartyPlay.Kind.RATHER, "", listOf("Mare=Montagna"))
        assertEquals(4, play.current()!!.waiting)
        send(ids[0], "vote", 1)
        assertEquals(3, play.current()!!.waiting)
        now += PartyPlay.PRESENT_MS + 1
        play.phoneJson(ids[0])
        assertEquals("chi ha chiuso la pagina non si aspetta", 0, play.current()!!.waiting)
        play.start(PartyPlay.Kind.DRAWING_WALL, "")
        assertNull(play.current()!!.waiting)
    }

    @Test
    fun `the drawing gets easier as time goes by`() {
        assertNull(PartyPlay.hint("gatto", PartyPlay.HINT_LENGTH_MS - 1))
        assertEquals("_ _ _ _ _", PartyPlay.hint("gatto", PartyPlay.HINT_LENGTH_MS))
        assertEquals("G _ _ _ _", PartyPlay.hint("gatto", PartyPlay.HINT_LETTER_MS))
        assertEquals("P _ _   _ _", PartyPlay.hint("pan di", PartyPlay.HINT_LETTER_MS))
        open(2)
        play.start(PartyPlay.Kind.DRAW_GUESS, "", listOf("gatto"))
        val drawer = play.current()!!.special!!.player
        val other = ids.first { it != drawer }
        assertFalse(game(other).has("hint"))
        now += PartyPlay.HINT_LETTER_MS
        assertEquals("G _ _ _ _", game(other).getString("hint"))
        assertFalse(game(drawer).has("hint"))
    }

    @Test
    fun `the surprise is a game nobody has played yet`() {
        val all = PartyPlay.surprises(emptyList(), Random(1))
        assertFalse(PartyPlay.Kind.CAPSULE in all)
        val left = PartyPlay.surprises(all.drop(3), Random(2))
        assertEquals("prima quelli mai fatti", all.take(3).toSet(), left.take(3).toSet())
        assertEquals("poi i meno recenti", all.drop(3), left.drop(3))
    }

    @Test
    fun `turns go around everyone across games`() {
        open(4)
        val chosen = (0 until 8).map { index ->
            val kind = if (index % 2 == 0) PartyPlay.Kind.MIME else PartyPlay.Kind.TRUTHS
            play.start(kind, "", listOf("gatto", "cane", "topo"))!!.special!!.player
        }
        assertEquals("due giri, due turni a testa", setOf(2), chosen.groupingBy { it }.eachCount().values.toSet())
        assertTrue(chosen.zipWithNext().all { (a, b) -> a != b })
    }

    @Test
    fun `whoever closed the page is not called`() {
        open(3)
        now += PartyPlay.PRESENT_MS + 1
        play.phoneJson(ids[1])
        repeat(5) { assertEquals(ids[1], play.start(PartyPlay.Kind.DRAW_GUESS, "", listOf("gatto"))!!.special!!.player) }
    }

    @Test
    fun `words do not come back until they are all used`() {
        open(2)
        val words = (1..6).map { "parola $it" }
        listOf(PartyPlay.Kind.DRAW_GUESS, PartyPlay.Kind.WHISPER, PartyPlay.Kind.STORY, PartyPlay.Kind.MOLE).forEach { kind ->
            assertEquals(words.toSet(), words.map { play.start(kind, "", words)!!.secret }.toSet())
        }
    }

    @Test
    fun `a slip of the keyboard is forgiven in long words only`() {
        listOf("chittarra", "chitara", "chitrara", "la chitarrs!").forEach { assertTrue(it, PartyPlay.guessMatches(it, "chitarra")) }
        assertFalse(PartyPlay.guessMatches("ghetto", "gatto"))
        assertFalse(PartyPlay.guessMatches("matto", "gatto"))
        assertFalse(PartyPlay.guessMatches("chitttarraa", "chitarra"))
        assertTrue(PartyPlay.guessMatches("una torta gigante", "torta"))
        assertTrue(PartyPlay.guessMatches("il pupazzo di neve", "pupazzo di neve"))
        assertFalse(PartyPlay.guessMatches("pupazzo", "pupazzo di neve"))
    }

    @Test
    fun `nobody has to read forty lines to vote`() {
        val lines = (0 until 40).toList()
        val ballots = ids.map { PartyPlay.ballotFor(it, lines) }
        assertEquals(setOf(PartyPlay.MAX_BALLOT), ballots.map { it.toSet().size }.toSet())
        assertEquals("tutte le frasi arrivano su qualche telefono", lines.toSet(), ballots.flatten().toSet())
        assertEquals((0..5).toList(), PartyPlay.ballotFor(ids[0], (0..5).toList()))
    }

    @Test
    fun `phones never learn which photo is on the TV`() {
        open(4)
        val dated = photos.take(12).mapIndexed { index, photo -> "$photo=${1_500_000_000_000L + index * 40_000_000_000L}" }
        listOf(PartyPlay.Kind.MERCHANT, PartyPlay.Kind.TALK, PartyPlay.Kind.DUB, PartyPlay.Kind.CLUE, PartyPlay.Kind.COMIC, PartyPlay.Kind.TIMELINE).forEach { kind ->
            val more = when (kind) {
                PartyPlay.Kind.TIMELINE -> dated
                PartyPlay.Kind.DUB -> photos.take(1)
                PartyPlay.Kind.COMIC -> photos.take(3)
                else -> photos
            }
            assertNotNull("$kind", play.start(kind, "titolo", listOf("Una battuta=Un'altra"), more))
            repeat(12) { step ->
                ids.take(4).forEach { assertFalse("$kind, passo $step", play.phoneJson(it).contains(".jpg")) }
                play.startVoting()
                pass(5_000)
            }
            play.reveal()
            ids.take(4).forEach { assertFalse("$kind alla fine", play.phoneJson(it).contains(".jpg")) }
        }
    }

    @Test
    fun `nobody waits for the author of the only line to vote`() {
        open(3)
        listOf(PartyPlay.Kind.COMIC, PartyPlay.Kind.CAPTION).forEach { kind ->
            play.start(kind, "titolo", listOf("Una battuta=Un'altra"), photos.take(3))
            assertEquals(200, send(ids[0], null, text = "L'unica battuta"))
            play.startVoting()
            assertEquals("$kind", 2, play.current()!!.waiting)
        }
    }
}
