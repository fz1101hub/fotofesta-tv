package it.fotofesta.tv.guests

import org.json.JSONArray
import org.json.JSONObject

/** "Lupi e villaggio": il villaggio come lo vede la TV; i ruoli si sanno solo di chi è fuori, o a partita finita. */
data class WolvesState(
    val phase: Phase,
    /** Prima notte, seconda notte… */
    val night: Int,
    val deadlineMillis: Long,
    val seats: List<Seat>,
    /** Quanti di quelli in gioco hanno già toccato il telefono in questa fase. */
    val acted: Int,
    /** Chi è uscito stanotte o con il voto; null se nessuno. */
    val victim: Seat?,
    /** Stanotte il guardiano ha salvato qualcuno. */
    val saved: Boolean,
    /** A partita finita: true se ha vinto il villaggio, false i lupi. */
    val villageWon: Boolean?,
) : TableState {
    enum class Phase { ROLES, NIGHT, DAY, VOTE, VERDICT, OVER }
    enum class Role { WOLF, SEER, GUARD, VILLAGER }
    data class Seat(val name: String, val alive: Boolean, val role: Role?, val votes: Int)

    val living: Int get() = seats.count { it.alive }
}

/**
 * "Lupi e villaggio": i ruoli sono segreti sui telefoni e la TV racconta. Di notte i lupi scelgono una
 * vittima, la veggente scopre un ruolo e il guardiano protegge qualcuno; anche gli altri toccano un nome,
 * così nessuno si fa scoprire. Di giorno si discute e si vota. Il villaggio vince quando non ci sono più
 * lupi, i lupi quando sono almeno quanti gli altri.
 */
internal class WolvesGame(table: GameTable, people: List<PartyHub.Participant>, now: Long) : TableGame(table) {
    private class Seat(val who: PartyHub.Participant, val role: WolvesState.Role) {
        var alive = true
        val wolf get() = role == WolvesState.Role.WOLF
    }

    private val seats: List<Seat>
    private var phase = WolvesState.Phase.ROLES
    private var night = 0
    private var phaseAt = now
    private var deadline = now + ROLES_MS
    /** Il nome toccato da ognuno in questa fase: indice del posto, o [NOBODY]. */
    private val acted = LinkedHashMap<String, Int>()
    private var victim: Seat? = null
    private var saved = false
    private var guarded = NOBODY
    private var tally = emptyMap<Int, Int>()
    private var villageWon: Boolean? = null

    init {
        val shuffled = people.shuffled(table.random).take(MAX_SEATS)
        val roles = rolesFor(shuffled.size).shuffled(table.random)
        // I posti restano mescolati: l'ordine non dice niente sui ruoli.
        seats = shuffled.mapIndexed { index, who -> Seat(who, roles[index]) }
    }

    private val living get() = seats.filter { it.alive }
    private fun seatOf(player: String) = seats.firstOrNull { it.who.player == player }

    override fun advance(now: Long): Boolean {
        when (phase) {
            WolvesState.Phase.ROLES, WolvesState.Phase.VERDICT -> startNight(now)
            // Se la notte finisse appena i lupi hanno scelto, si capirebbe chi sono.
            WolvesState.Phase.NIGHT -> {
                val soonest = phaseAt + NIGHT_MIN_MS
                when {
                    now >= soonest -> dawn(now)
                    deadline == soonest -> return false
                    else -> deadline = soonest
                }
            }
            WolvesState.Phase.DAY -> enter(WolvesState.Phase.VOTE, now, VOTE_MS)
            WolvesState.Phase.VOTE -> verdict(now)
            WolvesState.Phase.OVER -> return false
        }
        return true
    }

    override fun tick(now: Long): Boolean {
        if (!open) return false
        val everyone = when (phase) {
            WolvesState.Phase.ROLES, WolvesState.Phase.NIGHT, WolvesState.Phase.VOTE -> living.all { it.who.player in acted }
            else -> false
        }
        return (now >= deadline || everyone) && advance(now)
    }

    private fun enter(next: WolvesState.Phase, now: Long, millis: Long) {
        phase = next
        phaseAt = now
        deadline = now + millis
        acted.clear()
        voting = next == WolvesState.Phase.VOTE
    }

    private fun startNight(now: Long) {
        night++
        victim = null
        saved = false
        tally = emptyMap()
        enter(WolvesState.Phase.NIGHT, now, NIGHT_MS)
    }

    private fun dawn(now: Long) {
        val target = mostWanted(living.filter { it.wolf })
        guarded = living.firstOrNull { it.role == WolvesState.Role.GUARD }?.let { acted[it.who.player] } ?: NOBODY
        saved = target != null && target == guarded
        victim = target?.takeIf { !saved }?.let(seats::get)?.also { it.alive = false }
        if (!checkEnd()) enter(WolvesState.Phase.DAY, now, DAY_MS)
    }

    /** Il più scelto da [voters]; tra pari merito uno a caso, null se nessuno ha scelto. */
    private fun mostWanted(voters: List<Seat>): Int? {
        val counts = voters.mapNotNull { acted[it.who.player] }.filter { it != NOBODY }.groupingBy { it }.eachCount()
        return counts.filterValues { it == counts.values.max() }.keys.randomOrNull(table.random)
    }

    private fun verdict(now: Long) {
        tally = acted.values.groupingBy { it }.eachCount()
        val top = tally.filterValues { it == tally.values.max() }.keys
        // In parità, o se i più non vogliono mandare via nessuno, restano tutti.
        victim = top.singleOrNull()?.takeIf { it != NOBODY }?.let(seats::get)?.also { it.alive = false }
        saved = false
        if (!checkEnd()) enter(WolvesState.Phase.VERDICT, now, VERDICT_MS)
    }

