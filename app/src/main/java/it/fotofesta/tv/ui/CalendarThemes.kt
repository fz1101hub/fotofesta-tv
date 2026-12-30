package it.fotofesta.tv.ui

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Matrix
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathOperation
import androidx.compose.ui.unit.dp
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.sin
import kotlin.random.Random

// ---------------------------------------------------------------------------------------------
// Gli otto temi del calendario a sorpresa. Sfondi in unità di 960 per 540, caselle alte 110.
// ---------------------------------------------------------------------------------------------

private val Paper = rgb(0xFFFAF0)

/** Un filo che pende in [spans] campate larghe quanto lo schermo: il suo tracciato, e dove sta ognuno dei [per] oggetti per campata. */
private class Strand(spans: Int, y: Float, drop: Float, per: Int) {
    class Spot(val x: Float, val y: Float, val index: Int)

    val path: String
    val spots: List<Spot>

    init {
        val w = 960f / spans
        path = "M0 $y" + (0 until spans).joinToString("") { " Q${(it + .5f) * w} ${y + 2 * drop} ${(it + 1) * w} $y" }
        spots = (0 until spans).flatMap { k ->
            (0 until per).map { j ->
                val t = (j + .5f) / per
                Spot((k + t) * w, y + 4 * drop * t * (1 - t), k * per + j)
            }
        }
    }
}

/** Quanto scende un filo appeso ogni [span] unità, nel punto [x]. */
private fun sag(x: Float, span: Float, drop: Float): Float {
    val t = x % span / span
    return 4 * drop * t * (1 - t)
}

private fun Random.between(low: Float, high: Float) = low + nextFloat() * (high - low)

/** Se un puntino in ([x], [y]) sta dietro al titolo: accanto alle lettere sembrerebbe punteggiatura. */
private fun behindTitle(x: Float, y: Float) = x < 500 && y > 36 && y < 116

private fun Pen.speck(x: Float, y: Float, radius: Float, color: Color) {
    if (!behindTitle(x, y)) circle(x, y, radius, color)
}

private fun Pen.stars(count: Int, seed: Int, bottom: Float, color: Color = Color.White) {
    val random = Random(seed)
    repeat(count) { speck(random.nextFloat() * 960, random.nextFloat() * bottom, random.between(.5f, 1.9f), color.copy(alpha = random.between(.25f, .85f))) }
}

private fun star(x: Float, y: Float, points: Int, outer: Float, inner: Float): String = (0 until points * 2).joinToString("", postfix = "Z") { i ->
    val r = if (i % 2 == 0) outer else inner
    val t = -PI.toFloat() / 2 + i * PI.toFloat() / points
    (if (i == 0) "M" else "L") + "${x + r * cos(t)} ${y + r * sin(t)}"
}

/** Una nuvola larga circa 150, appoggiata su y = 0. */
private fun Pen.cloud(x: Float, y: Float, zoom: Float, color: Color) = at(x, y, zoom = zoom) {
    circle(0f, 0f, 30f, color)
    circle(40f, -14f, 40f, color)
    circle(92f, -4f, 34f, color)
    circle(130f, 8f, 24f, color)
    rect(-30f, 0f, 184f, 60f, color)
}

private const val PLANE = "M0 -14 C3 -14 3.4 -8 3.4 -4 L16 5 V9 L3.4 5 L2.6 13 L6 16 V18.5 L0 17 L-6 18.5 V16 L-2.6 13 L-3.4 5 L-16 9 V5 L-3.4 -4 C-3.4 -8 -3 -14 0 -14Z"

// ------------------------------------------------------------------------------- Avvento

/** Finestre nella neve: le persiane si aprono sulla luce accesa. */
internal object AdventArt : CalendarArt(
    accent = rgb(0xFFD27A), button = rgb(0x265452), selected = rgb(0x9C3530), glow = rgb(0xFFC862),
    sky = listOf(rgb(0x061019), rgb(0x0B2229), rgb(0x12363A)), gap = 13.dp, rise = .1f, tall = 1.08f, wide = 1.25f,
) {
    private val Frame = rgb(0xF4EAD8)
    private val Light = rgb(0xFFD873)
    private val DarkInk = rgb(0x5B2A12)
    private val DayInk = rgb(0x5F5646)

    /** Persiane e stecche: rosse, verdi e color legno. */
    private val shutters = listOf(rgb(0xB23A35) to rgb(0x8F2B28), rgb(0x2F7D58) to rgb(0x22603F), rgb(0xD9C8A4) to rgb(0xB9A57D))
    private val numbers = listOf(rgb(0x8F2B28), rgb(0x22603F), rgb(0x6B5A35))
    override val inks = numbers.map { Ink(it, Paper, 4.5f) } + listOf(Ink(DarkInk, Light, 4.5f), Ink(DayInk, Frame, 4.5f), Ink(rgb(0x7C2A27), Frame, 4.5f))

    private fun kind(box: ArtBox) = (box.index + box.row) % 3

    override fun Pen.land() {
        val random = Random(7)
        glow(200f, 560f, 420f, rgb(0xFFB85C).copy(alpha = .2f))
        stars(70, 11, 330f)
        fill("M0 470 Q160 430 330 468 T700 462 T960 446 V540 H0Z", rgb(0x17434A))
        val trees = (0 until 26).joinToString("") { i ->
            val x = i * 40 + random.between(-10f, 10f)
            val h = random.between(48f, 104f)
            val y = random.between(500f, 516f)
            "M$x ${y - h} l${h * .3f} ${h * .42f} h${-h * .12f} l${h * .24f} ${h * .3f} h${-h * .14f} l${h * .2f} ${h * .28f} h${-h * .96f} l${h * .2f} ${-h * .28f} h${-h * .14f} l${h * .24f} ${-h * .3f} h${-h * .12f}Z"
        }
        fill(trees, rgb(0x1F5553))
        fill("M0 512 Q200 488 440 510 T960 498 V540 H0Z", rgb(0xDFEEF2).copy(alpha = .92f))
        repeat(70) { speck(random.nextFloat() * 960, random.nextFloat() * 540, random.between(1f, 3f), Color.White.copy(alpha = random.between(.25f, .75f))) }
    }

    override fun Pen.hang() {
        val random = Random(3)
        // Il ramo di pino: tanti aghi in tre verdi, un tracciato per colore.
        val needles = List(3) { StringBuilder() }
        repeat(120) { i ->
            val x = i * 8f + 4
            needles[i % 3].append("M$x ${2 + sag(x, 240f, 13f)} q${random.between(-5f, 5f)} 9 ${random.between(-7f, 7f)} ${random.between(11f, 17f)}")
        }
        needles.zip(listOf(rgb(0x2C7A52), rgb(0x236344), rgb(0x3B8D61))).forEach { (d, color) -> line(d.toString(), color, 3f) }
        val bulbs = listOf(rgb(0xFF6B5E), rgb(0xFFD76A), rgb(0xFFF3D6), rgb(0x58C98A))
        Strand(4, 2f, 13f, 6).spots.forEach { spot ->
            val color = bulbs[spot.index % 4]
            glow(spot.x, spot.y + 11, 15f, color.copy(alpha = .55f))
            circle(spot.x, spot.y + 11, 4.6f, color)
        }
    }

    private fun Pen.frame(w: Float, h: Float) {
        rect(1f, 4f, w, h, shade, 9f)
        rect(0f, 0f, w, h, Frame, 9f)
    }

    fun Pen.snow(w: Float) = fill(
        "M-2 5 Q-3 -4 7 -4 Q${w * .3f} -9 ${w * .5f} -4 T${w - 6} -4 Q${w + 3} -4 ${w + 2} 5 Q${w * .92f} 9 ${w * .82f} 4 Q${w * .7f} 10 ${w * .58f} 4 Q${w * .45f} 9 ${w * .3f} 4 Q${w * .15f} 10 -2 5Z",
        Color.White,
    )

    /** Una persiana alta [h]; socchiusa ([ajar]) si vede di scorcio, con il lato libero più corto. */
    fun Pen.shutter(w: Float, h: Float, box: ArtBox, right: Boolean, ajar: Boolean) {
        val (wood, slats) = shutters[kind(box)]
        fill(
            when {
                !ajar -> "M0 0H${w}V${h}H0Z"
                right -> "M$w 0 L0 5 V${h - 5} L$w ${h}Z"
                else -> "M0 0 L$w 5 V${h - 5} L0 ${h}Z"
            },
            wood,
        )
        repeat(7) { rect(5f, h * .1f + it * h * .118f, w - 10, h * .055f, slats, 1.5f) }
    }

    /** Il davanzale, con il giorno. */
    fun Pen.sill(w: Float, h: Float, box: ArtBox) {
        rect(0f, h - 21, w, 21f, Frame, 7f)
        day(w / 2, h - 6.5f, box.day, DayInk, room = w - 8)
    }

    fun Pen.disc(w: Float, h: Float, box: ArtBox) {
        circle(w / 2, h * .41f, h * .25f, Paper)
        number(w / 2, h * .515f, h * .3f, box.label, numbers[kind(box)])
    }

    override fun Pen.closed(w: Float, h: Float, box: ArtBox) {
        frame(w, h)
        val half = w / 2 - EDGE
        rect(EDGE, EDGE, w - 2 * EDGE, h - 2 * EDGE - 3, rgb(0x5B4A2E), 4f)
        at(EDGE, EDGE) { shutter(half - 1, h - 15, box, right = false, ajar = false) }
        at(w / 2 + 1, EDGE) { shutter(half - 1, h - 15, box, right = true, ajar = false) }
        disc(w, h, box)
        sill(w, h, box)
        snow(w)
    }

    override fun Pen.ready(w: Float, h: Float, box: ArtBox) {
        frame(w, h)
        rect(EDGE, EDGE, w - 2 * EDGE, h - 15, Light, 4f)
        val open = (w - 2 * EDGE) * .21f
        at(EDGE, EDGE) { shutter(open, h - 15, box, right = false, ajar = true) }
        at(w - EDGE - open, EDGE) { shutter(open, h - 15, box, right = true, ajar = true) }
        number(w / 2, h * .58f, h * .32f, box.label, DarkInk)
        day(w / 2, h * .77f, box.day, DarkInk, 10.5f, room = w - 2 * EDGE - 2 * open - 4)
        snow(w)
    }

    override fun Pen.under(w: Float, h: Float, box: ArtBox) = frame(w, h)
    override fun photo(w: Float, h: Float) = Rect(EDGE, EDGE, w - EDGE, h - EDGE - 3)

    override fun Pen.over(w: Float, h: Float, box: ArtBox) {
        line("M${w / 2} $EDGE v${h - 15} M$EDGE ${EDGE + (h - 15) / 2} h${w - 2 * EDGE}", Frame, 3f)
        rect(w / 2 - 14, h - 24, 28f, 19f, Frame, 6f)
        number(w / 2, h - 9.5f, 14f, box.label, rgb(0x7C2A27))
        snow(w)
    }

    const val EDGE = 6f
}

