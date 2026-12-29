package it.fotofesta.tv.guests

import org.json.JSONArray
import org.json.JSONObject
import kotlin.random.Random

/**
 * Tombola: la TV estrae i numeri da 1 a 90 e ogni telefono ha da una a tre cartelle, che si coprono da
 * sole. Ambo, terno, quaterna, cinquina e tombola li controlla la TV: vince la prima cartella che ci
 * arriva, o tutte quelle che ci arrivano con lo stesso numero. Resta aperta anche se si cambia schermata.
 *
 * È la stessa logica dell'app Apple (`PartyTombola.swift`). Thread-safe.
 */
class PartyTombola(private val random: Random = Random.Default) {
    /** I premi in ordine: [count] numeri sulla stessa riga; per la tombola tutta la cartella. */
    enum class Prize(val key: String, val count: Int, val coins: Int) {
        AMBO("ambo", 2, 2),
        TERNO("terno", 3, 3),
        QUATERNA("quaterna", 4, 4),
        CINQUINA("cinquina", 5, 5),
        TOMBOLA("tombola", NUMBERS_PER_CARD, 10),
    }

    /** Premio vinto, con il numero che lo ha deciso e chi ce l'ha fatta. */
    data class Win(val prize: Prize, val number: Int, val names: List<String>)

    data class State(
        /** Numeri estratti, dal primo all'ultimo. */
        val drawn: List<Int>,
        val wins: List<Win>,
        /** Telefoni e cartelle in gioco. */
        val players: Int,
        val cards: Int,
        /** Premio in palio; null quando la tombola è stata fatta. */
        val next: Prize?,
    ) {
        val finished: Boolean get() = next == null
    }

    /** Un'estrazione: il numero, il premio che ha fatto vincere (se c'è) e i telefoni che l'hanno vinto. */
    class Draw(val number: Int, val win: Win?, val winners: List<String>)

    /** Una cartella: 27 caselle, riga per riga; 0 è una casella vuota. */
    private class Card(val cells: List<Int>) {
        val rows: List<List<Int>> = cells.chunked(COLUMNS).map { row -> row.filter { it > 0 } }

        fun has(prize: Prize, drawn: Set<Int>): Boolean =
            if (prize == Prize.TOMBOLA) rows.all { row -> row.all { it in drawn } }
            else rows.any { row -> row.count { it in drawn } >= prize.count }
    }

    private class Seat(val cards: MutableList<Card>) {
        var name = PhoneGame.DEFAULT_NAME
        val won = ArrayList<Prize>()
    }

    /** Come si chiama un numero, da scrivere sui telefoni accanto all'ultimo uscito. */
    @Volatile var caller: (Int) -> TombolaCalls.Call? = { null }

    private var bag = ArrayDeque<Int>()
    private val drawn = LinkedHashSet<Int>()
    private val seats = LinkedHashMap<String, Seat>()
    private val wins = ArrayList<Win>()
    private var active = false

    /** Nuova partita: numeri rimescolati e cartelle nuove; chi ne aveva più di una le ritrova nello stesso numero. */
    @Synchronized
    fun start() {
        val wanted = seats.mapValues { it.value.cards.size }
        clear()
        active = true
        bag = ArrayDeque((1..NUMBERS).shuffled(random))
        wanted.forEach { (player, count) -> seats[player] = Seat(MutableList(count) { Card(newCard(random)) }) }
    }

    @Synchronized
    fun stop() = clear()

    private fun clear() {
        active = false
        bag.clear()
        drawn.clear()
        seats.clear()
        wins.clear()
    }

    @Synchronized
    fun state(): State? = if (!active) null else State(drawn.toList(), wins.toList(), seats.size, seats.values.sumOf { it.cards.size }, nextPrize())

    private fun nextPrize(): Prize? = Prize.entries.getOrNull(wins.size)

    /** Estrae un numero; null se non si gioca, se la tombola è stata fatta o se nessuno ha una cartella. */
    @Synchronized
    fun draw(): Draw? {
        val prize = nextPrize()
        if (!active || prize == null || seats.isEmpty()) return null
        val number = bag.removeFirstOrNull() ?: return null
        drawn += number
        val winners = seats.filterValues { seat -> seat.cards.any { it.has(prize, drawn) } }
        if (winners.isEmpty()) return Draw(number, null, emptyList())
        winners.values.forEach { it.won += prize }
        val win = Win(prize, number, winners.values.map { it.name })
        wins += win
        return Draw(number, win, winners.keys.toList())
    }

