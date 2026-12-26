package it.fotofesta.tv.media

import android.content.Context
import android.util.Log
import it.fotofesta.tv.guests.CameraPhoto
import it.fotofesta.tv.model.RecapPlan
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.io.File
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/**
 * Video ricordo della festa: lo monta in sottofondo, uno alla volta, e lo tiene su disco finché la
 * festa non finisce. Il server lo offre ai telefoni con lo stesso QR della festa.
 */
class PartyRecap(private val context: Context) {
    sealed interface State {
        data object None : State
        /** [progress] da 0 a 100. */
        data class Working(val progress: Int) : State
        data class Ready(val file: File, val seconds: Int, val sizeBytes: Long) : State
        data class Failed(val reason: Problem) : State
    }

    enum class Problem { SPACE, ENCODER, PHOTO_REMOVED }

    class Request(
        val scenes: List<RecapPlan.Scene>,
        val title: String,
        val subtitle: String,
        val thanks: String,
        val numbers: String,
        val music: Boolean,
        val still: Boolean,
        /** Byte di una foto della festa; null se nel frattempo è stata tolta. */
        val read: (id: String) -> ByteArray?,
    ) {
        val photoIds = scenes.filterIsInstance<RecapPlan.Picture>().mapTo(HashSet()) { it.photo.id }
        val quoteIds = scenes.filterIsInstance<RecapPlan.Dedication>().mapTo(HashSet()) { it.quote.id }
    }

    private val _state = MutableStateFlow<State>(State.None)
    val state = _state.asStateFlow()

    private val folder = File(context.cacheDir, "recap")
    private val worker = Executors.newSingleThreadExecutor { task -> Thread(task, "party-recap").apply { isDaemon = true; priority = Thread.NORM_PRIORITY - 1 } }

    /** Cresce a ogni nuovo video, annullamento o fine festa: il montaggio di prima si ferma e non conta più. */
    private val turn = AtomicInteger()
    @Volatile private var request: Request? = null

    init {
        // Un video rimasto da un'app chiusa: lo stato della festa non lo conosce più.
        worker.execute { folder.deleteRecursively() }
    }

    fun file(): File? = (_state.value as? State.Ready)?.file?.takeIf(File::exists)

    @Synchronized
    fun start(wanted: Request) {
        val mine = turn.incrementAndGet()
        request = wanted
        _state.value = State.Working(0)
        worker.execute { make(wanted, mine) }
    }

    /** Annulla il montaggio in corso, o cancella il video pronto. */
    @Synchronized
    fun clear() {
        turn.incrementAndGet()
        request = null
        _state.value = State.None
        worker.execute { folder.deleteRecursively() }
    }

    /**
     * Chi toglie una foto o una dedica la toglie anche dal video: se ne usa una che non c'è più, il
     * video si cancella e va rifatto.
     */
    @Synchronized
    fun keepOnly(photoIds: Set<String>, quoteIds: Set<String>) {
        val used = request ?: return
        if (photoIds.containsAll(used.photoIds) && quoteIds.containsAll(used.quoteIds)) return
        clear()
        _state.value = State.Failed(Problem.PHOTO_REMOVED)
    }

    private fun make(wanted: Request, mine: Int) {
        if (turn.get() != mine) return
        folder.deleteRecursively()
        folder.mkdirs()
        val millis = RecapPlan.millis(wanted.scenes)
        if (folder.usableSpace < RecapEncoder.expectedBytes(millis) + FREE_MARGIN) return finish(mine, State.Failed(Problem.SPACE))
        val file = File(folder, "video.mp4")
        val result = try {
            var artist: RecapArtist? = null
            RecapEncoder(file, wanted.scenes.map { it.millis }, wanted.music, wanted.still) { index, width, height ->
                val pencil = artist ?: RecapArtist(context, width, height).also { artist = it }
                draw(pencil, wanted, wanted.scenes[index])
            }.encode { part ->
                val percent = (part * 100).toInt()
                synchronized(this) {
                    if (turn.get() != mine) return@synchronized false
                    if ((_state.value as? State.Working)?.progress != percent) _state.value = State.Working(percent)
                    true
                }
            }
            State.Ready(file, (millis + 500) / 1000, file.length())
        } catch (_: RecapEncoder.Cancelled) {
            return
        } catch (error: Exception) {
            Log.w(TAG, "Video ricordo non riuscito", error)
            State.Failed(Problem.ENCODER)
        } catch (error: OutOfMemoryError) {
            Log.w(TAG, "Memoria finita durante il video ricordo", error)
            State.Failed(Problem.ENCODER)
        }
        finish(mine, result)
    }

    @Synchronized
    private fun finish(mine: Int, result: State) {
        // Festa finita o video annullato proprio ora: il file lo cancella chi ha annullato.
        if (turn.get() == mine) _state.value = result
    }

    private fun draw(artist: RecapArtist, wanted: Request, scene: RecapPlan.Scene): RecapEncoder.Layers = when (scene) {
        RecapPlan.Title -> {
            val first = wanted.scenes.firstNotNullOfOrNull { (it as? RecapPlan.Picture)?.photo?.id }
            artist.title(first?.let { photo(wanted, it) }, wanted.title, wanted.subtitle)
        }
        is RecapPlan.Picture -> photo(wanted, scene.photo.id)?.let { artist.picture(it, scene.photo.sender, scene.photo.reactions) }
            // Foto rovinata: al suo posto il titolo, il video va avanti.
            ?: artist.title(null, wanted.title, wanted.subtitle)
        is RecapPlan.Dedication -> artist.dedication(scene.quote.text, scene.quote.name)
        is RecapPlan.Thanks -> artist.thanks(wanted.thanks, scene.names, wanted.numbers)
    }

    private fun photo(wanted: Request, id: String) = wanted.read(id)?.let { CameraPhoto.decode(it, PHOTO_SIDE) }

    private companion object {
        const val TAG = "PartyRecap"
        const val PHOTO_SIDE = 1280
        const val FREE_MARGIN = 80L * 1024 * 1024
    }
}