// ---------------------------------------------------------------------------- Compleanno

/** Pacchi regalo: salta il coperchio ed esce la foto. */
internal object BirthdayArt : CalendarArt(
    accent = rgb(0xFFC94D), button = rgb(0x71357F), selected = rgb(0xA8326E), glow = rgb(0xFFD34D),
    sky = listOf(rgb(0x1C0D3A), rgb(0x3A1660), rgb(0x7A2A78)), gap = 20.dp, rise = .36f, tall = 1f, wide = 1.3f,
) {
    private val Night = rgb(0x3A1660)
    private val DayInk = rgb(0x5F4A76)

    /** Carta e nastro. */
    private val wraps = listOf(
        rgb(0xFF6FAE) to rgb(0xFFD34D), rgb(0x4FC9D6) to rgb(0xFFF3DC), rgb(0xFFB23F) to rgb(0xE8455F), rgb(0x9D86FF) to rgb(0xFFD34D), rgb(0x5FD08F) to rgb(0xFF6FAE),
    )
    private val flags = listOf(rgb(0xFFC145), rgb(0xFF6FAE), rgb(0x4FD6C6), rgb(0x9D86FF), rgb(0xFF8A5B))
    override val inks = listOf(Ink(Night, Paper, 4.5f), Ink(DayInk, Paper, 4.5f))

    private fun wrap(box: ArtBox) = wraps[(box.index * 2 + box.row) % wraps.size]

    override fun Pen.land() {
        glow(820f, 520f, 420f, rgb(0xFF6FAE).copy(alpha = .42f))
        glow(60f, 520f, 360f, rgb(0xFFB545).copy(alpha = .25f))
        val random = Random(5)
        repeat(75) { i ->
            val x = random.nextFloat() * 960
            val y = random.nextFloat() * 540
            at(x, y, turn = random.nextFloat() * 180) {
                val color = flags[i % 5].copy(alpha = random.between(.35f, .85f))
                val long = random.between(4f, 9f)
                if (!behindTitle(x, y)) rect(0f, 0f, long, 3f, color, 1f)
            }
        }
    }

    override fun Pen.hang() {
        val strand = Strand(3, 0f, 20f, 9)
        line(strand.path, Color.White.copy(alpha = .7f), 1.6f)
        strand.spots.forEach { (x, y, i) ->
            fill("M${x - 12} ${y - 1} h24 l-12 25Z", flags[i % 5])
            fill("M${x - 12} ${y - 1} h24 l-2 4 h-20Z", Color.Black.copy(alpha = .12f))
        }
    }

    /** La scatola senza coperchio, con la carta a righe o a pallini. */
    fun Pen.body(w: Float, h: Float, box: ArtBox) {
        val (paper, ribbon) = wrap(box)
        val top = h * LID
        within(Pen.box(5f, top, w - 10, h - top, 8f)) {
            rect(5f, top, w - 10, h - top, paper)
            if (box.index % 2 == 1) {
                for (k in 0..(w / 22).toInt()) rect(5f + k * 22, top, 9f, h, Color.White.copy(alpha = .2f))
            } else {
                for (row in 0..4) for (k in 0..(w / 20).toInt()) circle(14f + k * 20 + row % 2 * 10, top + 12 + row * 20, 3.4f, Color.White.copy(alpha = .28f))
            }
            rect(5f, top, w - 10, 9f, Color.Black.copy(alpha = .16f))
        }
        rect(w / 2 - 9, top, 18f, h - top, ribbon)
    }

    fun Pen.lid(w: Float, h: Float, box: ArtBox) {
        val (paper, ribbon) = wrap(box)
        val deep = h * LID
        rect(0f, deep * .35f, w, deep * .75f, paper, 6f)
        rect(0f, deep * .35f, w, deep * .75f, Color.White.copy(alpha = .16f), 6f)
        rect(w / 2 - 9, deep * .35f, 18f, deep * .75f, ribbon)
        at(w / 2, deep * .38f) {
            fill("M0 0 C-10 -24 -38 -22 -34 -6 C-32 4 -12 4 0 0 C10 -24 38 -22 34 -6 C32 4 12 4 0 0Z", ribbon)
            line("M-6 -4 C-14 -14 -26 -13 -26 -7 M6 -4 C14 -14 26 -13 26 -7", Color.Black.copy(alpha = .18f), 3f)
            rect(-7f, -8f, 14f, 12f, ribbon, 4f)
            rect(-7f, -8f, 14f, 12f, Color.Black.copy(alpha = .12f), 4f)
        }
    }

    fun Pen.tag(w: Float, h: Float, box: ArtBox) {
        val wide = (dayWidth(box.day) + 12).coerceIn(h * .5f, w * .74f)
        rect((w - wide) / 2, h * .38f, wide, h * .53f, Paper, 14f)
        number(w / 2, h * .665f, h * .29f, box.label, Night)
        day(w / 2, h * .825f, box.day, DayInk, room = wide - 6)
    }

    override fun Pen.closed(w: Float, h: Float, box: ArtBox) {
        rect(4f, h * .2f, w - 6, h * .85f, shade, 10f)
        body(w, h, box)
        lid(w, h, box)
        tag(w, h, box)
    }

    override fun Pen.ready(w: Float, h: Float, box: ArtBox) {
        val top = h * LID
        rect(4f, h * .2f, w - 6, h * .85f, shade, 10f)
        // Luce e stelline dalla scatola socchiusa.
        glow(w * .42f, top - 6, w * .5f, rgb(0xFFE98F).copy(alpha = .75f))
        fill(star(16f, -2f, 4, 11f, 4f), rgb(0xFFF3B0))
        fill(star(40f, -14f, 4, 8f, 3f), rgb(0xFF9CCB))
        fill(star(-2f, -18f, 4, 7f, 2.6f), rgb(0x8FF0E2))
        body(w, h, box)
        rect(5f, top - 2, w - 10, 8f, rgb(0xFFF0A8), 4f)
        at(w, top - 7, turn = 9f) { at(-w, -top) { lid(w, h, box) } }
        tag(w, h, box)
    }

    override fun silhouette(w: Float, h: Float, box: ArtBox, state: DoorState): Path {
        val top = h * LID
        val body = Pen.box(5f, top, w - 10, h - top, 8f)
        if (state == DoorState.OPENED) return Pen.box(8f, 1f, w - 16, h * .8f, 8f) + Pen.box(0f, h * .7f + 1, w, h * .3f, 8f)
        val lid = Pen.box(0f, top * .35f, w, top * .75f, 6f) + Pen.path("M${w / 2} ${top * .5f} C${w / 2 - 10} ${top * .38f - 24} ${w / 2 - 38} ${top * .38f - 22} ${w / 2 - 34} ${top * .38f - 4} L${w / 2 + 34} ${top * .38f - 4} C${w / 2 + 38} ${top * .38f - 22} ${w / 2 + 10} ${top * .38f - 24} ${w / 2} ${top * .5f}Z")
        if (state == DoorState.CLOSED) return body + lid
        // Il coperchio alzato come in ready, e la fessura da cui esce la luce.
        lid.translate(Offset(-w, -top))
        lid.transform(Matrix().apply { rotateZ(9f) })
        lid.translate(Offset(w, top - 7))
        return body + lid + Pen.path("M5 ${top + 2} H${w - 5} L$w ${top - 7} L${w * .012f} ${top - 7 - w * .156f}Z")
    }

    override fun Pen.under(w: Float, h: Float, box: ArtBox) {
        rect(4f, 6f, w - 6, h, shade, 10f)
        rect(8f, 1f, w - 16, h * .8f, Color.White, 8f)
    }

    override fun photo(w: Float, h: Float) = Rect(12f, 5f, w - 12, h * .8f)

    override fun Pen.over(w: Float, h: Float, box: ArtBox) {
        within(Pen.box(0f, h * .7f, w, h * .3f)) { body(w, h, box) }
        line("M6 ${h * .7f} h${w - 12}", Color.Black.copy(alpha = .22f), 2.4f)
        rect(w / 2 - 20, h * .755f, 40f, h * .19f, Paper, 9f)
        number(w / 2, h * .9f, h * .15f, box.label, Night)
    }

    const val LID = .24f
}

