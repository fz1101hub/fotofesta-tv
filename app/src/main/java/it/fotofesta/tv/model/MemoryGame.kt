package it.fotofesta.tv.model

import kotlin.random.Random

/** Livelli di "Trova la coppia": quante coppie e quante carte per riga. */
enum class MemoryLevel(val pairs: Int, val columns: Int) {
    EASY(4, 4),
    MEDIUM(6, 4),
    HARD(9, 6),
}

data class MemoryCard(
    val key: Int,
    val photo: PhotoItem,
    val revealed: Boolean = false,
    val matched: Boolean = false,
)

/**
 * "Trova la coppia": le carte e di chi è il turno. In due squadre chi trova una coppia segna un punto e gioca
 * ancora, chi sbaglia passa la mano. La stessa logica è nell'app Apple (`MemoryGame.swift`).
 */
data class MemoryGame(
    val cards: List<MemoryCard>,
    val columns: Int,
    val teams: Boolean = false,
    val moves: Int = 0,
    val turn: Int = 0,
    val scores: List<Int> = listOf(0, 0),
) {
    val complete: Boolean get() = cards.isNotEmpty() && cards.all { it.matched }

    /** Le carte girate e non ancora abbinate: con due si aspetta un attimo e poi si chiama [settle]. */
    val open: List<Int> get() = cards.indices.filter { cards[it].revealed && !cards[it].matched }

    /** Partita non ancora cominciata: si possono cambiare livello e squadre. */
    val fresh: Boolean get() = moves == 0 && open.isEmpty()

    /** La squadra in testa a partita finita; null se è pari. */
    val leader: Int? get() = if (scores[0] == scores[1]) null else if (scores[0] > scores[1]) 0 else 1

    /** Gira la carta [index]; se non si può non cambia niente. */
    fun reveal(index: Int): MemoryGame {
        val card = cards.getOrNull(index) ?: return this
        if (card.revealed || card.matched || open.size >= 2) return this
        val next = copy(cards = cards.toMutableList().also { it[index] = card.copy(revealed = true) })
        return if (next.open.size == 2) next.copy(moves = moves + 1) else next
    }

    /** Le due carte girate sono uguali? */
    val pair: Boolean get() = open.let { it.size == 2 && cards[it[0]].photo.id == cards[it[1]].photo.id }

    /** Due carte uguali restano scoperte, due diverse si coprono di nuovo. */
    fun settle(): MemoryGame {
        val shown = open
        if (shown.size != 2) return this
        val same = pair
        return copy(
            cards = cards.mapIndexed { index, card -> if (index !in shown) card else if (same) card.copy(matched = true) else card.copy(revealed = false) },
            scores = if (same && teams) scores.mapIndexed { side, points -> if (side == turn) points + 1 else points } else scores,
            turn = if (!same && teams) 1 - turn else turn,
        )
    }

    companion object {
        /** I livelli che si possono fare con [photos] foto; il primo sempre, anche con qualche coppia in meno. */
        fun levels(photos: Int): List<MemoryLevel> = MemoryLevel.entries.filter { it == MemoryLevel.EASY || photos >= it.pairs }

        fun deal(photos: List<PhotoItem>, level: MemoryLevel, teams: Boolean, random: Random = Random): MemoryGame {
            val chosen = photos.shuffled(random).take(level.pairs)
            return MemoryGame((chosen + chosen).shuffled(random).mapIndexed { index, photo -> MemoryCard(index, photo) }, level.columns, teams)
        }
    }
}
