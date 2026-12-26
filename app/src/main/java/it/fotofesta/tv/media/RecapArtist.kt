package it.fotofesta.tv.media

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import androidx.core.content.res.ResourcesCompat
import it.fotofesta.tv.R
import kotlin.math.max
import kotlin.math.roundToInt

/** Disegna le immagini delle scene del video ricordo: titolo, foto con il nome, dediche e ringraziamenti. */
class RecapArtist(context: Context, private val width: Int, private val height: Int) {
    private val heavy = font(context, R.font.figtree_extrabold)
    private val medium = font(context, R.font.figtree_semibold)
    /** Le misure sono pensate per 720 righe. */
    private val unit = height / 720f

    /** Titolo della festa e data, su una foto sfocata. */
    fun title(photo: Bitmap?, title: String, subtitle: String): RecapEncoder.Layers {
        val base = backdrop(photo, dim = 0.55f)
        val canvas = Canvas(base)
        val heading = fitted(title, heavy, 84f, width * 0.84f, height * 0.5f, maxLines = 3)
        val small = layout(subtitle, medium, 34f, width * 0.84f, SOFT)
        val total = heading.height + 26 * unit + small.height
        centered(canvas, heading, (height - total) / 2)
        centered(canvas, small, (height + total) / 2 - small.height)
        photo?.recycle()
        return RecapEncoder.Layers(base)
    }

