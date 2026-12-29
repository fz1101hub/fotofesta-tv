package it.fotofesta.tv.calendar

import java.time.LocalDate

/** Per cosa si contano i giorni: dà il nome al calendario e le prime scelte di data e caselle. */
enum class CalendarOccasion(val boxes: Int) {
    ADVENT(24), BIRTHDAY(7), WEDDING(30), TRIP(10), OTHER(24);

    /** Ultima casella proposta: la vigilia di Natale, o tanti giorni da domani quante sono le caselle. */
    fun suggestedLastDay(today: LocalDate): LocalDate {
        if (this != ADVENT) return today.plusDays(boxes.toLong())
        val christmasEve = LocalDate.of(today.year, 12, 24)
        return if (today.isAfter(christmasEve)) christmasEve.plusYears(1) else christmasEve
    }
}

/**
 * Calendario a sorpresa: una casella al giorno fino a [lastDay], ognuna con una foto o un video.
 * Senza Android, come `SurpriseCalendar.swift`.
 */
data class SurpriseCalendar(
    val occasion: CalendarOccasion,
    /** Nome scritto da chi lo prepara; vuoto per usare quello dell'occasione. */
    val title: String,
    val lastDay: LocalDate,
    val boxes: List<Box>,
) {
    data class Box(
        val number: Int,
        /** Null finché non si è scelto niente: lo pesca l'app, al più tardi quando la casella si apre. */
        val media: Media? = null,
        val note: String? = null,
        /** La foto l'ha scelta chi prepara il calendario; altrimenti è una sorpresa anche per lui. */
        val chosen: Boolean = false,
        val opened: Boolean = false,
    )

    /** Un file nella cartella del calendario ([file]) o una foto di Google Foto ([googleId]), che non si copia. */
    data class Media(val file: String?, val googleId: String?, val video: Boolean, /** Da quale foto della raccolta viene. */ val origin: String?)

    val firstDay: LocalDate get() = dayOf(1)

    fun box(number: Int): Box? = boxes.getOrNull(number - 1)

    fun dayOf(number: Int): LocalDate = lastDay.minusDays((boxes.size - number).toLong())

    /** Le caselle dei giorni passati restano da aprire: chi salta un giorno non perde niente. */
    fun canOpen(number: Int, today: LocalDate): Boolean = !dayOf(number).isAfter(today)

    /** Caselle che si possono aprire e sono ancora chiuse, dalla prima. */
    fun waiting(today: LocalDate): List<Int> = boxes.filter { !it.opened && canOpen(it.number, today) }.map { it.number }

    /** Prossima casella che si aprirà, dopo [today]. */
    fun upcoming(today: LocalDate): Int? = boxes.firstOrNull { !it.opened && !canOpen(it.number, today) }?.number

    val opened: List<Box> get() = boxes.filter { it.opened }

    val finished: Boolean get() = boxes.all { it.opened }

    /** Dove mettere il fuoco: la casella di oggi se è da aprire, poi la prima rimasta indietro, poi la prossima. */
    fun focus(today: LocalDate): Int {
        val waiting = waiting(today)
        return waiting.firstOrNull { dayOf(it) == today } ?: waiting.firstOrNull() ?: upcoming(today) ?: boxes.size
    }

    /** Lo stesso calendario con altri nome, data o numero di caselle: ogni casella tiene quello che ha. */
    fun replanned(occasion: CalendarOccasion, title: String, lastDay: LocalDate, count: Int): SurpriseCalendar =
        SurpriseCalendar(occasion, title, lastDay, List(count.coerceIn(1, MAX_BOXES)) { box(it + 1) ?: Box(it + 1) })

    companion object {
        const val MAX_BOXES = 31
        const val MAX_TITLE = 40
        const val MAX_NOTE = 160

        /** Fin quando si può programmare l'ultima casella. */
        const val MAX_DAYS_AHEAD = 400L

        /** Colonne della griglia: righe piene quanto si può e caselle poco più larghe che alte. */
        fun columns(count: Int): Int = when {
            count <= 4 -> count.coerceAtLeast(1)
            count <= 8 -> 4
            count <= 10 -> 5
            count <= 18 -> 6
            count <= 21 -> 7
            else -> 8
        }
    }
}
