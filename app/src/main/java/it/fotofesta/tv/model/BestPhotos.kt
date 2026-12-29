package it.fotofesta.tv.model

import kotlin.math.abs
import kotlin.math.min

/**
 * Scelta delle foto migliori degli invitati: riconosce quelle sfocate o mosse e gli scatti quasi
 * uguali, così lo slideshow le salta. Senza Android, come `BestPhotos.swift`.
 *
 * Le soglie sono prudenti: nel dubbio una foto resta. Provate su foto vere, nitide e poi sfocate.
 */
object BestPhotos {
    /** Quello che serve ricordare di una foto: [sharpness] è null se non si può dire. */
    class Look(val sharpness: Float?, val print: Long, val colors: IntArray)

    class Shot(val id: String, val atMillis: Long, val reactions: Int, val look: Look?)

    /** Lato lungo a cui ridurre la foto prima di [look]: la nitidezza dipende dalla misura. */
    const val SIDE = 640

    /** Sotto questo valore la foto è sfocata: le foto nitide stanno sopra 0,8, quelle sfocate sotto 0,3. */
    private const val SHARP = 0.34f
    private const val TILES = 8
    private const val MIN_TEXTURE = 2.0
    private const val PRINT_BITS = 10
    private const val COLOR_STEPS = 12

    /** Scatti quasi uguali solo se arrivano vicini: la stessa posa a due ore di distanza è un'altra foto. */
    private const val BURST_MILLIS = 5 * 60_000L

    /** Se di buone ne restano meno, si mostrano tutte: con poche foto una sfocata è meglio di niente. */
    private const val MIN_LEFT = 5

    /**
     * Foto da saltare. Quelle con almeno una reazione restano sempre: a qualcuno sono piaciute. Di un
     * gruppo di scatti quasi uguali resta la più votata, poi la più nitida.
     */
    fun skipped(shots: List<Shot>): Set<String> {
        val ordered = shots.sortedBy { it.atMillis }
        val skipped = HashSet<String>()
        val groups = ArrayList<MutableList<Shot>>()
        for (shot in ordered) {
            val look = shot.look ?: continue
            val group = groups.lastOrNull { shot.atMillis - it.last().atMillis <= BURST_MILLIS && alike(it.first().look, look) }
            if (group != null) group += shot else groups += mutableListOf(shot)
        }
        for (group in groups) {
            val best = group.maxWith(compareBy<Shot> { it.reactions }.thenBy { it.look?.sharpness ?: SHARP })
            for (shot in group) {
                if (shot.reactions == 0 && (shot !== best || shot.look?.let(::blurred) == true)) skipped += shot.id
            }
        }
        return if (shots.size - skipped.size < MIN_LEFT) emptySet() else skipped
    }

    /** Foto sfocata o mossa. */
    fun blurred(look: Look): Boolean = (look.sharpness ?: SHARP) < SHARP

    /** Due foto quasi uguali. */
    fun alike(a: Look?, b: Look): Boolean {
        if (a == null || java.lang.Long.bitCount(a.print xor b.print) > PRINT_BITS) return false
        return a.colors.indices.sumOf { abs(a.colors[it] - b.colors[it]) } <= COLOR_STEPS * a.colors.size
    }

    /** Esamina una foto già ridotta a [SIDE]: [pixels] in ARGB, riga per riga. */
    fun look(pixels: IntArray, width: Int, height: Int): Look {
        val luma = FloatArray(width * height) {
            val pixel = pixels[it]
            0.299f * (pixel shr 16 and 0xFF) + 0.587f * (pixel shr 8 and 0xFF) + 0.114f * (pixel and 0xFF)
        }
        return Look(sharpness(luma, width, height), print(luma, width, height), colors(pixels, width, height))
    }

    /**
     * Quanto in fretta cambia la luce ai bordi, riquadro per riquadro: energia della derivata seconda
     * su quella della prima, che non dipende da contrasto e luminosità. Conta la direzione peggiore (una
     * foto mossa è nitida solo lungo il movimento) e uno dei riquadri migliori: uno sfondo sfocato
     * apposta non basta a scartarla.
     */
    private fun sharpness(luma: FloatArray, width: Int, height: Int): Float? {
        if (width < TILES * 4 || height < TILES * 4) return null
        val scores = ArrayList<Double>(TILES * TILES)
        for (tileY in 0 until TILES) for (tileX in 0 until TILES) {
            val top = tileY * (height - 2) / TILES
            val bottom = (tileY + 1) * (height - 2) / TILES
            val left = tileX * (width - 2) / TILES
            val right = (tileX + 1) * (width - 2) / TILES
            var firstX = 0.0
            var firstY = 0.0
            var secondX = 0.0
            var secondY = 0.0
            for (y in top until bottom) for (x in left until right) {
                val at = y * width + x
                val dx = luma[at + 1] - luma[at]
                val dy = luma[at + width] - luma[at]
                val ddx = luma[at + 2] - luma[at + 1] - dx
                val ddy = luma[at + 2 * width] - luma[at + width] - dy
                firstX += dx * dx
                firstY += dy * dy
                secondX += ddx * ddx
                secondY += ddy * ddy
            }
            // Un riquadro liscio (cielo, parete) non dice niente.
            if (min(firstX, firstY) >= MIN_TEXTURE * (bottom - top) * (right - left)) scores += min(secondX / firstX, secondY / firstY)
        }
        if (scores.size < 3) return null
        scores.sort()
        return scores[(scores.size * 0.85).toInt()].toFloat()
    }

    /** Impronta di 64 bit: in una griglia di 9×8 medie, se ogni casella è più chiara di quella a sinistra. */
    private fun print(luma: FloatArray, width: Int, height: Int): Long {
        val cells = grid(9, 8, width, height) { luma[it].toDouble() }
        var bits = 0L
        for (y in 0 until 8) for (x in 0 until 8) {
            bits = bits shl 1 or if (cells[y * 9 + x + 1] > cells[y * 9 + x]) 1L else 0L
        }
        return bits
    }

    private fun colors(pixels: IntArray, width: Int, height: Int): IntArray =
        listOf(16, 8, 0).flatMap { shift -> grid(4, 4, width, height) { (pixels[it] shr shift and 0xFF).toDouble() }.map { it.toInt() } }.toIntArray()

    private fun grid(columns: Int, rows: Int, width: Int, height: Int, value: (Int) -> Double): DoubleArray = DoubleArray(columns * rows) { cell ->
        val left = cell % columns * width / columns
        val right = ((cell % columns + 1) * width / columns).coerceAtLeast(left + 1).coerceAtMost(width)
        val top = cell / columns * height / rows
        val bottom = ((cell / columns + 1) * height / rows).coerceAtLeast(top + 1).coerceAtMost(height)
        var sum = 0.0
        for (y in top until bottom) for (x in left until right) sum += value(y * width + x)
        sum / ((bottom - top) * (right - left)).coerceAtLeast(1)
    }
}