private operator fun Path.plus(other: Path) = Path.combine(PathOperation.Union, this, other)
private operator fun Strand.Spot.component1() = x
private operator fun Strand.Spot.component2() = y
private operator fun Strand.Spot.component3() = index

// ---------------------------------------------------------------------------- Matrimonio

/** Buste con la ceralacca: la foto esce come un invito. */
internal object WeddingArt : CalendarArt(
    accent = rgb(0xF0CF9A), button = rgb(0x6A3C4F), selected = rgb(0x9C2F45), glow = rgb(0xFFE3B0),
    sky = listOf(rgb(0x1F111C), rgb(0x3B1F30), rgb(0x6B3A4C)), gap = 18.dp, rise = .36f, tall = .98f, wide = 1.4f,
) {
    private val Wax = rgb(0x9C2F45)
    private val Berry = rgb(0x7C3B4F)
    private val Gold = rgb(0xD9B373)
    private val DayInk = rgb(0x6A5043)
    private val Fold = rgb(0x7A5A48)
    private val papers = listOf(rgb(0xFBF1E4), rgb(0xF3CFD0), rgb(0xD5DFCD), rgb(0xF1DFC3))
    private val Card = rgb(0xFFFDF8)
    override val inks = papers.map { Ink(DayInk, it, 4.5f) } + listOf(Ink(rgb(0xFFE9DC), Wax, 4.5f), Ink(Berry, Card, 4.5f), Ink(rgb(0x7A5B4E), Card, 4.5f))

    fun paper(box: ArtBox) = papers[(box.index + box.row) % papers.size]

    override fun Pen.land() {
        glow(480f, 560f, 520f, rgb(0xF7C9A6).copy(alpha = .3f))
        glow(900f, 60f, 260f, rgb(0xE9A9BD).copy(alpha = .18f))
        val random = Random(9)
        repeat(40) { circle(random.nextFloat() * 960, random.between(120f, 540f), random.between(2f, 8f), rgb(0xFFE1B8).copy(alpha = random.between(.05f, .2f))) }
    }

    override fun Pen.hang() {
        rect(20f, 20f, 920f, 500f, accent.copy(alpha = .28f), 16f, line = 1f)
        val random = Random(4)
        line(Strand(2, 4f, 20f, 1).path, rgb(0x7D9A7C), 2f)
        val greens = listOf(rgb(0x8FB08C), rgb(0x6F9472), rgb(0xA9C3A0), rgb(0x587E63))
        repeat(148) { i ->
            val x = i * 6.5f
            at(x, 7 + sag(x, 480f, 20f), turn = (if (i % 2 == 1) 35 else 145) + random.between(-15f, 15f)) {
                val long = random.between(6.5f, 10.5f)
                oval(long, 0f, long, 3.6f, greens[i % 4])
            }
        }
        val petals = listOf(rgb(0xFFF6EE), rgb(0xF6C9CF), rgb(0xFBE3D0))
        repeat(11) { k ->
            val x = 30f + k * 90
            val r = if (k % 2 == 1) 9f else 12f
            at(x, 7 + sag(x, 480f, 20f)) {
                repeat(6) { petal -> at(0f, 0f, turn = petal * 60f) { oval(0f, -r * .55f, r * .42f, r * .62f, petals[k % 3]) } }
                circle(0f, 0f, r * .3f, rgb(0xE2B35C))
            }
        }
    }

    /** Il davanti della busta, sotto la linguetta: con l'apertura a V, da cui si vede quello che c'è dentro. */
    fun Pen.pocket(w: Float, h: Float, box: ArtBox, top: Float) {
        fill("M0 $top L${w / 2} ${top + h * .42f} L$w $top V${h - 6} Q$w $h ${w - 6} $h H6 Q0 $h 0 ${h - 6}Z", paper(box))
        line("M1 $top L${w / 2} ${top + h * .42f} L${w - 1} $top", Fold.copy(alpha = .35f), 1.5f)
    }

    fun Pen.flap(w: Float, h: Float, box: ArtBox) {
        val tip = h * .56f
        fill("M0 6 Q0 0 6 0 H${w - 6} Q$w 0 $w 6 L${w / 2 + 6} ${tip - 4} Q${w / 2} ${tip + 2} ${w / 2 - 6} ${tip - 4}Z", paper(box))
        fill("M2 2 H${w - 2} L${w / 2} ${tip}Z", Color.White.copy(alpha = .22f))
        line("M1 6 L${w / 2 - 6} ${tip - 4} Q${w / 2} ${tip + 2} ${w / 2 + 6} ${tip - 4} L${w - 1} 6", Fold.copy(alpha = .4f), 1.4f)
    }

    fun Pen.seal(w: Float, h: Float, box: ArtBox) {
        val r = h * .2f
        val y = h * .56f - 2
        // Un bordo irregolare, come la cera schiacciata.
        val edge = (0 until 14).joinToString("", postfix = "Z") { k ->
            val t = k / 14f * 2 * PI.toFloat()
            val out = r * (1 + .07f * sin(k * 2.4f)) + 2.5f
            (if (k == 0) "M" else "L") + "${w / 2 + out * cos(t)} ${y + out * sin(t)}"
        }
        fill(edge, Wax)
        line(edge, Wax, 2f)
        circle(w / 2, y, r * .84f, rgb(0xC95A6E), line = 1.6f)
        number(w / 2, y + r * .4f, r * 1.14f, box.label, rgb(0xFFE9DC))
    }

    private fun Pen.back(w: Float, h: Float, box: ArtBox) {
        rect(1f, 5f, w, h, shade, 7f)
        rect(0f, 0f, w, h, paper(box), 6f)
    }

    override fun Pen.closed(w: Float, h: Float, box: ArtBox) {
        back(w, h, box)
        line("M2 ${h - 4} L${w * .42f} ${h * .5f} M${w - 2} ${h - 4} L${w * .58f} ${h * .5f}", Fold.copy(alpha = .28f), 1.4f)
        flap(w, h, box)
        seal(w, h, box)
        day(w / 2, h * .925f, box.day, DayInk, room = w - 12)
    }

    override fun Pen.ready(w: Float, h: Float, box: ArtBox) {
        fill("M3 3 L${w / 2} ${-h * .3f} L${w - 3} 3Z", paper(box))
        fill("M3 3 L${w / 2} ${-h * .3f} L${w - 3} 3Z", Fold.copy(alpha = .2f))
        back(w, h, box)
        rect(0f, 0f, w, h, Fold.copy(alpha = .3f), 6f)
        rect(9f, -13f, w - 18, h * .66f, Card, 4f)
        rect(13f, -9f, w - 26, h * .66f - 8, Gold, 2f, line = 1f)
        number(w / 2, h * .28f, h * .32f, box.label, Berry)
        day(w / 2, h * .43f, box.day, rgb(0x7A5B4E), room = w - 34)
        pocket(w, h, box, h * .42f)
        at(w / 2, h * .88f) { fill("M0 5 C-10 -4 -14 1 -11 6 C-9 10 -4 12 0 16 C4 12 9 10 11 6 C14 1 10 -4 0 5Z", rgb(0xA8324A)) }
    }

    override fun silhouette(w: Float, h: Float, box: ArtBox, state: DoorState): Path {
        val envelope = Pen.box(0f, 0f, w, h, 7f)
        return if (state == DoorState.READY) envelope + Pen.path("M3 3 L${w / 2} ${-h * .3f} L${w - 3} 3Z") + Pen.box(9f, -13f, w - 18, h * .5f, 4f) else envelope
    }

    override fun Pen.under(w: Float, h: Float, box: ArtBox) {
        rect(1f, 5f, w, h, shade, 7f)
        rect(0f, 0f, w, h, rgb(0xFFFAF2), 6f)
        number(w / 2, h - 6.5f, 16f, box.label, Berry)
    }

    override fun photo(w: Float, h: Float) = Rect(6f, 6f, w - 6, h - 24)
    override fun Pen.over(w: Float, h: Float, box: ArtBox) = rect(6f, 6f, w - 12, h - 30, Gold, 3f, line = 1.4f)
}

