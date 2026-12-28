package it.fotofesta.tv.guests

import org.json.JSONObject

/** "Ripeti la sequenza": cosa accendere sulla TV, a che punto si è e chi è ancora in gioco. */
data class SequenceState(
    val phase: Phase,
    val level: Int,
    /** Tasti da accendere, da 0 a 3, dal momento [showAtMillis] e uno ogni [stepMillis]. */
    val sequence: List<Int>,
    val showAtMillis: Long,
    val stepMillis: Long,
    /** Fino a quando si può rispondere. */
    val deadlineMillis: Long,
    /** Chi ha già ripetuto giusto, chi deve ancora farlo e chi è fuori (dall'ultimo). */
    val passed: List<String>,
    val waiting: List<String>,
    val out: List<String>,
    val winners: List<String>,
) : TableState {
    enum class Phase { SHOW, REPEAT, PAUSE, OVER }
}

/**
 * "Ripeti la sequenza": la TV accende quattro colori, i telefoni li ripetono e a ogni livello se ne aggiunge
 * uno. Chi sbaglia o non fa in tempo esce; vince chi resta, o tutti quelli che escono insieme per ultimi.
 */
internal class SequenceGame(table: GameTable, now: Long) : TableGame(table) {
    private var phase = SequenceState.Phase.SHOW
    private var level = 0
    private val sequence = ArrayList<Int>()
    private var showAt = 0L
    private var step = 0L
    private var deadline = 0L
    private var nextAt = 0L
    /** Chi gioca questo livello: al primo è dentro chiunque risponda. */
    private var players: Set<String>? = null
    private val passed = LinkedHashSet<String>()
    private val failed = LinkedHashSet<String>()
    private val out = ArrayList<String>()
    private var winners = emptyList<String>()
    private var started = 0

    init {
        repeat(FIRST_LENGTH - 1) { sequence += table.random.nextInt(PADS) }
        nextLevel(now + FIRST_WAIT_MS)
    }

    private val repeatAt get() = showAt + sequence.size * step + AFTER_SHOW_MS

    private fun nextLevel(at: Long) {
        level++
        sequence += table.random.nextInt(PADS)
        passed.clear()
        failed.clear()
        // Un po' più svelta a ogni livello.
        step = (STEP_MS - level * 30).coerceAtLeast(MIN_STEP_MS)
        showAt = at + LEAD_MS
        deadline = repeatAt + ANSWER_MS + sequence.size * ANSWER_STEP_MS
        phase = SequenceState.Phase.SHOW
    }

    override fun tick(now: Long): Boolean {
        when (phase) {
            SequenceState.Phase.SHOW -> if (now < repeatAt) return false else phase = SequenceState.Phase.REPEAT
            SequenceState.Phase.REPEAT -> if (now < deadline + GRACE_MS && !everyoneAnswered()) return false else settle(now)
            SequenceState.Phase.PAUSE -> if (now < nextAt) return false else nextLevel(now)
            SequenceState.Phase.OVER -> return false
        }
        return true
    }

    private fun everyoneAnswered(): Boolean {
        val expected = players ?: table.present().map { it.player }.toSet()
        val answered = passed.size + failed.size
        return answered > 0 && expected.all { it in passed || it in failed }
    }

    private fun settle(now: Long) {
        val before = players ?: (passed + failed).also { started = it.size }
        val lost = before.filter { it !in passed }
        out.addAll(0, lost)
        passed.forEach { table.reward(it, 1) }
        players = passed.toSet()
        winners = when {
            // Fuori tutti insieme: pari merito tra chi era arrivato fin qui.
            passed.isEmpty() -> if (level > 1) lost else emptyList()
            passed.size == 1 && started > 1 || level >= MAX_LEVEL -> passed.toList()
            else -> {
                phase = SequenceState.Phase.PAUSE
                nextAt = now + PAUSE_MS
                return
            }
        }
        out.removeAll(winners.toSet())
        if (started > 1) winners.forEach { table.reward(it, 5) }
        phase = SequenceState.Phase.OVER
        close()
    }

    override fun handle(player: String, form: Map<String, String>, now: Long): PartyPlay.Result {
        if (form["command"] != "sequence" || phase != SequenceState.Phase.REPEAT) return PartyPlay.Result.CLOSED
        if (players?.contains(player) == false) return PartyPlay.Result.CLOSED
        if (player in passed || player in failed) return PartyPlay.Result.ALREADY
        if (players == null && passed.size + failed.size >= PartyPlay.MAX_PLAYERS) return PartyPlay.Result.CLOSED
        val pads = form["target"]?.map { it.digitToIntOrNull() ?: -1 } ?: return PartyPlay.Result.INVALID
        if (pads.size != sequence.size || pads.any { it !in 0 until PADS }) return PartyPlay.Result.INVALID
        return if (pads == sequence) {
            passed += player
            PartyPlay.Result.CORRECT
        } else {
            failed += player
            PartyPlay.Result.WRONG
        }
    }

    override fun phone(player: String, json: JSONObject, now: Long): String {
        val playing = players?.contains(player) ?: true
        json.put("phase", phase.name.lowercase())
        json.put("level", level)
        json.put("length", sequence.size)
        json.put("playing", playing && player !in failed)
        json.put("sent", player in passed)
        json.put("opens", (repeatAt - now).coerceAtLeast(0))
        json.put("left", (deadline - now).coerceAtLeast(0))
        if (revealed) {
            json.put("winner", winners.joinToString(" · ", transform = table.nameOf))
            json.put("won", player in winners && started > 1)
        }
        return if (phase == SequenceState.Phase.REPEAT && playing && player !in passed && player !in failed) "sequence" else "none"
    }

    override fun state() = SequenceState(
        phase = phase,
        level = level,
        sequence = sequence.toList(),
        showAtMillis = showAt,
        stepMillis = step,
        deadlineMillis = deadline,
        passed = passed.map(table.nameOf),
        waiting = players.orEmpty().filter { it !in passed && it !in failed }.map(table.nameOf),
        out = (failed + out).distinct().filter { it !in winners }.map(table.nameOf),
        winners = winners.map(table.nameOf),
    )

    internal companion object {
        const val PADS = 4
        const val FIRST_LENGTH = 3
        const val MAX_LEVEL = 20
        const val FIRST_WAIT_MS = 4_000L
        const val LEAD_MS = 1_000L
        const val STEP_MS = 800L
        const val MIN_STEP_MS = 420L
        const val AFTER_SHOW_MS = 200L
        const val ANSWER_MS = 5_000L
        const val ANSWER_STEP_MS = 1_200L
        /** Un attimo in più per le risposte partite all'ultimo. */
        const val GRACE_MS = 1_200L
        const val PAUSE_MS = 2_500L
    }
}
