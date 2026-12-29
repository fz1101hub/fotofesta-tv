package it.fotofesta.tv.model

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random

/** Fotolibro: le stesse regole di `BookPlanTests.swift`. */
class BookPlanTest {
    private val ratios = listOf(4 / 3f, 3 / 4f, 16 / 9f, 9 / 16f, 1f)

    private fun photos(count: Int, seed: Int = 1, reactions: (Int) -> Int = { 0 }): List<BookPlan.Photo> {
        val random = Random(seed)
        return List(count) { BookPlan.Photo("p$it", if (it % 3 == 0) null else "Giulia", it * 1000L, reactions(it), ratios[random.nextInt(ratios.size)], if (it % 7 == 3) "Didascalia $it" else null) }
    }

    private fun quotes(count: Int) = List(count) { BookPlan.Quote("q$it", "Dedica $it", null) }

    private fun prints(pages: List<BookPlan.Page>) = pages.filterIsInstance<BookPlan.Page.Photos>().flatMap { it.prints }

    @Test
    fun everyPhotoAppearsOnceInOrderInsideThePageAndWithoutOverlaps() {
        for (count in 4..60) {
            val pool = photos(count, seed = count)
            val pages = BookPlan.pages(pool.shuffled(Random(count)), quotes(count % 14))
            assertEquals(0, pages.size % 2)
            assertTrue(pages.first() is BookPlan.Page.Cover)
            assertEquals(BookPlan.Page.Thanks, pages.last())
            assertEquals(pool.map { it.id }.toSet(), prints(pages).map { it.photo.id }.toSet())
            assertEquals(count, prints(pages).size)
            var latest = -1L
            for (page in pages.filterIsInstance<BookPlan.Page.Photos>()) {
                assertTrue(page.prints.minOf { it.photo.atMillis } > latest)
                latest = page.prints.maxOf { it.photo.atMillis }
                assertTrue(page.prints.size <= 4)
                val strip = if (page.prints.any { it.photo.caption != null }) BookPlan.CAPTION_STRIP else if (page.prints.any { it.photo.sender != null }) BookPlan.SENDER_STRIP else 0
                page.prints.forEachIndexed { index, print ->
                    val box = print.box
                    assertTrue("$box", box.left >= 129 && box.top >= 109 && box.right <= BookPlan.WIDTH - 129 && box.bottom + strip <= BookPlan.HEIGHT - 129)
                    val shown = box.width / box.height
                    assertTrue(minOf(shown / print.photo.ratio, print.photo.ratio / shown) >= 1 - BookPlan.MAX_CROP - .001f)
                    for (other in page.prints.drop(index + 1).map { it.box }) {
                        assertTrue(box.right <= other.left || other.right <= box.left || box.bottom + strip <= other.top || other.bottom + strip <= box.top)
                    }
                }
            }
        }
    }

    @Test
    fun dedicationsAreAllThereSpreadAmongThePhotosAndNeverAlone() {
        val pages = BookPlan.pages(photos(40), quotes(13))
        val groups = pages.filterIsInstance<BookPlan.Page.Quotes>().map { it.quotes.size }
        assertEquals(listOf(4, 4, 5), groups)
        assertEquals(quotes(13), pages.filterIsInstance<BookPlan.Page.Quotes>().flatMap { it.quotes })
        val places = pages.indices.filter { pages[it] is BookPlan.Page.Quotes }
        assertTrue("$places", places.zipWithNext().all { (first, second) -> second - first > 2 } && places.first() > 1 && places.last() < pages.size - 2)
        // Solo le ultime, se sono tantissime.
        assertEquals(quotes(100).takeLast(BookPlan.MAX_QUOTES), BookPlan.pages(photos(10), quotes(100)).filterIsInstance<BookPlan.Page.Quotes>().flatMap { it.quotes })
        for (count in 1..6) {
            val boxes = BookPlan.quoteBoxes(count)
            assertEquals(count, boxes.size)
            assertTrue(boxes.all { it.left >= 129 && it.right <= BookPlan.WIDTH - 129 && it.bottom <= BookPlan.HEIGHT - 129 })
        }
    }

    @Test
    fun theMostLovedPhotoIsOnTheCoverAndGetsAPageOfItsOwn() {
        val pages = BookPlan.pages(photos(30) { if (it == 11) 9 else 0 }, emptyList())
        assertEquals("p11", (pages.first() as BookPlan.Page.Cover).photo.id)
        assertEquals(listOf("p11"), pages.filterIsInstance<BookPlan.Page.Photos>().first { page -> page.prints.any { it.photo.id == "p11" } }.prints.map { it.photo.id })
    }

    @Test
    fun aBigPartyKeepsTheBestPhotosAndAReasonableNumberOfPages() {
        val pages = BookPlan.pages(photos(400) { if (it % 40 == 5) 3 else 0 }, emptyList())
        val ids = prints(pages).mapTo(HashSet()) { it.photo.id }
        assertEquals(BookPlan.MAX_PHOTOS, ids.size)
        assertTrue((0 until 400).filter { it % 40 == 5 || it % 7 == 3 }.all { "p$it" in ids })
        // Anche le altre vengono da tutta la serata, non solo dall'inizio.
        assertTrue(ids.map { it.drop(1).toInt() }.filter { it % 7 != 3 && it % 40 != 5 }.max() > 380)
        assertTrue("${pages.size}", pages.size in 40..70)
        // Pagine diverse tra loro, non sempre la stessa griglia.
        val counts = pages.filterIsInstance<BookPlan.Page.Photos>().map { it.prints.size }
        assertTrue("$counts", counts.toSet().size >= 3)
    }

    @Test
    fun aFewPhotosAreEnoughButNotLess() {
        assertTrue(BookPlan.pages(photos(3), quotes(2)).isEmpty())
        val small = BookPlan.pages(photos(4), emptyList())
        assertTrue("${small.size}", small.size >= 4)
        assertEquals(small, BookPlan.pages(photos(4), emptyList()))
    }
}