// ------------------------------------------------------------------------------- Viaggio

/** Francobolli: aperti, prendono il timbro postale. */
internal object TripArt : CalendarArt(
    accent = rgb(0xFFD487), button = rgb(0x1E5678), selected = rgb(0xA8451F), glow = rgb(0xFFE08A),
    sky = listOf(rgb(0x0A1C3F), rgb(0x1F5480), rgb(0xF0A374)), gap = 15.dp, rise = .06f, tall = .9f, wide = 1.25f,
) {
    private val Brown = rgb(0x4A2A00)
    private val Sun = rgb(0xFFD34D)

    /** Colore del francobollo e delle sue scritte. */
    private val stamps = listOf(
        rgb(0xC9402F) to Color.White, rgb(0x1C7770) to Color.White, rgb(0xF2B33D) to Brown, rgb(0x3A6CAD) to Color.White, rgb(0x7C52A2) to Color.White, rgb(0xEB9A4C) to Brown,
    )
    override val inks = stamps.map { Ink(it.second, it.first, 4.5f) } + Ink(Brown, Sun, 4.5f)

    private fun smallCloud(pen: Pen, x: Float, y: Float, zoom: Float, alpha: Float) = pen.at(x, y, zoom = zoom) {
        // In un tracciato solo: con le trasparenze le forme sovrapposte si vedrebbero.
        fill("M-22 11 A22 22 0 0 1 0 -22 A28 28 0 0 1 48 -21 A22 22 0 0 1 80 11 A11 11 0 0 1 69 22 H-11 A11 11 0 0 1 -22 11Z", Color.White.copy(alpha = alpha))
    }

    override fun Pen.land() {
        glow(760f, 560f, 380f, rgb(0xFFD08A).copy(alpha = .6f))
        smallCloud(this, 90f, 478f, 1.5f, .3f)
        smallCloud(this, 560f, 500f, 1.9f, .28f)
        smallCloud(this, 850f, 430f, 1.2f, .25f)
        stars(40, 21, 150f)
    }

    override fun Pen.hang() {
        smallCloud(this, 330f, 28f, .8f, .16f)
        line("M-10 34 C180 2 300 2 420 16 S700 34 912 10", Color.White.copy(alpha = .85f), 2.6f, floatArrayOf(2f, 10f))
        at(918f, 14f, turn = 74f, zoom = 1.3f) { fill(PLANE, Color.White) }
    }

    /** La carta con i dentelli, che ha i buchi sul bordo. */
    fun Pen.perforated(w: Float, h: Float) {
        val paper = teeth(w, h)
        at(1f, 4f) { scopePath(paper, shade) }
        scopePath(paper, Paper)
    }

    private fun Pen.scopePath(path: Path, color: Color) = within(path) { rect(-6f, -6f, 4000f, 4000f, color) }

    private fun teeth(w: Float, h: Float): Path {
        val holes = Path()
        val across = floor(w / 11).toInt().coerceAtLeast(4)
        val down = floor(h / 11).toInt().coerceAtLeast(4)
        fun hole(x: Float, y: Float) = holes.addOval(Rect(x - 3.1f, y - 3.1f, x + 3.1f, y + 3.1f))
        for (k in 0..across) for (y in listOf(0f, h)) hole(k * w / across, y)
        for (k in 1 until down) for (x in listOf(0f, w)) hole(x, k * h / down)
        return Path.combine(PathOperation.Difference, Pen.box(0f, 0f, w, h), holes)
    }

    private fun Pen.stamp(w: Float, h: Float, box: ArtBox, ready: Boolean) {
        val (color, ink) = if (ready) Sun to Brown else stamps[(box.index + box.row * 2) % stamps.size]
        perforated(w, h)
        val bottom = h - EDGE
        // Il disegnino schiarisce i francobolli con le scritte scure e scurisce quelli con le scritte bianche: si leggono sempre.
        val shape = if (ready) Color.White.copy(alpha = .55f) else if (ink == Brown) Color.White.copy(alpha = .26f) else Color.Black.copy(alpha = .2f)
        within(Pen.box(EDGE, EDGE, w - 2 * EDGE, h - 2 * EDGE, 2f)) {
            rect(0f, 0f, w, h, color)
            when (box.index % 4) {
                0 -> fill("M0 $bottom L${w * .3f} ${h * .5f} L${w * .48f} ${h * .7f} L${w * .68f} ${h * .42f} L$w ${bottom}Z", shape)
                1 -> {
                    circle(w * .76f, h * .32f, h * .14f, shape)
                    fill("M0 ${h * .74f} q${w * .125f} -9 ${w * .25f} 0 t${w * .25f} 0 t${w * .25f} 0 t${w * .25f} 0 V$h H0Z", shape)
                }
                2 -> fill("M${w * .5f} $bottom V${h * .5f} h${w * .1f} V${h * .3f} h${w * .1f} V${h * .56f} h${w * .1f} V${h * .42f} l${w * .06f} ${-h * .1f} l${w * .06f} ${h * .1f} V${bottom}Z", shape)
                else -> at(w * .74f, h * .36f, turn = 58f, zoom = 1.7f) { fill(PLANE, shape) }
            }
        }
        number(w * .38f, h * .58f, h * .36f, box.label, ink)
        day(w * .38f, h * .8f, box.day, ink, room = w * .76f - 26)
    }

    override fun Pen.closed(w: Float, h: Float, box: ArtBox) = stamp(w, h, box, ready = false)
    override fun Pen.ready(w: Float, h: Float, box: ArtBox) = stamp(w, h, box, ready = true)
    override fun Pen.under(w: Float, h: Float, box: ArtBox) = perforated(w, h)
    override fun photo(w: Float, h: Float) = Rect(EDGE, EDGE, w - EDGE, h - EDGE)

    /** Il timbro postale, con il numero della casella. */
    fun Pen.postmark(box: ArtBox) {
        circle(0f, 0f, 18f, Color.Black.copy(alpha = .38f))
        circle(0f, 0f, 19f, Color.White, line = 1.7f)
        circle(0f, 0f, 14f, Color.White, line = 1.2f)
        line("M-46 -7 q7 -5 14 0 t12 0 M-46 0 q7 -5 14 0 t12 0 M-46 7 q7 -5 14 0 t12 0", Color.White, 1.7f)
        number(0f, 5.6f, 16f, box.label, Color.White)
    }

    override fun Pen.over(w: Float, h: Float, box: ArtBox) = at(w - 32, h - 30, turn = -16f) { postmark(box) }

    const val EDGE = 9f
}

