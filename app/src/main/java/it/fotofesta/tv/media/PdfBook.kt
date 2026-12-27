package it.fotofesta.tv.media

import java.io.OutputStream

/**
 * Un PDF con una immagine JPEG per pagina, scritto man mano: in memoria c'è una pagina sola, mentre
 * `PdfDocument` di Android le terrebbe tutte fino alla fine e le salverebbe senza comprimerle. Come
 * `PdfBook.swift`.
 */
class PdfBook(private val output: OutputStream, private val title: String) {
    /** Dov'è il JPEG di una pagina dentro il file: per rivederla senza un lettore di PDF. */
    data class Slice(val offset: Long, val length: Int)

    private val slices = ArrayList<Slice>()
    val pages: List<Slice> get() = slices

    private var written = 0L
    private val offsets = HashMap<Int, Long>()

    init {
        text("%PDF-1.4\n")
        // Quattro byte oltre l'ASCII: chi copia il file capisce che non è testo.
        raw(byteArrayOf('%'.code.toByte(), 0xE2.toByte(), 0xE3.toByte(), 0xCF.toByte(), 0xD3.toByte(), '\n'.code.toByte()))
    }

    /** Aggiunge una pagina A4 orizzontale riempita da [jpeg], largo [width] e alto [height] punti. */
    fun page(jpeg: ByteArray, width: Int, height: Int) {
        val first = FIRST + slices.size * 3
        val drawing = "q $PAGE_WIDTH 0 0 $PAGE_HEIGHT 0 0 cm /P Do Q"
        item(first, "<</Type/Page/Parent $PAGES 0 R/MediaBox[0 0 $PAGE_WIDTH $PAGE_HEIGHT]/Resources<</XObject<</P ${first + 2} 0 R>>>>/Contents ${first + 1} 0 R>>")
        item(first + 1, "<</Length ${drawing.length}>>\nstream\n$drawing\nendstream")
        offsets[first + 2] = written
        text("${first + 2} 0 obj\n<</Type/XObject/Subtype/Image/Width $width/Height $height/ColorSpace/DeviceRGB/BitsPerComponent 8/Filter/DCTDecode/Length ${jpeg.size}>>\nstream\n")
        slices += Slice(written, jpeg.size)
        raw(jpeg)
        text("\nendstream\nendobj\n")
    }

    /** Scrive l'indice: senza, il file non si apre. */
    fun finish() {
        item(CATALOG, "<</Type/Catalog/Pages $PAGES 0 R/ViewerPreferences<</DisplayDocTitle true>>>>")
        item(PAGES, "<</Type/Pages/Count ${slices.size}/Kids[${slices.indices.joinToString(" ") { "${FIRST + it * 3} 0 R" }}]>>")
        item(INFO, "<</Title<FEFF${title.map { "%04X".format(java.util.Locale.ROOT, it.code) }.joinToString("")}>/Producer(FotoFesta)>>")
        val start = written
        val count = FIRST + slices.size * 3
        text("xref\n0 $count\n0000000000 65535 f \n")
        for (number in 1 until count) text("%010d 00000 n \n".format(java.util.Locale.ROOT, offsets.getValue(number)))
        text("trailer\n<</Size $count/Root $CATALOG 0 R/Info $INFO 0 R>>\nstartxref\n$start\n%%EOF\n")
        output.flush()
    }

    private fun item(number: Int, body: String) {
        offsets[number] = written
        text("$number 0 obj\n$body\nendobj\n")
    }

    private fun text(value: String) = raw(value.toByteArray(Charsets.ISO_8859_1))

    private fun raw(bytes: ByteArray) {
        output.write(bytes)
        written += bytes.size
    }

    private companion object {
        const val PAGE_WIDTH = "841.89"
        const val PAGE_HEIGHT = "595.28"
        const val CATALOG = 1
        const val PAGES = 2
        const val INFO = 3
        const val FIRST = 4
    }
}