    private fun checkEnd(): Boolean {
        val wolves = living.count { it.wolf }
        val won = if (wolves == 0) true else if (wolves >= living.size - wolves) false else return false
        villageWon = won
        seats.forEach { if (it.wolf != won) table.reward(it.who.player, 5) }
        phase = WolvesState.Phase.OVER
        close()
        return true
    }

    override fun handle(player: String, form: Map<String, String>, now: Long): PartyPlay.Result {
        val seat = seatOf(player)?.takeIf { it.alive && open } ?: return PartyPlay.Result.CLOSED
        val target = form["target"]?.toIntOrNull()
        when (form["command"]) {
            "seen" -> if (phase != WolvesState.Phase.ROLES) return PartyPlay.Result.CLOSED else acted[player] = NOBODY
            "wolves" -> {
                if (phase != WolvesState.Phase.NIGHT && phase != WolvesState.Phase.VOTE) return PartyPlay.Result.CLOSED
                // La veggente vede subito il ruolo: una sola domanda per notte.
                if (phase == WolvesState.Phase.NIGHT && seat.role == WolvesState.Role.SEER && player in acted) return PartyPlay.Result.ALREADY
                if (target == null || target !in targets(seat)) return PartyPlay.Result.INVALID
                acted[player] = target
            }
            else -> return PartyPlay.Result.CLOSED
        }
        return PartyPlay.Result.OK
    }

    /** I posti che [seat] può toccare in questa fase. */
    private fun targets(seat: Seat): List<Int> {
        val others = seats.indices.filter { seats[it].alive && seats[it] !== seat }
        if (phase == WolvesState.Phase.VOTE) return others + NOBODY
        return when (seat.role) {
            WolvesState.Role.WOLF -> others.filter { !seats[it].wolf }
            // Il guardiano può proteggere anche sé stesso, ma non la stessa persona due notti di fila.
            WolvesState.Role.GUARD -> seats.indices.filter { seats[it].alive && it != guarded }
            else -> others
        }
    }

    override fun phone(player: String, json: JSONObject, now: Long): String {
        json.put("phase", phase.name.lowercase())
        json.put("night", night)
        json.put("left", (deadline - now).coerceAtLeast(0))
        if (revealed) {
            json.put("village", villageWon == true)
            json.put("roles", JSONArray(seats.map { JSONObject().put("name", it.who.name).put("role", it.role.name.lowercase()).put("alive", it.alive) }))
        }
        val seat = seatOf(player) ?: return "none"
        json.put("role", seat.role.name.lowercase())
        json.put("alive", seat.alive)
        if (revealed) json.put("won", seat.wolf != villageWon)
        if (seat.wolf) json.put("mates", JSONArray(seats.filter { it.wolf && it !== seat }.map { it.who.name }))
        if (!seat.alive) return "none"
        json.put("sent", player in acted)
        if (phase == WolvesState.Phase.ROLES) return "seen"
        if (phase != WolvesState.Phase.NIGHT && phase != WolvesState.Phase.VOTE) return "none"
        val pack = if (phase == WolvesState.Phase.NIGHT && seat.wolf) living.filter { it.wolf && it !== seat }.mapNotNull { acted[it.who.player] } else emptyList()
        json.put("options", JSONArray(targets(seat).map { index ->
            val option = JSONObject().put("id", "$index")
            if (index != NOBODY) option.put("text", seats[index].who.name)
            // I lupi vedono che cosa hanno scelto gli altri lupi.
            pack.count { it == index }.takeIf { it > 0 }?.let { option.put("votes", it) }
            option
        }))
        acted[player]?.let {
            json.put("voted", "$it")
            if (phase == WolvesState.Phase.NIGHT && seat.role == WolvesState.Role.SEER) json.put("seen", JSONObject().put("name", seats[it].who.name).put("wolf", seats[it].wolf))
        }
        return "wolves"
    }

    private fun view(seat: Seat) = WolvesState.Seat(seat.who.name, seat.alive, seat.role.takeIf { !seat.alive || revealed }, tally[seats.indexOf(seat)] ?: 0)

    override fun state() = WolvesState(
        phase = phase,
        night = night,
        deadlineMillis = deadline,
        seats = seats.map(::view),
        acted = living.count { it.who.player in acted },
        victim = victim?.let(::view),
        saved = saved,
        villageWon = villageWon,
    )

    internal companion object {
        const val NEEDED = 5
        const val MAX_SEATS = 40
        const val NOBODY = -1
        const val ROLES_MS = 45_000L
        const val NIGHT_MS = 45_000L
        const val NIGHT_MIN_MS = 12_000L
        const val DAY_MS = 180_000L
        const val VOTE_MS = 45_000L
        const val VERDICT_MS = 12_000L

        /** Un lupo fino a sei persone, poi uno ogni quattro o cinque; il guardiano arriva da sei in su. */
        fun rolesFor(people: Int): List<WolvesState.Role> {
            val wolves = if (people <= 6) 1 else (people + 1) / 4
            val special = listOfNotNull(WolvesState.Role.SEER, WolvesState.Role.GUARD.takeIf { people >= 6 })
            return List(wolves) { WolvesState.Role.WOLF } + special + List(people - wolves - special.size) { WolvesState.Role.VILLAGER }
        }
    }
}
