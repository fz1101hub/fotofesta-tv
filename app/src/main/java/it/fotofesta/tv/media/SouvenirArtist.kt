package it.fotofesta.tv.media

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.graphics.text.LineBreaker
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import androidx.core.content.res.ResourcesCompat
import it.fotofesta.tv.R
import it.fotofesta.tv.model.SouvenirPlan
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.roundToInt

/** Disegna la pagina di fumetto e la copertina di rivista. Le stesse misure di `SouvenirViews.swift`. */
class SouvenirArtist(context: Context) {
    sealed interface Page {
        val photoIds: Set<String>

        /** [paint] e [dots]: colori della testata e delle didascalie. */
        data class Comic(val title: String, val issue: String, val panels: List<SouvenirPlan.Panel>, val paint: Int = YELLOW, val dots: Int = ORANGE) : Page {
            override val photoIds = panels.mapTo(HashSet()) { it.photoId }
        }

        data class Cover(
            val title: String,
            val issue: String,
            val masthead: String,
            val headline: String,
            val lines: List<String>,
            val price: String,
            val credit: String?,
            val photoId: String,
            /** Colore della testata e delle righe. */
            val ink: Int,
        ) : Page {
            override val photoIds = setOf(photoId)
        }
    }

    private val heavy = font(context, R.font.figtree_extrabold)
    private val medium = font(context, R.font.figtree_semibold)

    /** [photo] apre una foto alla volta: più insieme, su una TV, sarebbero troppe. */
    fun draw(page: Page, photo: (id: String) -> Bitmap?): Bitmap = when (page) {
        is Page.Comic -> comic(page, photo)
        is Page.Cover -> cover(page, photo)
    }

    // ---- Fumetto ----

