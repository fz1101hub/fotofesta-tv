package it.fotofesta.tv.calendar

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.time.LocalDate

class CalendarStoreTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val directory get() = File(folder.root, "calendario")
    private val last = LocalDate.of(2026, 12, 24)

    private fun store(maxBytes: Long = 1_000_000, free: Long = 1_000_000_000) = CalendarStore(directory, maxBytes) { free }.apply { load() }

    private fun CalendarStore.photo(text: String = "foto"): File = newFile(video = false).also { it.writeText(text) }

    private fun files() = directory.listFiles().orEmpty().map { it.name }.filter { it != "calendar.json" }

    @Test
    fun theCalendarSurvivesARestart() {
        val store = store()
        assertNull(store.calendar.value)
        store.plan(CalendarOccasion.ADVENT, "  Il nostro\nAvvento ", last, 24)
        assertTrue(store.put(3, store.photo(), video = false, origin = "usb:1", chosen = true))
        store.setNote(3, "  Ricordi  la neve? ")
        assertTrue(store.putGoogle(4, "media-4", video = true, origin = "google:4", chosen = false))
        store.open(4)
        val again = store()
        assertEquals(store.calendar.value, again.calendar.value)
        val calendar = again.calendar.value!!
        assertEquals("Il nostro Avvento", calendar.title)
        assertEquals("Ricordi la neve?", calendar.box(3)?.note)
        assertEquals("foto", again.file(calendar.box(3)!!.media!!)?.readText())
        assertEquals("media-4", calendar.box(4)?.media?.googleId)
        assertTrue(calendar.box(4)!!.opened)
    }

    @Test
    fun theChosenLookSurvivesARestart() {
        val store = store()
        store.plan(CalendarOccasion.BIRTH, "", last, 21, CalendarTheme.TRIP)
        assertEquals(CalendarTheme.TRIP, store().calendar.value?.theme)
        store.plan(CalendarOccasion.BIRTH, "", last, 21)
        val automatic = store().calendar.value!!
        assertNull(automatic.theme)
        assertEquals(CalendarTheme.BIRTH, automatic.look)
        // Un tema che questa versione non conosce: resta quello dell'occasione, e le caselle ci sono tutte.
        val index = File(directory, "calendar.json")
        index.writeText(index.readText().replaceFirst("{", "{\"theme\":\"SPACE\","))
        assertEquals(CalendarTheme.BIRTH, store().calendar.value?.look)
        assertEquals(21, store().calendar.value?.boxes?.size)
    }

    @Test
    fun aSurpriseNeverReplacesAChoice() {
        val store = store()
        store.plan(CalendarOccasion.BIRTHDAY, "", last, 7)
        assertTrue(store.put(1, store.photo("scelta"), false, null, chosen = true))
        assertFalse(store.put(1, store.photo("sorpresa"), false, "x", chosen = false))
        assertFalse(store.putGoogle(1, "m", false, "x", chosen = false))
        assertFalse(store.put(8, store.photo("fuori"), false, null, chosen = true))
        assertEquals(1, files().size)
        assertEquals("scelta", store.file(store.calendar.value!!.box(1)!!.media!!)?.readText())
    }

    @Test
    fun filesLeaveWithTheirBox() {
        val store = store()
        store.plan(CalendarOccasion.OTHER, "", last, 5)
        val video = store.newFile(video = true).also { it.writeText("video") }
        store.put(5, video, video = true, origin = null, chosen = true, poster = store.photo("fotogramma"))
        val media = store.calendar.value!!.box(5)!!.media!!
        assertEquals("fotogramma", store.picture(media)?.readText())
        store.put(1, store.photo("a"), false, "a", chosen = false)
        store.put(2, store.photo("b"), false, "b", chosen = false)
        store.open(2)
        assertEquals(4, files().size)
        // Pescare di nuovo lascia stare le caselle aperte e quelle scelte.
        store.emptySurprises()
        assertEquals(3, files().size)
        assertNull(store.calendar.value!!.box(1)?.media)
        assertNotNull(store.calendar.value!!.box(2)?.media)
        store.empty(5)
        assertFalse(store.calendar.value!!.box(5)!!.chosen)
        assertEquals(1, files().size)
        // Meno caselle: quello che c'era in quelle tolte se ne va.
        store.plan(CalendarOccasion.OTHER, "", last, 1)
        assertTrue(files().isEmpty())
        store.delete()
        assertFalse(directory.exists())
        assertNull(store().calendar.value)
    }

    @Test
    fun theRoomIsWhatIsLeftForTheCalendar() {
        val store = store(maxBytes = 10_000)
        store.plan(CalendarOccasion.OTHER, "", last, 5)
        val before = store.room()
        store.put(1, store.photo("0123456789"), false, null, chosen = true)
        assertTrue(store.room() < before)
        assertEquals(10, store(free = 30).room())
    }

    @Test
    fun aDamagedIndexStartsFromScratchWithoutEscapingTheFolder() {
        directory.mkdirs()
        val outside = File(folder.root, "importante.jpg").also { it.writeText("x") }
        File(directory, "calendar.json").writeText("""{"occasion":"ADVENT","last":"2026-12-24","boxes":[{"file":"../importante.jpg"}]}""")
        val store = store()
        assertNull(store.file(store.calendar.value!!.box(1)!!.media!!))
        store.empty(1)
        assertTrue(outside.exists())
        File(directory, "calendar.json").writeText("{rotto")
        assertNull(store().calendar.value)
    }
}
