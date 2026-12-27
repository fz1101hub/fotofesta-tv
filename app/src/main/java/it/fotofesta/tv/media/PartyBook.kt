package it.fotofesta.tv.media

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.util.Log
import it.fotofesta.tv.guests.CameraPhoto
import it.fotofesta.tv.model.BookPlan
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.RandomAccessFile
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/**
 * Fotolibro della festa in PDF: lo impagina in sottofondo, uno alla volta, e lo tiene su disco finché la
 * festa non finisce. Il server lo offre ai telefoni con lo stesso QR della festa.
 */
class PartyBook(private val context: Context) {
    sealed interface State {
        data object None : State
        /** [progress] da 0 a 100. */
        data class Working(val progress: Int) : State
        data class Ready(val file: File, val pages: List<PdfBook.Slice>, val sizeBytes: Long) : State
        data class Failed(val reason: Problem) : State
    }

    enum class Problem { SPACE, DRAWING, PHOTO_REMOVED }

    class Request(
        /** Le proporzioni si misurano qui: quelle date non contano. */
        val photos: List<BookPlan.Photo>,
        val quotes: List<BookPlan.Quote>,
        val words: BookArtist.Words,
        /** Byte di una foto della festa; null se nel frattempo è stata tolta. */
        val read: (id: String) -> ByteArray?,
    )

    private class Stopped : Exception()

    /** Una foto che non si apre: il libro si rifà senza, invece di lasciare un riquadro vuoto. */
    private class Unreadable(val id: String) : Exception()

    private val _state = MutableStateFlow<State>(State.None)
    val state = _state.asStateFlow()

    private val folder = File(context.cacheDir, "book")
    private val worker = Executors.newSingleThreadExecutor { task -> Thread(task, "party-book").apply { isDaemon = true; priority = Thread.NORM_PRIORITY - 1 } }

    /** Cresce a ogni nuovo libro, annullamento o fine festa: quello di prima si ferma e non conta più. */
    private val turn = AtomicInteger()
    private var request: Request? = null

    init {
        // Un libro rimasto da un'app chiusa: lo stato della festa non lo conosce più.
        worker.execute { folder.deleteRecursively() }
    }

    fun file(): File? = (_state.value as? State.Ready)?.file?.takeIf(File::exists)

    /** La pagina [index] in JPEG, dalla copertina in poi; null se il libro non c'è. */
    fun page(index: Int): ByteArray? {
        val ready = _state.value as? State.Ready ?: return null
        val slice = ready.pages.getOrNull(index) ?: return null
        return runCatching {
            RandomAccessFile(ready.file, "r").use { file ->
                file.seek(slice.offset)
                ByteArray(slice.length).also(file::readFully)
            }
        }.getOrNull()
    }

    @Synchronized
    fun start(wanted: Request) {
        val mine = turn.incrementAndGet()
        request = wanted
        _state.value = State.Working(0)
        worker.execute { make(wanted, mine) }
    }

    /** Annulla l'impaginazione in corso, o cancella il libro pronto. */
    @Synchronized
    fun clear() {
        turn.incrementAndGet()
        request = null
        _state.value = State.None
        worker.execute { folder.deleteRecursively() }
    }

    /** Chi toglie una foto o una dedica la toglie anche dal libro: si cancella e va rifatto. */
    @Synchronized
    fun keepOnly(photoIds: Set<String>, quoteIds: Set<String>) {
        val used = request ?: return
        if (used.photos.all { it.id in photoIds } && used.quotes.all { it.id in quoteIds }) return
        clear()
        _state.value = State.Failed(Problem.PHOTO_REMOVED)
    }

    private fun make(wanted: Request, mine: Int) {
        if (turn.get() != mine) return
        folder.deleteRecursively()
        folder.mkdirs()
        val result = try {
            val spoiled = HashSet<String>()
            var book: State? = null
            while (book == null) {
                book = try {
                    write(wanted, spoiled, mine)
                } catch (photo: Unreadable) {
                    spoiled += photo.id
                    null
                }
            }
            book
        } catch (_: Stopped) {
            return
        } catch (error: Exception) {
            Log.w(TAG, "Fotolibro non riuscito", error)
            State.Failed(Problem.DRAWING)
        } catch (error: OutOfMemoryError) {
            Log.w(TAG, "Memoria finita durante il fotolibro", error)
            State.Failed(Problem.DRAWING)
        }
        synchronized(this) {
            // Festa finita o libro annullato proprio ora: il file lo cancella chi ha annullato.
            if (turn.get() == mine) _state.value = result
        }
    }

    private fun write(wanted: Request, spoiled: Set<String>, mine: Int): State {
        val pages = BookPlan.pages(wanted.photos.filter { it.id !in spoiled }.mapNotNull { photo -> wanted.read(photo.id)?.let(::ratio)?.let { photo.copy(ratio = it) } }, wanted.quotes)
        if (pages.isEmpty()) return State.Failed(Problem.DRAWING)
        if (folder.usableSpace < pages.size * PAGE_BYTES + FREE_MARGIN) return State.Failed(Problem.SPACE)
        val file = File(folder, "book.pdf")
        val artist = BookArtist(context, wanted.words)
        val picture = Bitmap.createBitmap(BookPlan.WIDTH, BookPlan.HEIGHT, Bitmap.Config.ARGB_8888)
        val slices = file.outputStream().buffered().use { output ->
            val book = PdfBook(output, wanted.words.title)
            val jpeg = ByteArrayOutputStream(PAGE_BYTES.toInt())
            pages.forEachIndexed { index, page ->
                if (!advance(index * 100 / pages.size, mine)) throw Stopped()
                artist.draw(Canvas(picture), page, index + 1) { id -> wanted.read(id)?.let { CameraPhoto.decode(it, PHOTO_SIDE) } ?: throw Unreadable(id) }
                jpeg.reset()
                picture.compress(Bitmap.CompressFormat.JPEG, QUALITY, jpeg)
                book.page(jpeg.toByteArray(), BookPlan.WIDTH, BookPlan.HEIGHT)
            }
            book.finish()
            book.pages
        }
        picture.recycle()
        return State.Ready(file, slices, file.length())
    }

    @Synchronized
    private fun advance(percent: Int, mine: Int): Boolean {
        if (turn.get() != mine) return false
        if ((_state.value as? State.Working)?.progress != percent) _state.value = State.Working(percent)
        return true
    }

    /** Larghezza diviso altezza, a foto dritta, senza aprirla. */
    private fun ratio(bytes: ByteArray): Float? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        val ratio = bounds.outWidth.toFloat() / bounds.outHeight
        return if (CameraPhoto.isSideways(bytes)) 1 / ratio else ratio
    }

    private companion object {
        const val TAG = "PartyBook"
        const val PHOTO_SIDE = 2000
        const val QUALITY = 88
        const val PAGE_BYTES = 1_500_000L
        const val FREE_MARGIN = 60L * 1024 * 1024
    }
}
