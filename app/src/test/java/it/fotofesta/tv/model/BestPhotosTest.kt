package it.fotofesta.tv.model

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random

class BestPhotosTest {
    private val width = 320
    private val height = 240

    /** Una "foto" con forme a contrasto netto: rettangoli di colori diversi. */
    private fun scene(seed: Int, shift: Int = 0): IntArray {
        val random = Random(seed)
        val pixels = IntArray(width * height) { 0xFF808080.toInt() }
        repeat(160) {
            val left = random.nextInt(-20, width)
            val top = random.nextInt(-20, height)
            val right = left + random.nextInt(8, 60)
            val bottom = top + random.nextInt(8, 60)
            val color = 0xFF000000.toInt() or random.nextInt(0x1000000)
            for (y in top.coerceAtLeast(0) until bottom.coerceAtMost(height)) {
                for (x in (left + shift).coerceAtLeast(0) until (right + shift).coerceAtMost(width)) pixels[y * width + x] = color
            }
        }
        return pixels
    }

    /** Sfocatura: media su un quadrato, ripetuta. In orizzontale soltanto è una foto mossa. */
    private fun blur(pixels: IntArray, radius: Int, vertical: Boolean = true): IntArray {
        fun pass(source: IntArray, stepX: Int, stepY: Int) = IntArray(source.size) { at ->
            val x = at % width
            val y = at / width
            val sums = IntArray(3)
            for (offset in -radius..radius) {
                val pixel = source[(y + offset * stepY).coerceIn(0, height - 1) * width + (x + offset * stepX).coerceIn(0, width - 1)]
                for (channel in 0..2) sums[channel] += pixel shr (8 * channel) and 0xFF
            }
            val count = 2 * radius + 1
            0xFF000000.toInt() or (sums[2] / count shl 16) or (sums[1] / count shl 8) or (sums[0] / count)
        }
        var result = pixels
        repeat(2) {
            result = pass(result, 1, 0)
            if (vertical) result = pass(result, 0, 1)
        }
        return result
    }

    private fun shot(id: String, atSeconds: Int, pixels: IntArray, reactions: Int = 0) =
        BestPhotos.Shot(id, atSeconds * 1000L, reactions, BestPhotos.look(pixels, width, height))

    private fun others(count: Int = 6) = List(count) { shot("altra$it", 10_000 + it * 1_000, scene(100 + it)) }

    @Test
    fun blurredAndShakenPhotosAreSkippedSharpOnesStay() {
        val sharp = scene(1)
        val shots = others() + shot("nitida", 0, sharp) + shot("sfocata", 1_000, blur(scene(2), 4)) + shot("mossa", 2_000, blur(scene(3), 7, vertical = false))
        assertEquals(setOf("sfocata", "mossa"), BestPhotos.skipped(shots))
    }

    @Test
    fun aBlurredBackgroundIsNotABlurredPhoto() {
        // Ritratto: nitido solo un quarto della foto, al centro.
        val sharp = scene(4)
        val portrait = blur(sharp, 5).also {
            for (y in height / 4 until height * 3 / 4) for (x in width / 4 until width * 3 / 4) it[y * width + x] = sharp[y * width + x]
        }
        assertTrue(BestPhotos.skipped(others() + shot("ritratto", 0, portrait)).isEmpty())
    }

    @Test
    fun ofABurstOnlyTheBestStays() {
        val burst = listOf(shot("a", 0, scene(5)), shot("b", 2, scene(5, shift = 2)), shot("c", 4, blur(scene(5, shift = 1), 2)))
        val skipped = BestPhotos.skipped(others() + burst)
        assertEquals(2, skipped.size)
        assertTrue("c" in skipped)
        // Con una reazione resta quella votata, anche se meno nitida.
        val voted = listOf(shot("a", 0, scene(5)), shot("b", 2, scene(5, shift = 2)), shot("c", 4, blur(scene(5, shift = 1), 2), reactions = 1))
        assertEquals(setOf("a", "b"), BestPhotos.skipped(others() + voted))
    }

    @Test
    fun theSamePoseMuchLaterIsAnotherPhoto() {
        assertTrue(BestPhotos.skipped(others() + shot("prima", 0, scene(6)) + shot("dopo", 3_600, scene(6))).isEmpty())
    }

    @Test
    fun withFewPhotosNothingIsSkipped() {
        assertTrue(BestPhotos.skipped(listOf(shot("sfocata", 0, blur(scene(7), 4))) + others(4)).isEmpty())
    }

    @Test
    fun plainAndTinyPicturesAreNotJudged() {
        val plain = IntArray(width * height) { 0xFF203040.toInt() }
        assertEquals(null, BestPhotos.look(plain, width, height).sharpness)
        assertEquals(null, BestPhotos.look(IntArray(4) { 0 }, 2, 2).sharpness)
    }

    @Test
    fun theFilmUsesSkippedPhotosOnlyForGuestsWithoutOthers() {
        val photos = listOf("a" to "Giulia", "b" to "Giulia", "c" to "Marco", "d" to "Anna")
            .mapIndexed { index, (id, sender) -> RecapPlan.Photo(id, sender, index * 1000L, 0) }
        assertEquals(setOf("a", "c", "d"), RecapPlan.withoutSkipped(photos, setOf("b", "c")).map { it.id }.toSet())
        assertEquals(3, RecapPlan.withoutSkipped(photos, setOf("a", "b")).size)
        assertEquals(3, RecapPlan.withoutSkipped(photos.take(3), setOf("b")).size)
    }

    @Test
    fun theSlideshowSkipsThemButNeverStops() {
        for (shuffle in listOf(false, true)) {
            val order = PlaybackOrder(Random(3))
            order.reset(6, shuffle)
            order.skip = { it == 2 || it == 5 }
            var current = 0
            val seen = List(40) { order.next(current).also { next -> current = next } }
            assertEquals(setOf(0, 1, 3, 4), seen.toSet())
            order.peekNext(current)?.let { assertEquals(it, order.next(current)) }
            repeat(10) { current = order.previous(current); assertTrue(current != 2 && current != 5) }
            order.skip = { true }
            assertTrue(order.next(0) in 0..5)
        }
    }
}
