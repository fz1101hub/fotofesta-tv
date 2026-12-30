package it.fotofesta.tv.calendar

import it.fotofesta.tv.guests.GuestPhotoStore
import it.fotofesta.tv.guests.GuestSender
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.LocalDate

/**
 * Il calendario a sorpresa sulla TV: le caselle in un file JSON e, accanto, una copia delle loro foto e
 * dei loro video. Le copie servono perché tra un mese la chiavetta potrebbe non esserci più, il NAS essere
 * spento o la raccolta in uso un'altra. Solo le foto di Google Foto non si copiano mai: se ne tiene
 * l'identificativo. Resta finché non lo si elimina.
 */
class CalendarStore(
    private val directory: File,
    private val maxBytes: Long = MAX_BYTES,
    private val freeSpace: () -> Long = { GuestPhotoStore.usableSpaceOf(directory) },
) {
    private val _calendar = MutableStateFlow<SurpriseCalendar?>(null)

    val calendar: StateFlow<SurpriseCalendar?> = _calendar.asStateFlow()

    /** Un indice che c'è ma adesso non si legge: non si tocca niente, o un errore di disco cancellerebbe tutto. */
    private var unreadable = false

    @Synchronized
    fun load() {
        val index = File(directory, INDEX)
        val text = if (index.exists()) runCatching { index.readText() }.getOrNull() else ""
        unreadable = text == null
        if (text == null) return
        _calendar.value = runCatching { parse(text) }.getOrNull()
        sweep()
    }

    /** Crea il calendario, o cambia nome, data, numero di caselle e aspetto a quello che c'è. */
    @Synchronized
    fun plan(occasion: CalendarOccasion, title: String, lastDay: LocalDate, count: Int, theme: CalendarTheme? = null) {
        val clean = GuestSender.clean(title, SurpriseCalendar.MAX_TITLE).orEmpty()
        val base = _calendar.value ?: SurpriseCalendar(occasion, clean, lastDay, emptyList())
        store(base.replanned(occasion, clean, lastDay, count, theme))
        sweep()
    }

    /** File nuovo in cui scrivere una foto o un video, da dare poi a [put]. */
    fun newFile(video: Boolean): File {
        directory.mkdirs()
        return File(directory, TEMPORARY + java.util.UUID.randomUUID().toString().take(12) + if (video) ".mp4" else ".jpg")
    }

    /** Spazio che resta per foto e video: mai più di un terzo di quello libero, la TV deve continuare a funzionare. */
    @Synchronized
    fun room(): Long {
        directory.mkdirs()
        val used = directory.listFiles().orEmpty().sumOf { it.length() }
        return minOf(maxBytes - used, freeSpace() / 3).coerceAtLeast(0)
    }

    /**
     * Mette nella casella [number] il file scritto in [file] (da [newFile]), con l'eventuale fotogramma
     * [poster] di un video. Una sorpresa non prende il posto di una foto scelta a mano nel frattempo.
     */
    @Synchronized
    fun put(number: Int, file: File, video: Boolean, origin: String?, chosen: Boolean, poster: File? = null): Boolean {
        if (!accepts(number, chosen)) {
            file.delete()
            poster?.delete()
            return false
        }
        val name = file.name.removePrefix(TEMPORARY)
        if (!file.renameTo(File(directory, name))) {
            file.delete()
            poster?.delete()
            return false
        }
        poster?.renameTo(File(directory, name + POSTER))
        fill(number, SurpriseCalendar.Media(name, null, video, origin), chosen)
        return true
    }

    /** Mette nella casella una foto o un video di Google Foto, senza copiarlo. */
    @Synchronized
    fun putGoogle(number: Int, mediaId: String, video: Boolean, origin: String?, chosen: Boolean): Boolean {
        if (!accepts(number, chosen)) return false
        fill(number, SurpriseCalendar.Media(null, mediaId, video, origin), chosen)
        return true
    }

    private fun accepts(number: Int, chosen: Boolean): Boolean {
        val box = _calendar.value?.box(number) ?: return false
        return chosen || !box.chosen
    }

    private fun fill(number: Int, media: SurpriseCalendar.Media, chosen: Boolean) {
        change(number) { it.copy(media = media, chosen = chosen) }
        sweep()
    }

    @Synchronized
    fun setNote(number: Int, note: String?) = change(number) { it.copy(note = GuestSender.clean(note, SurpriseCalendar.MAX_NOTE)) }

    /** La casella torna una sorpresa: quello che c'era se ne va. */
    @Synchronized
    fun empty(number: Int) {
        change(number) { it.copy(media = null, chosen = false) }
        sweep()
    }

    @Synchronized
    fun open(number: Int) = change(number) { it.copy(opened = true) }

    /** Svuota le caselle a sorpresa ancora chiuse, per pescare di nuovo. */
    @Synchronized
    fun emptySurprises() {
        val current = _calendar.value ?: return
        store(current.copy(boxes = current.boxes.map { if (it.opened || it.chosen) it else it.copy(media = null) }))
        sweep()
    }

    @Synchronized
    fun delete() {
        directory.deleteRecursively()
        unreadable = false
        _calendar.value = null
    }

    /** Il file di una casella; null se è di Google Foto o se non c'è più. */
    fun file(media: SurpriseCalendar.Media): File? = media.file?.let { File(directory, it) }?.takeIf { it.isFile }

    /** Un'immagine della casella per la griglia: la foto, o un fotogramma del video. */
    fun picture(media: SurpriseCalendar.Media): File? =
        if (media.video) media.file?.let { File(directory, it + POSTER) }?.takeIf { it.isFile } else file(media)

    private fun change(number: Int, edit: (SurpriseCalendar.Box) -> SurpriseCalendar.Box) {
        val current = _calendar.value ?: return
        store(current.copy(boxes = current.boxes.map { if (it.number == number) edit(it) else it }))
    }

    private fun store(calendar: SurpriseCalendar) {
        if (unreadable) return
        _calendar.value = calendar
        // Prima un file a parte e poi il cambio di nome: spegnendo la TV a metà resta quello di prima.
        runCatching {
            directory.mkdirs()
            val temporary = File(directory, "$INDEX.new")
            temporary.writeText(json(calendar))
            if (!temporary.renameTo(File(directory, INDEX))) temporary.delete()
        }
    }

    /** Cancella i file che nessuna casella usa più; quelli in scrittura solo se sono rimasti lì da tempo. */
    private fun sweep() {
        val used = _calendar.value?.boxes.orEmpty().mapNotNull { it.media?.file }.flatMapTo(hashSetOf(INDEX)) { listOf(it, it + POSTER) }
        val old = System.currentTimeMillis() - TEMPORARY_LIFE_MS
        directory.listFiles().orEmpty().forEach { file ->
            if (file.name in used) return@forEach
            if (!file.name.startsWith(TEMPORARY) || file.lastModified() < old) file.delete()
        }
    }

    private fun json(calendar: SurpriseCalendar): String = JSONObject()
        .put("occasion", calendar.occasion.name)
        .put("title", calendar.title)
        .put("last", calendar.lastDay.toString())
        .also { json -> calendar.theme?.let { json.put("theme", it.name) } }
        .put("boxes", JSONArray().also { all ->
            calendar.boxes.forEach { box ->
                val item = JSONObject().put("opened", box.opened).put("chosen", box.chosen)
                box.note?.let { item.put("note", it) }
                box.media?.let { media ->
                    media.file?.let { item.put("file", it) }
                    media.googleId?.let { item.put("google", it) }
                    media.origin?.let { item.put("origin", it) }
                    item.put("video", media.video)
                }
                all.put(item)
            }
        }).toString()

    private fun parse(text: String): SurpriseCalendar? {
        if (text.isEmpty()) return null
        val json = JSONObject(text)
        val boxes = json.getJSONArray("boxes")
        if (boxes.length() !in 1..SurpriseCalendar.MAX_BOXES) return null
        return SurpriseCalendar(
            occasion = CalendarOccasion.entries.firstOrNull { it.name == json.optString("occasion") } ?: CalendarOccasion.OTHER,
            title = json.optString("title"),
            lastDay = LocalDate.parse(json.getString("last")),
            boxes = List(boxes.length()) { index ->
                val item = boxes.getJSONObject(index)
                // Solo il nome del file: niente percorsi che escono dalla cartella.
                val file = item.optString("file").ifEmpty { null }?.let { File(it).name }
                val google = item.optString("google").ifEmpty { null }
                SurpriseCalendar.Box(
                    number = index + 1,
                    media = if (file == null && google == null) null else SurpriseCalendar.Media(file, google, item.optBoolean("video"), item.optString("origin").ifEmpty { null }),
                    note = item.optString("note").ifEmpty { null },
                    chosen = item.optBoolean("chosen"),
                    opened = item.optBoolean("opened"),
                )
            },
            theme = CalendarTheme.entries.firstOrNull { it.name == json.optString("theme") },
        )
    }

    companion object {
        const val MAX_BYTES = 1024L * 1024 * 1024
        const val MAX_VIDEO_BYTES = 150L * 1024 * 1024
        const val MAX_PHOTO_BYTES = 12L * 1024 * 1024
        private const val INDEX = "calendar.json"
        private const val POSTER = ".poster.jpg"
        private const val TEMPORARY = "new-"
        private const val TEMPORARY_LIFE_MS = 6 * 3600_000L
    }
}
