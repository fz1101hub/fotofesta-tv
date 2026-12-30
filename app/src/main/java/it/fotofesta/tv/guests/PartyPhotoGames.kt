package it.fotofesta.tv.guests

import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import kotlin.random.Random

// Giochi che partono dalle foto della raccolta: mercante in fiera, la conferenza, doppiaggio dal vivo, prima o
// dopo, foto e indizio, finisci il fumetto. Le foto si vedono solo sulla TV, ognuna con il suo numero: ai
// telefoni non ne arriva nemmeno una, perché sono quelle di casa e non solo quelle degli invitati.

// ---------------------------------------------------------------------------------------------
// Mercante in fiera
// ---------------------------------------------------------------------------------------------

data class MerchantState(
    val phase: Phase,
    val cards: List<Card>,
    /** Vendita: la carta all'asta, l'offerta più alta e chi l'ha fatta; [sold] mentre si annuncia com'è andata. */
    val lot: Int?,
    val bid: Int,
    val bidder: String?,
    val sold: Boolean,
    /** Quante carte restano da mettere all'asta, compresa questa. */
    val lots: Int,
    val deadlineMillis: Long,
    /** Estrazione: l'ultima carta uscita. */
    val lastOut: Int?,
) : TableState {
    enum class Phase { SALE, DRAW, OVER }

    /** Una foto e di chi è; [prize] da 1 a 3 per le tre che vincono. */
    data class Card(val photo: String, val owners: List<String>, val out: Boolean, val prize: Int?)
}

/**
 * "Mercante in fiera": le carte sono foto. Una a testa la regala il mercante (se gli invitati sono tanti si va in
 * società), le altre vanno all'asta con dieci gettoni ciascuno. Poi le carte escono a una a una, e le ultime tre
 * vincono.
 */
internal class MerchantGame(table: GameTable, people: List<PartyHub.Participant>, photos: List<String>, now: Long) : TableGame(table) {
    private class Card(val photo: String) {
        val owners = LinkedHashSet<String>()
        var out = false
        var prize: Int? = null
    }

    private val cards: List<Card>
    private val lots: ArrayDeque<Int>
    private val purses = HashMap<String, Int>()
    private var phase = MerchantState.Phase.SALE
    private var bid = 0
    private var bidder: String? = null
    private var sold = false
    private var deadline = now + LOT_MS
    /** Le carte che devono ancora uscire, in ordine; le ultime tre sono quelle che vincono. */
    private var queue = ArrayDeque<Int>()
    private var lastOut: Int? = null

    init {
        val total = minOf(photos.size, MAX_CARDS)
        val given = minOf(people.size, MAX_GIVEN, total - MIN_LOTS)
        val auction = minOf(maxOf(MIN_CARDS - given, MAX_LOTS), total - given)
        val deck = photos.take(given + auction).map(::Card)
        people.shuffled(table.random).forEachIndexed { index, person -> deck[index % given].owners += person.player }
        cards = deck.shuffled(table.random)
        lots = ArrayDeque(cards.indices.filter { cards[it].owners.isEmpty() })
    }

    private fun purse(player: String) = purses[player] ?: PURSE

    /** Il pulsante della TV: chiude l'asta di questa carta, o fa uscire subito la prossima. */
    override fun advance(now: Long): Boolean {
        if (phase == MerchantState.Phase.OVER) return false
        deadline = now
        return tick(now)
    }

    override fun tick(now: Long): Boolean {
        if (now < deadline) return false
        when (phase) {
            MerchantState.Phase.SALE -> if (!sold) sell(now) else nextLot(now)
            MerchantState.Phase.DRAW -> drawNext(now)
            MerchantState.Phase.OVER -> return false
        }
        return true
    }

    private fun sell(now: Long) {
        bidder?.let {
            cards[lots.first()].owners += it
            purses[it] = purse(it) - bid
        }
        sold = true
        deadline = now + SOLD_MS
    }