// ------------------------------------------------------------------------------- Nascita

/** Cubi di legno: il cubo si gira e mostra la foto. */
internal object BirthArt : CalendarArt(
    accent = rgb(0xFFD9A0), button = rgb(0x4A5090), selected = rgb(0x7A50BD), glow = rgb(0xFFF0B8),
    sky = listOf(rgb(0x1A1C4A), rgb(0x363A80), rgb(0x7F74B8)), gap = 16.dp, rise = .06f, tall = .98f, wide = 1.25f,
) {
    private val Wood = rgb(0xEDC894)
    private val Face = rgb(0xFFF8EA)
    private val DayInk = rgb(0x6F5B40)
    private val colors = listOf(rgb(0xC43D66), rgb(0x1F7A91), rgb(0x9E5E08), rgb(0x3F7433), rgb(0x7A50BD))
    override val inks = colors.flatMap { listOf(Ink(it, Face, 4.5f), Ink(Color.White, it, 4.5f)) } + Ink(DayInk, Face, 4.5f)

    private fun color(box: ArtBox) = colors[(box.index + box.row * 2) % colors.size]

    override fun Pen.land() {
        stars(80, 31, 420f, rgb(0xFFF3CF))
        glow(850f, 40f, 200f, rgb(0xFFEAB0).copy(alpha = .3f))
        cloud(40f, 520f, 1.2f, rgb(0xA99FD6))
        cloud(330f, 532f, 1.3f, rgb(0xB9B0E2))
        cloud(700f, 522f, 1.4f, rgb(0xA99FD6))
        cloud(180f, 546f, 1.1f, rgb(0xD9D3F2))
        cloud(540f, 548f, 1.2f, rgb(0xD9D3F2))
        cloud(850f, 546f, 1.1f, rgb(0xD9D3F2))
    }

    override fun Pen.hang() {
        // Una giostrina: stelle, nuvole e lune appese a fili di lunghezza diversa.
        val lengths = listOf(22f, 28f, 16f, 25f, 15f, 24f, 16f, 25f, 13f, 22f, 15f)
        val colors = listOf(rgb(0xFFD98A), rgb(0xFFB3C7), rgb(0xA8E6D9))
        lengths.forEachIndexed { i, y ->
            val x = 70f + i * 83
            line("M$x 0 V${y - 8}", Color.White.copy(alpha = .5f), 1f)
            when (i % 4) {
                1 -> at(x - 8, y, zoom = .17f) {
                    circle(0f, 0f, 30f, Color.White)
                    circle(40f, -14f, 40f, Color.White)
                    circle(92f, -4f, 34f, Color.White)
                    rect(-30f, -4f, 156f, 34f, Color.White, 17f)
                }
                3 -> fill("M${x + 3} ${y - 10} a10.5 10.5 0 1 0 7 15 a8.5 8.5 0 0 1 -7 -15Z", rgb(0xFFE9A8))
                else -> {
                    val shape = star(x, y, 5, 10f, 4.6f)
                    fill(shape, colors[i % 3])
                    line(shape, colors[i % 3], 3f)
                }
            }
        }
    }

    fun Pen.cube(w: Float, h: Float, lit: Boolean) {
        rect(2f, 8f, w, h, shade, 13f)
        rect(0f, SIDE, w, h - SIDE, rgb(0xC08F58), 13f)
        rect(0f, 0f, w, h - SIDE, if (lit) rgb(0xFFF1CF) else Wood, 13f)
        line("M12 5 Q${w * .4f} 9 ${w - 14} 5 M10 ${h - SIDE - 5} Q${w * .6f} ${h - SIDE - 9} ${w - 12} ${h - SIDE - 4}", rgb(0xB98650).copy(alpha = .35f), 1f)
    }

    private fun Pen.face(w: Float, h: Float, box: ArtBox, ready: Boolean) {
        cube(w, h, ready)
        rect(EDGE, EDGE, w - 2 * EDGE, h - SIDE - 2 * EDGE, if (ready) color(box) else Face, 8f)
        number(w / 2, h * .56f, h * .43f, box.label, if (ready) Color.White else color(box))
        day(w / 2, h * .75f, box.day, if (ready) Color.White else DayInk, room = w - 2 * EDGE - 8)
    }

    override fun Pen.closed(w: Float, h: Float, box: ArtBox) = face(w, h, box, ready = false)
    override fun Pen.ready(w: Float, h: Float, box: ArtBox) = face(w, h, box, ready = true)
    override fun Pen.under(w: Float, h: Float, box: ArtBox) = cube(w, h, false)
    override fun photo(w: Float, h: Float) = Rect(EDGE, EDGE, w - EDGE, h - SIDE - EDGE)
    override fun outline(photo: Rect, w: Float) = Pen.box(photo.left, photo.top, photo.width, photo.height, 8f)

    override fun Pen.over(w: Float, h: Float, box: ArtBox) {
        circle(EDGE + 14, EDGE + 14, 13f, color(box))
        number(EDGE + 14, EDGE + 19.5f, 15f, box.label, Color.White)
    }

    private const val EDGE = 9f
    private const val SIDE = 7f
}