    private fun comic(page: Page.Comic, photo: (String) -> Bitmap?): Bitmap {
        val width = SouvenirPlan.COMIC_WIDTH.toFloat()
        val height = SouvenirPlan.COMIC_HEIGHT.toFloat()
        val result = Bitmap.createBitmap(width.toInt(), height.toInt(), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(result)
        canvas.drawColor(PAPER)

        // Testata: una striscia colorata con i puntini della stampa di una volta.
        val head = RectF(22f, 22f, width - 22f, 140f)
        canvas.drawRect(head, fill(page.paint))
        canvas.save()
        canvas.clipRect(head)
        val dot = fill(page.dots)
        var column = 0
        var x = head.right
        while (x > head.left + head.width() * .45f) {
            val radius = 7.5f * (x - head.left - head.width() * .45f) / (head.width() * .55f)
            var y = head.top + if (column % 2 == 0) 0f else 9f
            while (y < head.bottom + 9) {
                canvas.drawCircle(x, y, radius, dot)
                y += 18f
            }
            x -= 16f
            column++
        }
        canvas.restore()
        canvas.drawRect(head, stroke(7f))
        val title = fitted(page.title.uppercase(), heavy, 78f, head.width() * .68f, 104f, INK, maxLines = 2)
        canvas.draw(title, head.left + 30, head.centerY() - title.height / 2f)
        val issue = fitted(twoLines(page.issue), medium, 27f, 330f, 70f, INK, maxLines = 2, align = Layout.Alignment.ALIGN_CENTER)
        val label = RectF(head.right - 24 - issue.inkWidth() - 36, head.centerY() - issue.height / 2f - 12, head.right - 24, head.centerY() + issue.height / 2f + 12)
        canvas.drawRect(label, fill(Color.WHITE))
        canvas.drawRect(label, stroke(4f))
        canvas.draw(issue, label.centerX() - issue.width / 2f, label.centerY() - issue.height / 2f)

        for (panel in page.panels) {
            val box = RectF(panel.box.left * width, panel.box.top * height, (panel.box.left + panel.box.width) * width, (panel.box.top + panel.box.height) * height)
            canvas.save()
            canvas.clipRect(box)
            canvas.drawRect(box, fill(0xFF6FC7E8.toInt()))
            photo(panel.photoId)?.let {
                canvas.fillWith(it, box, Paint(Paint.FILTER_BITMAP_FLAG).apply { colorFilter = VIVID })
                it.recycle()
            }
            canvas.restore()
            canvas.drawRect(box, stroke(7f))
            panel.narration?.let { narration(canvas, box, it, page.paint) }
            panel.balloon?.let { balloon(canvas, box, it, panel.onRight) }
        }
        return result
    }

    private fun narration(canvas: Canvas, box: RectF, text: String, paint: Int) {
        val label = fitted(text, medium, 30f, box.width() * .72f, box.height() * .26f, INK, maxLines = 2)
        val area = RectF(box.left, box.top, box.left + label.inkWidth() + 40, box.top + label.height + 22)
        canvas.drawRect(area, fill(paint))
        canvas.drawRect(area, stroke(5f))
        canvas.draw(label, area.left + 20, area.top + 11)
    }

    /** Fumetto in basso con la coda verso l'alto e il centro, dove di solito c'è chi parla. */
    private fun balloon(canvas: Canvas, box: RectF, text: String, right: Boolean) {
        val words = fitted(text, heavy, 38f, box.width() * .74f, box.height() * .3f, INK, maxLines = 4, align = Layout.Alignment.ALIGN_CENTER)
        val width = words.inkWidth() + 64
        val height = words.height + 36f
        val left = if (right) box.right - 22 - width else box.left + 22
        val area = RectF(left, box.bottom - 22 - height, left + width, box.bottom - 22)
        val radius = minOf(height / 2, 46f)
        val base = if (right) area.left + width * .3f else area.right - width * .3f
        val lean = if (right) -34f else 34f
        val shape = Path().apply { addRoundRect(area, radius, radius, Path.Direction.CW) }
        val tail = Path().apply {
            moveTo(base - 20, area.top + 8)
            lineTo(base + lean, area.top - 46)
            lineTo(base + 20, area.top + 8)
            close()
        }
        shape.op(tail, Path.Op.UNION)
        canvas.drawPath(shape, fill(Color.WHITE))
        canvas.drawPath(shape, stroke(6f))
        canvas.draw(words, area.centerX() - words.width / 2f, area.centerY() - words.height / 2f)
    }

    // ---- Copertina ----

    private fun cover(page: Page.Cover, photo: (String) -> Bitmap?): Bitmap {
        val width = SouvenirPlan.COVER_WIDTH.toFloat()
        val height = SouvenirPlan.COVER_HEIGHT.toFloat()
        val result = Bitmap.createBitmap(width.toInt(), height.toInt(), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(result)
        val whole = RectF(0f, 0f, width, height)
        canvas.drawColor(0xFF7A2450.toInt())
        photo(page.photoId)?.let {
            canvas.fillWith(it, whole, Paint(Paint.FILTER_BITMAP_FLAG))
            it.recycle()
        }
        shade(canvas, RectF(0f, 0f, width, 460f), 0xCC000000.toInt(), 0, vertical = true)
        shade(canvas, RectF(0f, height * .5f, width, height), 0, 0xE6000000.toInt(), vertical = true)
        // Su tutta l'altezza: se partisse a metà si vedrebbe il bordo.
        shade(canvas, RectF(0f, 0f, width * .6f, height), 0x8C000000.toInt(), 0, vertical = false)

        val margin = 60f
        val inner = width - margin * 2
        // Testata larga quanto la pagina.
        val masthead = widest(page.masthead, inner, 250f, page.ink)
        canvas.draw(masthead, margin, 40f)
        val under = 40f + masthead.height + 6
        val name = fitted(page.title, medium, 32f, inner * .55f, 90f, Color.WHITE, maxLines = 2)
        canvas.draw(name, margin, under)
        val issue = fitted(twoLines(page.issue), medium, 32f, inner * .42f, 90f, Color.WHITE, maxLines = 2, align = Layout.Alignment.ALIGN_OPPOSITE)
        canvas.draw(issue, width - margin - issue.width, under)

        // Dal basso: codice a barre e crediti, titolo grande, titoli a lato.
        val bars = RectF(width - margin - 250, height - 60 - 170, width - margin, height - 60)
        barcode(canvas, bars, page.price)
        val credit = page.credit?.let { fitted(it, medium, 28f, inner - bars.width() - 40, 40f, SOFT, maxLines = 1) }
        var bottom = height - 60
        credit?.let {
            canvas.draw(it, margin, bottom - it.height)
            bottom -= it.height + 22
        }
        val headline = fitted(page.headline, heavy, 104f, inner - bars.width() - 40, 420f, Color.WHITE, maxLines = 4)
        canvas.draw(headline, margin, bottom - headline.height)
        bottom -= headline.height + 60
        page.lines.asReversed().forEach { text ->
            val line = fitted(text, heavy, 40f, width * .43f, 150f, Color.WHITE, maxLines = 3)
            canvas.draw(line, margin, bottom - line.height)
            bottom -= line.height + 14
            canvas.drawRect(margin, bottom - 7, margin + 70, bottom, fill(page.ink))
            bottom -= 7 + 34
        }
        return result
    }

    private fun barcode(canvas: Canvas, box: RectF, price: String) {
        canvas.drawRect(box, fill(Color.WHITE))
        val ink = fill(INK)
        var x = box.left + 18
        var index = 0
        while (true) {
            val bar = BARS[index % BARS.size] * 3f
            if (x + bar > box.right - 18) break
            canvas.drawRect(x, box.top + 16, x + bar, box.bottom - 48, ink)
            x += bar + BARS[(index + 5) % BARS.size] * 3f
            index++
        }
        val label = fitted(price, medium, 25f, box.width() - 24, 36f, INK, maxLines = 1, align = Layout.Alignment.ALIGN_CENTER)
        canvas.draw(label, box.left + 12, box.bottom - 42)
    }

    private fun shade(canvas: Canvas, box: RectF, from: Int, to: Int, vertical: Boolean) {
        val paint = Paint().apply {
            shader = LinearGradient(box.left, box.top, if (vertical) box.left else box.right, if (vertical) box.bottom else box.top, from, to, Shader.TileMode.CLAMP)
        }
        canvas.drawRect(box, paint)
    }

    // ---- Attrezzi ----

    /** "Numero unico · 26 dicembre 2026": la data sta intera sulla sua riga. */
    private fun twoLines(text: String) = text.replace(" · ", "\n")

    /** La foto riempie il riquadro; se avanza in altezza si tiene la parte alta, dove stanno i visi. */
    private fun Canvas.fillWith(photo: Bitmap, box: RectF, paint: Paint) {
        val scale = max(box.width() / photo.width, box.height() / photo.height)
        val left = box.centerX() - photo.width * scale / 2
        val top = box.top - (photo.height * scale - box.height()) * .35f
        drawBitmap(photo, null, RectF(left, top, left + photo.width * scale, top + photo.height * scale), paint)
    }

    /** Una riga sola, larga quanto [width] (ma non più alta di [size]). */
    private fun widest(text: String, width: Float, size: Float, color: Int): StaticLayout {
        val paint = TextPaint().apply { typeface = heavy; textSize = 100f }
        val fit = minOf(size, 100f * width / paint.measureText(text) * .985f)
        return layout(text, heavy, fit, width, color, 1, Layout.Alignment.ALIGN_NORMAL)
    }

    /** Testo nella misura più grande che sta nello spazio. */
    private fun fitted(
        text: String,
        typeface: Typeface,
        size: Float,
        maxWidth: Float,
        maxHeight: Float,
        color: Int,
        maxLines: Int,
        align: Layout.Alignment = Layout.Alignment.ALIGN_NORMAL,
    ): StaticLayout {
        var current = size
        while (true) {
            val result = layout(text, typeface, current, maxWidth, color, Int.MAX_VALUE, align)
            if (result.lineCount <= maxLines && result.height <= maxHeight && !splitsWords(result)) return result
            if (current <= MIN_TEXT) return if (result.lineCount <= maxLines) result else layout(text, typeface, current, maxWidth, color, maxLines, align)
            current *= .93f
        }
    }

    /** Una parola più larga dello spazio andrebbe a capo a metà: meglio più piccola. */
    private fun splitsWords(layout: StaticLayout): Boolean = (0 until layout.lineCount - 1).any { line ->
        val end = layout.getLineEnd(line)
        end in 1 until layout.text.length && layout.text[end - 1].isLetterOrDigit() && layout.text[end].isLetterOrDigit() && layout.text[end].code < 0x2E80
    }

    // La costante ha lo stesso valore da Android 6, prima che LineBreaker esistesse.
    @SuppressLint("InlinedApi")
    private fun layout(text: String, typeface: Typeface, size: Float, maxWidth: Float, color: Int, maxLines: Int, align: Layout.Alignment): StaticLayout {
        val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            this.typeface = typeface
            textSize = size
            this.color = color
        }
        return StaticLayout.Builder.obtain(text, 0, text.length, paint, maxWidth.roundToInt())
            .setAlignment(align)
            .setIncludePad(false)
            // Righe di lunghezza simile: niente parola sola in fondo al fumetto.
            .setBreakStrategy(LineBreaker.BREAK_STRATEGY_BALANCED)
            .setLineSpacing(0f, 1.02f)
            .setMaxLines(maxLines)
            .setEllipsize(android.text.TextUtils.TruncateAt.END)
            .build()
    }

    /** Quanto è largo davvero il testo, non lo spazio che aveva. */
    private fun StaticLayout.inkWidth(): Float = ceil((0 until lineCount).maxOf { getLineWidth(it) })

    private fun Canvas.draw(layout: StaticLayout, left: Float, top: Float) {
        save()
        translate(left, top)
        layout.draw(this)
        restore()
    }

    private fun fill(color: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }

    private fun stroke(width: Float) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = INK
        style = Paint.Style.STROKE
        strokeWidth = width
        strokeJoin = Paint.Join.ROUND
    }

