package it.fotofesta.tv.calendar

import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.ByteArrayOutputStream
import java.net.InetAddress
import java.net.Socket
import java.time.LocalDate

class CalendarPageServerTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val loopback = InetAddress.getLoopbackAddress()
    private val changed = mutableListOf<Int>()
    private val store by lazy { CalendarStore(folder.newFolder("calendario"), 400_000) { 1_000_000_000 }.apply { load(); plan(CalendarOccasion.ADVENT, "", LocalDate.of(2026, 12, 24), 24) } }
    private val server by lazy { CalendarPageServer("chiave", { "<html>pagina</html>" }, { "Avvento" }, store, onChange = { synchronized(changed) { changed += it } }) }
    private val host by lazy { server.start(loopback).substringAfter("http://").substringBefore("/") }

    @After
    fun close() = server.close()

    private class Reply(val status: Int, val type: String, val body: String)

    private fun send(method: String, target: String, body: ByteArray = ByteArray(0)): Reply = Socket(loopback, host.substringAfter(':').toInt()).use { socket ->
        socket.soTimeout = 5_000
        val request = ByteArrayOutputStream()
        request.write("$method $target HTTP/1.1\r\nHost: $host\r\n${if (method == "POST") "Content-Length: ${body.size}\r\n" else ""}\r\n".toByteArray())
        request.write(body)
        socket.getOutputStream().write(request.toByteArray())
        socket.getOutputStream().flush()
        val text = socket.getInputStream().readBytes().toString(Charsets.ISO_8859_1)
        Reply(text.substringAfter(' ').substringBefore(' ').toInt(), text.substringAfter("Content-Type: ", "").substringBefore("\r\n"), text.substringAfter("\r\n\r\n"))
    }

    private fun jpeg(size: Int) = ByteArray(size) { 7 }.also { byteArrayOf(-1, -40, -1).copyInto(it) }

    private fun media(number: Int, bytes: ByteArray, at: Int = 0, total: Int = bytes.size, id: String = "invio0001", kind: String = "photo") =
        send("POST", "/media?k=chiave&n=$number&kind=$kind&id=$id&at=$at&total=$total", bytes)

    @Test
    fun onlyWithTheKeyAndWithoutSpoilers() {
        assertEquals(200, send("GET", "/?k=chiave").status)
        assertEquals(403, send("GET", "/?k=altra").status)
        assertEquals(403, send("GET", "/state").status)
        store.put(2, store.newFile(false).also { it.writeBytes(jpeg(10)) }, false, "usb:2", chosen = false)
        store.put(3, store.newFile(false).also { it.writeBytes(jpeg(10)) }, false, "usb:3", chosen = true)
        val state = JSONObject(send("GET", "/state?k=chiave").body)
        assertEquals("Avvento", state.getString("title"))
        val boxes = state.getJSONArray("boxes")
        assertEquals(24, boxes.length())
        assertEquals("2026-12-01", boxes.getJSONObject(0).getString("day"))
        // La sorpresa già pescata non si distingue da una casella vuota, nemmeno chiedendo la foto.
        assertEquals("surprise", boxes.getJSONObject(1).getString("kind"))
        assertFalse(boxes.getJSONObject(1).getBoolean("picture"))
        assertEquals(404, send("GET", "/photo?k=chiave&n=2").status)
        assertEquals("photo", boxes.getJSONObject(2).getString("kind"))
        assertEquals("image/jpeg", send("GET", "/photo?k=chiave&n=3").type)
    }

    @Test
    fun aPhotoArrivesInPieces() {
        val photo = jpeg(3000)
        assertTrue("more" in media(5, photo.copyOfRange(0, 1000), 0, 3000).body)
        assertTrue("more" in media(5, photo.copyOfRange(1000, 2000), 1000, 3000).body)
        // La risposta si è persa e il telefono rimanda lo stesso pezzo.
        assertTrue("2000" in media(5, photo.copyOfRange(1000, 2000), 1000, 3000).body)
        assertEquals(409, media(5, photo.copyOfRange(2500, 3000), 2500, 3000).status)
        assertTrue("ok" in media(5, photo.copyOfRange(2000, 3000), 2000, 3000).body)
        val box = store.calendar.value!!.box(5)!!
        assertTrue(box.chosen)
        assertTrue(store.file(box.media!!)!!.readBytes().contentEquals(photo))
        assertEquals(listOf(5), changed)
    }

    @Test
    fun whatCannotGoInTheCalendarIsRefused() {
        assertEquals(415, media(1, "ciao a tutti".toByteArray()).status)
        assertEquals(415, media(1, jpeg(100), kind = "video", id = "invio0002").status)
        assertEquals(507, media(1, jpeg(100), total = 500_000, id = "invio0003").status)
        assertEquals(413, media(1, jpeg(100), total = 200_000_000, kind = "video", id = "invio0004").status)
        assertEquals(409, media(1, jpeg(100), at = 100, total = 300, id = "invio0005").status)
        assertEquals(400, media(1, jpeg(100), id = "../../x").status)
        assertEquals(404, media(25, jpeg(100)).status)
        store.open(1)
        assertEquals("opened", JSONObject(media(1, jpeg(100), id = "invio0006").body).getString("error"))
        assertEquals(409, send("POST", "/note?k=chiave&n=1", "tardi".toByteArray()).status)
        assertTrue(store.calendar.value!!.boxes.all { it.media == null })
    }

    @Test
    fun messagesAndSurprises() {
        assertEquals(200, send("POST", "/note?k=chiave&n=7", "Buon compleanno, zia ❤".toByteArray()).status)
        assertEquals("Buon compleanno, zia ❤", store.calendar.value!!.box(7)?.note)
        media(7, jpeg(50))
        assertEquals(200, send("POST", "/clear?k=chiave&n=7").status)
        assertFalse(store.calendar.value!!.box(7)!!.chosen)
        assertEquals("Buon compleanno, zia ❤", store.calendar.value!!.box(7)?.note)
        send("POST", "/note?k=chiave&n=7")
        assertEquals(null, store.calendar.value!!.box(7)?.note)
        store.delete()
        assertEquals(410, send("GET", "/state?k=chiave").status)
    }
}
