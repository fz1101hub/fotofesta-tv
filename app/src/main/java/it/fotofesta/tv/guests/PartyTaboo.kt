package it.fotofesta.tv.guests

import org.json.JSONArray
import org.json.JSONObject

/** "Parole vietate": il turno di una squadra, i punti di tutte e, a fine turno, le parole prese e quelle bruciate. */
data class TabooState(
    /** Squadra che gioca, e i punti di ognuna: con la sfida a squadre [names] sono i suoi nomi, altrimenti è vuota (A e B). */
    val side: Int,
    val names: List<String>,
    val scores: List<Int>,
    val deadlineMillis: Long,
    val guessed: List<String>,
    val burned: List<String>,
    /** Parola che stava spiegando quando è finito il tempo. */
    val last: String?,
) : TableState

/** Squadre e punti di "Parole vietate": restano da un turno all'altro. */
internal class TabooMemory {
    val sides = HashMap<String, Int>()
    var names = emptyList<String>()
    var scores = IntArray(2)
    var side = -1
    val described = HashMap<Int, String>()

    fun reset() {
        sides.clear()
        names = emptyList()
        scores = IntArray(2)
        side = -1
        described.clear()
    }
}

/**
 * "Parole vietate": chi è di turno fa indovinare più parole che può alla sua squadra senza dire le cinque
 * proibite. Gli avversari le leggono sul telefono e segnalano il fallo: la parola brucia e il punto è loro.
 * Ogni carta di [pool] è "parola=vietata,vietata,…".
 */
internal class TabooGame private constructor(
    table: GameTable,
    private val memory: TabooMemory,
    private val teams: PartyTeams,
    private val pool: List<String>,
    private val describer: PartyHub.Participant,
    now: Long,
) : TableGame(table) {
    private val deadline = now + TURN_MS
    private var card = table.fresh(pool)
    private var changedAt = now
    private var skips = PartyPlay.MIME_SKIPS
    private val guessed = ArrayList<String>()
    private val burned = ArrayList<String>()

    override val special get() = describer
    private val word get() = card?.substringBefore('=')

    private fun sideOf(player: String): Int? {
        if (memory.names.isNotEmpty()) return teams.sideOf(player)
        return memory.sides[player] ?: assign(memory, table.present(), player)
    }

    override fun tick(now: Long): Boolean {
        if (!open || now < deadline) return false
        close()
        return true
    }

    override fun handle(player: String, form: Map<String, String>, now: Long): PartyPlay.Result {
        if (!open) return PartyPlay.Result.CLOSED
        val word = word ?: return PartyPlay.Result.CLOSED
        val command = form["command"]
        when (command) {
            "guessed", "skip" -> if (player != describer.player || command == "skip" && skips <= 0) return PartyPlay.Result.CLOSED
            "foul" -> if (sideOf(player).let { it == null || it == memory.side }) return PartyPlay.Result.CLOSED
            else -> return PartyPlay.Result.CLOSED
        }
        // Un doppio tocco, o due avversari insieme, non bruciano la parola appena arrivata; al secondo che
        // segnala lo stesso fallo non serve nessun avviso.
        if (now - changedAt < PartyPlay.MIME_GAP_MS) return if (command == "foul") PartyPlay.Result.OK else PartyPlay.Result.RATE_LIMITED
        when (command) {
            "guessed" -> {
                guessed += word
                memory.scores[memory.side]++
                table.reward(player, 2)
            }
            "skip" -> skips--
            else -> {
                burned += word
                sideOf(player)?.let { memory.scores[it]++ }
                table.reward(player, 1)
            }
        }
        card = table.fresh(pool)
        changedAt = now
        return PartyPlay.Result.OK
    }

    override fun phone(player: String, json: JSONObject, now: Long): String {
        val mine = sideOf(player)
        mine?.let { json.put("side", it) }
        json.put("turn", memory.side)
        if (memory.names.isNotEmpty()) json.put("names", JSONArray(memory.names))
        json.put("scores", JSONArray(memory.scores.toList()))
        json.put("left", (deadline - now).coerceAtLeast(0))
        json.put("count", guessed.size)
        if (revealed) {
            json.put("entries", JSONArray(guessed)).put("burned", JSONArray(burned))
            return "none"
        }
        val describing = player == describer.player
        // La squadra che indovina non deve vedere la parola.
        if (!describing && (mine == null || mine == memory.side)) return "none"
        json.put("secret", word)
        json.put("forbidden", JSONArray(card?.substringAfter('=')?.split(',').orEmpty()))
        if (describing) json.put("skips", skips)
        return if (describing) "taboo" else "foul"
    }

    override fun state() = TabooState(
        side = memory.side,
        names = memory.names,
        scores = memory.scores.toList(),
        deadlineMillis = deadline,
        guessed = guessed.toList(),
        burned = burned.toList(),
        last = word.takeIf { revealed },
    )

    internal companion object {
        const val TURN_MS = 60_000L
        const val NEEDED = 4

        /** Senza sfida a squadre la sala si divide in due: chi arriva va dove sono di meno. */
        private fun assign(memory: TabooMemory, present: List<PartyHub.Participant>, player: String): Int {
            val sizes = IntArray(2)
            present.forEach { other -> memory.sides[other.player]?.let { sizes[it]++ } }
            return (if (sizes[1] < sizes[0]) 1 else 0).also { memory.sides[player] = it }
        }

        /** Nuovo turno: tocca all'altra squadra, e a chi non ha spiegato per ultimo. null se non ci sono due squadre. */
        fun start(table: GameTable, memory: TabooMemory, teams: PartyTeams, pool: List<String>, now: Long): TabooGame? {
            val present = table.present()
            if (present.size < NEEDED || pool.isEmpty()) return null
            val challenge = teams.state()?.takeIf { !it.finished }?.teams?.map { it.name }.orEmpty()
            fun squads(side: (String) -> Int?) = present.groupBy { side(it.player) }.filterKeys { it != null }
            // Con la sfida a squadre si gioca con quelle, se bastano le persone.
            val names = challenge.takeIf { it.isNotEmpty() && squads(teams::sideOf).let { all -> all.size > 1 && all.values.any { mates -> mates.size > 1 } } }.orEmpty()
            if (names != memory.names) {
                memory.reset()
                memory.names = names
                memory.scores = IntArray(if (names.isEmpty()) 2 else names.size)
            }
            if (names.isEmpty()) present.forEach { if (it.player !in memory.sides) assign(memory, present, it.player) }
            val squads = squads(if (names.isEmpty()) memory.sides::get else teams::sideOf)
            // Chi spiega ha bisogno di almeno un compagno che indovini.
            val side = (1..memory.scores.size).map { (memory.side + it).mod(memory.scores.size) }.firstOrNull { (squads[it]?.size ?: 0) > 1 } ?: return null
            val mates = squads.getValue(side)
            val describer = mates.filter { it.player != memory.described[side] }.random(table.random)
            memory.side = side
            memory.described[side] = describer.player
            return TabooGame(table, memory, teams, pool, describer, now)
        }
    }
}
