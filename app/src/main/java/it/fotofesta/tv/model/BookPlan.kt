package it.fotofesta.tv.model

/**
 * Fotolibro della festa: quali foto entrano, come si dividono tra le pagine e dove stanno, con le
 * dediche in mezzo. A disegnarlo pensa `BookArtist`, a scrivere il PDF `PdfBook`. Le misure sono in punti
 * di una pagina A4 orizzontale a circa 212 per pollice. Senza Android, come `BookPlan.swift`.
 */
object BookPlan {
    const val WIDTH = 2480
    const val HEIGHT = 1754
    const val MIN_PHOTOS = 4
    const val MAX_PHOTOS = 150
    const val MAX_QUOTES = 36

    /** Quanto si può tagliare di una foto per riempire il suo spazio; oltre, resta del bianco intorno. */
    const val MAX_CROP = .18f

    /** Spazio sotto le foto per la didascalia vincente e per chi le ha mandate. */
    const val CAPTION_STRIP = 140
    const val SENDER_STRIP = 58

    private const val SIDE = 130f
    private const val TOP = 110f
    private const val BOTTOM = 130f
    private const val GUTTER = 44f
    private const val QUOTES_PER_PAGE = 6
    private const val QUOTES_TOP = 330f

    /** [ratio]: larghezza diviso altezza, a foto dritta. */
    data class Photo(val id: String, val sender: String?, val atMillis: Long, val reactions: Int, val ratio: Float, val caption: String? = null)

    data class Quote(val id: String, val text: String, val name: String?)

    data class Box(val left: Float, val top: Float, val width: Float, val height: Float) {
        val right get() = left + width
        val bottom get() = top + height
    }

    data class Print(val photo: Photo, val box: Box)

    sealed interface Page {
        data class Cover(val photo: Photo) : Page
        data class Photos(val prints: List<Print>) : Page
        data class Quotes(val quotes: List<Quote>) : Page
        /** Righe vuote per le firme: c'è solo se serve a rendere pari le pagine, per la stampa fronte e retro. */
        data object Signatures : Page
        data object Thanks : Page
    }

    /** Disposizione di una pagina: gli spazi, da 0 a 1, dentro i margini. */
    private class Template(vararg val slots: Box)

    private val templates = listOf(
        Template(Box(0f, 0f, 1f, 1f)),
        Template(Box(0f, 0f, .5f, 1f), Box(.5f, 0f, .5f, 1f)),
        Template(Box(0f, 0f, .6f, 1f), Box(.6f, 0f, .4f, 1f)),
        Template(Box(0f, 0f, .4f, 1f), Box(.4f, 0f, .6f, 1f)),
        Template(Box(0f, 0f, .6f, 1f), Box(.6f, 0f, .4f, .5f), Box(.6f, .5f, .4f, .5f)),
        Template(Box(0f, 0f, .4f, .5f), Box(0f, .5f, .4f, .5f), Box(.4f, 0f, .6f, 1f)),
        Template(Box(0f, 0f, 1 / 3f, 1f), Box(1 / 3f, 0f, 1 / 3f, 1f), Box(2 / 3f, 0f, 1 / 3f, 1f)),
        Template(Box(0f, 0f, .5f, .5f), Box(.5f, 0f, .5f, .5f), Box(0f, .5f, .5f, .5f), Box(.5f, .5f, .5f, .5f)),
        Template(Box(0f, 0f, .64f, 1f), Box(.64f, 0f, .36f, 1 / 3f), Box(.64f, 1 / 3f, .36f, 1 / 3f), Box(.64f, 2 / 3f, .36f, 1 / 3f)),
    )
    private const val MAX_PER_PAGE = 4

