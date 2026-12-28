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
import kotlin.random.Random

/** I giochi con regole e stato loro: preferiresti, chi ci va più vicino, quanto mi conosci, dizionario, parole vietate, lupi, sequenza. */
class PartyTableTest {
    private var now = 1_000_000L
    private val hub = PartyHub(nowMillis = { now })
    private val play = PartyPlay(hub, nowMillis = { now }, random = Random(3))
    private val people = (0..11).associate { "player-numero-$it" to "Invitato $it" }
    private val ids = people.keys.toList()

    private fun join(count: Int) = ids.take(count).forEach { hub.join(it, people[it]) }
    private fun open(count: Int) = ids.take(count).forEach { play.phoneJson(it) }
    private fun game(player: String): JSONObject = JSONObject(play.phoneJson(player)).getJSONObject("game")
    private fun send(player: String, command: String?, target: Any? = null, text: String? = null, wait: Long = 1_000): Int {
        now += wait
        val form = mutableMapOf("player" to player, "round" to (play.current()?.round ?: ""))
        command?.let { form["command"] = it }
        target?.let { form["target"] = "$it" }
        text?.let { form["text"] = it }
        return play.handle(form).first
    }
    private fun JSONArray.objects() = (0 until length()).map(::getJSONObject)
    private fun JSONArray.strings() = (0 until length()).map(::getString)
    private inline fun <reified T : TableState> table(): T = play.current()!!.table as T

    @Test
    fun `would you rather splits the room and rewards the majority`() {
        join(3)
        val state = play.start(PartyPlay.Kind.RATHER, "Preferiresti…?", listOf("Volare=Essere invisibile"))!!
        assertTrue(state.voting)
        assertEquals(listOf("Volare", "Essere invisibile"), game(ids[0]).getJSONArray("options").objects().map { it.getString("text") })
        assertEquals(200, send(ids[0], "vote", 1))
        assertEquals(200, send(ids[1], "vote", 0))
        assertEquals("si può cambiare idea", 200, send(ids[1], "vote", 1))
        assertEquals(200, send(ids[2], "vote", 0))
        assertEquals(400, send(ids[2], "vote", 2))
        assertEquals(409, send(ids[2], "guessed"))
        assertEquals("prima della fine non si sa chi ha scelto cosa", listOf(0, 0), table<ChoiceState>().options.map { it.voters.size })
        assertEquals(3, table<ChoiceState>().answered)
        play.reveal()
        assertEquals(listOf(listOf("Invitato 2"), listOf("Invitato 0", "Invitato 1")), table<ChoiceState>().options.map { it.voters })
        assertEquals(listOf(1, 2), game(ids[0]).getJSONArray("tally").let { listOf(it.getInt(0), it.getInt(1)) })
        assertEquals(listOf(2, 2, 0), ids.take(3).map(play::coinsOf))
        assertEquals(409, send(ids[2], "vote", 1))
    }

    @Test
    fun `closest wins with the same prize for the same distance`() {
        join(5)
        play.start(PartyPlay.Kind.CLOSEST, "Chi ci va più vicino?", listOf("Quante ossa ha un adulto?=206"))
        assertEquals("number", game(ids[0]).getString("input"))
        listOf("200", "1.206", "212", "ciao", "206").forEachIndexed { index, value ->
            assertEquals(if (value == "ciao") 400 else 200, send(ids[index], "number", value))
        }
        assertNull("il numero giusto si vede solo alla fine", table<NumberState>().target)
        assertFalse(game(ids[0]).has("answer"))
        play.reveal()
        val state = table<NumberState>()
        assertEquals(206L, state.target)
        assertEquals(listOf(206L, 200L, 212L, 1_206L), state.ranking.map { it.value })
        assertEquals(listOf(3, 2, 3, 0, 5), ids.take(5).map(play::coinsOf))
        assertEquals(1, game(ids[4]).getInt("place"))
        assertEquals(2, game(ids[2]).getInt("place"))
    }

    @Test
    fun `numbers are read with or without thousands separators`() {
        assertEquals(1200L, ClosestGame.parse("1.200"))
        assertEquals(1200L, ClosestGame.parse(" 1 200 "))
        assertEquals(86400L, ClosestGame.parse("86,400"))
        assertEquals(-5L, ClosestGame.parse("-5"))
        assertNull(ClosestGame.parse("3,5"))
        assertNull(ClosestGame.parse("12.34"))
        assertNull(ClosestGame.parse(""))
        assertNull(ClosestGame.parse("99999999999999999999"))
    }

