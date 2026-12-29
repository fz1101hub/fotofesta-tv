package it.fotofesta.tv.model

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random

class MysteryRoundTest {
    private fun photo(id: Int, title: String, receivedAt: Long? = null) =
        PhotoItem("p$id", title, PhotoRef.GuestPhoto("p$id"), SourceType.GUESTS, receivedAtMillis = receivedAt)

    @Test
    fun `the three answers are always different`() {
        val photos = List(12) { photo(it, listOf("Foto di Anna", "Foto di Luca", "Foto di Sara")[it % 3], it * 60_000L) }
        repeat(50) { seed ->
            val round = MysteryRound.create(photos, null, { "t$it" }, Random(seed))!!
            assertEquals(3, round.choices.map { it.label }.distinct().size)
            assertTrue(round.answer in round.choices)
        }
    }

    @Test
    fun `photos from the same guest are told apart by the time`() {
        val photos = List(4) { photo(it, "Foto di Anna", it * 60_000L) }
        val round = MysteryRound.create(photos, null, { "${it / 60_000}" }, Random(1))!!
        assertEquals(3, round.choices.map { it.label }.distinct().size)
        assertTrue(round.answer.label.startsWith("Foto di Anna · "))
    }

    @Test
    fun `identical photos cannot be played`() {
        assertNull(MysteryRound.create(List(5) { photo(it, "Foto") }, null, { "" }))
        assertNull(MysteryRound.create(emptyList(), null, { "" }))
    }

    @Test
    fun `the last answer does not come back right away`() {
        val photos = List(3) { photo(it, "Foto $it") }
        repeat(20) { assertNotEquals("p1", MysteryRound.create(photos, "p1", { "" }, Random(it))!!.answer.photo.id) }
    }
}
