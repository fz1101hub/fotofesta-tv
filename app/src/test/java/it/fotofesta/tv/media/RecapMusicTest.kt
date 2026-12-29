package it.fotofesta.tv.media

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

class RecapMusicTest {
    private fun render(millis: Int, rate: Int = 22_050): ShortArray {
        val music = RecapMusic(millis, rate)
        return (0 until music.bars).flatMap { music.bar(it).asList() }.toShortArray()
    }

    @Test
    fun lastsAsLongAsTheFilmStartsAndEndsInSilenceAndDoesNotClip() {
        val samples = render(31_700)
        assertEquals(31_700L * 22_050 / 1000, samples.size.toLong())
        assertTrue(abs(samples.first().toInt()) < 100)
        assertTrue(abs(samples.last().toInt()) < 100)
        val peak = samples.maxOf { abs(it.toInt()) }
        assertTrue("$peak", peak in 6_000..32_000)
    }

    @Test
    fun noClicksBetweenBars() {
        val samples = render(20_000)
        // Uno scatto nell'onda si sente come un clic: il salto più grande resta vicino a quello di una nota.
        val jump = (1 until samples.size).maxOf { abs(samples[it] - samples[it - 1]) }
        assertTrue("$jump", jump < 6_000)
    }
}
