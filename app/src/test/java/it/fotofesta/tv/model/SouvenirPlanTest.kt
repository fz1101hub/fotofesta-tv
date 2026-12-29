package it.fotofesta.tv.model

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random

class SouvenirPlanTest {
    private fun photos(count: Int, caption: (Int) -> String? = { null }) =
        (0 until count).map { SouvenirPlan.Photo("p$it", "Giulia", atMillis = 1_000L * (count - it), reactions = it, caption = caption(it)) }

    private val lines = (1..20).map { "Battuta $it" }
    private val narrations = listOf("Inizio", "Intanto", "Dopo", "Fine")

    @Test
    fun `the comic tells the evening in order, inside the page and without overlaps`() {
        repeat(200) { seed ->
            val pool = photos(3 + seed % 9)
            val panels = SouvenirPlan.comic(pool, lines, narrations, random = Random(seed))
            assertTrue(panels.size in SouvenirPlan.MIN_COMIC..SouvenirPlan.MAX_COMIC)
            assertEquals("ogni foto una volta", panels.size, panels.map { it.photoId }.toSet().size)
            val times = panels.map { panel -> pool.first { it.id == panel.photoId }.atMillis }
            assertEquals(times.sorted(), times)
            assertEquals("ogni battuta una volta", panels.size, panels.mapNotNull { it.balloon }.toSet().size)
            assertEquals("Inizio", panels.first().narration)
            assertEquals("Fine", panels.last().narration)
            panels.forEachIndexed { index, panel ->
                val a = panel.box
                assertTrue(a.left > 0 && a.top > 0.1f && a.left + a.width < 1 && a.top + a.height < 1)
                assertTrue("vignetta troppo stretta", a.width > .25f && a.height > .3f)
                panels.drop(index + 1).map { it.box }.forEach { b ->
                    val apart = a.left + a.width < b.left || b.left + b.width < a.left || a.top + a.height < b.top || b.top + b.height < a.top
                    assertTrue("vignette sovrapposte", apart)
                }
            }
        }
    }

    @Test
    fun `winning captions always enter the comic, in their own balloon`() {
        val pool = photos(30) { if (it == 4) "Chi ha preso la torta?" else if (it == 9) " " else null }
        repeat(50) { seed ->
            val panels = SouvenirPlan.comic(pool, lines, narrations, random = Random(seed))
            assertEquals("Chi ha preso la torta?", panels.single { it.photoId == "p4" }.balloon)
            assertTrue(panels.none { it.balloon.isNullOrBlank() })
        }
        assertTrue("troppo poche foto", SouvenirPlan.comic(photos(2), lines, narrations).isEmpty())
        // Senza battute né narrazioni la pagina resta, solo muta.
        assertTrue(SouvenirPlan.comic(photos(4), emptyList(), emptyList()).all { it.balloon == null && it.narration == null })
    }

    @Test
    fun `blurry photos stay out unless they are needed`() {
        val pool = photos(8)
        repeat(30) { seed ->
            assertTrue(SouvenirPlan.comic(pool, lines, narrations, setOf("p7", "p6"), Random(seed)).none { it.photoId in setOf("p7", "p6") })
            assertFalse(SouvenirPlan.cover(pool, skipped = setOf("p7"), random = Random(seed))!!.id == "p7")
        }
        assertEquals(3, SouvenirPlan.comic(photos(3), lines, narrations, setOf("p0")).size)
    }

    @Test
    fun `the cover changes photo and never uses the same line twice`() {
        val pool = photos(12)
        var previous: String? = null
        repeat(40) { seed ->
            val cover = SouvenirPlan.cover(pool, previous, random = Random(seed))!!
            assertTrue("una delle più amate", cover.reactions >= 6)
            assertFalse(cover.id == previous)
            previous = cover.id
        }
        assertNotNull(SouvenirPlan.cover(photos(1), previous = "p0"))
        assertNull(SouvenirPlan.cover(emptyList()))

        val named = listOf("{name} si racconta", "Il ballo di {name}", "{name}: la verità sulla torta")
        val plain = listOf("Dieci modi per finire il buffet", "Speciale scarpe comode", "L'oroscopo del brindisi")
        val lines = SouvenirPlan.coverLines(named, plain, listOf("Giulia", " ", "Marco", "Giulia"), Random(3))
        assertEquals(SouvenirPlan.COVER_LINES, lines.toSet().size)
        assertEquals("due con un nome", 2, lines.count { "Giulia" in it || "Marco" in it })
        assertTrue(lines.none { SouvenirPlan.NAME in it })
        assertEquals("nessun invitato, nessun nome", plain.toSet(), SouvenirPlan.coverLines(named, plain, emptyList()).toSet())
    }
}
