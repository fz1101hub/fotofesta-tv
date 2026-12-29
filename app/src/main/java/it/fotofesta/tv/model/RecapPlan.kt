package it.fotofesta.tv.model

/**
 * Scaletta del video ricordo: quali foto e quali dediche entrano nel filmato, in che ordine e per
 * quanto. Senza Android, come `RecapPlan.swift`: le due app montano lo stesso video.
 */
object RecapPlan {
    data class Photo(val id: String, val sender: String?, val atMillis: Long, val reactions: Int)

    data class Quote(val id: String, val text: String, val name: String?)

    sealed interface Scene {
        val millis: Int
    }

    data object Title : Scene {
        override val millis = TITLE_MS
    }

    data class Picture(val photo: Photo) : Scene {
        override val millis = PICTURE_MS
    }

    data class Dedication(val quote: Quote) : Scene {
        override val millis = QUOTE_MS
    }

    data class Thanks(val names: List<String>) : Scene {
        override val millis = THANKS_MS
    }

    /** Durata al massimo: con poche foto il video è più corto. */
    enum class Length(val seconds: Int, val quotes: Int) { SHORT(60, 3), LONG(120, 6) }

    const val MIN_PHOTOS = 3
    private const val TITLE_MS = 3_500
    private const val PICTURE_MS = 2_900
    private const val QUOTE_MS = 4_000
    private const val THANKS_MS = 5_500

    /** Nomi nei ringraziamenti: di più non si leggerebbero. */
    private const val MAX_NAMES = 40

    /** [skipped]: foto sfocate o doppie, usate solo per chi non ne ha mandate altre. */
    fun scenes(photos: List<Photo>, quotes: List<Quote>, names: List<String>, length: Length, skipped: Set<String> = emptySet()): List<Scene> {
        val shownQuotes = spread(quotes, length.quotes)
        val room = length.seconds * 1000 - TITLE_MS - THANKS_MS - shownQuotes.size * QUOTE_MS
        val shownPhotos = choose(withoutSkipped(photos, skipped), (room / PICTURE_MS).coerceAtLeast(1))
        val scenes = mutableListOf<Scene>(Title)
        // Le dediche stanno fra le foto, a distanze uguali: mai due di fila, mai all'inizio.
        val every = shownPhotos.size.toFloat() / (shownQuotes.size + 1)
        var nextQuote = 0
        shownPhotos.forEachIndexed { index, photo ->
            scenes += Picture(photo)
            if (nextQuote < shownQuotes.size && index + 1 >= every * (nextQuote + 1) && index < shownPhotos.lastIndex) {
                scenes += Dedication(shownQuotes[nextQuote++])
            }
        }
        scenes += Thanks(names.map(String::trim).filter(String::isNotEmpty).distinctBy(String::lowercase).take(MAX_NAMES))
        return scenes
    }

    fun millis(scenes: List<Scene>): Int = scenes.sumOf { it.millis }

    internal fun withoutSkipped(photos: List<Photo>, skipped: Set<String>): List<Photo> {
        val good = photos.filterNot { it.id in skipped }
        val present = good.mapNotNullTo(HashSet()) { person(it) }
        val only = photos.filter { photo -> photo.id in skipped && person(photo)?.let(present::add) == true }
        return (good + only).takeIf { it.size >= MIN_PHOTOS } ?: photos
    }

    /**
     * Le foto del video, in ordine di arrivo: prima le più votate (al massimo due terzi dei posti),
     * poi almeno una per ogni invitato che ancora non c'è, poi le altre a distanze uguali.
     */
    internal fun choose(photos: List<Photo>, room: Int): List<Photo> {
        val ordered = photos.sortedWith(compareBy<Photo> { it.atMillis }.thenBy { it.id })
        if (ordered.size <= room) return ordered
        val chosen = LinkedHashSet<Photo>()
        chosen += ordered.filter { it.reactions > 0 }.sortedByDescending { it.reactions }.take((room * 2 / 3).coerceAtLeast(1))
        val present = chosen.mapNotNullTo(HashSet()) { person(it) }
        val newcomers = ordered.filter { photo -> person(photo)?.let(present::add) == true }
        chosen += spread(newcomers, room - chosen.size)
        chosen += spread(ordered.filterNot(chosen::contains), room - chosen.size)
        return ordered.filter(chosen::contains)
    }

    private fun person(photo: Photo): String? = photo.sender?.trim()?.lowercase()?.takeIf(String::isNotEmpty)

    /** [count] elementi a distanze uguali, dal primo all'ultimo. */
    internal fun <T> spread(items: List<T>, count: Int): List<T> = when {
        count <= 0 -> emptyList()
        items.size <= count -> items
        count == 1 -> listOf(items[items.size / 2])
        else -> List(count) { items[(it.toLong() * (items.size - 1) / (count - 1)).toInt()] }
    }
}