// ------------------------------------------------------------------------------- Vacanze

/** Cabine sulla spiaggia: si apre la porta. */
internal object HolidayArt : CalendarArt(
    accent = rgb(0xFFE08A), button = rgb(0x0C687C), selected = rgb(0xB04A30), glow = rgb(0xFFF2A0),
    sky = listOf(rgb(0x06364F), rgb(0x0F7F92), rgb(0xFFB07A)), gap = 18.dp, rise = .07f, tall = 1.2f, wide = 1.15f,
) {
    private val Sea = rgb(0x134B5C)
    private val DayInk = rgb(0x4E5B61)
    private val Lit = rgb(0xFFF2A0)
    private val LitInk = rgb(0x7A3F0C)
    private val stripes = listOf(rgb(0xFF7D62), rgb(0x1FA5B5), rgb(0xFFC145), rgb(0xF28BB0), rgb(0x5AA9E6), rgb(0x54C08A))
    override val inks = listOf(Ink(Sea, Paper, 4.5f), Ink(DayInk, Paper, 4.5f), Ink(LitInk, Lit, 4.5f))

    fun color(box: ArtBox) = stripes[(box.index + box.row * 3) % stripes.size]

    override fun Pen.land() {
        glow(800f, 330f, 300f, rgb(0xFFE7A0).copy(alpha = .75f))
        circle(800f, 318f, 46f, rgb(0xFFF0B8))
        rect(0f, 318f, 960f, 150f, rgb(0x128A9C))
        val random = Random(3)
        line((0 until 46).joinToString("") { "M${random.nextFloat() * 960} ${random.between(326f, 446f)} q8 -5 16 0 t16 0" }, Color.White.copy(alpha = .32f), 1.8f)
        fill("M0 452 Q240 434 480 454 T960 446 V540 H0Z", Color.White.copy(alpha = .6f))
        fill("M0 460 Q240 442 480 462 T960 454 V540 H0Z", rgb(0xF0CF98))
        repeat(90) { circle(random.nextFloat() * 960, random.between(472f, 538f), 1.1f, rgb(0xB98C54).copy(alpha = .5f)) }
    }

    override fun Pen.hang() {
        // Lanterne di carta.
        val strand = Strand(4, 2f, 12f, 4)
        line(strand.path, Color.White.copy(alpha = .7f), 1.6f)
        val colors = listOf(rgb(0xFF7D62), rgb(0xFFE08A), Color.White, rgb(0x59D0C4))
        strand.spots.forEach { (x, y, i) ->
            oval(x, y + 12, 11f, 10f, colors[i % 4])
            line("M${x - 9.5f} ${y + 8} h19 M${x - 10.5f} ${y + 13} h21 M${x - 8} ${y + 17.5f} h16", Color.Black.copy(alpha = .12f), 1.4f)
            rect(x - 4, y, 8f, 3f, rgb(0x7A5A3A))
        }
    }

    /** La porta: dove comincia e quanto è grande. */
    fun door(w: Float, h: Float) = Rect(w * .16f, h * .3f, w * .84f, h)

    private fun walls(w: Float, h: Float) = Pen.path("M6 ${h * ROOF} L${w / 2} 4 L${w - 6} ${h * ROOF} V${h}H6Z")

    /** La cabina senza la porta. */
    fun Pen.cabin(w: Float, h: Float, box: ArtBox) {
        oval(w / 2, h, w * .52f, 6f, shade)
        within(walls(w, h)) {
            rect(0f, 0f, w, h, Paper)
            val wide = (w - 12) / 9
            for (k in 0..8 step 2) rect(6 + k * wide, 0f, wide, h, color(box))
        }
    }

    fun Pen.roof(w: Float, h: Float, box: ArtBox) {
        val d = "M2 ${h * ROOF + 3} L${w / 2} 2 L${w - 2} ${h * ROOF + 3}"
        line(d, Color.White, 7f)
        line(d, color(box), 3f)
    }

    /** La porta, con il salvagente e il numero; di [back] è solo legno. */
    fun Pen.panel(w: Float, h: Float, box: ArtBox, back: Boolean = false) {
        val door = door(w, h)
        val color = color(box)
        rect(door.left, door.top, door.width, door.height, Paper, 5f)
        rect(door.left + 4, door.top + 4, door.width - 8, door.height - 8, color, 3f, line = 2.4f)
        if (back) return
        val y = door.top + door.height * .41f
        val r = minOf(door.width * .33f, door.height * .28f)
        circle(w / 2, y, r, rgb(0xE9E4D8), line = 9f)
        // Quattro fasce colorate, un ottavo di giro ciascuna.
        val spot = PI.toFloat() / 8
        val bands = (0 until 4).joinToString("") { k ->
            val from = k * PI.toFloat() / 2 - spot
            val to = from + 2 * spot
            "M${w / 2 + r * cos(from)} ${y + r * sin(from)} A$r $r 0 0 1 ${w / 2 + r * cos(to)} ${y + r * sin(to)}"
        }
        flat(bands, color, 9f)
        number(w / 2, y + r * .36f, r * 1.02f, box.label, Sea)
        day(w / 2, h * .92f, box.day, DayInk, room = door(w, h).width - 20)
    }

    override fun Pen.closed(w: Float, h: Float, box: ArtBox) {
        cabin(w, h, box)
        panel(w, h, box)
        roof(w, h, box)
    }

    override fun Pen.ready(w: Float, h: Float, box: ArtBox) {
        cabin(w, h, box)
        val door = door(w, h)
        rect(door.left, door.top, door.width, door.height, Lit, 5f)
        number(w / 2 + 3, h * .66f, h * .29f, box.label, LitInk)
        day(w / 2 + 3, h * .79f, box.day, LitInk, 12f, room = door.width - 14)
        fill("M${door.left} ${door.top} l-13 9 V${h + 7} l13 -7Z", color(box))
        line("M${door.left} ${door.top} l-13 9 V${h + 7} l13 -7Z", Color.White, 2f)
        roof(w, h, box)
    }

    override fun Pen.under(w: Float, h: Float, box: ArtBox) {
        cabin(w, h, box)
        val door = door(w, h)
        rect(door.left - 3, door.top - 3, door.width + 6, door.height, Color.White, 6f)
    }

    override fun silhouette(w: Float, h: Float, box: ArtBox, state: DoorState): Path {
        val eaves = h * ROOF + 5
        val cabin = Pen.path("M-1 $eaves L${w / 2} -2 L${w + 1} $eaves L${w - 5} ${eaves + 2} V${h}H5V${eaves + 2}Z")
        val door = door(w, h)
        return if (state == DoorState.READY) cabin + Pen.path("M${door.left} ${door.top} l-14 9 V${h + 8} l14 -7Z") else cabin
    }

    override fun photo(w: Float, h: Float) = door(w, h).let { Rect(it.left + 1.5f, it.top + 1.5f, it.right - 1.5f, h - 7) }

    override fun Pen.over(w: Float, h: Float, box: ArtBox) {
        circle(w / 2, h * .185f, 12f, Color.White)
        number(w / 2, h * .185f + 5.2f, 14.5f, box.label, Sea)
        roof(w, h, box)
    }

    const val ROOF = .25f
}

// ----------------------------------------------------------------------------- Halloween

