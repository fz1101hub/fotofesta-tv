package it.fotofesta.tv.guests

import org.json.JSONArray
import org.json.JSONObject

/**
 * Sfida a squadre: chi organizza sceglie da due a quattro squadre (sposo e sposa, i tavoli), ogni
 * invitato entra nella sua dal telefono e da lì in poi le monete e i punti che vince in qualunque gioco
 * valgono anche per la squadra. Chi conduce può aggiungerne a mano ("il tavolo che urla di più").
 *
 * È la stessa logica dell'app Apple (`PartyTeams.swift`). Thread-safe.
 */
class PartyTeams {
    data class Team(val name: String, val points: Int, val members: Int)

    /** Sfida come la vede la TV; [finished] quando chi conduce l'ha chiusa. */
    data class State(val teams: List<Team>, val finished: Boolean) {
        /** Squadre in testa: più di una se sono pari, nessuna se nessuno ha ancora punti. */
        val leaders: List<Team> get() = teams.filter { it.points > 0 && it.points == teams.maxOf(Team::points) }
    }

    private var names = emptyList<String>()
    private var points = IntArray(0)
    private val members = HashMap<String, Int>()
    private var finished = false

    /** Nuova sfida tra le squadre [names] (da 2 a [MAX_TEAMS], senza ripetizioni); false se non bastano. */
    @Synchronized
    fun start(names: List<String>): Boolean {
        val clean = clean(names)
        if (clean.size < 2) return false
        // Stesse squadre di prima: chi c'era resta al suo posto e si riparte solo dai punti.
        if (clean != this.names) members.clear()
        this.names = clean
        points = IntArray(clean.size)
        finished = false
        return true
    }

    /** Fine della sfida: i punti non cambiano più e i telefoni vedono chi ha vinto. */
    @Synchronized
    fun finish() {
        if (names.isNotEmpty()) finished = true
    }

    @Synchronized
    fun stop() {
        names = emptyList()
        points = IntArray(0)
        members.clear()
        finished = false
    }

    @Synchronized
    fun state(): State? {
        if (names.isEmpty()) return null
        val sizes = members.values.groupingBy { it }.eachCount()
        return State(names.mapIndexed { index, name -> Team(name, points[index], sizes[index] ?: 0) }, finished)
    }

    /** Il telefono [player] entra nella squadra [index]; può cambiare idea, i punti già dati restano dove sono. */
    @Synchronized
    fun join(player: String, index: Int): Boolean {
        if (finished || index !in names.indices || player !in members && members.size >= PartyPlay.MAX_PLAYERS) return false
        members[player] = index
        return true
    }

    /** La squadra di [player]; null se non ne ha scelta una. */
    @Synchronized
    fun sideOf(player: String): Int? = members[player]

    /** Punti vinti da [player] in un gioco: valgono per la sua squadra. */
    @Synchronized
    fun add(player: String, amount: Int) {
        val team = members[player] ?: return
        if (!finished && amount > 0) points[team] += amount
    }

    /** Punti dati a mano dalla TV; mai sotto lo zero. */
    @Synchronized
    fun addToTeam(index: Int, amount: Int) {
        if (!finished && index in points.indices) points[index] = (points[index] + amount).coerceIn(0, MAX_POINTS)
    }

    /** Cosa vede il telefono [player]; null se non c'è una sfida. */
    @Synchronized
    fun phoneJson(player: String): JSONObject? {
        if (names.isEmpty()) return null
        return JSONObject()
            .put("names", JSONArray(names))
            .put("points", JSONArray(points.toList()))
            .put("mine", members[player] ?: -1)
            .put("finished", finished)
    }

    companion object {
        const val MAX_TEAMS = 4
        const val MAX_NAME_LENGTH = 24
        const val MAX_POINTS = 99_999

        /** Nomi di squadra puliti: senza righe vuote, senza ripetizioni, al massimo [MAX_TEAMS]. */
        fun clean(names: List<String>): List<String> =
            names.mapNotNull { GuestSender.clean(it, MAX_NAME_LENGTH) }.distinctBy { it.lowercase() }.take(MAX_TEAMS)
    }
}
