package it.fotofesta.tv.calendar

import it.fotofesta.tv.guests.GuestUploadServer
import it.fotofesta.tv.guests.GuestVideoStore
import it.fotofesta.tv.guests.ImageFormat
import it.fotofesta.tv.network.LocalHttpServer
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.InetAddress
import java.security.MessageDigest

/**
 * Pagina per preparare le caselle dal telefono (`shared/assets/guest/calendar.html`), aperta solo mentre
 * la TV ne mostra il QR:
 * - `GET /?k=KEY`: la pagina;
 * - `GET /state?k=KEY`: nome e caselle, con numero, giorno, dedica e se la foto è stata scelta. Delle
 *   sorprese dice solo che sono sorprese;
 * - `GET /photo?k=KEY&n=3`: la foto scelta per una casella;
 * - `POST /media?k=KEY&n=3&kind=photo|video&id=…&at=…&total=…`: un pezzo del file, al massimo
 *   [CHUNK_BYTES]; con l'ultimo il file va nella casella;
 * - `POST /note?k=KEY&n=3`: la dedica, come testo; vuota la toglie;
 * - `POST /clear?k=KEY&n=3`: la casella torna una sorpresa.
 *
 * Le caselle già aperte non si cambiano più.
 */
class CalendarPageServer(
    private val key: String,
    private val page: () -> String,
    private val title: () -> String,
    private val store: CalendarStore,
    /** Fotogramma di un video appena arrivato, per la griglia; null se non si può. */
    private val poster: (File) -> File? = { null },
    /** Lato lungo a cui il telefono riduce le foto. */
    private val maxSide: Int = 1920,
    /** Una casella è cambiata dal telefono. */
    private val onChange: (Int) -> Unit = {},
    readTimeoutMillis: Int = LocalHttpServer.READ_TIMEOUT_MS,
    deadlineMillis: Long = LocalHttpServer.DEADLINE_MS,
) : LocalHttpServer.Handler {
    private class Upload(val number: Int, val video: Boolean, val total: Long, val file: File) {
        var received = 0L
    }

    private val server = LocalHttpServer("calendar-page", CHUNK_BYTES, this, readTimeoutMillis, deadlineMillis)
    private val uploads = LinkedHashMap<String, Upload>()

    /** Avvia la pagina su [address] e restituisce il suo indirizzo, da mettere nel QR. */
    fun start(address: InetAddress): String = "http://${GuestUploadServer.hostHeader(address, server.start(address))}/?k=$key"

    fun close() {
        server.close()
        synchronized(uploads) {
            uploads.values.forEach { it.file.delete() }
            uploads.clear()
        }
    }

    override fun handle(request: GuestUploadServer.Request, body: LocalHttpServer.Body): LocalHttpServer.Response {
        val candidate = request.query["k"]
        if (candidate == null || !MessageDigest.isEqual(candidate.toByteArray(), key.toByteArray())) {
            return if (request.path == "/") expired(403) else failure(403, "key")
        }
        if (request.path == "/" && request.method == "GET") return LocalHttpServer.Response.html(200, page(), PAGE_POLICY)
        val calendar = store.calendar.value ?: return failure(410, "gone")
        if (request.path == "/state" && request.method == "GET") return LocalHttpServer.Response.json(200, state(calendar))
        val number = request.query["n"]?.toIntOrNull()?.takeIf { calendar.box(it) != null } ?: return failure(404, "box")
        if (request.path == "/photo" && request.method == "GET") return photo(calendar, number)
        if (request.method != "POST") return failure(405, "method")
        val bytes = when (body) {
            is LocalHttpServer.Body.Bytes -> body.bytes
            LocalHttpServer.Body.Missing -> return failure(411, "length")
            LocalHttpServer.Body.TooLarge -> return failure(413, "size")
        }
        // Una casella già aperta non cambia più: quello che c'era si è già visto.
        if (calendar.box(number)?.opened == true) return failure(409, "opened")
        return when (request.path) {
            "/media" -> media(number, request.query, bytes)
            "/note" -> {
                store.setNote(number, bytes.toString(Charsets.UTF_8))
                done(number)
            }
            "/clear" -> {
                store.empty(number)
                done(number)
            }
            else -> failure(404, "path")
        }
    }

    override fun error(status: Int, acceptLanguage: String?): LocalHttpServer.Response = expired(status)

    private fun state(calendar: SurpriseCalendar): String = JSONObject()
        .put("title", title())
        .put("maxSide", maxSide)
        .put("maxVideoBytes", CalendarStore.MAX_VIDEO_BYTES)
        .put("chunk", CHUNK_BYTES)
        .put("boxes", JSONArray().also { all ->
            calendar.boxes.forEach { box ->
                // Le sorprese restano tali anche per chi prepara: qui non si dice se c'è una foto o un video.
                val kind = if (!box.chosen || box.media == null) "surprise" else if (box.media.video) "video" else "photo"
                all.put(
                    JSONObject().put("n", box.number).put("day", calendar.dayOf(box.number).toString()).put("kind", kind)
                        .put("note", box.note.orEmpty()).put("opened", box.opened)
                        .put("picture", box.chosen && box.media?.let(store::picture) != null)
                )
            }
        }).toString()

    private fun photo(calendar: SurpriseCalendar, number: Int): LocalHttpServer.Response {
        val file = calendar.box(number)?.takeIf { it.chosen }?.media?.let(store::picture) ?: return failure(404, "photo")
        val bytes = runCatching { file.readBytes() }.getOrNull() ?: return failure(404, "photo")
        return LocalHttpServer.Response(200, "image/jpeg", bytes)
    }

    private fun media(number: Int, query: Map<String, String>, bytes: ByteArray): LocalHttpServer.Response {
        val video = query["kind"] == "video"
        val total = query["total"]?.toLongOrNull() ?: return failure(400, "total")
        val at = query["at"]?.toLongOrNull() ?: return failure(400, "at")
        val id = query["id"]?.takeIf { it.length in 8..64 && it.all(Char::isLetterOrDigit) } ?: return failure(400, "id")
        if (total <= 0 || total > if (video) CalendarStore.MAX_VIDEO_BYTES else CalendarStore.MAX_PHOTO_BYTES) return failure(413, "size")
        val upload = synchronized(uploads) {
            if (at == 0L) {
                uploads.remove(id)?.file?.delete()
                if (total > store.room()) return failure(507, "full")
                // Un telefono che si ferma a metà lascia il suo pezzo: resta solo per qualche altro invio.
                while (uploads.size >= MAX_UPLOADS) uploads.remove(uploads.keys.first())?.file?.delete()
                uploads[id] = Upload(number, video, total, store.newFile(video))
            }
            uploads[id] ?: return failure(409, "restart")
        }
        synchronized(upload) {
            if (upload.number != number || upload.video != video || upload.total != total) return failure(409, "restart")
            // Un pezzo ripetuto (risposta persa) non si scrive due volte.
            if (at + bytes.size <= upload.received && at > 0) return progress(upload)
            if (at != upload.received || upload.received + bytes.size > total) return failure(409, "restart")
            if (at == 0L && !(if (video) GuestVideoStore.looksLikeVideo(bytes) else ImageFormat.sniff(bytes) != null)) {
                forget(id)
                return failure(415, "format")
            }
            val written = runCatching { java.io.FileOutputStream(upload.file, true).use { it.write(bytes) } }.isSuccess
            if (!written) {
                forget(id)
                return failure(507, "full")
            }
            upload.received += bytes.size
            if (upload.received < total) return progress(upload)
            synchronized(uploads) { uploads.remove(id) }
            if (!store.put(number, upload.file, video, origin = null, chosen = true, poster = if (video) poster(upload.file) else null)) return failure(507, "full")
        }
        return done(number)
    }

    private fun forget(id: String) = synchronized(uploads) { uploads.remove(id)?.file?.delete() }

    private fun progress(upload: Upload) = LocalHttpServer.Response.json(200, """{"status":"more","at":${upload.received}}""")

    private fun done(number: Int): LocalHttpServer.Response {
        onChange(number)
        return LocalHttpServer.Response.json(200, """{"status":"ok"}""")
    }

    private fun failure(status: Int, error: String) = LocalHttpServer.Response.json(status, """{"error":"$error"}""")

    private fun expired(status: Int) = LocalHttpServer.Response.html(status, EXPIRED_PAGE)

    companion object {
        const val PAGE_ASSET = "guest/calendar.html"
        const val CHUNK_BYTES = 1024 * 1024
        private const val MAX_UPLOADS = 3

        /** Come le altre pagine con script, più le foto scelte e le anteprime del telefono. */
        private const val PAGE_POLICY = LocalHttpServer.SCRIPT_PAGE_POLICY + "; img-src 'self' blob: data:; media-src blob:"

        private const val EXPIRED_PAGE = """<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1"><meta name="color-scheme" content="light dark"><title>FotoFesta</title></head>
<body style="font:17px/1.5 system-ui,-apple-system,sans-serif;margin:32px 20px;background:Canvas;color:CanvasText">
<h1 style="font-size:1.4rem">FotoFesta</h1>
<p>Questa pagina è chiusa: inquadra di nuovo il QR sulla TV.</p>
<p>This page is closed: scan the QR code on the TV again.</p>
</body></html>"""
    }
}