    @Test
    fun `a guest can write the closest question about the photo on the screen`() {
        join(3)
        assertNull("serve qualcuno con la pagina aperta", play.start(PartyPlay.Kind.CLOSEST, "Domanda di un invitato"))
        open(3)
        val asker = play.start(PartyPlay.Kind.CLOSEST, "Domanda di un invitato")!!.special!!.player
        val others = ids.take(3) - asker
        assertEquals("ask", game(asker).getString("input"))
        assertEquals("none", game(others[0]).getString("input"))
        assertEquals("prima serve la domanda", 409, send(others[0], "number", 7))
        play.reveal()
        assertFalse("senza domanda non c'è niente da mostrare", play.current()!!.revealed)
        assertEquals(400, send(asker, "ask", "tante", "Quante candeline ci sono?"))
        assertEquals(200, send(asker, "ask", 18, "Quante candeline ci sono?"))
        assertEquals(409, send(asker, "number", 18))
        assertEquals(200, send(others[0], "number", 20))
        assertEquals("Quante candeline ci sono?", game(others[1]).getString("secret"))
        play.reveal()
        assertEquals(18L, table<NumberState>().target)
        assertEquals(5, play.coinsOf(others[0]))
        assertEquals(2, play.coinsOf(asker))
        assertNotEquals("la volta dopo tocca a un altro", asker, play.start(PartyPlay.Kind.CLOSEST, "Domanda di un invitato")!!.special!!.player)
    }

    @Test
    fun `a phone that only typed its name is in the game`() {
        ids.take(5).forEach { play.phoneJson(it) }
        assertNull("senza nome non ci sono", play.start(PartyPlay.Kind.WOLVES, "Lupi"))
        ids.take(5).forEach { assertEquals(200, play.handle(mapOf("player" to it, "command" to "hello", "name" to people.getValue(it))).first) }
        assertEquals(ids.take(5).map(people::getValue), hub.participants().map { it.name })
        assertNotNull(play.start(PartyPlay.Kind.WOLVES, "Lupi"))
        // Vale anche a gioco in corso, senza il codice della partita.
        assertEquals(200, play.handle(mapOf("player" to ids[5], "command" to "hello", "name" to "Tardi")).first)
        assertEquals("Tardi", hub.nameOf(ids[5]))
    }

    @Test
    fun `how well do you know me - someone volunteers, answers in secret and the tally goes on`() {
        join(1)
        val questions = listOf("Cosa porterei su un'isola?=Un libro/Il telefono/Una chitarra/Il gatto", "Il mio piatto preferito?=Pizza/Pasta/Sushi/Gelato")
        assertNull(play.start(PartyPlay.Kind.KNOW, "Quanto mi conosci?", questions))
        join(3)
        play.start(PartyPlay.Kind.KNOW, "Quanto mi conosci?", questions)
        assertEquals("volunteer", game(ids[1]).getString("input"))
        assertFalse(game(ids[1]).has("secret"))
        assertEquals(409, send(ids[0], "vote", 0))
        assertEquals(200, send(ids[1], "me"))
        assertEquals("il posto è preso", 409, send(ids[2], "me"))
        assertEquals("Invitato 1", table<ChoiceState>().person)
        assertEquals(200, send(ids[0], "vote", 2))
        play.reveal()
        assertFalse("finché non ha risposto non si scopre niente", play.current()!!.revealed)
        assertEquals(200, send(ids[1], "vote", 2))
        assertEquals(200, send(ids[2], "vote", 3))
        assertTrue(table<ChoiceState>().personReady)
        assertFalse(game(ids[0]).has("answer"))
        assertTrue(table<ChoiceState>().options.none { it.right })
        play.reveal()
        assertEquals(listOf(false, false, true, false), table<ChoiceState>().options.map { it.right })
        assertEquals(listOf("Invitato 0" to 1), table<ChoiceState>().scores)
        assertTrue(game(ids[0]).getBoolean("right"))
        assertFalse(game(ids[2]).getBoolean("right"))
        assertEquals(listOf(2, 0, 0), ids.take(3).map(play::coinsOf))
        play.start(PartyPlay.Kind.KNOW, "Quanto mi conosci?", questions)
        assertEquals("resta la stessa persona", "Invitato 1", table<ChoiceState>().person)
        assertEquals(listOf("Invitato 0" to 1), table<ChoiceState>().scores)
        play.changePerson()
        play.start(PartyPlay.Kind.KNOW, "Quanto mi conosci?", questions)
        assertNull(table<ChoiceState>().person)
        assertTrue(table<ChoiceState>().scores.isEmpty())
    }

