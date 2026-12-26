package it.fotofesta.tv.model

import kotlin.random.Random

/**
 * Ricordi da portare a casa: il fumetto della festa e la copertina di rivista. Qui si decide quali foto
 * entrano, in che ordine, dove e con quali parole; a disegnarli pensa `SouvenirArtist`. Senza Android,
 * come `SouvenirPlan.swift`.
 */
object SouvenirPlan {
    enum class Kind { COMIC, COVER }

    /** [caption] è la didascalia vincente della foto, se ne ha una: va nel suo fumetto. */
    data class Photo(val id: String, val sender: String?, val atMillis: Long, val reactions: Int, val caption: String? = null)

    /** Rettangolo nella pagina, da 0 a 1. */
    data class Box(val left: Float, val top: Float, val width: Float, val height: Float)

    /** Una vignetta; il fumetto sta in basso, dove copre meno i visi: a sinistra o a destra ([onRight]). */
    data class Panel(val photoId: String, val box: Box, val balloon: String?, val narration: String?, val onRight: Boolean)

    const val COMIC_WIDTH = 1600
    const val COMIC_HEIGHT = 1200
    const val COVER_WIDTH = 1350
    const val COVER_HEIGHT = 1800
    const val MIN_COMIC = 3
    const val MAX_COMIC = 6
    const val COVER_LINES = 3

    /** Segnaposto del nome di un invitato nei titoli della copertina. */
    const val NAME = "{name}"

    private const val HEADER = 0.135f
    private const val MARGIN = 0.014f
    private const val GUTTER = 0.01f

    private val rows = mapOf(
        3 to listOf(listOf(1f), listOf(.55f, .45f)),
        4 to listOf(listOf(.58f, .42f), listOf(.42f, .58f)),
        5 to listOf(listOf(.55f, .45f), listOf(.33f, .34f, .33f)),
        6 to listOf(listOf(.38f, .31f, .31f), listOf(.31f, .31f, .38f)),
    )

    fun minimum(kind: Kind) = if (kind == Kind.COMIC) MIN_COMIC else 1

    /**
     * Vignette in ordine di arrivo, così il fumetto racconta la serata. Le foto con la didascalia
     * vincente entrano per prime (al massimo tre), poi quelle con più reazioni e un po' di caso: ogni
     * versione è diversa. [narrations]: la prima apre, l'ultima chiude, le altre stanno in mezzo.
     */
    fun comic(photos: List<Photo>, lines: List<String>, narrations: List<String>, skipped: Set<String> = emptySet(), random: Random = Random): List<Panel> {
        val pool = usable(photos, skipped, MIN_COMIC)
        if (pool.size < MIN_COMIC) return emptyList()
        val count = minOf(pool.size, random.nextInt(4, MAX_COMIC + 1))
        val captioned = pool.filter { !it.caption.isNullOrBlank() }.shuffled(random).take(3)
        val others = (pool - captioned.toSet()).map { it to it.reactions + random.nextFloat() * 4 }.sortedByDescending { it.second }.map { it.first }
        val chosen = (captioned + others).take(count).sortedBy { it.atMillis }
        val jokes = lines.filter(String::isNotBlank).shuffled(random).iterator()
        val middle = narrations.drop(1).dropLast(1).shuffled(random).iterator()
        val boxes = boxes(chosen.size)
        return chosen.mapIndexed { index, photo ->
            Panel(
                photoId = photo.id,
                box = boxes[index],
                balloon = photo.caption?.takeIf(String::isNotBlank) ?: if (jokes.hasNext()) jokes.next() else null,
                narration = when {
                    index == 0 -> narrations.firstOrNull()
                    index == chosen.lastIndex -> narrations.lastOrNull()
                    index % 2 == 0 && middle.hasNext() -> middle.next()
                    else -> null
                },
                onRight = index % 2 == 1,
            )
        }
    }

    /** Foto della copertina: una delle cinque più amate, mai la stessa di prima se ce n'è un'altra. */
    fun cover(photos: List<Photo>, previous: String? = null, skipped: Set<String> = emptySet(), random: Random = Random): Photo? {
        val pool = usable(photos, skipped, 1)
        val fresh = pool.filter { it.id != previous }.ifEmpty { pool }
        return fresh.shuffled(random).sortedByDescending { it.reactions }.take(5).randomOrNull(random)
    }

    /** Titoli a lato della copertina: due con un nome vero, se ci sono invitati, e gli altri senza. */
    fun coverLines(named: List<String>, plain: List<String>, names: List<String>, random: Random = Random): List<String> {
        val people = names.map(String::trim).filter(String::isNotEmpty).distinct().shuffled(random)
        val personal = named.shuffled(random).zip(people).take(2).map { (line, name) -> line.replace(NAME, name) }
        return (personal + plain.shuffled(random)).take(COVER_LINES)
    }

    private fun usable(photos: List<Photo>, skipped: Set<String>, minimum: Int): List<Photo> =
        photos.filter { it.id !in skipped }.takeIf { it.size >= minimum } ?: photos

    private fun boxes(count: Int): List<Box> {
        val layout = rows.getValue(count)
        // La pagina è più larga che alta: lo stesso spazio tra le vignette vale di più in altezza.
        val ratio = COMIC_WIDTH.toFloat() / COMIC_HEIGHT
        val gutterY = GUTTER * ratio
        val bottom = 1 - MARGIN * ratio
        val height = (bottom - HEADER - gutterY * (layout.size - 1)) / layout.size
        return layout.flatMapIndexed { row, widths ->
            val space = 1 - 2 * MARGIN - GUTTER * (widths.size - 1)
            var left = MARGIN
            widths.map { share ->
                Box(left, HEADER + row * (height + gutterY), space * share, height).also { left += space * share + GUTTER }
            }
        }
    }
}
