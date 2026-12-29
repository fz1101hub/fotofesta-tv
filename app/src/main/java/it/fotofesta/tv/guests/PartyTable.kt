package it.fotofesta.tv.guests

import org.json.JSONArray
import org.json.JSONObject
import kotlin.random.Random

/** Quello che un gioco può chiedere alla festa. Si usa solo con il lucchetto di [PartyPlay] già preso. */
internal class GameTable(
    val random: Random,
    /** Invitati con il nome. */
    val everyone: () -> List<PartyHub.Participant>,
    /** Quelli che hanno la pagina aperta adesso. */
    val present: () -> List<PartyHub.Participant>,
    val nameOf: (String) -> String,
    val reward: (player: String, amount: Int) -> Unit,
    /** Un testo che stasera non è ancora uscito. */
    val fresh: (List<String>) -> String?,
    /** Frase da tenere sotto a una foto fino alla fine della festa. */
    val caption: (photo: String, caption: PartyPlay.Caption) -> Unit,
)

/** Cosa mostra la TV di un gioco che ha uno stato suo. */
sealed interface TableState

/** Una risposta tra cui scegliere: chi l'ha scritta e chi l'ha scelta si sanno solo alla fine. */
data class Choice(
    val id: String,
    val text: String,
    val author: String? = null,
    val voters: List<String> = emptyList(),
    val right: Boolean = false,
)

/** "Preferiresti…?", "Quanto mi conosci?" e "Dizionario pazzo": una domanda e le risposte. */
data class ChoiceState(
    /** Domanda o parola; null se le due scelte bastano da sole. */
    val question: String?,
    val options: List<Choice>,
    /** Quanti hanno risposto, scritto o votato finora. */
    val answered: Int,
    /** "Quanto mi conosci?": chi si fa indovinare, se ha già risposto e chi lo conosce meglio finora. */
    val person: String? = null,
    val personReady: Boolean = false,
    val scores: List<Pair<String, Int>> = emptyList(),
) : TableState

/** "Chi ci va più vicino?": le risposte in ordine di distanza dal numero giusto, solo alla fine. */
data class NumberState(
    /** null finché l'invitato di turno non ha scritto la sua domanda. */
    val question: String?,
    val asker: String?,
    val answered: Int,
    val target: Long?,
    val ranking: List<Guess>,
) : TableState {
    data class Guess(val name: String, val value: Long, val distance: Long)
}

/** Un gioco con regole sue dentro a [PartyPlay]: riceve i comandi dei telefoni e dice che cosa mostrare. */
internal abstract class TableGame(protected val table: GameTable) {
    var open = true
        protected set
    var voting = false
        protected set
    var revealed = false
        protected set

    /** Chi è di turno. */
    open val special: PartyHub.Participant? get() = null

    /** Il pulsante della TV che porta avanti il gioco; false se adesso non si può. */
    open fun advance(now: Long): Boolean = false

    /** Il pulsante della TV che mostra il risultato: qui si danno le monete. */
    open fun finish(now: Long): Boolean = false

    /** Tocca a questo telefono e non ha ancora risposto: la TV conta quelli che mancano. */
    open fun waits(player: String): Boolean = false

    /** Il tempo che passa; true se è cambiato qualcosa. */
    open fun tick(now: Long): Boolean = false

    abstract fun handle(player: String, form: Map<String, String>, now: Long): PartyPlay.Result

    /** Aggiunge a [json] quello che serve al telefono di [player] e dice che comandi mostrare. */
    abstract fun phone(player: String, json: JSONObject, now: Long): String

    abstract fun state(): TableState

    protected fun close() {
        open = false
        voting = false
        revealed = true
    }

    protected fun options(list: List<Pair<String, String>>) =
        JSONArray(list.map { (id, text) -> JSONObject().put("id", id).put("text", text) })
}

/** "Preferiresti…?": due scelte ("una=l'altra") e la sala che si divide; vince le monete chi sta con i più. */
internal class RatherGame(table: GameTable, line: String) : TableGame(table) {
    private val sides = line.split('=', limit = 2)
    private val votes = LinkedHashMap<String, Int>()

