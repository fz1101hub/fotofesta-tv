package it.fotofesta.tv.calendar

import android.content.Context
import android.graphics.Bitmap
import android.graphics.drawable.BitmapDrawable
import android.media.MediaMetadataRetriever
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import coil.imageLoader
import coil.request.CachePolicy
import coil.request.ImageRequest
import coil.request.SuccessResult
import coil.size.Precision
import it.fotofesta.tv.google.GooglePhotosStream
import it.fotofesta.tv.google.GoogleSelectionStore
import it.fotofesta.tv.media.videoUri
import it.fotofesta.tv.model.BestPhotos
import it.fotofesta.tv.model.PhotoItem
import it.fotofesta.tv.model.PhotoRef
import it.fotofesta.tv.model.SourceType
import it.fotofesta.tv.ui.coilModel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.isActive
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.File
import java.io.IOException

/** Riempie le caselle del calendario: copia foto e video dalla raccolta in uso, a caso o scelti. */
class CalendarKeeper(
    private val context: Context,
    val store: CalendarStore,
    private val google: GooglePhotosStream,
    private val selection: GoogleSelectionStore,
    private val sources: DataSource.Factory,
    /** Lato lungo delle copie: quello dello schermo, entro [MAX_SIDE]. */
    screenSide: Int,
) {
    enum class Result { OK, TOO_BIG, FAILED }

    /** Quello che va in una casella: un file copiato, o una foto di Google Foto da non copiare. */
    private class Content(val file: File?, val poster: File? = null, val googleId: String? = null)

    val maxSide = screenSide.coerceIn(1280, MAX_SIDE)

    /** Una casella alla volta: chi ne apre una vuota mentre si pescano le altre aspetta solo il suo turno. */
    private val drawing = Mutex()

    /** Mette una sorpresa in ogni casella vuota, pescando da [items]. False se non ci è riuscito. */
    suspend fun fill(items: List<PhotoItem>): Boolean {
        val calendar = store.calendar.value ?: return false
        val empty = calendar.boxes.filter { it.media == null }.map { it.number }
        val draw = draw(items, calendar)
        for (number in empty) {
            drawing.withLock {
                // Eliminato, o casella riempita nel frattempo (dal telefono, o perché l'hanno aperta).
                val now = store.calendar.value ?: return false
                if (now.box(number)?.let { it.media == null } == true) {
                    val drawn = draw.draw() ?: return false
                    // Non salvata (memoria piena): si riprova quando la casella si apre, non all'infinito.
                    if (!put(number, drawn.item, drawn.content, chosen = false) && store.calendar.value?.box(number)?.media == null) return false
                }
            }
        }
        return true
    }

    /** Mette [item] nella casella [number] per scelta di chi prepara il calendario. */
    suspend fun choose(number: Int, item: PhotoItem): Result {
        val loaded = try {
            load(item, store.room())
        } catch (_: TooBigException) {
            return Result.TOO_BIG
        } ?: return Result.FAILED
        return if (put(number, item, loaded.content, chosen = true)) Result.OK else Result.FAILED
    }

    /**
     * La foto o il video della casella che si sta aprendo, o riguardando. Se non c'è ancora, o non esiste
     * più (file cancellato, selezione di Google Foto scaduta), ne pesca un'altra da [items]. Null se in
     * questo momento non se ne può avere nessuna: la casella resta com'è.
     */
    suspend fun open(number: Int, items: List<PhotoItem>): PhotoItem? {
        val media = store.calendar.value?.box(number)?.media
        if (media == null || gone(media)) {
            drawing.withLock {
                val calendar = store.calendar.value ?: return null
                // Riempita mentre si aspettava il turno?
                if (calendar.box(number)?.media == media) {
                    val drawn = draw(items, calendar).draw() ?: return null
                    if (media != null) store.empty(number)
                    put(number, drawn.item, drawn.content, chosen = false)
                }
            }
        }
        val box = store.calendar.value?.box(number) ?: return null
        // Senza internet una foto di Google Foto non si vede: meglio dirlo che aprire una casella vuota.
        if (box.media?.googleId?.let { reachable(it) } == false) return null
        val item = item(box) ?: return null
        store.open(number)
        return item
    }

    /** La casella come elemento da mostrare a tutto schermo. */
    fun item(box: SurpriseCalendar.Box): PhotoItem? {
        val media = box.media ?: return null
        val ref = store.file(media)?.let { PhotoRef.LocalFile(it.absolutePath) } ?: media.googleId?.let { PhotoRef.GooglePhoto(it) } ?: return null
        return PhotoItem(
            id = "calendar:${media.file ?: media.googleId}",
            title = box.note.orEmpty(),
            ref = ref,
            source = if (media.googleId != null) SourceType.GOOGLE_PHOTOS else SourceType.USB,
            video = media.video,
        )
    }

    /** Immagine della casella aperta per la griglia; null per un video senza fotogramma. */
    fun picture(box: SurpriseCalendar.Box): PhotoItem? {
        val media = box.media ?: return null
        val item = item(box) ?: return null
        if (!media.video) return item
        return store.picture(media)?.let { item.copy(id = item.id + ":poster", ref = PhotoRef.LocalFile(it.absolutePath), video = false) }
    }

    private suspend fun gone(media: SurpriseCalendar.Media): Boolean {
        val id = media.googleId ?: return store.file(media) == null
        if (google.gone.value != null) return true
        return withContext(Dispatchers.IO) { selection.current() }?.items?.none { it.id == id } ?: true
    }

    private suspend fun reachable(mediaId: String): Boolean = try {
        google.access(mediaId)
        true
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (_: Exception) {
        false
    }

    private fun draw(items: List<PhotoItem>, calendar: SurpriseCalendar) = SurpriseDraw(
        items = items,
        used = calendar.boxes.mapNotNullTo(hashSetOf()) { it.media?.origin },
        boxes = calendar.boxes.size,
        // I video pescati non devono finire lo spazio: ne resta sempre per le altre caselle.
        load = { item -> try { load(item, store.room() / 4) } catch (_: TooBigException) { null } },
        discard = { content: Content ->
            content.file?.delete()
            content.poster?.delete()
        },
    )

    private fun put(number: Int, item: PhotoItem, content: Content, chosen: Boolean): Boolean = when {
        content.googleId != null -> store.putGoogle(number, content.googleId, item.video, item.id, chosen)
        content.file != null -> store.put(number, content.file, item.video, item.id, chosen, content.poster)
        else -> false
    }

    private suspend fun load(item: PhotoItem, videoLimit: Long): SurpriseDraw.Loaded<Content>? = withContext(Dispatchers.IO) {
        try {
            val ref = item.ref
            when {
                ref is PhotoRef.GooglePhoto -> {
                    // Le condizioni di Google non permettono di tenerne una copia. Un'occhiata in piccolo per scartare le mosse.
                    if (item.video) {
                        google.access(ref.mediaId)
                        SurpriseDraw.Loaded(item, null, Content(null, googleId = ref.mediaId))
                    } else {
                        val bitmap = bitmap(item, BestPhotos.SIDE) ?: return@withContext null
                        SurpriseDraw.Loaded(item, look(bitmap), Content(null, googleId = ref.mediaId))
                    }
                }
                item.video -> copyVideo(item, minOf(videoLimit, CalendarStore.MAX_VIDEO_BYTES))?.let { SurpriseDraw.Loaded(item, null, Content(it, poster(it))) }
                else -> {
                    val bitmap = bitmap(item, maxSide) ?: return@withContext null
                    val file = store.newFile(video = false)
                    val saved = file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 90, it) }
                    if (!saved || file.length() > store.room()) {
                        file.delete()
                        null
                    } else {
                        SurpriseDraw.Loaded(item, look(bitmap), Content(file))
                    }
                }
            }
        } catch (failure: TooBigException) {
            throw failure
        } catch (failure: CancellationException) {
            throw failure
        } catch (_: Exception) {
            null
        }
    }

    private suspend fun bitmap(item: PhotoItem, side: Int): Bitmap? {
        val request = ImageRequest.Builder(context).data(item.ref.coilModel()).size(side)
            .precision(Precision.INEXACT)
            .allowHardware(false)
            // Solo di passaggio: non deve togliere dalla memoria le foto che servono allo schermo.
            .memoryCachePolicy(CachePolicy.DISABLED)
            .build()
        return ((context.imageLoader.execute(request) as? SuccessResult)?.drawable as? BitmapDrawable)?.bitmap
    }

    private fun look(bitmap: Bitmap): BestPhotos.Look {
        val scale = minOf(1f, BestPhotos.SIDE / maxOf(bitmap.width, bitmap.height).toFloat())
        val small = Bitmap.createScaledBitmap(bitmap, (bitmap.width * scale).toInt().coerceAtLeast(1), (bitmap.height * scale).toInt().coerceAtLeast(1), true)
        val pixels = IntArray(small.width * small.height)
        small.getPixels(pixels, 0, small.width, 0, 0, small.width, small.height)
        return BestPhotos.look(pixels, small.width, small.height)
    }

    /** Copia un video, da dovunque venga, con lo stesso codice che lo legge per riprodurlo. */
    @OptIn(UnstableApi::class)
    private suspend fun copyVideo(item: PhotoItem, limit: Long): File? = withContext(Dispatchers.IO) {
        val source = sources.createDataSource()
        val file = store.newFile(video = true)
        var complete = false
        try {
            val length = source.open(DataSpec(item.ref.videoUri()))
            if (length != C.LENGTH_UNSET.toLong() && length > limit) throw TooBigException()
            file.outputStream().use { output ->
                val buffer = ByteArray(64 * 1024)
                var total = 0L
                while (true) {
                    if (!isActive) throw CancellationException()
                    val read = source.read(buffer, 0, buffer.size)
                    if (read == C.RESULT_END_OF_INPUT) break
                    total += read
                    if (total > limit) throw TooBigException()
                    output.write(buffer, 0, read)
                }
                complete = total > 0
            }
            file.takeIf { complete }
        } finally {
            runCatching { source.close() }
            if (!complete) file.delete()
        }
    }

    /** Un fotogramma di [video], salvato accanto; null se la TV non lo sa leggere. */
    fun poster(video: File): File? = runCatching {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(video.absolutePath)
            val frame = retriever.getFrameAtTime(POSTER_AT_US) ?: retriever.frameAtTime ?: return null
            val scale = minOf(1f, POSTER_SIDE / maxOf(frame.width, frame.height).toFloat())
            val small = Bitmap.createScaledBitmap(frame, (frame.width * scale).toInt().coerceAtLeast(1), (frame.height * scale).toInt().coerceAtLeast(1), true)
            store.newFile(video = false).also { file -> file.outputStream().use { small.compress(Bitmap.CompressFormat.JPEG, 85, it) } }
        } finally {
            retriever.release()
        }
    }.getOrNull()

    private class TooBigException : IOException()

    companion object {
        const val MAX_SIDE = 2560
        private const val POSTER_SIDE = 960f
        private const val POSTER_AT_US = 1_000_000L
    }
}
