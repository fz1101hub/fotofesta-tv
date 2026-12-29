package it.fotofesta.tv.model

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class RecapPlanTest {
    private fun photo(index: Int, sender: String? = null, reactions: Int = 0) =
        RecapPlan.Photo("p%03d".format(index), sender, index * 1000L, reactions)

    private fun quotes(count: Int) = List(count) { RecapPlan.Quote("q$it", "Auguri $it", "Giulia") }

    @Test
    fun aFullPartyFitsTheChosenLength() {
        val photos = List(300) { photo(it, "Invitato ${it % 40}", it % 5) }
        for (length in RecapPlan.Length.entries) {
            val scenes = RecapPlan.scenes(photos, quotes(30), listOf("Giulia"), length)
            val millis = RecapPlan.millis(scenes)
            assertTrue("$millis", millis <= length.seconds * 1000)
            assertTrue("$millis", millis > length.seconds * 1000 - 3_000)
            assertEquals(length.quotes, scenes.count { it is RecapPlan.Dedication })
        }
    }

    @Test
    fun fewPhotosAreAllThereAndTheFilmIsShorter() {
        val scenes = RecapPlan.scenes(List(3) { photo(it) }, emptyList(), emptyList(), RecapPlan.Length.LONG)
        assertEquals(3, scenes.count { it is RecapPlan.Picture })
        assertEquals(RecapPlan.Title, scenes.first())
        assertTrue(scenes.last() is RecapPlan.Thanks)
    }

    @Test
    fun mostVotedAreAlwaysInAndOrderIsByArrival() {
        val photos = List(100) { photo(it, "Giulia", if (it == 13 || it == 77) 9 else 0) }
        val chosen = RecapPlan.choose(photos, 10)
        assertEquals(10, chosen.size)
        assertTrue(chosen.containsAll(listOf(photos[13], photos[77])))
        assertEquals(chosen.sortedBy { it.atMillis }, chosen)
    }

    @Test
    fun whoSentOnePhotoIsNotLeftOut() {
        // Giulia ha mandato quasi tutto e ha tutti i voti: gli altri ci sono lo stesso.
        val photos = List(100) { photo(it, "Giulia", 3) } + listOf(photo(200, "Marco"), photo(201, " marco "), photo(202, "Sara"))
        val chosen = RecapPlan.choose(photos, 12)
        assertEquals(12, chosen.size)
        assertTrue(chosen.any { it.sender?.trim().equals("Marco", ignoreCase = true) })
        assertTrue(chosen.any { it.sender == "Sara" })
    }

    @Test
    fun quotesSitBetweenPhotosNeverTwoInARow() {
        val scenes = RecapPlan.scenes(List(8) { photo(it) }, quotes(3), emptyList(), RecapPlan.Length.SHORT)
        val places = scenes.indices.filter { scenes[it] is RecapPlan.Dedication }
        assertEquals(3, places.size)
        places.forEach {
            assertTrue(scenes[it - 1] is RecapPlan.Picture)
            assertTrue(scenes[it + 1] is RecapPlan.Picture)
        }
    }

    @Test
    fun thankedNamesDoNotRepeat() {
        val thanks = RecapPlan.scenes(List(3) { photo(it) }, emptyList(), listOf("Giulia", " giulia", "", "Marco"), RecapPlan.Length.SHORT).last()
        assertEquals(listOf("Giulia", "Marco"), (thanks as RecapPlan.Thanks).names)
        assertFalse(thanks.names.any(String::isBlank))
    }
}