    private fun nextLot(now: Long) {
        lots.removeFirst()
        sold = false
        bid = 0
        bidder = null
        if (lots.isNotEmpty()) {
            deadline = now + LOT_MS
            return
        }
        phase = MerchantState.Phase.DRAW
        // Vincono carte di qualcuno: una rimasta al mercante farebbe festa da sola.
        val (owned, unsold) = cards.indices.shuffled(table.random).partition { cards[it].owners.isNotEmpty() }
        val winners = (owned + unsold).take(PRIZES.size)
        queue = ArrayDeque(cards.indices.filter { it !in winners }.shuffled(table.random) + winners)
        deadline = now + SOLD_MS
    }

    private fun drawNext(now: Long) {
        val place = queue.size
        val index = queue.removeFirst()
        val card = cards[index]
        lastOut = index
        if (place <= PRIZES.size) {
            card.prize = place
            card.owners.forEach { table.reward(it, PRIZES[place - 1]) }
        } else {
            card.out = true
        }
        if (queue.isEmpty()) {
            phase = MerchantState.Phase.OVER
            close()
        }
        deadline = now + when {
            queue.size <= PRIZES.size -> FINAL_MS
            queue.size > MANY_LEFT -> FAST_MS
            else -> OUT_MS
        }
    }

    override fun handle(player: String, form: Map<String, String>, now: Long): PartyPlay.Result {
        if (form["command"] != "bid" || phase != MerchantState.Phase.SALE || sold) return PartyPlay.Result.CLOSED
        val offer = form["target"]?.toIntOrNull() ?: return PartyPlay.Result.INVALID
        // Il telefono manda la cifra intera: due tocchi insieme non si sommano, vale il primo.
        if (offer <= bid) return PartyPlay.Result.TOO_LATE
        if (offer > purse(player)) return PartyPlay.Result.INVALID
        if (player == bidder) return PartyPlay.Result.ALREADY
        if (player !in purses) {
            if (purses.size >= PartyPlay.MAX_PLAYERS) return PartyPlay.Result.CLOSED
            purses[player] = PURSE
        }
        bid = offer
        bidder = player
        deadline = maxOf(deadline, now + AGAIN_MS)
        return PartyPlay.Result.OK
    }

    override fun phone(player: String, json: JSONObject, now: Long): String {
        val mine = cards.withIndex().filter { player in it.value.owners }
        json.put("phase", phase.name.lowercase())
        json.put("cards", JSONArray(mine.map { (index, card) ->
            JSONObject().put("n", index + 1).put("out", card.out).also { row -> card.prize?.let { row.put("prize", it) } }
        }))
        if (phase != MerchantState.Phase.SALE) return "none"
        json.put("lot", lots.first() + 1).put("bid", bid).put("purse", purse(player)).put("sold", sold)
        json.put("top", player == bidder)
        bidder?.let { json.put("bidder", table.nameOf(it)) }
        if (!sold) json.put("left", (deadline - now).coerceAtLeast(0))
        return if (!sold && player != bidder && purse(player) > bid) "auction" else "none"
    }

    override fun state() = MerchantState(
        phase = phase,
        cards = cards.map { MerchantState.Card(it.photo, it.owners.map(table.nameOf), it.out, it.prize) },
        lot = lots.firstOrNull(),
        bid = bid,
        bidder = bidder?.let(table.nameOf),
        sold = sold,
        lots = lots.size,
        deadlineMillis = if (phase == MerchantState.Phase.SALE && !sold) deadline else 0,
        lastOut = lastOut,
    )

    companion object {
        const val NEEDED = 2
        /** Con meno foto l'estrazione finisce prima di cominciare. */
        const val MIN_CARDS = 8
        /** Quante se ne riconoscono ancora sulla TV, dal divano. */
        const val MAX_CARDS = 24
        const val PURSE = 10
        private const val MAX_GIVEN = 18
        private const val MIN_LOTS = 2
        private const val MAX_LOTS = 6
        const val LOT_MS = 15_000L
        const val AGAIN_MS = 6_000L
        const val SOLD_MS = 3_500L
        const val OUT_MS = 3_000L
        const val FAST_MS = 2_000L
        const val FINAL_MS = 5_000L
        private const val MANY_LEFT = 10
        /** Monete della prima, della seconda e della terza carta. */
        private val PRIZES = listOf(10, 6, 4)
    }
}

// ---------------------------------------------------------------------------------------------
// La conferenza e il doppiaggio dal vivo: qualcuno si alza in piedi, gli altri giudicano
// ---------------------------------------------------------------------------------------------