    @Test
    fun `the crazy dictionary hides the truth among the made up definitions`() {
        join(3)
        play.start(PartyPlay.Kind.DICTIONARY, "Dizionario pazzo", listOf("Zimarra=Lunga sopravveste con le maniche"))
        play.startVoting()
        assertFalse("senza definizioni non si vota", play.current()!!.voting)
        assertEquals("Zimarra", game(ids[0]).getString("secret"))
        assertEquals(200, send(ids[0], null, text = "Una zia di Zamarra"))
        assertEquals(200, send(ids[1], null, text = "Chitarra scordata"))
        assertEquals("si può correggere", 200, send(ids[1], null, text = "Chitarra senza corde"))
        assertEquals(400, send(ids[2], null, text = "  "))
        play.startVoting()
        val mine = game(ids[0]).getJSONArray("options").objects()
        assertEquals("la propria non c'è", setOf("Chitarra senza corde", "Lunga sopravveste con le maniche"), mine.map { it.getString("text") }.toSet())
        val all = game(ids[2]).getJSONArray("options").objects().associate { it.getString("text") to it.getString("id") }
        assertEquals(3, all.size)
        assertEquals(400, send(ids[0], "vote", all["Una zia di Zamarra"]))
        assertEquals(200, send(ids[0], "vote", all["Chitarra senza corde"]))
        assertEquals(200, send(ids[1], "vote", all["Lunga sopravveste con le maniche"]))
        assertEquals(200, send(ids[2], "vote", all["Chitarra senza corde"]))
        assertTrue("autori e verità restano nascosti", table<ChoiceState>().options.all { it.author == null && !it.right && it.voters.isEmpty() })
        play.reveal()
        val truth = table<ChoiceState>().options.single { it.right }
        assertEquals("Lunga sopravveste con le maniche", truth.text)
        assertEquals(listOf("Invitato 1"), truth.voters)
        assertEquals("Invitato 1", table<ChoiceState>().options.single { it.voters.size == 2 }.author)
        // Una per aver scritto, due per aver indovinato, una per ogni ingannato.
        assertEquals(listOf(1, 5, 0), ids.take(3).map(play::coinsOf))
        assertEquals(2, game(ids[1]).getInt("points"))
    }

    @Test
    fun `with many definitions only a few are read out`() {
        join(12)
        play.start(PartyPlay.Kind.DICTIONARY, "Dizionario pazzo", listOf("Zimarra=Sopravveste"))
        ids.forEachIndexed { index, player -> send(player, null, text = "Definizione numero $index") }
        play.startVoting()
        assertEquals(8, table<ChoiceState>().options.size)
    }