    /** Il telefono [player] gioca con [count] cartelle: si sceglie solo prima del primo numero. */
    @Synchronized
    fun choose(player: String, name: String, count: Int): PartyPlay.Result {
        if (!active || drawn.isNotEmpty()) return PartyPlay.Result.CLOSED
        if (count !in 1..MAX_CARDS) return PartyPlay.Result.INVALID
        val seat = seatOf(player) ?: return PartyPlay.Result.CLOSED
        seat.name = name
        while (seat.cards.size > count) seat.cards.removeAt(seat.cards.lastIndex)
        while (seat.cards.size < count) seat.cards += Card(newCard(random))
        return PartyPlay.Result.OK
    }

    /** Le cartelle del telefono [player], date la prima volta che le chiede; null se non si gioca. */
    @Synchronized
    fun phoneJson(player: String, name: String): JSONObject? {
        if (!active) return null
        val seat = seatOf(player)?.also { it.name = name }
        val next = nextPrize()
        val json = JSONObject()
            .put("cards", JSONArray(seat?.cards.orEmpty().map { JSONArray(it.cells) }))
            .put("drawn", JSONArray(drawn.toList()))
            .put("wins", JSONArray(wins.map { JSONObject().put("prize", it.prize.key).put("names", JSONArray(it.names)) }))
            .put("won", JSONArray(seat?.won.orEmpty().map { it.key }))
            .put("finished", next == null)
            .put("choose", drawn.isEmpty())
        next?.let { json.put("next", it.key).put("count", it.count) }
        drawn.lastOrNull()?.let(caller)?.let { json.putOpt("call", it.name).putOpt("meaning", it.meaning) }
        return json
    }

    /** Il posto di [player]: si entra finché nessuno ha vinto l'ambo, con una cartella che non lo abbia già. */
    private fun seatOf(player: String): Seat? {
        seats[player]?.let { return it }
        if (!active || wins.isNotEmpty() || seats.size >= PartyPlay.MAX_PLAYERS) return null
        repeat(LATE_TRIES) {
            val card = Card(newCard(random))
            if (!card.has(Prize.AMBO, drawn)) return Seat(mutableListOf(card)).also { seats[player] = it }
        }
        return null
    }

    companion object {
        const val NUMBERS = 90
        const val ROWS = 3
        const val COLUMNS = 9
        const val NUMBERS_PER_CARD = 15
        const val MAX_CARDS = 3
        private const val PER_ROW = 5
        private const val LATE_TRIES = 60

        /** Numeri della colonna [column]: 1–9, 10–19 … 80–90. */
        fun column(column: Int): IntRange = when (column) {
            0 -> 1..9
            COLUMNS - 1 -> 80..NUMBERS
            else -> column * 10..column * 10 + 9
        }

        /**
         * Una cartella come quelle di carta: tre righe da nove caselle, cinque numeri per riga, almeno uno
         * per colonna e in ordine dall'alto in basso.
         */
        fun newCard(random: Random): List<Int> {
            // Un numero per colonna, più altri sei dove c'è posto.
            val counts = IntArray(COLUMNS) { 1 }
            repeat(NUMBERS_PER_CARD - COLUMNS) {
                val free = counts.indices.filter { counts[it] < ROWS }
                counts[free[random.nextInt(free.size)]]++
            }
            val left = IntArray(ROWS) { PER_ROW }
            val cells = IntArray(ROWS * COLUMNS)
            // Prima le colonne più piene, ognuna sulle righe con più posti liberi: così tornano sempre cinque per riga.
            counts.indices.shuffled(random).sortedByDescending { counts[it] }.forEach { column ->
                val rows = left.indices.shuffled(random).sortedByDescending { left[it] }.take(counts[column]).sorted()
                val numbers = column(column).shuffled(random).take(counts[column]).sorted()
                rows.forEachIndexed { index, row ->
                    cells[row * COLUMNS + column] = numbers[index]
                    left[row]--
                }
            }
            return cells.toList()
        }
    }
}