    init {
        voting = true
    }

    override fun waits(player: String) = open && player !in votes

    override fun finish(now: Long): Boolean {
        val counts = sides.indices.map { side -> votes.values.count { it == side } }
        votes.forEach { (player, side) -> if (counts[side] == counts.max()) table.reward(player, 2) }
        close()
        return true
    }

    override fun handle(player: String, form: Map<String, String>, now: Long): PartyPlay.Result {
        if (form["command"] != "vote" || !voting) return PartyPlay.Result.CLOSED
        votes[player] = form["target"]?.toIntOrNull()?.takeIf { it in sides.indices } ?: return PartyPlay.Result.INVALID
        return PartyPlay.Result.OK
    }

    override fun phone(player: String, json: JSONObject, now: Long): String {
        json.put("options", options(sides.mapIndexed { index, text -> "$index" to text }))
        votes[player]?.let { json.put("voted", "$it") }
        if (revealed) json.put("tally", JSONArray(sides.indices.map { side -> votes.values.count { it == side } }))
        return "choice"
    }

    override fun state() = ChoiceState(
        question = null,
        options = sides.mapIndexed { index, text ->
            Choice("$index", text, voters = if (revealed) votes.filterValues { it == index }.keys.map(table.nameOf) else emptyList())
        },
        answered = votes.size,
    )
}

/** Chi si fa indovinare in "Quanto mi conosci?" e quante ne ha prese ognuno: restano da una domanda all'altra. */
internal class KnowMemory {
    var person: PartyHub.Participant? = null
    val scores = LinkedHashMap<String, Int>()

    fun reset() {
        person = null
        scores.clear()
    }
}

/** "Quanto mi conosci?": uno risponde in segreto a "domanda=a/b/c/d", gli altri indovinano che cosa ha detto. */
internal class KnowGame(table: GameTable, private val memory: KnowMemory, line: String) : TableGame(table) {
    private val question = line.substringBefore('=')
    private val answers = line.substringAfter('=').split('/')
    private val votes = LinkedHashMap<String, Int>()

    init {
        voting = true
        // Chi ha lasciato la festa non può più rispondere.
        if (memory.person != null && table.everyone().none { it.player == memory.person?.player }) memory.reset()
    }

    override val special get() = memory.person
    private val truth: Int? get() = memory.person?.let { votes[it.player] }

    override fun waits(player: String) = open && memory.person != null && player != memory.person?.player && player !in votes

    override fun finish(now: Long): Boolean {
        val truth = truth ?: return false
        votes.forEach { (player, answer) ->
            if (player != memory.person?.player && answer == truth) {
                table.reward(player, 2)
                memory.scores[player] = (memory.scores[player] ?: 0) + 1
            }
        }
        close()
        return true
    }

    override fun handle(player: String, form: Map<String, String>, now: Long): PartyPlay.Result {
        if (!open) return PartyPlay.Result.CLOSED
        when (form["command"]) {
            // "Tocca a me": il festeggiato, o chi ha voglia di farsi indovinare.
            "me" -> {
                if (memory.person != null) return PartyPlay.Result.CLOSED
                memory.person = table.everyone().firstOrNull { it.player == player } ?: return PartyPlay.Result.INVALID
            }
            "vote" -> {
                if (memory.person == null) return PartyPlay.Result.CLOSED
                votes[player] = form["target"]?.toIntOrNull()?.takeIf { it in answers.indices } ?: return PartyPlay.Result.INVALID
            }
            else -> return PartyPlay.Result.CLOSED
        }
        return PartyPlay.Result.OK
    }

    override fun phone(player: String, json: JSONObject, now: Long): String {
        if (memory.person == null) return if (table.everyone().any { it.player == player }) "volunteer" else "none"
        json.put("secret", question)
        json.put("options", options(answers.mapIndexed { index, text -> "$index" to text }))
        votes[player]?.let { json.put("voted", "$it") }
        if (revealed) truth?.let {
            json.put("answer", answers[it])
            json.put("right", votes[player] == it)
        }
        return "choice"
    }

