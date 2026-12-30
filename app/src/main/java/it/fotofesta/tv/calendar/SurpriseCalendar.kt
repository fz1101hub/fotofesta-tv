package it.fotofesta.tv.calendar

import it.fotofesta.tv.model.PartyTheme
import java.time.LocalDate

/**
 * Aspetto del calendario: sfondo, caselle, modo in cui si aprono e coriandoli. [CLASSIC] è quello
 * dell'app, senza un'occasione. Su Apple TV e Mac cambiano solo colori, simboli e coriandoli.
 */
enum class CalendarTheme(val confetti: PartyTheme) {
    ADVENT(PartyTheme.CHRISTMAS),
    BIRTHDAY(PartyTheme.BIRTHDAY),
    WEDDING(PartyTheme.WEDDING),
    TRIP(PartyTheme.TRIP),
    BIRTH(PartyTheme.BIRTH),
    HOLIDAY(PartyTheme.HOLIDAY),
    HALLOWEEN(PartyTheme.HALLOWEEN),
    GRADUATION(PartyTheme.GRADUATION),
    CLASSIC(PartyTheme.NONE),
}

/** Per cosa si contano i giorni: dà il nome al calendario, l'aspetto e le prime scelte di data e caselle. */
enum class CalendarOccasion(val boxes: Int, val theme: CalendarTheme) {
    ADVENT(24, CalendarTheme.ADVENT),
    BIRTHDAY(7, CalendarTheme.BIRTHDAY),
    WEDDING(30, CalendarTheme.WEDDING),
    TRIP(10, CalendarTheme.TRIP),
    BIRTH(21, CalendarTheme.BIRTH),
    HOLIDAY(14, CalendarTheme.HOLIDAY),
    HALLOWEEN(10, CalendarTheme.HALLOWEEN),
    GRADUATION(10, CalendarTheme.GRADUATION),
    OTHER(24, CalendarTheme.CLASSIC);

    /** Ultima casella proposta: la vigilia di Natale, Halloween, o tanti giorni da domani quante sono le caselle. */
    fun suggestedLastDay(today: LocalDate): LocalDate {
        val feast = when (this) {
            ADVENT -> LocalDate.of(today.year, 12, 24)
            HALLOWEEN -> LocalDate.of(today.year, 10, 31)
            else -> return today.plusDays(boxes.toLong())
        }
        return if (today.isAfter(feast)) feast.plusYears(1) else feast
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
    /** L'aspetto scelto a mano; null per avere quello dell'occasione, anche se poi l'occasione cambia. */
    val theme: CalendarTheme? = null,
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

    /** L'aspetto con cui si mostra. */
    val look: CalendarTheme get() = theme ?: occasion.theme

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

    /** Lo stesso calendario con altri nome, data, numero di caselle o aspetto: ogni casella tiene quello che ha. */
    fun replanned(occasion: CalendarOccasion, title: String, lastDay: LocalDate, count: Int, theme: CalendarTheme? = null): SurpriseCalendar =
        SurpriseCalendar(occasion, title, lastDay, List(count.coerceIn(1, MAX_BOXES)) { box(it + 1) ?: Box(it + 1) }, theme)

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