    @Test
    fun `taboo - sides alternate, opponents see the words and burn them`() {
        val cards = (1..30).map { "Parola $it=a$it,b$it,c$it,d$it,e$it" }
        join(6)
        open(3)
        assertNull("servono quattro telefoni", play.start(PartyPlay.Kind.TABOO, "Parole vietate", cards))
        open(6)
        play.start(PartyPlay.Kind.TABOO, "Parole vietate", cards)
        val describer = play.current()!!.special!!.player
        val side = table<TabooState>().side
        val mates = ids.take(6).filter { it != describer && game(it).getInt("side") == side }
        val rivals = ids.take(6).filter { game(it).getInt("side") != side }
        assertEquals(3, rivals.size)
        assertEquals("taboo", game(describer).getString("input"))
        assertEquals(5, game(describer).getJSONArray("forbidden").length())
        assertFalse("chi indovina non vede la parola", game(mates[0]).has("secret"))
        assertEquals(game(describer).getString("secret"), game(rivals[0]).getString("secret"))
        assertEquals("foul", game(rivals[0]).getString("input"))
        assertNull("sulla TV la parola non c'è", table<TabooState>().last)

        val first = game(describer).getString("secret")
        assertEquals(409, send(mates[0], "guessed"))
        assertEquals(409, send(mates[0], "foul"))
        assertEquals(200, send(describer, "guessed"))
        assertNotEquals(first, game(describer).getString("secret"))
        val second = game(describer).getString("secret")
        assertEquals(200, send(rivals[0], "foul"))
        val third = game(describer).getString("secret")
        assertEquals("il secondo avversario non brucia la parola dopo", 200, send(rivals[1], "foul", wait = 100))
        assertEquals(third, game(describer).getString("secret"))
        assertEquals("un doppio tocco non conta", 429, send(describer, "guessed", wait = 100))
        repeat(3) { assertEquals(200, send(describer, "skip")) }
        assertEquals("i passo sono finiti", 409, send(describer, "skip"))
        assertEquals(listOf(first), table<TabooState>().guessed)
        assertEquals(listOf(second), table<TabooState>().burned)
        assertEquals(listOf(1, 1), table<TabooState>().scores)
        assertEquals(2, play.coinsOf(describer))
        assertEquals(1, play.coinsOf(rivals[0]))
        now += TabooGame.TURN_MS
        play.tick()
        assertTrue(play.current()!!.revealed)
        assertNotNull(table<TabooState>().last)
        assertEquals(409, send(describer, "guessed"))

        open(6)
        play.start(PartyPlay.Kind.TABOO, "Parole vietate", cards)
        assertEquals("tocca agli altri", 1 - side, table<TabooState>().side)
        assertEquals("i punti restano", listOf(1, 1), table<TabooState>().scores)
    }

    @Test
    fun `taboo uses the squads of the team challenge`() {
        val cards = (1..30).map { "Parola $it=a,b,c,d,e" }
        join(5)
        play.teams.start(listOf("Sposa", "Sposo"))
        listOf(0, 0, 1, 1).forEachIndexed { index, team -> play.teams.join(ids[index], team) }
        open(5)
        play.start(PartyPlay.Kind.TABOO, "Parole vietate", cards)
        assertEquals(listOf("Sposa", "Sposo"), table<TabooState>().names)
        val describer = play.current()!!.special!!.player
        assertTrue(describer in ids.take(2))
        assertEquals("chi non ha squadra guarda", "none", game(ids[4]).getString("input"))
        assertFalse(game(ids[4]).has("secret"))
        send(describer, "guessed")
        assertEquals(2, play.teams.state()!!.teams[0].points)
    }

    private fun wolves(count: Int): Map<String, String> {
        join(count)
        open(count)
        assertNotNull(play.start(PartyPlay.Kind.WOLVES, "Lupi e villaggio"))
        return ids.take(count).associateWith { game(it).getString("role") }
    }

    private fun option(player: String, target: String): String =
        game(player).getJSONArray("options").objects().first { it.optString("text") == people[target] }.getString("id")

    @Test
    fun `wolves - roles depend on how many play`() {
        fun count(people: Int) = WolvesGame.rolesFor(people).groupingBy { it }.eachCount()
        assertEquals(mapOf(WolvesState.Role.WOLF to 1, WolvesState.Role.SEER to 1, WolvesState.Role.VILLAGER to 3), count(5))
        (5..40).forEach { people ->
            val roles = count(people)
            assertEquals(people, roles.values.sum())
            assertTrue("i lupi sono in minoranza", roles.getValue(WolvesState.Role.WOLF) * 2 < people)
        }
        assertEquals(2, count(8)[WolvesState.Role.WOLF])
        assertEquals(1, count(8)[WolvesState.Role.GUARD])
    }