    override fun state() = ChoiceState(
        question = question.takeIf { memory.person != null },
        options = if (memory.person == null) emptyList() else answers.mapIndexed { index, text ->
            Choice(
                "$index", text,
                voters = if (revealed) votes.filter { it.value == index && it.key != memory.person?.player }.keys.map(table.nameOf) else emptyList(),
                right = revealed && index == truth,
            )
        },
        answered = votes.keys.count { it != memory.person?.player },
        person = memory.person?.name,
        personReady = truth != null,
        scores = memory.scores.entries.sortedByDescending { it.value }.take(TOP).map { table.nameOf(it.key) to it.value },
    )

    private companion object {
        const val TOP = 5
    }
}

/** "Dizionario pazzo": una parola vera con la sua definizione ("parola=definizione") nascosta tra quelle inventate. */
internal class DictionaryGame(table: GameTable, line: String) : TableGame(table) {
    private class Ballot(val id: String, val player: String?, val text: String)

    private val word = line.substringBefore('=')
    private val definition = line.substringAfter('=')
    private val written = LinkedHashMap<String, String>()
    private var ballot = emptyList<Ballot>()
    private val votes = LinkedHashMap<String, String>()

    override fun waits(player: String) = open && if (voting) player !in votes else player !in written

    /** Si vota: con tante definizioni se ne pescano poche, altrimenti nessuno le legge tutte. */
    override fun advance(now: Long): Boolean {
        if (voting || revealed || written.isEmpty()) return false
        val fakes = written.entries.shuffled(table.random).take(MAX_FAKES)
        ballot = (fakes.map { it.key to it.value } + (null to definition)).shuffled(table.random)
            .mapIndexed { index, (player, text) -> Ballot("$index", player, text) }
        voting = true
        return true
    }

    override fun finish(now: Long): Boolean {
        if (!voting) return false
        votes.forEach { (player, id) ->
            // Chi la riconosce ne prende due; chi ha ingannato qualcuno una per ogni ingannato.
            val author = ballot.first { it.id == id }.player
            if (author == null) table.reward(player, 2) else table.reward(author, 1)
        }
        close()
        return true
    }

    override fun handle(player: String, form: Map<String, String>, now: Long): PartyPlay.Result {
        if (!open) return PartyPlay.Result.CLOSED
        if (form["command"] == "vote") {
            if (!voting) return PartyPlay.Result.CLOSED
            votes[player] = ballot.firstOrNull { it.id == form["target"] && it.player != player }?.id ?: return PartyPlay.Result.INVALID
            return PartyPlay.Result.OK
        }
        if (voting) return PartyPlay.Result.CLOSED
        val text = GuestSender.clean(form["text"], MAX_LENGTH) ?: return PartyPlay.Result.INVALID
        if (player !in written && written.size >= MAX_WRITERS) return PartyPlay.Result.CLOSED
        if (written.put(player, text) == null) table.reward(player, 1)
        return PartyPlay.Result.OK
    }

    override fun phone(player: String, json: JSONObject, now: Long): String {
        json.put("secret", word)
        written[player]?.let { json.put("previous", it) }
        json.put("sent", player in written)
        if (revealed) {
            json.put("answer", definition)
            json.put("right", ballot.firstOrNull { it.id == votes[player] }?.let { it.player == null } ?: false)
            json.put("points", votes.values.count { id -> ballot.first { it.id == id }.player == player })
        }
        if (!voting) return "text"
        json.put("options", options(ballot.filter { it.player != player }.map { it.id to it.text }))
        votes[player]?.let { json.put("voted", it) }
        return "choice"
    }

    override fun state() = ChoiceState(
        question = word,
        options = ballot.map { line ->
            Choice(
                line.id, line.text,
                author = line.player?.takeIf { revealed }?.let(table.nameOf),
                voters = if (revealed) votes.filterValues { it == line.id }.keys.map(table.nameOf) else emptyList(),
                right = revealed && line.player == null,
            )
        },
        answered = if (voting || revealed) votes.size else written.size,
    )

