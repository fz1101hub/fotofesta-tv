package it.fotofesta.tv.guests

import org.json.JSONArray
import org.json.JSONObject
import kotlin.random.Random

/**
 * Bingo della festa: ogni telefono ha una cartella diversa di nove cose da vedere ("qualcuno balla
 * scalzo") e le tocca quando succedono. Chi completa una riga, una colonna o una diagonale fa bingo;
 * chi le vede tutte fa tombola. Dura tutta la sera, anche mentre si fanno altri giochi.
 *
 * È la stessa logica dell'app Apple (`PartyBingo.swift`). Thread-safe.
 */
class PartyBingo(private val nowMillis: () -> Long = System::currentTimeMillis, private val random: Random = Random.Default) {
    /** Cartella di un invitato come la mostra la TV; [marks] sono le nove caselle, riga per riga. */
    data class Card(val name: String, val marks: List<Boolean>, val line: Boolean, val full: Boolean)

    data class State(val cards: List<Card>, val finished: Boolean)

    /** Bingo o tombola appena fatti: la TV li annuncia una volta sola. */
    data class News(val name: String, val full: Boolean)

    class Outcome(val result: PartyPlay.Result, val coins: Int = 0)

    private class Sheet(val cells: List<Int>, val order: Int) {
        val marks = BooleanArray(CELLS)
        var name = PhoneGame.DEFAULT_NAME
        var lineRank = 0
        var fullRank = 0
        var lastMark = 0L
    }

    private var pool = emptyList<String>()
    private val sheets = LinkedHashMap<String, Sheet>()
    private val news = ArrayDeque<News>()
    private var lines = 0
    private var fulls = 0
    private var finished = false

    /** Nuovo bingo con le cose da vedere [things]; false se non bastano per una cartella. */
    @Synchronized
    fun start(things: List<String>): Boolean {
        val clean = things.mapNotNull { GuestSender.clean(it, MAX_CELL_LENGTH) }.distinct()
        if (clean.size < CELLS) return false
        clear()
        pool = clean
        return true
    }

    /** Fine del gioco: le cartelle non cambiano più e la TV mostra la classifica. */
    @Synchronized
    fun finish() {
        if (pool.isNotEmpty()) finished = true
    }

    @Synchronized
    fun stop() = clear()

    private fun clear() {
        pool = emptyList()
        sheets.clear()
        news.clear()
        lines = 0
        fulls = 0
        finished = false
    }

    /** Cartelle con almeno una casella: prima le tombole, poi i bingo (nell'ordine in cui sono arrivati), poi le più piene. */
    @Synchronized
    fun state(): State? {
        if (pool.isEmpty()) return null
        val cards = sheets.values.filter { sheet -> sheet.marks.any { it } }
            .sortedWith(
                compareBy<Sheet> { if (it.fullRank > 0) it.fullRank else Int.MAX_VALUE }
                    .thenBy { if (it.lineRank > 0) it.lineRank else Int.MAX_VALUE }
                    .thenByDescending { sheet -> sheet.marks.count { it } }
                    .thenBy { it.order },
            )
            .map { Card(it.name, it.marks.toList(), it.lineRank > 0, it.fullRank > 0) }
        return State(cards, finished)
    }

    /** Bingo e tombole non ancora annunciati; chi li legge li annuncia. */
    @Synchronized
    fun takeNews(): List<News> = news.toList().also { news.clear() }

    /**
     * Il telefono [player] segna (o toglie) la casella [cell]. Tra una casella e l'altra passa qualche
     * secondo: chi le tocca tutte di fila non sta guardando la festa.
     */
    @Synchronized
    fun mark(player: String, cell: Int, name: String): Outcome {
        if (pool.isEmpty() || finished) return Outcome(PartyPlay.Result.CLOSED)
        val sheet = sheetOf(player)
        if (sheet == null || cell !in 0 until CELLS) return Outcome(PartyPlay.Result.INVALID)
        sheet.name = name
        if (sheet.marks[cell]) {
            sheet.marks[cell] = false
            return Outcome(PartyPlay.Result.OK)
        }
        val now = nowMillis()
        if (sheet.lastMark > 0 && now - sheet.lastMark < MARK_GAP_MS) return Outcome(PartyPlay.Result.RATE_LIMITED)
        sheet.lastMark = now
        sheet.marks[cell] = true
        var coins = 0
        // Bingo e tombola valgono una volta sola, anche togliendo e rimettendo una casella.
        if (sheet.fullRank == 0 && sheet.marks.all { it }) {
            sheet.fullRank = ++fulls
            coins += if (fulls == 1) 10 else 5
            news += News(name, full = true)
        } else if (sheet.lineRank == 0 && LINES.any { line -> line.all { sheet.marks[it] } }) {
            sheet.lineRank = ++lines
            coins += if (lines == 1) 5 else 3
            news += News(name, full = false)
        }
        return Outcome(if (coins > 0) PartyPlay.Result.CORRECT else PartyPlay.Result.OK, coins)
    }

    /** Cartella del telefono [player], creata la prima volta che la chiede; null se non si gioca. */
    @Synchronized
    fun phoneJson(player: String): JSONObject? {
        if (pool.isEmpty()) return null
        val sheet = sheetOf(player) ?: return null
        return JSONObject()
            .put("cells", JSONArray(sheet.cells.map(pool::get)))
            .put("marks", JSONArray(sheet.marks.toList()))
            .put("line", sheet.lineRank > 0)
            .put("full", sheet.fullRank > 0)
            .put("finished", finished)
    }

    private fun sheetOf(player: String): Sheet? {
        sheets[player]?.let { return it }
        if (finished || sheets.size >= PartyPlay.MAX_PLAYERS) return null
        return Sheet(pool.indices.shuffled(random).take(CELLS), sheets.size).also { sheets[player] = it }
    }

    companion object {
        const val SIDE = 3
        const val CELLS = SIDE * SIDE
        const val MAX_CELL_LENGTH = 60
        const val MARK_GAP_MS = 4_000L

        /** Righe, colonne e diagonali. */
        val LINES: List<List<Int>> = (0 until SIDE).map { row -> (0 until SIDE).map { row * SIDE + it } } +
            (0 until SIDE).map { column -> (0 until SIDE).map { it * SIDE + column } } +
            listOf((0 until SIDE).map { it * SIDE + it }, (0 until SIDE).map { it * SIDE + SIDE - 1 - it })
    }
}
