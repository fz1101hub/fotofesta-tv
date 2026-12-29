package it.fotofesta.tv.calendar

import it.fotofesta.tv.model.BestPhotos
import it.fotofesta.tv.model.PhotoItem
import kotlin.random.Random

/**
 * Pesca a caso dalla raccolta le foto e i video per le caselle, uno alla volta con [draw]. Salta le foto
 * mosse e quelle quasi uguali a una già pescata, e non mette troppi video; se così non bastano, le
 * riprende, e se la raccolta è più piccola del calendario ricomincia da capo.
 *
 * [load] legge un elemento (null se non si può) e [discard] butta quello che era stato letto e non serve.
 */
class SurpriseDraw<T>(
    private val items: List<PhotoItem>,
    /** Elementi già nel calendario: si riusano solo quando sono finiti gli altri. */
    used: Set<String>,
    boxes: Int,
    private val random: Random = Random.Default,
    private val load: suspend (PhotoItem) -> Loaded<T>?,
    private val discard: (T) -> Unit = {},
) {
    class Loaded<T>(val item: PhotoItem, /** Null per i video e quando non si può dire. */ val look: BestPhotos.Look?, val content: T)

    private val queue = ArrayDeque(items.filter { it.id !in used }.shuffled(random))
    private val spare = ArrayList<PhotoItem>()
    private val looks = ArrayList<BestPhotos.Look>()
    private var videosLeft = (boxes / 3).coerceAtLeast(1)

    /** Una raccolta di foto tutte mosse o enorme non deve tenere occupata la TV: dopo un po' va bene tutto. */
    private var patience = boxes * 2 + 10

    /** Letture fallite di seguito: con il NAS spento o senza rete non si prova tutta la raccolta. */
    private var failures = 0

    suspend fun draw(): Loaded<T>? {
        next()?.let { return it }
        // Le scartate, poi di nuovo tutta la raccolta.
        patience = 0
        videosLeft = Int.MAX_VALUE
        queue += spare.also { it.shuffle(random) }
        spare.clear()
        next()?.let { return it }
        queue += items.shuffled(random)
        return next()
    }

    private suspend fun next(): Loaded<T>? {
        while (failures < MAX_FAILURES) {
            val item = queue.removeFirstOrNull() ?: return null
            if (item.video && videosLeft == 0) {
                spare += item
                continue
            }
            val loaded = load(item)
            if (loaded == null) {
                failures++
                continue
            }
            failures = 0
            val look = loaded.look
            if (look != null && patience > 0 && (BestPhotos.blurred(look) || looks.any { BestPhotos.alike(it, look) })) {
                patience--
                spare += item
                discard(loaded.content)
                continue
            }
            look?.let(looks::add)
            if (item.video) videosLeft--
            return loaded
        }
        return null
    }

    private companion object {
        const val MAX_FAILURES = 12
    }
}