    /**
     * Le pagine del libro, sempre in numero pari: copertina, foto in ordine di arrivo con le pagine delle
     * dediche in mezzo, ringraziamenti. Vuoto se le foto sono meno di [MIN_PHOTOS].
     */
    fun pages(photos: List<Photo>, quotes: List<Quote>): List<Page> {
        val chosen = choose(photos)
        if (chosen.size < MIN_PHOTOS) return emptyList()
        val inside = layOut(chosen).toMutableList<Page>()
        val chunks = chunks(quotes.takeLast(MAX_QUOTES))
        val gaps = chunks.size + 1
        // Dall'ultima alla prima, così i posti di prima non si spostano.
        val pictures = inside.size
        chunks.indices.reversed().forEach { index -> inside.add(((index + 1) * pictures + gaps - 1) / gaps, Page.Quotes(chunks[index])) }
        if (inside.size % 2 != 0) inside.add(Page.Signatures)
        return listOf(Page.Cover(cover(chosen))) + inside + Page.Thanks
    }

    /** Se sono troppe restano le più amate e quelle con una didascalia; le altre a distanze regolari. */
    private fun choose(photos: List<Photo>): List<Photo> {
        val sorted = photos.sortedBy { it.atMillis }
        if (sorted.size <= MAX_PHOTOS) return sorted
        val loved = sorted.filter { it.reactions > 0 || !it.caption.isNullOrBlank() }
            .sortedByDescending { it.reactions + if (it.caption.isNullOrBlank()) 0 else 1000 }.take(MAX_PHOTOS).mapTo(HashSet()) { it.id }
        val others = sorted.filter { it.id !in loved }
        val room = MAX_PHOTOS - loved.size
        repeat(room) { loved += others[it * others.size / room].id }
        return sorted.filter { it.id in loved }
    }

    /** La più amata; a pari merito quella che si taglia meno nel riquadro quasi quadrato della copertina. */
    private fun cover(photos: List<Photo>): Photo = photos.minWith(compareBy({ -it.reactions }, { maxOf(it.ratio / .85f, .85f / it.ratio) }))

    private class Laid(val prints: List<Print>, val cost: Float)

    /** Divide le foto in pagine da una a quattro: il meno bianco e il meno taglio, senza ripetere la stessa disposizione. */
    private fun layOut(photos: List<Photo>): List<Page.Photos> {
        val stars = photos.filter { it.reactions >= 2 }.sortedByDescending { it.reactions }.take(maxOf(1, photos.size / 8)).mapTo(HashSet()) { it.id }
        // Con poche foto ne va meno per pagina, così il libro non è troppo sottile.
        val pageCost = when {
            photos.size <= 12 -> .12f
            photos.size <= 40 -> .35f
            else -> .6f
        }
        val best = Array(photos.size + 1) { FloatArray(templates.size) { Float.MAX_VALUE } }
        val from = Array(photos.size + 1) { arrayOfNulls<Pair<Int, Laid>>(templates.size) }
        for (end in 1..photos.size) {
            templates.forEachIndexed { index, template ->
                val start = end - template.slots.size
                if (start < 0) return@forEachIndexed
                var before = 0f
                var previous = -1
                if (start > 0) {
                    before = Float.MAX_VALUE
                    for (other in templates.indices) {
                        if (best[start][other] == Float.MAX_VALUE) continue
                        val cost = best[start][other] + if (other == index) .14f else 0f
                        if (cost < before) { before = cost; previous = other }
                    }
                    if (previous < 0) return@forEachIndexed
                }
                val laid = arrange(photos.subList(start, end), template, stars, alone = pageCost + .4f)
                best[end][index] = before + laid.cost + pageCost
                from[end][index] = previous to laid
            }
        }
        val pages = ArrayDeque<Page.Photos>()
        var end = photos.size
        var index = templates.indices.minBy { best[end][it] }
        while (end > 0) {
            val (previous, laid) = from[end][index]!!
            pages.addFirst(Page.Photos(laid.prints))
            end -= templates[index].slots.size
            index = previous
        }
        return pages
    }

