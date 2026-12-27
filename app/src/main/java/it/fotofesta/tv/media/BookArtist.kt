package it.fotofesta.tv.media

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.text.Layout
import it.fotofesta.tv.model.BookPlan
import it.fotofesta.tv.model.PartyTheme

/** Disegna le pagine del fotolibro, una alla volta sulla stessa immagine. Le stesse misure di `BookArtist.swift`. */
class BookArtist(context: Context, private val words: Words) : PagePencil(context) {
    /** Tutto quello che c'è scritto, oltre a dediche e didascalie. */
    data class Words(
        val title: String,
        val headline: String,
        val date: String,
        val kicker: String,
        val quotes: String,
        val signatures: String,
        val thanks: String,
        val names: List<String>,
        val numbers: String,
        /** Colori della festa: quello scelto dalla regia, poi quelli del tema. */
        val colors: List<Int>,
        val symbols: List<String>,
    ) {
        constructor(
            title: String, headline: String, date: String, kicker: String, quotes: String, signatures: String, thanks: String,
            names: List<String>, numbers: String, theme: PartyTheme, accent: Int?,
        ) : this(title, headline, date, kicker, quotes, signatures, thanks, names, numbers, listOf(accent ?: theme.colors[0]) + theme.colors.drop(1), theme.symbols)
    }

    private val width = BookPlan.WIDTH.toFloat()
    private val height = BookPlan.HEIGHT.toFloat()

    /** [photo] apre una foto alla volta: più insieme, su una TV, sarebbero troppe. */
    fun draw(canvas: Canvas, page: BookPlan.Page, number: Int, photo: (id: String) -> Bitmap?) {
        canvas.drawColor(Color.WHITE)
        when (page) {
            is BookPlan.Page.Cover -> cover(canvas, page, photo)
            is BookPlan.Page.Photos -> photos(canvas, page, photo)
            is BookPlan.Page.Quotes -> quotes(canvas, page)
            BookPlan.Page.Signatures -> signatures(canvas)
            BookPlan.Page.Thanks -> thanks(canvas)
        }
        if (page !is BookPlan.Page.Cover && page != BookPlan.Page.Thanks) footer(canvas, number)
    }

    private fun cover(canvas: Canvas, page: BookPlan.Page.Cover, photo: (String) -> Bitmap?) {
        val edge = width * .6f
        party(canvas, RectF(edge, 0f, width, height))
        canvas.save()
        canvas.clipRect(0f, 0f, edge, height)
        canvas.drawColor(tint(words.colors[2], .3f))
        photo(page.photo.id)?.let {
            canvas.fillWith(it, RectF(0f, 0f, edge, height), Paint(Paint.FILTER_BITMAP_FLAG))
            it.recycle()
        }
        canvas.restore()
        canvas.drawRect(edge - 7, 0f, edge + 7, height, fill(Color.WHITE))

        val left = edge + 96
        val inner = width - left - 96
        val kicker = fitted(words.kicker, medium, 40f, inner, 110f, INK, maxLines = 2)
        val title = fitted(words.title, heavy, 150f, inner, 660f, INK, maxLines = 5)
        val headline = fitted(words.headline, medium, 54f, inner, 260f, INK, maxLines = 4)
        // Sopra e sotto i simboli e la data; il titolo sta al centro di quello che resta.
        symbols(canvas, left, 190f, 96f)
        var y = 300 + (height - 300 - 220 - kicker.height - 34 - title.height - 100 - headline.height) / 2
        canvas.draw(kicker, left, y)
        y += kicker.height + 34
        canvas.draw(title, left, y)
        y += title.height + 46
        canvas.drawRect(left, y, left + 150, y + 10, fill(INK))
        canvas.draw(headline, left, y + 54)
        val date = fitted(words.date, medium, 42f, inner, 60f, INK, maxLines = 1)
        canvas.draw(date, left, height - 130 - date.height)
    }

    private fun photos(canvas: Canvas, page: BookPlan.Page.Photos, photo: (String) -> Bitmap?) {
        for (print in page.prints) {
            val box = RectF(print.box.left, print.box.top, print.box.right, print.box.bottom)
            canvas.save()
            canvas.clipRect(box)
            canvas.drawColor(0xFFE9EAEE.toInt())
            photo(print.photo.id)?.let {
                canvas.fillWith(it, box, Paint(Paint.FILTER_BITMAP_FLAG))
                it.recycle()
            }
            canvas.restore()
            // Un filo intorno: una foto chiara non si perde nel bianco della carta.
            canvas.drawRect(box, stroke(2f).apply { color = 0x30000000 })
            var y = box.bottom + 12
            print.photo.caption?.takeIf(String::isNotBlank)?.let { text ->
                val caption = fitted(text, heavy, 38f, box.width(), 86f, INK, maxLines = 2)
                canvas.draw(caption, box.left, y)
                y += caption.height + 4
            }
            print.photo.sender?.takeIf(String::isNotBlank)?.let { canvas.draw(fitted(it, medium, 28f, box.width(), 38f, GREY, maxLines = 1), box.left, y) }
        }
    }

