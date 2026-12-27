package it.fotofesta.tv.media

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayOutputStream

/** Il PDF scritto a mano: le stesse prove di `PdfBookTests.swift`. */
class PdfBookTest {
    private val pictures = listOf(byteArrayOf(-1, -40, 1, 2, 3, -1, -39), byteArrayOf(-1, -40, 9, 10, 13, 0, -1, -39))

    @Test
    fun theIndexPointsToEveryObjectAndThePagesHoldTheirPictures() {
        val output = ByteArrayOutputStream()
        val book = PdfBook(output, "Festa di Zoë (18) 🎂")
        pictures.forEach { book.page(it, 2480, 1754) }
        book.finish()
        val bytes = output.toByteArray()
        val text = String(bytes, Charsets.ISO_8859_1)
        assertTrue(text.startsWith("%PDF-1.4\n") && text.endsWith("%%EOF\n"))
        val start = text.substringAfterLast("startxref\n").substringBefore("\n").toInt()
        val lines = text.substring(start).lines()
        assertEquals(listOf("xref", "0 10", "0000000000 65535 f "), lines.take(3))
        for (number in 1..9) {
            val line = lines[2 + number]
            // Ogni riga dell'indice è lunga venti byte, a capo compreso.
            assertEquals(19, line.length)
            assertTrue(text.startsWith("$number 0 obj\n", line.take(10).toInt()))
        }
        assertEquals(2, book.pages.size)
        book.pages.forEachIndexed { index, slice ->
            assertArrayEquals(pictures[index], bytes.copyOfRange(slice.offset.toInt(), slice.offset.toInt() + slice.length))
            assertTrue(text.startsWith("\nendstream", slice.offset.toInt() + slice.length))
        }
        assertTrue(text.contains("/Count 2/Kids[4 0 R 7 0 R]"))
        // Titolo con accenti, parentesi ed emoji.
        assertTrue(text.contains("/Title<FEFF004600650073007400610020006400690020005A006F00EB002000280031003800290020D83CDF82>"))
        for (stream in Regex("<</Length (\\d+)>>\nstream\n(.*?)\nendstream").findAll(text)) assertEquals(stream.groupValues[1].toInt(), stream.groupValues[2].length)
    }
}