/** Porte stregate: si aprono cigolando, e qualcuno guarda. */
internal object HalloweenArt : CalendarArt(
    accent = rgb(0xFF9D3C), button = rgb(0x4E2C6E), selected = rgb(0xA84A12), glow = rgb(0x9DFF6A),
    sky = listOf(rgb(0x0D0718), rgb(0x24103D), rgb(0x5A2350)), gap = 22.dp, rise = .06f, tall = 1.15f, wide = 1.15f,
) {
    private val Dark = rgb(0x150A22)
    private val Iron = rgb(0x2C2338)
    private val Slime = rgb(0xB8FF7A)
    private val SlimeInk = rgb(0x1C3A08)
    private val Bone = rgb(0xFFE9C9)
    private val doors = listOf(
        rgb(0x6A4A86) to rgb(0x4E3466), rgb(0x8A4A2C) to rgb(0x66341D), rgb(0x46633F) to rgb(0x365031), rgb(0x7C3A52) to rgb(0x5C283B), rgb(0x44567C) to rgb(0x30405F),
    )
    private val DayInk = rgb(0xF0E2F2)
    private val Pumpkin = rgb(0xFF8A2A)
    override val inks = doors.flatMap { listOf(Ink(Bone, it.first, 4.5f), Ink(DayInk, it.first, 4.5f)) } + listOf(Ink(SlimeInk, Slime, 4.5f), Ink(rgb(0x2A1000), Pumpkin, 4.5f))

    fun colors(box: ArtBox) = doors[(box.index * 2 + box.row) % doors.size]

    override fun Pen.land() {
        glow(770f, 170f, 330f, accent.copy(alpha = .5f))
        circle(770f, 170f, 104f, rgb(0xFFB457))
        circle(738f, 140f, 17f, rgb(0xE8963C).copy(alpha = .55f))
        circle(800f, 205f, 24f, rgb(0xE8963C).copy(alpha = .5f))
        stars(50, 17, 260f)
        fill("M0 480 Q180 420 380 476 T760 460 T960 470 V540 H0Z", Dark)
        line("M925 540 Q915 420 932 330", Dark, 17f)
        line("M929 400 Q880 360 862 300 M880 352 Q850 350 826 330 M932 350 Q950 300 938 250 M936 300 Q960 280 965 250", Dark, 7f)
        bat(712f, 120f, .75f)
        bat(830f, 92f, .5f)
    }

    private fun Pen.bat(x: Float, y: Float, zoom: Float) = at(x, y, zoom = zoom) {
        fill("M0 0 C-6 -10 -8 -4 -10 -6 C-18 -14 -32 -12 -40 2 C-32 -3 -27 0 -25 6 C-20 0 -14 2 -12 8 C-8 4 -3 6 0 13 C3 6 8 4 12 8 C14 2 20 0 25 6 C27 0 32 -3 40 2 C32 -12 18 -14 10 -6 C8 -4 6 -10 0 0Z", Dark)
    }

    override fun Pen.hang() {
        val web = Color(0x80CDB9E0)
        line(listOf(20f, 45f, 75f, 105f).joinToString("") { q -> "M0 $q Q${q * .42f} ${q * .78f} ${q * .62f} ${q * .62f} Q${q * .78f} ${q * .42f} $q 0" } + "M0 0 L74 74 M0 0 L38 98 M0 0 L98 38", web, 1f)
        val strand = Strand(4, 1f, 10f, 3)
        line(strand.path, rgb(0x7D5A96), 1.6f)
        strand.spots.forEach { (x, y, _) -> at(x, y + 14) { lantern() } }
    }

    private fun Pen.lantern() {
        glow(0f, 0f, 26f, Pumpkin.copy(alpha = .5f))
        oval(-6f, 0f, 8f, 10f, rgb(0xE8741D))
        oval(6f, 0f, 8f, 10f, rgb(0xE8741D))
        oval(0f, 0f, 7.5f, 10.5f, rgb(0xFF9636))
        rect(-1.8f, -15f, 3.6f, 6f, rgb(0x5E8A3A), 1.5f)
        fill("M-7 -2 l3.5 -4 l2.5 4Z M7 -2 l-3.5 -4 l-2.5 4Z M-7 3 q7 6 14 0 l-2.5 .8 l-2 -1.6 l-2.5 2 l-2.5 -2 l-2 1.6Z", rgb(0xFFF2A0))
    }

    /** L'arco di pietra, rientrato di [inset]. */
    fun arch(w: Float, h: Float, inset: Float): Path {
        val spring = minOf(w * .42f, h * .5f)
        return Pen.path("M$inset $h V$spring Q$inset $inset ${w / 2} $inset Q${w - inset} $inset ${w - inset} $spring V${h}Z")
    }

    fun Pen.stone(w: Float, h: Float) = outside(arch(w, h, FRAME)) {
        within(arch(w, h, 0f)) {
            rect(0f, 0f, w, h, rgb(0x8F86A0))
            val spring = minOf(w * .42f, h * .5f)
            line("M0 $h V$spring Q0 0 ${w / 2} 0 Q$w 0 $w $spring V$h", rgb(0x5E5570), 4f, floatArrayOf(15f, 7f))
        }
    }

    /** Il battente di assi, con le cerniere di ferro e il numero; di [back] non c'è scritto niente. */
    fun Pen.planks(w: Float, h: Float, box: ArtBox, back: Boolean = false) {
        val (wood, gaps) = colors(box)
        within(arch(w, h, FRAME)) {
            rect(0f, 0f, w, h, wood)
            for (k in 1..4) rect(FRAME + k * (w - 2 * FRAME) / 5 - 1.5f, 0f, 3f, h, gaps)
            rect(0f, h * .33f, w, 7f, Iron)
            rect(0f, h * .84f, w, 7f, Iron)
        }
        if (back) return
        if (box.index % 3 == 2) eyes(w / 2, h * .22f, 1f)
        circle(w - 21, h * .6f, 4f, rgb(0xD9B24A))
        number(w / 2, h * .65f, h * .28f, box.label, Bone)
        day(w / 2, h * .785f, box.day, DayInk, 12f, room = w - 2 * FRAME - 8)
    }

    fun Pen.eyes(x: Float, y: Float, zoom: Float) = at(x, y, zoom = zoom) {
        for (side in listOf(-11f, 11f)) {
            oval(side, 0f, 7.5f, 6f, rgb(0xFFE14D))
            circle(side + 1, 0f, 2.8f, Color.Black)
        }
    }

    override fun Pen.closed(w: Float, h: Float, box: ArtBox) = at(w / 2, h, turn = TILT[box.index % TILT.size]) {
        // Tutte un po' storte, ognuna a modo suo.
        at(-w / 2, -h) {
            stone(w, h)
            planks(w, h, box)
        }
    }

    override fun Pen.ready(w: Float, h: Float, box: ArtBox) {
        within(arch(w, h, FRAME)) { rect(0f, 0f, w, h, Slime) }
        stone(w, h)
        for (x in listOf(w * .42f, w * .64f)) oval(x, h * .23f, 5.5f, 7.5f, SlimeInk)
        number(w * .54f, h * .65f, h * .34f, box.label, SlimeInk)
        day(w * .54f, h * .8f, box.day, SlimeInk, 12.5f, room = w * .92f - 2 * FRAME - 8)
        val spring = minOf(w * .42f, h * .5f)
        val leaf = "M$FRAME $spring Q$FRAME 22 20 16 L-9 34 V${h + 7} L$FRAME ${h}Z"
        fill(leaf, colors(box).first)
        line(leaf, Iron, 2f)
    }

    override fun silhouette(w: Float, h: Float, box: ArtBox, state: DoorState): Path {
        val stone = arch(w, h, 0f)
        when (state) {
            DoorState.READY -> return stone + leaf(w, h)
            DoorState.OPENED -> Unit
            DoorState.CLOSED -> {
                stone.translate(Offset(-w / 2, -h))
                stone.transform(Matrix().apply { rotateZ(TILT[box.index % TILT.size]) })
                stone.translate(Offset(w / 2, h))
            }
        }
        return stone
    }

    /** La porta spalancata, vista di taglio. */
    private fun leaf(w: Float, h: Float) = Pen.path("M$FRAME ${minOf(w * .42f, h * .5f)} Q$FRAME 22 20 16 L-9 34 V${h + 7} L$FRAME ${h}Z")

    override fun Pen.under(w: Float, h: Float, box: ArtBox) = within(arch(w, h, FRAME)) { rect(0f, 0f, w, h, Dark) }
    override fun photo(w: Float, h: Float) = Rect(FRAME, FRAME, w - FRAME, h)
    override fun outline(photo: Rect, w: Float) = arch(w, photo.bottom, FRAME)

    override fun Pen.over(w: Float, h: Float, box: ArtBox) {
        stone(w, h)
        at(w - 24, h - 20) {
            oval(0f, 0f, 19f, 16f, Pumpkin)
            oval(0f, 0f, 9f, 16f, rgb(0xFFA24A))
            rect(-2.5f, -21f, 5f, 7f, rgb(0x5E8A3A), 2f)
            number(0f, 5.8f, 16.5f, box.label, rgb(0x2A1000))
        }
    }

    const val FRAME = 9f
    private val TILT = listOf(-1.6f, 1.2f, -.8f, 1.8f, -1.3f)
}