    private fun quotes(canvas: Canvas, page: BookPlan.Page.Quotes) {
        canvas.drawColor(tint(words.colors[2], .82f))
        heading(canvas, words.quotes)
        val shade = fill(0x14000000)
        BookPlan.quoteBoxes(page.quotes.size).forEachIndexed { index, place ->
            val quote = page.quotes[index]
            val box = RectF(place.left, place.top, place.right, place.bottom)
            canvas.drawRoundRect(RectF(box.left + 5, box.top + 9, box.right + 5, box.bottom + 9), 30f, 30f, shade)
            canvas.drawRoundRect(box, 30f, 30f, fill(Color.WHITE))
            canvas.drawRoundRect(RectF(box.left + 34, box.top + 40, box.left + 48, box.bottom - 40), 7f, 7f, fill(words.colors[index % words.colors.size]))
            val inner = box.width() - 86 - 48
            val name = quote.name?.trim()?.takeIf(String::isNotEmpty)?.let { fitted("— $it", medium, 36f, inner, 50f, GREY, maxLines = 1) }
            val room = box.height() - 76 - (name?.let { it.height + 18 } ?: 0)
            val text = fitted(quote.text, heavy, 60f, inner, room, INK, maxLines = 6)
            val y = box.centerY() - (text.height + (name?.let { it.height + 18 } ?: 0)) / 2f
            canvas.draw(text, box.left + 86, y)
            name?.let { canvas.draw(it, box.left + 86, y + text.height + 18) }
        }
    }

    private fun signatures(canvas: Canvas) {
        heading(canvas, words.signatures)
        val line = fill(0xFFC9CCD4.toInt())
        val column = (width - SIDE * 2 - 80 * 2) / 3
        for (index in 0 until 3) {
            val left = SIDE + index * (column + 80)
            var y = 520f
            while (y < height - 180) {
                canvas.drawRect(left, y, left + column, y + 3, line)
                y += 158
            }
        }
    }

    private fun thanks(canvas: Canvas) {
        party(canvas, RectF(0f, 0f, width, height))
        val inner = width - 300
        val thanks = fitted(words.thanks, heavy, 170f, inner, 380f, INK, maxLines = 2, align = Layout.Alignment.ALIGN_CENTER)
        val names = words.names.takeIf { it.isNotEmpty() }?.let {
            // Un nome non si spezza, e il puntino resta in fondo alla riga.
            fitted(it.joinToString("\u00A0· ") { name -> name.replace(' ', '\u00A0') }, medium, 58f, inner - 200, 720f, INK, maxLines = 14, align = Layout.Alignment.ALIGN_CENTER)
        }
        val numbers = fitted(words.numbers, medium, 44f, inner, 70f, INK, maxLines = 1, align = Layout.Alignment.ALIGN_CENTER)
        val size = 110f
        var y = (height - size - 60 - thanks.height - (names?.let { it.height + 70 } ?: 0) - 80 - numbers.height) / 2
        symbols(canvas, width / 2 - words.symbols.size * size * .7f, y + size, size)
        y += size + 60
        canvas.draw(thanks, width / 2 - thanks.width / 2f, y)
        y += thanks.height
        names?.let {
            canvas.draw(it, width / 2 - it.width / 2f, y + 70)
            y += it.height + 70
        }
        canvas.draw(numbers, width / 2 - numbers.width / 2f, y + 80)
    }

    private fun heading(canvas: Canvas, text: String) {
        val title = fitted(text, heavy, 96f, width - SIDE * 2 - 400, 130f, INK, maxLines = 1)
        canvas.draw(title, SIDE, 210 - title.height / 2f)
        canvas.drawRect(SIDE, 282f, SIDE + 150, 292f, fill(words.colors[0]))
        symbols(canvas, width - SIDE - 2 * 72 * 1.4f, 238f, 72f, count = 2)
    }

    /** Titolo della festa e numero di pagina, con tre puntini nei colori della festa. */
    private fun footer(canvas: Canvas, number: Int) {
        val y = height - 74
        val title = fitted(words.title, medium, 28f, width * .4f, 40f, GREY, maxLines = 1)
        canvas.draw(title, SIDE, y - title.height / 2f)
        val page = fitted(number.toString(), heavy, 30f, 200f, 44f, GREY, maxLines = 1, align = Layout.Alignment.ALIGN_OPPOSITE)
        canvas.draw(page, width - SIDE - page.width, y - page.height / 2f)
        words.colors.forEachIndexed { index, color -> canvas.drawCircle(width / 2 + (index - 1) * 36, y, 9f, fill(color)) }
    }

    /** Sfumatura nei colori della festa. */
    private fun party(canvas: Canvas, box: RectF) {
        canvas.drawRect(box, Paint().apply { shader = LinearGradient(box.left, box.top, box.right, box.bottom, words.colors.take(3).toIntArray(), floatArrayOf(0f, .55f, 1f), Shader.TileMode.CLAMP) })
    }

    private fun symbols(canvas: Canvas, left: Float, baseline: Float, size: Float, count: Int = words.symbols.size) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { textSize = size; color = INK }
        words.symbols.take(count).forEachIndexed { index, symbol -> canvas.drawText(symbol, left + index * size * 1.4f, baseline, paint) }
    }

    /** [color] schiarito verso il bianco. */
    private fun tint(color: Int, white: Float): Int {
        fun mix(part: Int) = (part + (255 - part) * white).toInt()
        return Color.rgb(mix(Color.red(color)), mix(Color.green(color)), mix(Color.blue(color)))
    }

    private companion object {
        const val SIDE = 130f
        const val GREY = 0xFF666B76.toInt()
    }
}