data class StageState(
    val phase: Phase,
    val performers: List<String>,
    /** Titolo della conferenza o situazione da doppiare. */
    val title: String,
    /** Foto della conferenza, o il video da doppiare. */
    val media: List<String>,
    val index: Int,
    val deadlineMillis: Long,
    val answered: Int,
    /** Alla fine: quanti hanno dato ogni voto, dal peggiore al migliore, e la media da 0 a 3. */
    val marks: List<Int>,
    val average: Float?,
) : TableState {
    enum class Phase { READY, SHOW, VOTE, OVER }
}

/**
 * "La conferenza" (uno solo, cinque foto mai viste e un titolo assurdo) e "Doppiaggio dal vivo" (due voci sopra a
 * un video senza audio). Manda avanti chi è sul palco con il suo telefono, la TV o il tempo.
 */
internal class StageGame(
    table: GameTable,
    private val performers: List<PartyHub.Participant>,
    private val title: String,
    private val media: List<String>,
    private val showMillis: Long,
) : TableGame(table) {
    private val votes = LinkedHashMap<String, Int>()
    private var phase = StageState.Phase.READY
    private var index = 0
    private var deadline = 0L

    override val special get() = performers.first()

    private fun onStage(player: String) = performers.any { it.player == player }

    override fun waits(player: String) = phase == StageState.Phase.VOTE && !onStage(player) && player !in votes

    override fun advance(now: Long): Boolean {
        when (phase) {
            StageState.Phase.READY -> {
                phase = StageState.Phase.SHOW
                deadline = now + showMillis
            }
            StageState.Phase.SHOW -> if (index < media.lastIndex) {
                index++
                deadline = now + showMillis
            } else {
                phase = StageState.Phase.VOTE
                voting = true
                deadline = now + VOTE_MS
            }
            StageState.Phase.VOTE -> return finish(now)
            StageState.Phase.OVER -> return false
        }
        return true
    }

    override fun finish(now: Long): Boolean {
        if (phase != StageState.Phase.VOTE) return false
        phase = StageState.Phase.OVER
        // Salire sul palco vale già tre monete, il resto lo decide la sala.
        val prize = COURAGE + (average() ?: 0f).let(Math::round)
        performers.forEach { table.reward(it.player, prize) }
        votes.keys.forEach { table.reward(it, 1) }
        close()
        return true
    }

    override fun tick(now: Long): Boolean {
        if (phase == StageState.Phase.READY || phase == StageState.Phase.OVER) return false
        // Quando hanno giudicato tutti non c'è motivo di aspettare.
        val everyone = phase == StageState.Phase.VOTE && votes.isNotEmpty() && table.present().none { waits(it.player) }
        return if (now >= deadline || everyone) advance(now) else false
    }

    private fun average(): Float? = votes.values.takeIf { it.isNotEmpty() }?.average()?.toFloat()

    override fun handle(player: String, form: Map<String, String>, now: Long): PartyPlay.Result {
        when (form["command"]) {
            "go" -> {
                // L'indice evita che un doppio tocco salti una foto. All'ultima vuol dire "ho finito": si vota.
                if (!onStage(player) || phase != StageState.Phase.READY && phase != StageState.Phase.SHOW) return PartyPlay.Result.CLOSED
                if (form["target"]?.toIntOrNull() != step()) return PartyPlay.Result.CLOSED
                advance(now)
            }
            "vote" -> {
                if (phase != StageState.Phase.VOTE || onStage(player)) return PartyPlay.Result.CLOSED
                if (player !in votes && votes.size >= PartyPlay.MAX_PLAYERS) return PartyPlay.Result.CLOSED
                votes[player] = form["target"]?.toIntOrNull()?.takeIf { it in 0 until MARKS } ?: return PartyPlay.Result.INVALID
            }
            else -> return PartyPlay.Result.CLOSED
        }
        return PartyPlay.Result.OK
    }

    private fun step() = if (phase == StageState.Phase.READY) 0 else index + 1

    override fun phone(player: String, json: JSONObject, now: Long): String {
        val you = onStage(player)
        json.put("you", you)
        json.put("special", performers.joinToString(" + ") { it.name })
        json.put("phase", phase.name.lowercase())
        json.put("secret", title)
        json.put("step", step()).put("count", media.size)
        votes[player]?.let { json.put("voted", "$it") }
        if (phase == StageState.Phase.SHOW || phase == StageState.Phase.VOTE) json.put("left", (deadline - now).coerceAtLeast(0))
        average()?.takeIf { revealed }?.let { json.put("mark", Math.round(it)) }
        return when (phase) {
            StageState.Phase.READY, StageState.Phase.SHOW -> if (you) "go" else "none"
            StageState.Phase.VOTE -> if (you) "none" else "choice"
            StageState.Phase.OVER -> "none"
        }
    }

    override fun state() = StageState(
        phase = phase,
        performers = performers.map { it.name },
        title = title,
        media = media,
        index = index,
        deadlineMillis = deadline,
        answered = votes.size,
        marks = if (revealed) (0 until MARKS).map { mark -> votes.values.count { it == mark } } else emptyList(),
        average = average().takeIf { revealed },
    )

    companion object {
        const val PHOTOS = 5
        const val MIN_PHOTOS = 3
        /** Quanto resta ogni foto della conferenza. */
        const val PHOTO_MS = 20_000L
        /** Quanto dura il doppiaggio: il video ricomincia se è più corto. */
        const val DUB_MS = 45_000L
        const val VOTE_MS = 30_000L
        /** Da dormire, quasi, convincente, da premio. */
        const val MARKS = 4
        const val DUB_NEEDED = 2
        private const val COURAGE = 3
    }
}