// -------------------------------------------------------------------------------- Laurea

/** Libri: si aprono a metà, con la foto sulle pagine. */
internal object GraduationArt : CalendarArt(
    accent = rgb(0xFFD27A), button = rgb(0x73282C), selected = rgb(0x2F6E52), glow = rgb(0xFFD76A),
    sky = listOf(rgb(0x1C0A0C), rgb(0x3D1315), rgb(0x6B2420)), gap = 16.dp, rise = .06f, tall = .95f, wide = 1.3f,
) {
    private val Gold = rgb(0xFFD98A)
    private val Page = rgb(0xFFF8E8)
    private val Foil = rgb(0xFFCF52)
    private val Brown = rgb(0x5C2208)
    private val Cream = rgb(0xFFF3D8)
    private val covers = listOf(rgb(0x2F5D8A), rgb(0x8A2F36), rgb(0x2F6E52), rgb(0x80551A), rgb(0x5C4486), rgb(0x8F4426))
    override val inks = covers.map { Ink(Cream, it, 4.5f) } + listOf(Ink(Brown, Foil, 4.5f), Ink(rgb(0x7A2A22), Page, 4.5f))

    fun cover(box: ArtBox) = covers[(box.index + box.row * 2) % covers.size]

    override fun Pen.land() {
        glow(480f, 20f, 460f, rgb(0xFFB45C).copy(alpha = .26f))
        glow(120f, 560f, 360f, rgb(0xFFB45C).copy(alpha = .16f))
        val random = Random(13)
        repeat(30) { speck(random.nextFloat() * 960, random.between(100f, 540f), random.between(1f, 3.4f), Gold.copy(alpha = random.between(.12f, .42f))) }
        // Il tocco, in basso a destra.
        at(842f, 482f, turn = -8f, zoom = 1.5f) {
            fill("M-26 9 V24 Q0 38 26 24 V9 L0 20Z", rgb(0x120C0E))
            fill("M-46 0 L0 -20 L46 0 L0 20Z", rgb(0x1C1416))
            line("M-46 0 L0 -20 L46 0 L0 20Z", rgb(0x4A3034), 1.5f)
            line("M0 0 L34 8 V30", accent, 2.4f)
            fill("M30 28 h8 l2 15 h-12Z", accent)
        }
    }

    override fun Pen.hang() {
        line(Strand(2, 2f, 17f, 1).path, rgb(0x4E7A3E), 2.4f)
        val greens = listOf(rgb(0x5F9A4A), rgb(0x487D3A), rgb(0x79B060))
        repeat(110) { i ->
            val x = i * 8.8f
            val y = 2 + sag(x, 480f, 17f)
            val lean = if (i % 2 == 1) -38f else 38f
            at(x, y, turn = if (x % 480 < 240) lean else 180 - lean) { fill("M0 0 Q9 -7 21 0 Q9 7 0 0Z", greens[i % 3]) }
            if (i % 6 == 3) circle(x, y + 6, 3.4f, rgb(0xE23F3F))
        }
        for (x in listOf(0f, 480f, 960f)) at(x, 4f, zoom = .85f) {
            fill("M-3 0 L-17 46 L-7 41 L-1 49 L4 2Z M3 0 L17 46 L7 41 L1 49 L-4 2Z", rgb(0xD8322F))
            circle(0f, 0f, 9f, rgb(0xEE4A45))
        }
    }

    /** La copertina: con [ready] è dorata. */
    fun Pen.front(w: Float, h: Float, box: ArtBox, ready: Boolean) {
        rect(0f, 0f, w - 5, h - 3, if (ready) Foil else cover(box), 6f)
        rect(0f, 0f, 13f, h - 3, Color.Black.copy(alpha = .22f), 6f)
        line("M4 ${h * .18f} h6 M4 ${h * .24f} h6 M4 ${h * .76f} h6 M4 ${h * .82f} h6", Gold, 2f)
        val foil = if (ready) rgb(0x7A3A10) else Gold
        rect(19f, 8f, w - 32, h - 19, foil, 4f, line = 1.6f)
        rect(23f, 12f, w - 40, h - 27, foil, 2f, line = .7f)
        number(w / 2 + 4, h * .57f, h * .35f, box.label, if (ready) Brown else Cream)
        day(w / 2 + 4, h * .76f, box.day, if (ready) Brown else Cream, room = w - 46)
    }

    private fun Pen.shut(w: Float, h: Float, box: ArtBox, ready: Boolean) {
        rect(2f, 5f, w, h, shade, 6f)
        rect(4f, 3f, w - 3, h - 3, Cream, 4f)
        line("M${w - 3} 8 V${h - 6} M${w - 1} 8 V${h - 6}", rgb(0xC9B48A), .8f)
        if (box.index % 2 == 1) fill("M${w * .72f} ${h - 4} v11 l5 -4 l5 4 v-11Z", rgb(0xE23F3F))
        front(w, h, box, ready)
    }

    override fun Pen.closed(w: Float, h: Float, box: ArtBox) = shut(w, h, box, ready = false)
    override fun Pen.ready(w: Float, h: Float, box: ArtBox) = shut(w, h, box, ready = true)

    override fun Pen.under(w: Float, h: Float, box: ArtBox) {
        rect(2f, 5f, w, h, shade, 6f)
        rect(0f, 0f, w, h, cover(box), 6f)
        fill("M5 5 Q${w * .27f} -1 ${w / 2} 6 Q${w * .73f} -1 ${w - 5} 5 V${h - 6} Q${w * .73f} ${h - 12} ${w / 2} ${h - 5} Q${w * .27f} ${h - 12} 5 ${h - 6}Z", Page)
        number(w - 21, h - 9f, 13.5f, box.label, rgb(0x7A2A22))
    }

    override fun photo(w: Float, h: Float) = Rect(11f, 11f, w - 11, h - 20)

    override fun Pen.over(w: Float, h: Float, box: ArtBox) {
        line("M${w / 2} 8 V${h - 7}", Color.Black.copy(alpha = .22f), 5f)
        line("M${w / 2} 8 V${h - 7}", Color.White.copy(alpha = .4f), 1f)
    }
}
