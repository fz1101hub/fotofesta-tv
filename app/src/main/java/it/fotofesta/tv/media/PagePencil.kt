package it.fotofesta.tv.media

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.text.LineBreaker
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import androidx.core.content.res.ResourcesCompat
import it.fotofesta.tv.R
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.roundToInt

/** Attrezzi per disegnare le pagine da portare a casa: fumetto, copertina e fotolibro. Come `PagePencil.swift`. */
abstract class PagePencil(context: Context) {
    protected val heavy = font(context, R.font.figtree_extrabold)
    protected val medium = font(context, R.font.figtree_semibold)

    /** La foto riempie il riquadro; se avanza in altezza si tiene la parte alta, dove stanno i visi. */
    protected fun Canvas.fillWith(photo: Bitmap, box: RectF, paint: Paint) {
        val scale = max(box.width() / photo.width, box.height() / photo.height)
        val left = box.centerX() - photo.width * scale / 2
        val top = box.top - (photo.height * scale - box.height()) * .35f
        drawBitmap(photo, null, RectF(left, top, left + photo.width * scale, top + photo.height * scale), paint)
    }

    /** Una riga sola, larga quanto [width] (ma non più alta di [size]). */
    protected fun widest(text: String, width: Float, size: Float, color: Int): StaticLayout {
        val paint = TextPaint().apply { typeface = heavy; textSize = 100f }
        val fit = minOf(size, 100f * width / paint.measureText(text) * .985f)
        return layout(text, heavy, fit, width, color, 1, Layout.Alignment.ALIGN_NORMAL)
    }

    /** Testo nella misura più grande che sta nello spazio. */
    protected fun fitted(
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
    protected fun layout(text: String, typeface: Typeface, size: Float, maxWidth: Float, color: Int, maxLines: Int, align: Layout.Alignment): StaticLayout {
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
    protected fun StaticLayout.inkWidth(): Float = ceil((0 until lineCount).maxOf { getLineWidth(it) })

    protected fun Canvas.draw(layout: StaticLayout, left: Float, top: Float) {
        save()
        translate(left, top)
        layout.draw(this)
        restore()
    }

    protected fun fill(color: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }

    protected fun stroke(width: Float) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = INK
        style = Paint.Style.STROKE
        strokeWidth = width
        strokeJoin = Paint.Join.ROUND
    }

    private fun font(context: Context, id: Int): Typeface = runCatching { ResourcesCompat.getFont(context, id) }.getOrNull() ?: Typeface.DEFAULT_BOLD

    companion object {
        const val INK = 0xFF16161A.toInt()
        private const val MIN_TEXT = 18f
    }
}
