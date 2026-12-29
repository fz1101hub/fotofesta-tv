package it.fotofesta.tv.guests

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/** Una festa finita, tenuta sulla TV: foto approvate, dediche e classifiche. */
data class PastParty(
    val id: String,
    /** Nome dato alla festa nella preparazione; vuoto se non ne aveva uno. */
    val name: String,
    val startedAtMillis: Long,
    val endedAtMillis: Long,
    val photos: List<Photo>,
    val messages: List<Message>,
    val photographers: List<Rank>,
    val quiz: List<Rank>,
    val coins: List<Rank>,
) {
    data class Photo(val file: File, val sender: String?, val receivedAtMillis: Long, val reactions: Int)

    data class Message(val text: String, val name: String?)

    data class Rank(val name: String, val points: Int)

    /** Copertina: la foto più amata, altrimenti la prima. */
    val cover: Photo? get() = photos.maxByOrNull { it.reactions }
}

/**
 * Storico delle feste, facoltativo e spento di base: a fine festa le foto approvate, le dediche e le
 * classifiche restano sulla TV, una cartella per festa, finché non le si cancella. Ha un limite di
 * feste e di spazio: per far posto alla nuova se ne va la più vecchia.
 */
class PartyHistory(
    private val root: File,
    private val maxBytes: Long = MAX_BYTES,
    private val freeSpace: () -> Long = { GuestPhotoStore.usableSpaceOf(root) },
) {
    /** Foto della festa che finisce: [read] ne legge i byte solo quando serve. */
    class Shot(val sender: String?, val receivedAtMillis: Long, val reactions: Int, val sizeBytes: Long, val read: () -> ByteArray?)

    private val _parties = MutableStateFlow<List<PastParty>>(emptyList())

    /** Feste passate, dalla più recente. */
    val parties: StateFlow<List<PastParty>> = _parties.asStateFlow()

    @Synchronized
    fun load() {
        // Un salvataggio interrotto (TV spenta) lascia una cartella a metà.
        // Lo stesso vale per una festa senza un indice valido: non si vedrebbe, e le sue foto non si
        // potrebbero più cancellare.
        root.listFiles().orEmpty().filter { it.isDirectory && (it.name.startsWith(PARTIAL) || isBroken(it)) }.forEach { it.deleteRecursively() }
        _parties.value = root.listFiles().orEmpty().filter { it.isDirectory }.mapNotNull(::read).sortedByDescending { it.endedAtMillis }
    }

    /** Conserva la festa appena finita; false se non c'era niente da tenere o non c'è posto. */
    @Synchronized
    fun save(
        name: String,
        startedAtMillis: Long,
        endedAtMillis: Long,
        shots: List<Shot>,
        messages: List<PastParty.Message>,
        quiz: List<PastParty.Rank>,
        coins: List<PastParty.Rank>,
    ): Boolean {
        if (shots.isEmpty() && messages.isEmpty()) return false
        val id = "p$endedAtMillis"
        val partial = File(root, PARTIAL + id)
        partial.deleteRecursively()
        if (!partial.mkdirs()) return false
        // Mai più di un quinto dello spazio libero: la TV deve continuare a funzionare.
        val budget = minOf(maxBytes / 2, freeSpace() / 5)
        var used = 0L
        val saved = runCatching {
            val photos = JSONArray()
            for (index in choose(shots.map { it.reactions })) {
                val shot = shots[index]
                if (used + shot.sizeBytes > budget) continue
                val bytes = shot.read() ?: continue
                val file = "%04d.jpg".format(java.util.Locale.ROOT, index + 1)
                File(partial, file).writeBytes(bytes)
                used += bytes.size
                photos.put(
                    JSONObject().put("file", file).put("sender", shot.sender ?: JSONObject.NULL)
                        .put("at", shot.receivedAtMillis).put("reactions", shot.reactions)
                )
            }
            val dedications = JSONArray()
            messages.takeLast(MAX_MESSAGES).forEach { dedications.put(JSONObject().put("text", it.text).put("name", it.name ?: JSONObject.NULL)) }
            File(partial, INFO).writeText(
                JSONObject().put("name", name).put("started", startedAtMillis).put("ended", endedAtMillis)
                    .put("photos", photos).put("messages", dedications)
                    .put("photographers", ranks(photographers(shots.mapNotNull { it.sender })))
                    .put("quiz", ranks(quiz)).put("coins", ranks(coins)).toString()
            )
            photos.length() > 0 || dedications.length() > 0
        }.getOrDefault(false)
        val target = File(root, id)
        if (!saved || !partial.renameTo(target)) {
            partial.deleteRecursively()
            return false
        }
        load()
        makeRoom()
        return true
    }

    @Synchronized
    fun delete(id: String) {
        _parties.value.firstOrNull { it.id == id }?.let { File(root, it.id).deleteRecursively() }
        load()
    }

    /** Le feste più vecchie lasciano il posto quando sono troppe o pesano troppo. */
    private fun makeRoom() {
        val sizes = _parties.value.associate { party -> party.id to party.photos.sumOf { it.file.length() } }
        var total = 0L
        val old = _parties.value.filterIndexed { index, party ->
            total += sizes.getValue(party.id)
            index > 0 && (index >= MAX_PARTIES || total > maxBytes)
        }
        if (old.isEmpty()) return
        old.forEach { File(root, it.id).deleteRecursively() }
        load()
    }

    /** Un errore di lettura non basta: si butta solo un indice che manca o che non è una festa. */
    private fun isBroken(directory: File): Boolean {
        val info = File(directory, INFO)
        if (!info.exists()) return true
        val text = runCatching { info.readText() }.getOrNull() ?: return false
        return runCatching { JSONObject(text).getLong("ended") }.isFailure
    }

    private fun read(directory: File): PastParty? = runCatching {
        val json = JSONObject(File(directory, INFO).readText())
        PastParty(
            id = directory.name,
            name = json.optString("name"),
            startedAtMillis = json.optLong("started"),
            endedAtMillis = json.getLong("ended"),
            photos = json.objects("photos").mapNotNull { item ->
                // Solo il nome del file: niente percorsi che escono dalla cartella della festa.
                val file = File(directory, File(item.getString("file")).name)
                PastParty.Photo(file, item.text("sender"), item.optLong("at"), item.optInt("reactions")).takeIf { file.isFile }
            },
            messages = json.objects("messages").map { PastParty.Message(it.getString("text"), it.text("name")) },
            photographers = json.ranks("photographers"),
            quiz = json.ranks("quiz"),
            coins = json.ranks("coins"),
        )
    }.getOrNull()

    private fun ranks(all: List<PastParty.Rank>) = JSONArray().also { list ->
        all.take(MAX_RANKS).forEach { list.put(JSONObject().put("name", it.name).put("points", it.points)) }
    }

    private fun JSONObject.objects(key: String): List<JSONObject> =
        optJSONArray(key)?.let { all -> (0 until all.length()).mapNotNull(all::optJSONObject) }.orEmpty()

    private fun JSONObject.ranks(key: String) = objects(key).map { PastParty.Rank(it.getString("name"), it.optInt("points")) }

    private fun JSONObject.text(key: String): String? = if (isNull(key)) null else optString(key).ifEmpty { null }

    companion object {
        const val MAX_PARTIES = 10
        const val MAX_PHOTOS = 300
        const val MAX_MESSAGES = 200
        const val MAX_RANKS = 10
        const val MAX_BYTES = 1024L * 1024 * 1024
        private const val PARTIAL = "tmp-"
        private const val INFO = "party.json"

        /**
         * Quali foto tenere, per posizione e in ordine: tutte se ci stanno in [limit]; altrimenti prima
         * quelle con più reazioni (metà dei posti) e poi le altre prese a distanza regolare nella serata.
         */
        fun choose(reactions: List<Int>, limit: Int = MAX_PHOTOS): List<Int> {
            if (reactions.size <= limit) return reactions.indices.toList()
            val loved = reactions.indices.filter { reactions[it] > 0 }.sortedByDescending { reactions[it] }.take(limit / 2)
            val others = reactions.indices - loved.toSet()
            val places = limit - loved.size
            return (loved + List(places) { others[(it.toLong() * others.size / places).toInt()] }).sorted()
        }

        /** Chi ha mandato più foto, senza badare a maiuscole e spazi; a parità, chi ha cominciato prima. */
        fun photographers(senders: List<String>): List<PastParty.Rank> =
            senders.map { it.trim() }.filter { it.isNotEmpty() }
                .groupBy { it.lowercase(java.util.Locale.ROOT) }.values
                .map { PastParty.Rank(it.first(), it.size) }
                .sortedByDescending { it.points }
                .take(MAX_RANKS)
    }
}
