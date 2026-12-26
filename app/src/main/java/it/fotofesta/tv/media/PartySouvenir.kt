package it.fotofesta.tv.media

import android.content.Context
import android.graphics.Bitmap
import android.util.Log
import it.fotofesta.tv.guests.CameraPhoto
import it.fotofesta.tv.model.SouvenirPlan
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/**
 * Fumetto o copertina di rivista della festa: uno alla volta, in memoria e mai su disco. La versione di
 * prima resta sullo schermo e sui telefoni finché la nuova non è pronta.
 */
class PartySouvenir(private val context: Context) {
    enum class Problem { DRAWING, PHOTO_REMOVED }

    class Ready(val kind: SouvenirPlan.Kind, val picture: Bitmap, val jpeg: ByteArray, val page: SouvenirArtist.Page)

    data class State(val ready: Ready? = null, val working: Boolean = false, val problem: Problem? = null)

    private val _state = MutableStateFlow(State())
    val state = _state.asStateFlow()

    private val worker = Executors.newSingleThreadExecutor { task -> Thread(task, "party-souvenir").apply { isDaemon = true; priority = Thread.NORM_PRIORITY - 1 } }

    /** Cresce a ogni nuova versione o fine festa: il disegno di prima non conta più. */
    private val turn = AtomicInteger()
    private var wanted: SouvenirArtist.Page? = null

    /** L'immagine da mandare ai telefoni. */
    fun image(): ByteArray? = _state.value.ready?.jpeg

    /** Foto della copertina di adesso, per sceglierne un'altra. */
    fun coverPhoto(): String? = (_state.value.ready?.page as? SouvenirArtist.Page.Cover)?.photoId

    /** [read]: byte di una foto della festa; null se nel frattempo è stata tolta. */
    @Synchronized
    fun start(kind: SouvenirPlan.Kind, page: SouvenirArtist.Page, read: (id: String) -> ByteArray?) {
        val mine = turn.incrementAndGet()
        wanted = page
        _state.value = State(_state.value.ready, working = true)
        worker.execute {
            if (turn.get() == mine) finish(mine, make(kind, page, read))
        }
    }

    @Synchronized
    fun clear() {
        turn.incrementAndGet()
        wanted = null
        _state.value = State()
    }

    /** Chi toglie una foto la toglie anche da qui: la pagina che la usa si cancella e va rifatta. */
    @Synchronized
    fun keepOnly(photoIds: Set<String>) {
        val used = wanted?.photoIds.orEmpty() + _state.value.ready?.page?.photoIds.orEmpty()
        if (photoIds.containsAll(used)) return
        clear()
        _state.value = State(problem = Problem.PHOTO_REMOVED)
    }

    @Synchronized
    private fun finish(mine: Int, ready: Ready?) {
        if (turn.get() != mine) return
        wanted = null
        _state.value = if (ready != null) State(ready) else State(_state.value.ready, problem = Problem.DRAWING)
    }

    private fun make(kind: SouvenirPlan.Kind, page: SouvenirArtist.Page, read: (String) -> ByteArray?): Ready? = try {
        val picture = SouvenirArtist(context).draw(page) { id -> read(id)?.let { CameraPhoto.decode(it, PHOTO_SIDE) } }
        val jpeg = ByteArrayOutputStream().also { picture.compress(Bitmap.CompressFormat.JPEG, QUALITY, it) }.toByteArray()
        Ready(kind, picture, jpeg, page)
    } catch (error: RuntimeException) {
        Log.w(TAG, "Fumetto o copertina non riusciti", error)
        null
    } catch (error: OutOfMemoryError) {
        Log.w(TAG, "Memoria finita durante il disegno", error)
        null
    }

    private companion object {
        const val TAG = "PartySouvenir"
        const val PHOTO_SIDE = 1600
        const val QUALITY = 90
    }
}
