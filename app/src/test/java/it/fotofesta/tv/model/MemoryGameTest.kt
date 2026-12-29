package it.fotofesta.tv.model

import kotlin.random.Random
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

class MemoryGameTest {
    private val photos = List(12) { PhotoItem("foto-$it", "Foto $it", PhotoRef.Resource(it), SourceType.DEMO) }

    private fun deal(level: MemoryLevel = MemoryLevel.EASY, teams: Boolean = false) = MemoryGame.deal(photos, level, teams, Random(7))

    private fun MemoryGame.twin(index: Int) = cards.indices.first { it != index && cards[it].photo.id == cards[index].photo.id }

    private fun MemoryGame.stranger(index: Int) = cards.indices.first { cards[it].photo.id != cards[index].photo.id && !cards[it].matched }

    private fun MemoryGame.play(first: Int, second: Int) = reveal(first).reveal(second).settle()

    @Test
    fun `ogni livello ha le sue coppie`() {
        MemoryLevel.entries.forEach { level ->
            val game = deal(level)
            assertEquals(level.pairs * 2, game.cards.size)
            assertEquals(0, game.cards.size % level.columns)
            assertTrue(game.cards.groupBy { it.photo.id }.values.all { it.size == 2 })
        }
    }

    @Test
    fun `i livelli grandi vogliono abbastanza foto`() {
        assertEquals(listOf(MemoryLevel.EASY), MemoryGame.levels(3))
        assertEquals(listOf(MemoryLevel.EASY, MemoryLevel.MEDIUM), MemoryGame.levels(8))
        assertEquals(MemoryLevel.entries, MemoryGame.levels(9))
        assertEquals(4, MemoryGame.deal(photos.take(2), MemoryLevel.EASY, false).cards.size)
    }

    @Test
    fun `la coppia resta scoperta e le carte diverse si coprono`() {
        val game = deal()
        val found = game.play(0, game.twin(0))
        assertTrue(found.cards[0].matched)
        assertEquals(1, found.moves)
        val missed = game.play(0, game.stranger(0))
        assertTrue(missed.cards.none { it.revealed || it.matched })
        assertEquals(1, missed.moves)
    }

    @Test
    fun `la terza carta e quelle gia girate non fanno niente`() {
        val game = deal()
        val two = game.reveal(0).reveal(game.stranger(0))
        assertSame(two, two.reveal(two.cards.indices.first { !two.cards[it].revealed }))
        val one = game.reveal(0)
        assertSame(one, one.reveal(0))
        assertSame(one, one.settle())
        assertSame(one, one.reveal(99))
    }

    @Test
    fun `chi trova la coppia gioca ancora e chi sbaglia passa la mano`() {
        var game = deal(teams = true)
        game = game.play(0, game.twin(0))
        assertEquals(listOf(1, 0), game.scores)
        assertEquals(0, game.turn)
        val next = game.cards.indices.first { !game.cards[it].matched }
        game = game.play(next, game.stranger(next))
        assertEquals(1, game.turn)
        assertEquals(listOf(1, 0), game.scores)
        while (!game.complete) game.cards.indices.first { !game.cards[it].matched }.let { game = game.play(it, game.twin(it)) }
        assertEquals(listOf(1, 3), game.scores)
        assertEquals(1, game.leader)
    }

    @Test
    fun `da soli non ci sono punti ne turni`() {
        var game = deal()
        assertTrue(game.fresh)
        assertFalse(game.reveal(0).fresh)
        game = game.play(0, game.stranger(0))
        assertEquals(0, game.turn)
        assertFalse(game.fresh)
        while (!game.complete) game.cards.indices.first { !game.cards[it].matched }.let { game = game.play(it, game.twin(it)) }
        assertEquals(listOf(0, 0), game.scores)
        assertNull(game.leader)
    }
}