    private companion object {
        const val MAX_LENGTH = 100
        const val MAX_FAKES = 7
        const val MAX_WRITERS = 200
    }
}

/**
 * "Chi ci va più vicino?": una domanda con un numero ("domanda=numero"), oppure, senza [line], la domanda
 * la scrive [asker] dal telefono guardando la foto sulla TV ("Quante candeline ci sono?").
 */
internal class ClosestGame(table: GameTable, line: String?, private val asker: PartyHub.Participant?) : TableGame(table) {
    private var question = line?.substringBeforeLast('=')
    private var target = line?.substringAfterLast('=')?.toLongOrNull()
    private val guesses = LinkedHashMap<String, Long>()

    override val special get() = asker

    override fun waits(player: String) = open && question != null && player != asker?.player && player !in guesses

    private fun ranking(): List<Pair<String, Long>> {
        val target = target ?: return emptyList()
        return guesses.entries.map { it.key to kotlin.math.abs(it.value - target) }.sortedBy { it.second }
    }

    override fun finish(now: Long): Boolean {
        if (target == null) return false
        val ranking = ranking()
        // A pari distanza stesso premio.
        val distances = ranking.map { it.second }.distinct()
        ranking.forEach { (player, distance) -> PRIZES.getOrNull(distances.indexOf(distance))?.let { table.reward(player, it) } }
        close()
        return true
    }

    override fun handle(player: String, form: Map<String, String>, now: Long): PartyPlay.Result {
        if (!open) return PartyPlay.Result.CLOSED
        val number = parse(form["target"])
        when (form["command"]) {
            "ask" -> {
                if (player != asker?.player || question != null) return PartyPlay.Result.CLOSED
                val text = GuestSender.clean(form["text"], MAX_QUESTION)
                if (text == null || number == null) return PartyPlay.Result.INVALID
                question = text
                target = number
                table.reward(player, 2)
            }
            "number" -> {
                // Chi ha scritto la domanda sa già la risposta.
                if (question == null || player == asker?.player) return PartyPlay.Result.CLOSED
                if (player !in guesses && guesses.size >= PartyPlay.MAX_PLAYERS) return PartyPlay.Result.CLOSED
                guesses[player] = number ?: return PartyPlay.Result.INVALID
            }
            else -> return PartyPlay.Result.CLOSED
        }
        return PartyPlay.Result.OK
    }

    override fun phone(player: String, json: JSONObject, now: Long): String {
        val question = question ?: return if (player == asker?.player) "ask" else "none"
        json.put("secret", question)
        guesses[player]?.let { json.put("mine", it) }
        if (revealed) {
            json.put("answer", target)
            ranking().firstOrNull { it.first == player }?.let { mine ->
                json.put("place", ranking().map { it.second }.distinct().indexOf(mine.second) + 1).put("distance", mine.second)
            }
        }
        return if (player == asker?.player) "none" else "number"
    }

    override fun state() = NumberState(
        question = question,
        asker = asker?.name,
        answered = guesses.size,
        target = target.takeIf { revealed },
        ranking = if (revealed) ranking().map { (player, distance) -> NumberState.Guess(table.nameOf(player), guesses.getValue(player), distance) } else emptyList(),
    )

    internal companion object {
        private const val MAX_QUESTION = 120
        private val PRIZES = listOf(5, 3, 2)
        private val GROUPED = Regex("""-?\d{1,3}([., '’]\d{3})+""")

        /** "1200", "1.200" e "1 200" sono lo stesso numero; con la virgola dei decimali non vale. */
        fun parse(value: String?): Long? {
            val text = value?.trim()?.replace('\u00a0', ' ')?.replace('\u202f', ' ') ?: return null
            val digits = if (GROUPED.matches(text)) text.filter { it.isDigit() || it == '-' } else text
            return digits.takeIf { it.length <= 13 }?.toLongOrNull()
        }
    }
}
