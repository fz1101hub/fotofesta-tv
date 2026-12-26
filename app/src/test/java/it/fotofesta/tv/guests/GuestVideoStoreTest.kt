package it.fotofesta.tv.guests

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.IOException

class GuestVideoStoreTest {
    @get:Rule val folder = TemporaryFolder()

    private val mp4 = ByteArray(5_000) { (it % 200).toByte() }.also {
        "ftypisom".toByteArray().copyInto(it, 4)
    }

    private fun store(max: Long = 20_000, now: Long = 1_000) =
        GuestVideoStore(folder.newFolder(), maxTotalBytes = max, freeSpace = { Long.MAX_VALUE }, clock = { now })

    @Test
    fun `videos go to disk and come back after a restart`() {
        val store = store()
        val added = store.add(mp4.inputStream(), mp4.size.toLong(), "Giulia", GuestVideoStore::looksLikeVideo)
        assertTrue(added is GuestVideoStore.AddResult.Added)
        val video = (added as GuestVideoStore.AddResult.Added).video
        assertEquals("Giulia", video.sender)
        assertTrue(video.file.readBytes().contentEquals(mp4))
        val again = GuestVideoStore(video.file.parentFile!!, 20_000, freeSpace = { Long.MAX_VALUE }, clock = { 2_000 })
        again.restore(maxAgeMillis = 10_000)
        assertEquals(listOf(video.id), again.videos.value.map { it.id })
        assertEquals("Giulia", again.videos.value.single().sender)
        assertTrue(again.remove(video.id))
        assertFalse(video.file.exists())
    }

    @Test
    fun `not a video, too big or cut short`() {
        val store = store()
        val text = "ciao a tutti, questo non è un video".toByteArray()
        assertEquals(GuestVideoStore.AddResult.Invalid, store.add(text.inputStream(), text.size.toLong(), null, GuestVideoStore::looksLikeVideo))
        assertEquals(GuestVideoStore.AddResult.Full, store.add(mp4.inputStream(), 30_000, null, GuestVideoStore::looksLikeVideo))
        try {
            store.add(mp4.inputStream(), 9_000, null, GuestVideoStore::looksLikeVideo)
            throw AssertionError("doveva fallire")
        } catch (_: IOException) {
        }
        assertTrue(store.videos.value.isEmpty())
        assertTrue(folder.root.walk().none { it.name.endsWith(".part") })
    }

    @Test
    fun `old videos are deleted on restore and everything on clear`() {
        val store = store(now = 1_000)
        store.add(mp4.inputStream(), mp4.size.toLong(), null, GuestVideoStore::looksLikeVideo)
        val dir = store.videos.value.single().file.parentFile!!
        val later = GuestVideoStore(dir, 20_000, freeSpace = { Long.MAX_VALUE }, clock = { 100_000 })
        later.restore(maxAgeMillis = 10_000)
        assertTrue(later.videos.value.isEmpty())
        assertTrue(dir.listFiles().orEmpty().isEmpty())
        store.clear()
    }