    @Test
    fun `wolves - a night, a vote and the village wins`() {
        join(4)
        open(4)
        assertNull("in quattro non si gioca", play.start(PartyPlay.Kind.WOLVES, "Lupi e villaggio"))
        val roles = wolves(6)
        val wolf = roles.entries.single { it.value == "wolf" }.key
        val seer = roles.entries.single { it.value == "seer" }.key
        val guard = roles.entries.single { it.value == "guard" }.key
        val (victim, other, third) = roles.filterValues { it == "villager" }.keys.toList()
        assertTrue("la TV non sa i ruoli", table<WolvesState>().seats.all { it.role == null })
        assertEquals("seen", game(wolf).getString("input"))
        ids.take(6).forEach { assertEquals(200, send(it, "seen", wait = 100)) }
        play.tick()
        assertEquals(WolvesState.Phase.NIGHT, table<WolvesState>().phase)
        assertEquals(1, table<WolvesState>().night)
        assertTrue("tutti toccano un nome: nessuno si fa scoprire", ids.take(6).all { game(it).getString("input") == "wolves" })

        assertEquals("il lupo non può scegliere sé stesso", 400, send(wolf, "wolves", 99))
        assertEquals(200, send(wolf, "wolves", option(wolf, victim)))
        assertEquals(200, send(seer, "wolves", option(seer, wolf)))
        assertTrue(game(seer).getJSONObject("seen").getBoolean("wolf"))
        assertEquals("una domanda per notte", 409, send(seer, "wolves", option(seer, victim)))
        assertEquals(200, send(guard, "wolves", option(guard, victim)))
        listOf(victim, other, third).forEach { assertEquals(200, send(it, "wolves", option(it, wolf))) }
        play.tick()
        assertEquals("la notte dura almeno un po'", WolvesState.Phase.NIGHT, table<WolvesState>().phase)
        now += WolvesGame.NIGHT_MIN_MS
        play.tick()
        assertEquals(WolvesState.Phase.DAY, table<WolvesState>().phase)
        assertTrue("il guardiano l'ha salvato", table<WolvesState>().saved)
        assertEquals(6, table<WolvesState>().living)

        play.startVoting()
        assertEquals(WolvesState.Phase.VOTE, table<WolvesState>().phase)
        ids.take(6).filter { it != wolf }.forEach { assertEquals(200, send(it, "wolves", option(it, wolf))) }
        assertEquals("ci si può astenere", 200, send(wolf, "wolves", WolvesGame.NOBODY))
        play.tick()
        val end = table<WolvesState>()
        assertEquals(WolvesState.Phase.OVER, end.phase)
        assertEquals(true, end.villageWon)
        assertEquals(people[wolf], end.victim!!.name)
        assertEquals(5, end.victim!!.votes)
        assertTrue(play.current()!!.revealed)
        assertEquals(0, play.coinsOf(wolf))
        assertEquals(5, play.coinsOf(victim))
        assertTrue(game(victim).getBoolean("won"))
        assertEquals(6, game(victim).getJSONArray("roles").length())
    }

    @Test
    fun `wolves - they win when they are as many as the others`() {
        val roles = wolves(5)
        val wolf = roles.entries.single { it.value == "wolf" }.key
        val prey = (roles.keys - wolf).toMutableList()
        play.startVoting()
        // Il guardiano non c'è in cinque: ogni notte ne sparisce uno, e di giorno nessuno si mette d'accordo.
        repeat(3) { night ->
            assertEquals(WolvesState.Phase.NIGHT, table<WolvesState>().phase)
            val victim = prey.removeAt(0)
            send(wolf, "wolves", option(wolf, victim))
            now += WolvesGame.NIGHT_MS
            play.tick()
            assertEquals(people[victim], table<WolvesState>().victim!!.name)
            assertEquals("chi è uscito si scopre", roles[victim], table<WolvesState>().victim!!.role!!.name.lowercase())
            assertEquals(409, send(victim, "wolves", 0))
            if (night < 2) {
                play.startVoting()
                now += WolvesGame.VOTE_MS
                play.tick()
                assertEquals(WolvesState.Phase.VERDICT, table<WolvesState>().phase)
                assertNull(table<WolvesState>().victim)
                now += WolvesGame.VERDICT_MS
                play.tick()
            }
        }
        assertEquals(false, table<WolvesState>().villageWon)
        assertEquals(5, play.coinsOf(wolf))
        assertEquals(0, play.coinsOf(prey[0]))
    }

    /** Porta avanti l'orologio finché la sequenza arriva alla fase [phase]. */
    private fun until(phase: SequenceState.Phase) {
        repeat(600) {
            if (table<SequenceState>().phase == phase) return
            now += 100
            play.tick()
        }
        throw AssertionError("la fase $phase non arriva")
    }