// ---------------------------------------------------------------------------------------------
// Prima o dopo?
// ---------------------------------------------------------------------------------------------

data class TimelineState(
    val phase: Phase,
    /** Quanto è precisa la data da mostrare. */
    val grain: Grain,
    /** Le foto già al loro posto, dalla più vecchia. */
    val line: List<Placed>,
    /** La foto da collocare; la data si sa solo con il risultato. */
    val photo: String,
    val photoMillis: Long?,
    /** Con il risultato: dove andava (0 = prima di tutte). */
    val gap: Int?,
    val answered: Int,
    /** Con il risultato: chi ha indovinato. */
    val right: List<String>,
    val scores: List<Pair<String, Int>>,
    val round: Int,
    val rounds: Int,
    val deadlineMillis: Long,
) : TableState {
    enum class Phase { GUESS, RESULT, OVER }
    /** Mese e anno, giorno, ora, oppure giorno e ora se la serata è finita dopo mezzanotte. */
    enum class Grain { MONTH, DAY, TIME, MOMENT }

    data class Placed(val photo: String, val millis: Long)
}

/** "Prima o dopo?": si mettono in fila le foto della raccolta secondo la data di scatto, una alla volta. */
internal class TimelineGame(table: GameTable, private val picked: Picked, now: Long) : TableGame(table) {
    class Picked(val grain: TimelineState.Grain, val photos: List<TimelineState.Placed>)

    private val line = arrayListOf(picked.photos.first())
    private val votes = LinkedHashMap<String, Int>()
    private val scores = LinkedHashMap<String, Int>()
    private var phase = TimelineState.Phase.GUESS
    private var round = 1
    private var deadline = now + GUESS_MS

    private val current get() = picked.photos[round]
    private val gap get() = line.count { it.millis < current.millis }
    private val rounds get() = picked.photos.size - 1

    override fun waits(player: String) = phase == TimelineState.Phase.GUESS && player !in votes

    override fun advance(now: Long): Boolean {
        when (phase) {
            TimelineState.Phase.GUESS -> {
                phase = TimelineState.Phase.RESULT
                deadline = now + RESULT_MS
                votes.forEach { (player, answer) ->
                    if (answer == gap) {
                        table.reward(player, 2)
                        scores[player] = (scores[player] ?: 0) + 1
                    }
                }
            }
            TimelineState.Phase.RESULT -> if (round < rounds) {
                line.add(gap, current)
                round++
                votes.clear()
                phase = TimelineState.Phase.GUESS
                deadline = now + GUESS_MS
            } else {
                phase = TimelineState.Phase.OVER
                line.add(gap, current)
                // Chi ne ha prese di più ne riceve altre tre.
                scores.filterValues { it == scores.values.max() }.keys.forEach { table.reward(it, 3) }
                close()
            }
            TimelineState.Phase.OVER -> return false
        }
        return true
    }

