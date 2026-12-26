package it.fotofesta.tv.guests

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class PartyHistoryTest {
    @get:Rule val folder = TemporaryFolder()

    private fun history(maxBytes: Long = 10_000, free: Long = 1_000_000) = PartyHistory(File(folder.root, "history"), maxBytes) { free }

    private fun shot(sender: String?, at: Long, reactions: Int = 0, size: Int = 10) =
        PartyHistory.Shot(sender, at, reactions, size.toLong()) { ByteArray(size) { 7 } }

    private fun PartyHistory.keep(end: Long, shots: List<PartyHistory.Shot>, messages: List<PastParty.Message> = emptyList()) =
        save("Festa", end - 100, end, shots, messages, listOf(PastParty.Rank("Sara", 5)), listOf(PastParty.Rank("Luca", 30)))

    @Test fun `saves photos dedications and rankings and reads them back`() {
        val history = history()
        assertTrue(
            history.keep(
                1_000,
                listOf(shot("Anna", 1), shot("Marco", 2, reactions = 4), shot("anna ", 3), shot(null, 4)),
                listOf(PastParty.Message("Auguri \"a tutti\"", "Anna"), PastParty.Message("Evviva", null)),
            )
        )
        val again = history().apply { load() }.parties.value.single()
        assertEquals("Festa", again.name)
        assertEquals(listOf("Anna", "Marco", "anna ", null), again.photos.map { it.sender })
        assertEquals("Marco", again.cover?.sender)
        assertTrue(again.photos.all { it.file.length() == 10L })
        assertEquals(listOf(PastParty.Message("Auguri \"a tutti\"", "Anna"), PastParty.Message("Evviva", null)), again.messages)
        assertEquals(listOf(PastParty.Rank("Anna", 2), PastParty.Rank("Marco", 1)), again.photographers)
        assertEquals(listOf(PastParty.Rank("Sara", 5)), again.quiz)
        assertEquals(listOf(PastParty.Rank("Luca", 30)), again.coins)
    }

    @Test fun `an empty party leaves nothing`() {
        val history = history()
        assertFalse(history.keep(1_000, emptyList()))
        assertTrue(history.parties.value.isEmpty())
        assertTrue(File(folder.root, "history").listFiles().orEmpty().isEmpty())
    }

    @Test fun `old parties make room by number and by size`() {
        val history = history()
        for (end in 1L..12L) history.keep(end, listOf(shot("Anna", end)))
        assertEquals((12L downTo 3L).toList(), history.parties.value.map { it.endedAtMillis })
        history.keep(20, List(5) { shot("Anna", 20, size = 990) })
        history.keep(21, List(5) { shot("Anna", 21, size = 990) })
        history.keep(22, List(5) { shot("Anna", 22, size = 990) })
        assertEquals(listOf(22L, 21L), history.parties.value.map { it.endedAtMillis })
    }

    @Test fun `with little space it keeps what fits`() {
        val history = history(free = 125)
        history.keep(1_000, List(5) { shot("Anna", it.toLong()) })
        assertEquals(2, history.parties.value.single().photos.size)
    }

    @Test fun `deleting removes the files and leftovers go away`() {
        val history = history()
        history.keep(1_000, listOf(shot("Anna", 1)))
        val root = File(folder.root, "history")
        File(root, "tmp-p5").mkdirs()
        File(root, "rotta").mkdirs()
        // Corrente mancata durante la scrittura: le foto ci sono, l'indice è vuoto.
        File(root, "p7").mkdirs()
        File(root, "p7/0001.jpg").writeText("foto")
        File(root, "p7/party.json").writeText("")
        history.load()
        assertEquals(listOf("p1000"), root.list().orEmpty().toList())
        history.delete("p1000")
        assertTrue(history.parties.value.isEmpty())
        assertFalse(File(root, "p1000").exists())
        history.delete("../altro")
    }

    @Test fun `too many photos keep the loved ones and a sample of the evening`() {
        assertEquals(listOf(0, 1, 2), PartyHistory.choose(listOf(0, 0, 0), limit = 5))
        val reactions = MutableList(1_000) { 0 }.also { it[7] = 3; it[8] = 9; it[999] = 1 }
        val kept = PartyHistory.choose(reactions, limit = 10)
        assertEquals(10, kept.toSet().size)
        assertEquals(kept.sorted(), kept)
        assertTrue(kept.containsAll(listOf(7, 8, 999)))
        assertTrue(kept.any { it in 300..700 })
    }
}
