package it.fotofesta.tv.calendar

import it.fotofesta.tv.model.BestPhotos
import it.fotofesta.tv.model.PhotoItem
import it.fotofesta.tv.model.PhotoRef
import it.fotofesta.tv.model.SourceType
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import kotlin.random.Random

/** Stessi casi di `SurpriseCalendarTests.swift`. */
class SurpriseCalendarTest {
    private fun advent(boxes: Int = 24) = SurpriseCalendar(CalendarOccasion.ADVENT, "", LocalDate.of(2026, 12, 24), List(boxes) { SurpriseCalendar.Box(it + 1) })

    private fun SurpriseCalendar.opening(vararg numbers: Int) = copy(boxes = boxes.map { if (it.number in numbers) it.copy(opened = true) else it })

    @Test
    fun oneBoxADayUntilTheLast() {
        val calendar = advent()
        assertEquals(LocalDate.of(2026, 12, 1), calendar.firstDay)
        assertEquals(LocalDate.of(2026, 12, 24), calendar.dayOf(24))
        val eighth = LocalDate.of(2026, 12, 8)
        assertTrue(calendar.canOpen(8, eighth))
        assertFalse(calendar.canOpen(9, eighth))
        // I giorni saltati restano da aprire.
        assertEquals((1..8).toList(), calendar.waiting(eighth))
        assertEquals(9, calendar.upcoming(eighth))
        assertTrue(calendar.waiting(LocalDate.of(2026, 11, 30)).isEmpty())
        assertNull(calendar.upcoming(LocalDate.of(2026, 12, 24)))
    }

    @Test
    fun theFocusGoesToTodayThenToTheOldOnesThenToTheNext() {
        val eighth = LocalDate.of(2026, 12, 8)
        assertEquals(8, advent().focus(eighth))
        assertEquals(3, advent().opening(1, 2, 8).focus(eighth))
        assertEquals(9, advent().opening(1, 2, 3, 4, 5, 6, 7, 8).focus(eighth))
        assertEquals(24, advent().opening(*(1..24).toList().toIntArray()).focus(eighth))
        assertTrue(advent().opening(*(1..24).toList().toIntArray()).finished)
    }

    @Test
    fun changingThePlanKeepsWhatIsInTheBoxes() {
        val photo = SurpriseCalendar.Media("a.jpg", null, false, "id")
        val calendar = advent().let { it.copy(boxes = it.boxes.map { box -> if (box.number == 5) box.copy(media = photo, chosen = true, note = "Ciao") else box }) }
        val shorter = calendar.replanned(CalendarOccasion.TRIP, "Lisbona", LocalDate.of(2027, 3, 1), 7)
        assertEquals(7, shorter.boxes.size)
        assertEquals(photo, shorter.box(5)?.media)
        assertEquals("Ciao", shorter.box(5)?.note)
        assertEquals(LocalDate.of(2027, 2, 23), shorter.firstDay)
        assertEquals(31, calendar.replanned(CalendarOccasion.OTHER, "", LocalDate.of(2027, 3, 1), 90).boxes.size)
        assertEquals(1, calendar.replanned(CalendarOccasion.OTHER, "", LocalDate.of(2027, 3, 1), 0).boxes.size)
    }

    @Test
    fun suggestedDays() {
        assertEquals(LocalDate.of(2026, 12, 24), CalendarOccasion.ADVENT.suggestedLastDay(LocalDate.of(2026, 11, 20)))
        assertEquals(LocalDate.of(2026, 12, 24), CalendarOccasion.ADVENT.suggestedLastDay(LocalDate.of(2026, 12, 24)))
        assertEquals(LocalDate.of(2027, 12, 24), CalendarOccasion.ADVENT.suggestedLastDay(LocalDate.of(2026, 12, 29)))
        // Sette caselle: la prima domani, l'ultima tra una settimana.
        val birthday = CalendarOccasion.BIRTHDAY
        val last = birthday.suggestedLastDay(LocalDate.of(2026, 6, 1))
        assertEquals(LocalDate.of(2026, 6, 8), last)
        assertEquals(LocalDate.of(2026, 10, 31), CalendarOccasion.HALLOWEEN.suggestedLastDay(LocalDate.of(2026, 10, 31)))
        assertEquals(LocalDate.of(2027, 10, 31), CalendarOccasion.HALLOWEEN.suggestedLastDay(LocalDate.of(2026, 11, 1)))
    }