    override fun tick(now: Long): Boolean {
        if (phase == TimelineState.Phase.OVER) return false
        val everyone = phase == TimelineState.Phase.GUESS && votes.isNotEmpty() && table.present().none { waits(it.player) }
        return if (now >= deadline || everyone) advance(now) else false
    }

    override fun handle(player: String, form: Map<String, String>, now: Long): PartyPlay.Result {
        if (form["command"] != "vote" || phase != TimelineState.Phase.GUESS) return PartyPlay.Result.CLOSED
        if (player !in votes && votes.size >= PartyPlay.MAX_PLAYERS) return PartyPlay.Result.CLOSED
        // "turno-posto": una risposta arrivata tardi non finisce sulla foto dopo.
        val (turn, place) = form["target"]?.split('-')?.map { it.toIntOrNull() ?: -1 }?.takeIf { it.size == 2 } ?: return PartyPlay.Result.INVALID
        if (turn != round) return PartyPlay.Result.TOO_LATE
        if (place !in 0..line.size) return PartyPlay.Result.INVALID
        votes[player] = place
        return PartyPlay.Result.OK
    }

    override fun phone(player: String, json: JSONObject, now: Long): String {
        json.put("phase", phase.name.lowercase())
        json.put("grain", picked.grain.name.lowercase())
        json.put("level", round).put("count", rounds)
        json.put("points", scores[player] ?: 0)
        votes[player]?.let { json.put("voted", "$round-$it") }
        if (phase == TimelineState.Phase.OVER) return "none"
        if (phase == TimelineState.Phase.RESULT) {
            json.put("date", wall(current.millis))
            json.put("right", votes[player] == gap)
            return "none"
        }
        json.put("left", (deadline - now).coerceAtLeast(0))
        json.put("gaps", JSONArray((0..line.size).map { place ->
            JSONObject().put("id", "$round-$place").also { gap ->
                line.getOrNull(place - 1)?.let { gap.put("after", wall(it.millis)) }
                line.getOrNull(place)?.let { gap.put("before", wall(it.millis)) }
            }
        }))
        return "choice"
    }

    override fun state(): TimelineState {
        val shown = phase != TimelineState.Phase.GUESS
        val over = phase == TimelineState.Phase.OVER
        return TimelineState(
            phase = phase,
            grain = picked.grain,
            line = line.toList(),
            photo = current.photo,
            photoMillis = current.millis.takeIf { shown },
            gap = gap.takeIf { shown },
            answered = votes.size,
            right = if (shown) votes.filterValues { it == gap }.keys.map(table.nameOf) else emptyList(),
            scores = scores.entries.sortedByDescending { it.value }.take(if (over) TOP else 3).map { table.nameOf(it.key) to it.value },
            round = round,
            rounds = rounds,
            deadlineMillis = if (phase == TimelineState.Phase.GUESS) deadline else 0,
        )
    }

    companion object {
        const val ROUNDS = 5
        /** Con due foto si gioca una volta sola: poco. */
        const val MIN_PHOTOS = 3
        const val GUESS_MS = 25_000L
        const val RESULT_MS = 7_000L
        private const val TOP = 6
        private const val APART_MS = 10 * 60_000L

        /** L'ora che si legge sull'orologio della TV, come se fosse UTC: un telefono con un altro fuso mostra la stessa. */
        private fun wall(millis: Long): Long = millis + java.util.TimeZone.getDefault().getOffset(millis)

        /** "foto=millisecondi"; il nome della foto può contenere altri uguali. */
        fun read(photos: List<String>): List<TimelineState.Placed> = photos.mapNotNull { photo ->
            photo.substringAfterLast('=', "").toLongOrNull()?.let { TimelineState.Placed(photo.substringBeforeLast('='), it) }
        }

        /**
         * Le foto da mettere in fila, con date che si distinguono: mesi diversi se la raccolta ne ha abbastanza,
         * altrimenti giorni diversi, altrimenti (le foto della serata) almeno dieci minuti una dall'altra. Null se
         * non ce ne sono tre.
         */
        fun pick(photos: List<TimelineState.Placed>, random: Random): Picked? {
            val calendar = Calendar.getInstance()
            fun month(millis: Long): Long = calendar.run { timeInMillis = millis; get(Calendar.YEAR) * 100L + get(Calendar.MONTH) }
            fun day(millis: Long): Long = calendar.run { timeInMillis = millis; get(Calendar.YEAR) * 1_000L + get(Calendar.DAY_OF_YEAR) }
            val mixed = photos.shuffled(random)
            val months = mixed.distinctBy { month(it.millis) }
            if (months.size > ROUNDS - 1) return Picked(TimelineState.Grain.MONTH, months.take(ROUNDS + 1))
            val days = mixed.distinctBy { day(it.millis) }
            if (days.size >= MIN_PHOTOS) return Picked(TimelineState.Grain.DAY, days.take(ROUNDS + 1))
            val times = ArrayList<TimelineState.Placed>()
            mixed.forEach { photo -> if (times.none { kotlin.math.abs(it.millis - photo.millis) < APART_MS }) times += photo }
            return times.take(ROUNDS + 1).takeIf { it.size >= MIN_PHOTOS }?.let { Picked(if (days.size > 1) TimelineState.Grain.MOMENT else TimelineState.Grain.TIME, it) }
        }
    }
}

