package it.fotofesta.tv.guests

import it.fotofesta.tv.model.BestPhotos
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.util.concurrent.Executors

/**
 * Esamina in sottofondo le foto degli invitati e dice quali lo slideshow può saltare (sfocate o quasi
 * uguali). Non cancella niente: le foto restano nella festa, nell'album e nei giochi.
 */
class PhotoCurator(private val read: (String) -> ByteArray?) {
    private val _skipped = MutableStateFlow<Set<String>>(emptySet())

    /** Identificativi delle foto da saltare. */
    val skipped = _skipped.asStateFlow()

    // Un thread solo, dopo lo schermo e il server: una foto aperta alla volta.
    private val worker = Executors.newSingleThreadExecutor { task ->
        Thread(task, "photo-curator").apply { isDaemon = true; priority = Thread.MIN_PRIORITY }
    }
    /** Usata solo dal thread di lavoro. Il valore nullo ricorda una foto che non si legge. */
    private val looks = HashMap<String, BestPhotos.Look?>()
    @Volatile private var latest: Request? = null

    private class Request(val photos: List<GuestPhotoStore.Photo>, val reactions: (String) -> Int)

    /** Foto approvate di adesso; [reactions] dà le reazioni di una foto. Lista vuota: non si salta niente. */
    fun update(photos: List<GuestPhotoStore.Photo>, reactions: (String) -> Int) {
        val request = Request(photos, reactions)
        latest = request
        worker.execute { examine(request) }
    }

    private fun examine(request: Request) {
        looks.keys.retainAll(request.photos.mapTo(HashSet()) { it.id })
        for (photo in request.photos) {
            // Ne è arrivata una richiesta più nuova: continua quella.
            if (latest !== request) return
            if (photo.id !in looks) looks[photo.id] = read(photo.id)?.let(::look)
        }
        if (latest !== request) return
        _skipped.value = BestPhotos.skipped(
            request.photos.map { BestPhotos.Shot(it.id, it.receivedAtMillis, request.reactions(it.id), looks[it.id]) }
        )
    }

    private fun look(bytes: ByteArray): BestPhotos.Look? {
        val bitmap = CameraPhoto.decode(bytes, BestPhotos.SIDE) ?: return null
        val pixels = IntArray(bitmap.width * bitmap.height)
        bitmap.getPixels(pixels, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height)
        val look = BestPhotos.look(pixels, bitmap.width, bitmap.height)
        bitmap.recycle()
        return look
    }
}