    @Test
    fun theLookFollowsTheOccasionUntilOneIsChosen() {
        val calendar = advent()
        assertEquals(CalendarTheme.ADVENT, calendar.look)
        val trip = calendar.replanned(CalendarOccasion.TRIP, "", calendar.lastDay, 10)
        assertEquals(CalendarTheme.TRIP, trip.look)
        val dressed = trip.replanned(CalendarOccasion.TRIP, "", calendar.lastDay, 10, CalendarTheme.HOLIDAY)
        assertEquals(CalendarTheme.HOLIDAY, dressed.look)
        // Tornando ad "automatico" l'aspetto è di nuovo quello dell'occasione.
        assertEquals(CalendarTheme.TRIP, dressed.replanned(CalendarOccasion.TRIP, "", calendar.lastDay, 10).look)
    }

    @Test
    fun everyThemeBelongsToOneOccasion() {
        assertEquals(CalendarTheme.entries, CalendarOccasion.entries.map { it.theme })
        assertEquals(CalendarTheme.entries.size, CalendarTheme.entries.map { it.confetti.key }.distinct().size)
        for (occasion in CalendarOccasion.entries) assertTrue(occasion.name, occasion.boxes in 1..SurpriseCalendar.MAX_BOXES)
    }

    @Test
    fun theGridIsAlwaysFullEnough() {
        for (count in 1..31) {
            val columns = SurpriseCalendar.columns(count)
            val rows = (count + columns - 1) / columns
            assertTrue("$count caselle: $columns colonne, $rows righe", columns in 1..8 && rows <= 4)
        }
        assertEquals(8, SurpriseCalendar.columns(24))
        assertEquals(4, SurpriseCalendar.columns(7))
    }

    private fun item(id: String, video: Boolean = false) = PhotoItem(id, id, PhotoRef.LocalFile("/$id"), SourceType.USB, video = video)

    /** Impronta diversa per ogni numero, abbastanza da non sembrare la stessa foto. */
    private fun look(seed: Int, sharpness: Float = 1f) = BestPhotos.Look(sharpness, Random(seed).nextLong(), IntArray(48) { Random(seed * 100 + it).nextInt(256) })

    private fun draw(items: List<PhotoItem>, looks: Map<String, BestPhotos.Look>, boxes: Int, used: Set<String> = emptySet(), discarded: MutableList<String> = mutableListOf(), broken: Set<String> = emptySet()) =
        SurpriseDraw(items, used, boxes, Random(1), load = { if (it.id in broken) null else SurpriseDraw.Loaded(it, looks[it.id], it.id) }, discard = { discarded += it })

    @Test
    fun drawsDifferentPhotosWithoutBlurredOrRepeatedOnes() = runBlocking {
        val good = (1..10).map { item("buona$it") }
        val items = good + item("mossa") + item("gemella") + item("rotta")
        val looks = good.mapIndexed { index, photo -> photo.id to look(index) }.toMap() + ("mossa" to look(50, .1f)) + ("gemella" to look(0))
        val discarded = mutableListOf<String>()
        val draw = draw(items, looks, 10, discarded = discarded, broken = setOf("rotta"))
        val drawn = List(10) { draw.draw()!!.item.id }
        assertEquals(10, drawn.toSet().size)
        assertFalse("mossa" in drawn)
        assertFalse("rotta" in drawn)
        // Delle due quasi uguali ne esce una sola.
        assertEquals(1, drawn.count { it == "gemella" || it == "buona1" })
        assertTrue(discarded.none { it in drawn })
    }

    @Test
    fun aSmallCollectionStartsAgain() = runBlocking {
        val items = listOf(item("a"), item("b"), item("mossa"))
        val draw = draw(items, mapOf("a" to look(1), "b" to look(2), "mossa" to look(3, .1f)), 7)
        val drawn = List(6) { draw.draw()!!.item.id }
        assertEquals(setOf("a", "b"), drawn.take(2).toSet())
        assertEquals("mossa", drawn[2])
        assertEquals(setOf("a", "b", "mossa"), drawn.drop(3).toSet())
    }

    @Test
    fun notTooManyVideosAndNoneAlreadyInside() = runBlocking {
        val items = (1..20).map { item("video$it", video = true) } + (1..20).map { item("foto$it") }
        val looks = (1..20).associate { "foto$it" to look(it) }
        val draw = draw(items, looks, 12, used = setOf("foto1", "foto2"))
        val drawn = List(12) { draw.draw()!!.item }
        assertTrue(drawn.count { it.video } <= 4)
        assertTrue(drawn.none { it.id == "foto1" || it.id == "foto2" })
    }

    @Test
    fun aCollectionThatDoesNotAnswerIsNotTriedToTheEnd() = runBlocking {
        val items = (1..500).map { item("nas$it") }
        var tries = 0
        val draw = SurpriseDraw<String>(items, emptySet(), 24, Random(1), load = { tries++; null })
        assertNull(draw.draw())
        assertNull(draw.draw())
        assertTrue("$tries letture", tries <= 12)
    }
}