    private fun font(context: Context, id: Int): Typeface = runCatching { ResourcesCompat.getFont(context, id) }.getOrNull() ?: Typeface.DEFAULT_BOLD

    companion object {
        /** Colori della testata: giallo, corallo, menta e bianco. */
        val INKS = listOf(0xFFFFD23F.toInt(), 0xFFFF6B6B.toInt(), 0xFF7CF5C4.toInt(), Color.WHITE)
        private const val PAPER = 0xFFFFF8E7.toInt()
        private const val YELLOW = 0xFFFFD83D.toInt()
        private const val ORANGE = 0xFFFF8A3D.toInt()
        private const val INK = 0xFF16161A.toInt()
        private const val SOFT = 0xFFE3E6EC.toInt()
        private const val MIN_TEXT = 18f
        private val BARS = intArrayOf(1, 2, 1, 1, 3, 1, 2, 2, 1, 3, 1)

        /** Colori accesi e contrasto, come in una stampa a fumetti. */
        private val VIVID = ColorMatrixColorFilter(
            ColorMatrix().apply {
                setSaturation(1.4f)
                val contrast = 1.18f
                val shift = 128 * (1 - contrast) + 6
                postConcat(ColorMatrix(floatArrayOf(contrast, 0f, 0f, 0f, shift, 0f, contrast, 0f, 0f, shift, 0f, 0f, contrast, 0f, shift, 0f, 0f, 0f, 1f, 0f)))
            }
        )
    }
}
