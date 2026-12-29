package it.fotofesta.tv.model

import kotlin.random.Random

/** Un turno della foto misteriosa: la foto nascosta e le risposte tra cui scegliere, tutte diverse. */
class MysteryRound private constructor(val answer: Choice, val choices: List<Choice>) {
    data class Choice(val photo: PhotoItem, val label: String)

    companion object {
        const val CHOICES = 3

        /**
         * Le foto degli invitati si chiamano tutte "Foto di Anna": se i titoli diversi non bastano, la
         * risposta porta anche l'ora di arrivo ([time]). Null se restano comunque tutte uguali.
         */
        fun create(photos: List<PhotoItem>, lastAnswerId: String?, time: (Long) -> String, random: Random = Random.Default): MysteryRound? {
            val enoughTitles = photos.distinctBy { it.title.trim().lowercase() }.size >= CHOICES
            fun label(photo: PhotoItem): String {
                val title = photo.title.trim()
                val received = photo.receivedAtMillis
                return if (enoughTitles || received == null) title else "$title · ${time(received)}"
            }
            val answer = photos.filter { it.id != lastAnswerId }.ifEmpty { photos }.randomOrNull(random) ?: return null
            val right = Choice(answer, label(answer))
            val used = mutableSetOf(right.label.lowercase())
            val others = photos.shuffled(random).map { Choice(it, label(it)) }.filter { used.add(it.label.lowercase()) }.take(CHOICES - 1)
            if (others.isEmpty()) return null
            return MysteryRound(right, (others + right).shuffled(random))
        }
    }
}