    @Test
    fun `recognises mp4, mov and webm`() {
        assertTrue(GuestVideoStore.looksLikeVideo(mp4.copyOf(12)))
        assertTrue(GuestVideoStore.looksLikeVideo(byteArrayOf(0x1A, 0x45, 0xDF.toByte(), 0xA3.toByte(), 0, 0)))
        assertFalse(GuestVideoStore.looksLikeVideo(byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 0xFF.toByte(), 0xE0.toByte(), 0, 0, 0, 0)))
    }

    @Test
    fun `the first video finds room even if the folder does not exist yet`() {
        // Con lo spazio libero vero: su una cartella mancante risulta zero, e ogni video veniva rifiutato.
        val store = GuestVideoStore(java.io.File(folder.root, "mai/creata"), maxTotalBytes = 20_000)
        assertTrue(store.add(mp4.inputStream(), mp4.size.toLong(), null, GuestVideoStore::looksLikeVideo) is GuestVideoStore.AddResult.Added)
    }

    @Test
    fun `names that contain underscores once encoded survive a restart`() {
        // In base64 "url" alcuni nomi contengono il trattino basso, lo stesso che separa i campi.
        val names = listOf("Noè", "Ünal ✨", "🎉🎉", "Zoë ÿ", "???")
        assertTrue(names.any { "_" in java.util.Base64.getUrlEncoder().encodeToString(it.toByteArray()) })
        val directory = folder.newFolder()
        val store = GuestVideoStore(directory, 100_000, freeSpace = { Long.MAX_VALUE }, clock = { 1_000 })
        names.forEach { store.add(mp4.inputStream(), mp4.size.toLong(), it, GuestVideoStore::looksLikeVideo) }
        val again = GuestVideoStore(directory, 100_000, freeSpace = { Long.MAX_VALUE }, clock = { 2_000 })
        again.restore(maxAgeMillis = 10_000)
        assertEquals(names.toSet(), again.videos.value.map { it.sender }.toSet())
    }

    private fun box(type: String, vararg content: ByteArray): ByteArray {
        val size = 8 + content.sumOf { it.size }
        return java.nio.ByteBuffer.allocate(size).putInt(size).put(type.toByteArray(Charsets.ISO_8859_1)).apply { content.forEach(::put) }.array()
    }

    @Test
    fun `the location of a phone video is erased without moving anything`() {
        val gps = "+45.4642+009.1900/".toByteArray()
        val frames = ByteArray(300) { (it * 7).toByte() }
        val movie = box("ftyp", "isom0000".toByteArray()) + box(
            "moov",
            box("mvhd", ByteArray(20) { 3 }),
            box("trak", box("tkhd", ByteArray(12) { 5 }), box("udta", box("\u00A9xyz", gps)), box("mdia", ByteArray(16) { 9 })),
            box("udta", box("\u00A9xyz", gps)),
            box("meta", "com.apple.quicktime.location.ISO6709".toByteArray(), gps),
        ) + box("mdat", frames)
        val added = store().add(movie.inputStream(), movie.size.toLong(), null, GuestVideoStore::looksLikeVideo) as GuestVideoStore.AddResult.Added
        val saved = added.video.file.readBytes()
        assertEquals(movie.size, saved.size)
        val text = saved.toString(Charsets.ISO_8859_1)
        assertFalse(text.contains("45.4642"))
        assertFalse(text.contains("quicktime"))
        // Immagini, tracce e indirizzi restano dov'erano.
        assertTrue(saved.copyOfRange(saved.size - 300, saved.size).contentEquals(frames))
        assertTrue(text.contains("tkhd") && text.contains("mdia"))
        assertEquals(movie.toString(Charsets.ISO_8859_1).indexOf("mdia"), text.indexOf("mdia"))
    }

    @Test
    fun `a damaged video is left alone`() {
        val broken = box("ftyp", "isom0000".toByteArray()) + byteArrayOf(0x7F, 0x7F, 0x7F, 0x7F) + "moovudta".toByteArray()
        val added = store().add(broken.inputStream(), broken.size.toLong(), null, GuestVideoStore::looksLikeVideo) as GuestVideoStore.AddResult.Added
        assertTrue(added.video.file.readBytes().contentEquals(broken))
    }

    @Test
    fun `camera photos are reduced to the screen, never below it`() {
        assertEquals(1, CameraPhoto.sampleFor(longSide = 2_000, maxSide = 2_112))
        assertEquals(1, CameraPhoto.sampleFor(longSide = 4_000, maxSide = 2_112))
        assertEquals(2, CameraPhoto.sampleFor(longSide = 6_000, maxSide = 2_112))
        assertEquals(4, CameraPhoto.sampleFor(longSide = 9_504, maxSide = 2_112))
    }
}