    private fun answer(player: String, right: Boolean): Pair<Int, String> {
        val pads = table<SequenceState>().sequence.let { if (right) it else it.map { pad -> (pad + 1) % 4 } }
        return play.handle(mapOf("player" to player, "round" to play.current()!!.round, "command" to "sequence", "target" to pads.joinToString("")))
    }

    @Test
    fun `sequence - who is wrong or late is out and the last one wins`() {
        join(3)
        assertNull(play.start(PartyPlay.Kind.SEQUENCE, "Ripeti la sequenza"))
        open(3)
        play.start(PartyPlay.Kind.SEQUENCE, "Ripeti la sequenza")
        assertEquals("mentre la TV mostra non si risponde", 409, answer(ids[0], true).first)
        assertEquals("none", game(ids[0]).getString("input"))
        until(SequenceState.Phase.REPEAT)
        assertEquals("sequence", game(ids[0]).getString("input"))
        assertEquals(3, table<SequenceState>().sequence.size)
        assertEquals("""{"status":"correct"}""", answer(ids[0], true).second)
        assertEquals(409, answer(ids[0], true).first)
        assertEquals(200, answer(ids[1], true).first)
        assertEquals("""{"status":"wrong"}""", answer(ids[2], false).second)
        play.tick()
        assertEquals("hanno risposto tutti: si va avanti senza aspettare", SequenceState.Phase.PAUSE, table<SequenceState>().phase)
        assertEquals(listOf("Invitato 2"), table<SequenceState>().out)
        until(SequenceState.Phase.REPEAT)
        assertEquals(4, table<SequenceState>().sequence.size)
        assertEquals("chi è fuori guarda", 409, answer(ids[2], true).first)
        answer(ids[0], true)
        until(SequenceState.Phase.OVER)
        assertEquals("l'altro non ha risposto in tempo", listOf("Invitato 0"), table<SequenceState>().winners)
        assertEquals(listOf("Invitato 1", "Invitato 2"), table<SequenceState>().out)
        assertTrue(play.current()!!.revealed)
        assertEquals(listOf(7, 1, 0), ids.take(3).map(play::coinsOf))
        assertTrue(game(ids[0]).getBoolean("won"))
    }

    @Test
    fun `sequence - all out together is a tie, and one can play alone`() {
        join(2)
        open(2)
        play.start(PartyPlay.Kind.SEQUENCE, "Ripeti la sequenza")
        until(SequenceState.Phase.REPEAT)
        ids.take(2).forEach { answer(it, true) }
        play.tick()
        until(SequenceState.Phase.REPEAT)
        ids.take(2).forEach { answer(it, false) }
        play.tick()
        assertEquals(listOf("Invitato 0", "Invitato 1"), table<SequenceState>().winners.sorted())

        open(2)
        play.start(PartyPlay.Kind.SEQUENCE, "Ripeti la sequenza")
        now += 60_000
        // Nessuno risponde al primo livello.
        repeat(3) { play.tick() }
        assertTrue(table<SequenceState>().winners.isEmpty())
        assertTrue(play.current()!!.revealed)

        now += 20_000
        play.phoneJson(ids[0])
        play.start(PartyPlay.Kind.SEQUENCE, "Ripeti la sequenza")
        repeat(4) {
            until(SequenceState.Phase.REPEAT)
            answer(ids[0], true)
            play.tick()
        }
        assertEquals("da soli si continua", 4, table<SequenceState>().level)
        assertFalse(play.current()!!.revealed)
    }

    @Test
    fun `other party commands still work during these games and clear forgets everything`() {
        join(6)
        play.teams.start(listOf("Uno", "Due"))
        play.bingo.start((1..30).map { "Cosa $it" })
        play.start(PartyPlay.Kind.RATHER, "Preferiresti…?", listOf("a=b"))
        assertEquals(200, send(ids[0], "team", 1))
        assertEquals(200, send(ids[0], "bingo", 1))
        assertEquals("un giro vecchio non vale", 409, play.handle(mapOf("player" to ids[0], "round" to "vecchio", "command" to "vote", "target" to "0")).first)
        play.clear()
        assertNull(play.current())
    }
}