// ---------------------------------------------------------------------------------------------
// Foto e indizio
// ---------------------------------------------------------------------------------------------

data class ClueState(
    val photos: List<String>,
    val narrator: String,
    /** null finché chi racconta non ha scelto la foto e scritto l'indizio. */
    val clue: String?,
    val answered: Int,
    /** Alla fine: la foto giusta e chi ha scelto ognuna. */
    val right: Int?,
    val voters: List<List<String>>,
) : TableState

/** "Foto e indizio": uno sceglie in segreto una foto e scrive una frase, chiara ma non troppo; gli altri indovinano quale. */
internal class ClueGame(table: GameTable, private val narrator: PartyHub.Participant, photos: List<String>) : TableGame(table) {
    private val photos = photos.take(PHOTOS)
    private var clue: String? = null
    private var right = -1
    private val votes = LinkedHashMap<String, Int>()

    override val special get() = narrator

    override fun waits(player: String) = open && clue != null && player != narrator.player && player !in votes

    override fun finish(now: Long): Boolean {
        if (clue == null) return false
        val found = votes.filterValues { it == right }.keys
        // Indizio troppo facile o troppo oscuro: chi l'ha scritto non prende niente e gli altri si consolano. In
        // due soli non c'è via di mezzo, quindi basta farsi capire.
        if (votes.size >= CROWD && (found.isEmpty() || found.size == votes.size)) {
            votes.keys.forEach { table.reward(it, 2) }
        } else if (found.isNotEmpty()) {
            table.reward(narrator.player, 4)
            found.forEach { table.reward(it, 3) }
        }
        close()
        return true
    }

    override fun handle(player: String, form: Map<String, String>, now: Long): PartyPlay.Result {
        if (!open) return PartyPlay.Result.CLOSED
        val chosen = form["target"]?.toIntOrNull()?.takeIf { it in photos.indices }
        when (form["command"]) {
            "clue" -> {
                if (player != narrator.player || clue != null) return PartyPlay.Result.CLOSED
                val text = GuestSender.clean(form["text"], MAX_CLUE)
                if (text == null || chosen == null) return PartyPlay.Result.INVALID
                clue = text
                right = chosen
                voting = true
            }
            "vote" -> {
                if (clue == null || player == narrator.player) return PartyPlay.Result.CLOSED
                if (player !in votes && votes.size >= PartyPlay.MAX_PLAYERS) return PartyPlay.Result.CLOSED
                votes[player] = chosen ?: return PartyPlay.Result.INVALID
            }
            else -> return PartyPlay.Result.CLOSED
        }
        return PartyPlay.Result.OK
    }

    override fun phone(player: String, json: JSONObject, now: Long): String {
        json.put("count", photos.size)
        clue?.let { json.put("secret", it) }
        votes[player]?.let { json.put("voted", "$it") }
        if (revealed) {
            json.put("answer", right + 1)
            json.put("right", votes[player] == right)
            json.put("found", votes.values.count { it == right }).put("votes", votes.size)
        }
        return when {
            player == narrator.player -> if (clue == null) "clue" else "none"
            clue == null -> "none"
            else -> "choice"
        }
    }