    /** Foto intera sulla stessa foto sfocata; in basso chi l'ha mandata e i cuori ricevuti. */
    fun picture(photo: Bitmap, sender: String?, votes: Int): RecapEncoder.Layers {
        val base = backdrop(photo, dim = 0.45f)
        val label = listOfNotNull(sender?.trim()?.takeIf(String::isNotEmpty), votes.takeIf { it > 0 }?.let { "❤️ $it" }).joinToString("   ")
        if (label.isEmpty()) return RecapEncoder.Layers(base, photo)
        val overlay = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(overlay)
        val text = layout(label, medium, 32f, width * 0.7f, Color.WHITE, maxLines = 1, align = Layout.Alignment.ALIGN_NORMAL)
        val textWidth = text.getLineWidth(0)
        val left = 40 * unit
        val bottom = height - 40 * unit
        val box = RectF(left, bottom - text.height - 24 * unit, left + textWidth + 48 * unit, bottom)
        canvas.drawRoundRect(box, box.height() / 2, box.height() / 2, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xB30D0F13.toInt() })
        canvas.save()
        canvas.translate(box.left + 24 * unit, box.top + 12 * unit)
        text.draw(canvas)
        canvas.restore()
        return RecapEncoder.Layers(base, photo, overlay)
    }

    fun dedication(text: String, name: String?): RecapEncoder.Layers {
        val base = gradient()
        val canvas = Canvas(base)
        val quote = fitted("“$text”", heavy, 60f, width * 0.8f, height * 0.6f, maxLines = 7)
        val author = name?.trim()?.takeIf(String::isNotEmpty)?.let { layout(it, medium, 36f, width * 0.8f, Color.WHITE, maxLines = 1) }
        val total = quote.height + (author?.let { it.height + 30 * unit } ?: 0f)
        centered(canvas, quote, (height - total) / 2)
        author?.let { centered(canvas, it, (height + total) / 2 - it.height) }
        return RecapEncoder.Layers(base)
    }

    fun thanks(title: String, names: List<String>, numbers: String): RecapEncoder.Layers {
        val base = gradient()
        val canvas = Canvas(base)
        val heading = fitted(title, heavy, 72f, width * 0.84f, height * 0.25f, maxLines = 2)
        val list = names.takeIf { it.isNotEmpty() }?.let { fitted(it.joinToString("  ·  "), medium, 38f, width * 0.8f, height * 0.42f, maxLines = 9) }
        val small = layout(numbers, medium, 30f, width * 0.84f, SOFT)
        val gap = 30 * unit
        val total = heading.height + small.height + gap + (list?.let { it.height + gap } ?: 0f)
        var top = (height - total) / 2
        centered(canvas, heading, top)
        top += heading.height + gap
        list?.let {
            centered(canvas, it, top)
            top += it.height + gap
        }
        centered(canvas, small, top)
        return RecapEncoder.Layers(base)
    }

    /** La foto ingrandita a tutto fotogramma e molto sfocata (rimpicciolita e riallargata), scurita di [dim]. */
    private fun backdrop(photo: Bitmap?, dim: Float): Bitmap {
        if (photo == null) return gradient()
        val base = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(base)
        val smooth = Paint(Paint.FILTER_BITMAP_FLAG)
        val tiny = Bitmap.createBitmap(BLUR_WIDTH, BLUR_WIDTH * height / width, Bitmap.Config.ARGB_8888)
        val scale = max(tiny.width.toFloat() / photo.width, tiny.height.toFloat() / photo.height)
        val shownWidth = photo.width * scale
        val shownHeight = photo.height * scale
        // Prima a metà strada: ridotta in un colpo solo una foto grande diventerebbe a macchie.
        val half = Bitmap.createScaledBitmap(photo, (shownWidth * 4).roundToInt().coerceAtLeast(1), (shownHeight * 4).roundToInt().coerceAtLeast(1), true)
        Canvas(tiny).drawBitmap(
            half, null,
            RectF((tiny.width - shownWidth) / 2, (tiny.height - shownHeight) / 2, (tiny.width + shownWidth) / 2, (tiny.height + shownHeight) / 2),
            smooth,
        )
        if (half !== photo) half.recycle()
        // Un raddoppio alla volta: in un colpo solo si vedrebbero i quadretti dell'immagine piccola.
        var soft = tiny
        repeat(3) {
            val larger = Bitmap.createScaledBitmap(soft, soft.width * 2, soft.height * 2, true)
            soft.recycle()
            soft = larger
        }
        canvas.drawBitmap(soft, null, RectF(0f, 0f, width.toFloat(), height.toFloat()), smooth)
        soft.recycle()
        canvas.drawColor(Color.argb((dim * 255).roundToInt(), 0, 0, 0))
        return base
    }

    /** Sfondo con i colori dell'app, scuro abbastanza per il testo bianco. */
    private fun gradient(): Bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).also {
        val paint = Paint().apply {
            shader = LinearGradient(0f, 0f, width.toFloat(), height.toFloat(), intArrayOf(0xFF8A3524.toInt(), 0xFF7A2450.toInt(), 0xFF3C2C78.toInt()), null, Shader.TileMode.CLAMP)
        }
        Canvas(it).drawRect(0f, 0f, width.toFloat(), height.toFloat(), paint)
    }

    /** Testo nella misura più grande che sta nello spazio. */
    private fun fitted(text: String, typeface: Typeface, size: Float, maxWidth: Float, maxHeight: Float, maxLines: Int): StaticLayout {
        var current = size
        while (true) {
            val result = layout(text, typeface, current, maxWidth, Color.WHITE)
            if ((result.lineCount <= maxLines && result.height <= maxHeight) || current <= MIN_TEXT) {
                return if (result.lineCount <= maxLines) result else layout(text, typeface, current, maxWidth, Color.WHITE, maxLines)
            }
            current *= 0.9f
        }
    }

    private fun layout(
        text: String,
        typeface: Typeface,
        size: Float,
        maxWidth: Float,
        color: Int,
        maxLines: Int = Int.MAX_VALUE,
        align: Layout.Alignment = Layout.Alignment.ALIGN_CENTER,
    ): StaticLayout {
        val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            this.typeface = typeface
            textSize = size * unit
            this.color = color
        }
        return StaticLayout.Builder.obtain(text, 0, text.length, paint, maxWidth.roundToInt())
            .setAlignment(align)
            .setLineSpacing(0f, 1.08f)
            .setMaxLines(maxLines)
            .setEllipsize(android.text.TextUtils.TruncateAt.END)
            .build()
    }

    private fun centered(canvas: Canvas, layout: StaticLayout, top: Float) {
        canvas.save()
        canvas.translate((width - layout.width) / 2f, top)
        layout.draw(canvas)
        canvas.restore()
    }

    private fun font(context: Context, id: Int): Typeface = runCatching { ResourcesCompat.getFont(context, id) }.getOrNull() ?: Typeface.DEFAULT_BOLD

    private companion object {
        const val SOFT = 0xFFE3E6EC.toInt()
        const val BLUR_WIDTH = 48
        const val MIN_TEXT = 22f
    }
}