    /** Il modo migliore di mettere [photos] negli spazi: a parità restano nell'ordine di arrivo. */
    private fun arrange(photos: List<Photo>, template: Template, stars: Set<String>, alone: Float): Laid {
        val strip = when {
            photos.any { !it.caption.isNullOrBlank() } -> CAPTION_STRIP
            photos.any { !it.sender.isNullOrBlank() } -> SENDER_STRIP
            else -> 0
        }
        val area = (WIDTH - SIDE * 2) * (HEIGHT - TOP - BOTTOM)
        val biggest = template.slots.indices.maxBy { template.slots[it].width * template.slots[it].height }
        var best: Laid? = null
        for (order in orders(photos.size)) {
            var used = 0f
            var crop = 0f
            var bonus = 0f
            val prints = order.mapIndexed { slot, index ->
                val photo = photos[index]
                val box = fit(photo.ratio, slot(template.slots[slot]), strip)
                used += box.width * box.height
                val shown = box.width / box.height
                crop += 1 - minOf(shown / photo.ratio, photo.ratio / shown)
                // Le più amate meritano una pagina tutta loro, o almeno lo spazio più grande.
                if (photo.id in stars && slot == biggest) bonus += if (photos.size == 1) alone else .08f
                Print(photo, box)
            }
            val cost = 1 - used / area + crop / photos.size * .7f - bonus
            if (best == null || cost < best.cost - .0001f) best = Laid(prints, cost)
        }
        return best!!
    }

    private val allOrders = (0..MAX_PER_PAGE).map { permutations((0 until it).toList()) }

    private fun orders(count: Int): List<List<Int>> = allOrders[count]

    private fun permutations(items: List<Int>): List<List<Int>> =
        if (items.size <= 1) listOf(items) else items.flatMap { first -> permutations(items - first).map { listOf(first) + it } }

    /** Lo spazio in punti, con mezza canalina dai lati interni. */
    private fun slot(part: Box): Box {
        val width = WIDTH - SIDE * 2
        val height = HEIGHT - TOP - BOTTOM
        val left = part.left * width + if (part.left > .001f) GUTTER / 2 else 0f
        val right = part.right * width - if (part.right < .999f) GUTTER / 2 else 0f
        val top = part.top * height + if (part.top > .001f) GUTTER / 2 else 0f
        val bottom = part.bottom * height - if (part.bottom < .999f) GUTTER / 2 else 0f
        return Box(SIDE + left, TOP + top, right - left, bottom - top)
    }

    /** La foto nello spazio, al centro con la sua didascalia: tagliata al più di [MAX_CROP]. */
    private fun fit(ratio: Float, slot: Box, strip: Int): Box {
        val room = slot.height - strip
        val space = slot.width / room
        val shown = if (ratio > space) maxOf(space, ratio * (1 - MAX_CROP)) else minOf(space, ratio / (1 - MAX_CROP))
        val width = if (shown >= space) slot.width else room * shown
        val height = if (shown >= space) slot.width / shown else room
        return Box(slot.left + (slot.width - width) / 2, slot.top + (room - height) / 2, width, height)
    }

    /** Al più sei dediche per pagina, divise bene: sette fanno quattro e tre, non sei e una. */
    private fun chunks(quotes: List<Quote>): List<List<Quote>> {
        val pages = (quotes.size + QUOTES_PER_PAGE - 1) / QUOTES_PER_PAGE
        return (0 until pages).map { quotes.subList(it * quotes.size / pages, (it + 1) * quotes.size / pages) }
    }

    /** Dove stanno [count] dediche nella loro pagina, sotto il titolo. */
    fun quoteBoxes(count: Int): List<Box> {
        val columns = if (count <= 2) 1 else 2
        val rows = (count + columns - 1) / columns
        val width = (WIDTH - SIDE * 2 - GUTTER * (columns - 1)) / columns
        val height = (HEIGHT - QUOTES_TOP - BOTTOM - GUTTER * (rows - 1)) / rows
        return List(count) { index ->
            val row = index / columns
            // L'ultima, se è sola nella sua riga, la occupa tutta.
            val alone = columns == 2 && index == count - 1 && count % 2 != 0
            Box(SIDE + (index % columns) * (width + GUTTER), QUOTES_TOP + row * (height + GUTTER), if (alone) WIDTH - SIDE * 2 else width, height)
        }
    }
}