    override fun state() = ClueState(
        photos = photos,
        narrator = narrator.name,
        clue = clue,
        answered = votes.size,
        right = right.takeIf { revealed },
        voters = photos.indices.map { index -> if (revealed) votes.filterValues { it == index }.keys.map(table.nameOf) else emptyList() },
    )

    companion object {
        const val NEEDED = 2
        const val PHOTOS = 8
        const val MIN_PHOTOS = 4
        const val MAX_CLUE = 80
        private const val CROWD = 3
    }
}

// ---------------------------------------------------------------------------------------------
// Finisci il fumetto
// ---------------------------------------------------------------------------------------------

data class ComicState(
    /** Tre foto: nelle prime due la battuta c'è già. */
    val photos: List<String>,
    val opening: String,
    val middle: String,
    /** Le battute finali tra cui si vota. */
    val options: List<Choice>,
    val answered: Int,
    val best: Choice?,
) : TableState

/** "Finisci il fumetto": tre foto della raccolta, due battute già scritte ("prima=seconda") e l'ultima la scrivono gli invitati. */
internal class ComicGame(table: GameTable, private val photos: List<String>, line: String) : TableGame(table) {
    private class Ballot(val id: String, val player: String, val text: String)

    private val opening = line.substringBefore('=')
    private val middle = line.substringAfter('=')
    private val written = LinkedHashMap<String, String>()
    private var ballot = emptyList<Ballot>()
    private val votes = LinkedHashMap<String, String>()
    private var best: Ballot? = null

    /** Chi ha scritto l'unica battuta non può votarla: non lo si aspetta. */
    override fun waits(player: String) = open && if (voting) player !in votes && ballot.any { it.player != player } else player !in written

    override fun advance(now: Long): Boolean {
        if (voting || revealed || written.isEmpty()) return false
        // Mescolate: l'ordine di arrivo farebbe capire chi le ha scritte.
        ballot = written.entries.shuffled(table.random).mapIndexed { index, (player, text) -> Ballot("$index", player, text) }
        voting = true
        return true
    }

    override fun finish(now: Long): Boolean {
        if (!voting) return false
        val counts = votes.values.groupingBy { it }.eachCount()
        best = ballot.filter { it.id in counts }.maxByOrNull { counts.getValue(it.id) }
        best?.let {
            table.reward(it.player, 5)
            // La battuta resta sotto alla sua foto, nello slideshow e nel fumetto della festa.
            table.caption(photos.last(), PartyPlay.Caption(it.text, table.nameOf(it.player)))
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
        val text = GuestSender.clean(form["text"], PartyPlay.MAX_CAPTION_LENGTH) ?: return PartyPlay.Result.INVALID
        if (player !in written && written.size >= MAX_WRITERS) return PartyPlay.Result.CLOSED
        if (written.put(player, text) == null) table.reward(player, 1)
        return PartyPlay.Result.OK
    }

    override fun phone(player: String, json: JSONObject, now: Long): String {
        written[player]?.let { json.put("previous", it) }
        json.put("sent", player in written)
        if (revealed) best?.let {
            json.put("answer", it.text)
            json.put("winner", table.nameOf(it.player))
            json.put("won", it.player == player)
        }
        if (!voting) {
            json.put("lines", JSONArray(listOf(opening, middle)))
            return "text"
        }
        json.put("options", options(PartyPlay.ballotFor(player, ballot.filter { it.player != player }).map { it.id to it.text }))
        votes[player]?.let { json.put("voted", it) }
        return "choice"
    }

    private fun choice(line: Ballot) = Choice(
        line.id, line.text,
        author = if (revealed) table.nameOf(line.player) else null,
        voters = if (revealed) votes.filterValues { it == line.id }.keys.map(table.nameOf) else emptyList(),
        right = revealed && line === best,
    )

    override fun state() = ComicState(
        photos = photos,
        opening = opening,
        middle = middle,
        options = ballot.map(::choice),
        answered = if (voting || revealed) votes.size else written.size,
        best = best?.let(::choice),
    )

    companion object {
        const val PHOTOS = 3
        private const val MAX_WRITERS = 200
    }
}
