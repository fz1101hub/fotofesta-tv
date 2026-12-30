package it.fotofesta.tv.ui

import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.GenericShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.center
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.GraphicsLayerScope
import androidx.compose.ui.graphics.Matrix
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.Dp

// ---------------------------------------------------------------------------------------------
// Come si aprono le caselle a tema, una volta scelte: ogni tema a modo suo. In tutti, prima si apre
// (swing, da 0 a 1) e poi la foto si allarga fino a riempire la TV mentre il resto svanisce (grow).
// ---------------------------------------------------------------------------------------------

/** Il tratto di [this] tra [from] e [to], da 0 a 1 e con partenza e arrivo dolci. */
private fun Float.part(from: Float, to: Float): Float = FastOutSlowInEasing.transform(((this - from) / (to - from)).coerceIn(0f, 1f))

/** Durata dell'apertura: le porte stregate cigolano, il francobollo si gira e poi arriva il timbro. */
internal fun openingMs(art: CalendarArt): Int = when (art) {
    HalloweenArt -> 2_100
    TripArt -> 1_700
    BirthdayArt, WeddingArt -> 1_500
    else -> 1_250
}

/** Quanto dello schermo è alta la casella che si apre. */
private const val OPENING_SCALE = .64f

/** Dove sta la casella in uno schermo grande [screen], e dove sta la foto nella casella. */
private class Place(private val art: CalendarArt, screen: Size) {
    private val unit = screen.height * OPENING_SCALE / CalendarArt.BOX_HEIGHT
    private val wide = CalendarArt.BOX_HEIGHT * art.wide
    private val frame = art.photo(wide, CalendarArt.BOX_HEIGHT)
    val width = wide * unit
    val left = (screen.width - width) / 2
    val center = Offset(left, (screen.height - CalendarArt.BOX_HEIGHT * unit) / 2) + frame.center * unit

    /** Quanto è rimpicciolita la foto per riempire la sua cornice. */
    val scale = maxOf(frame.width * unit / screen.width, frame.height * unit / screen.height)

    /** Il contorno della cornice intorno al centro della foto, [wider] volte più grande. */
    fun outline(wider: Float): Path = art.outline(frame, wide).apply {
        val zoom = wider * unit / this@Place.scale
        translate(-frame.center)
        transform(Matrix().apply { scale(zoom, zoom) })
    }
}

/** Quanto è girato il cubo della nascita, da 0 a 1. */
private fun turned(t: Float) = t.part(0f, 1f)

/** Lo spostamento del cubo mentre gira. Sta in un livello a parte: insieme alla rotazione verrebbe accorciato anche lui. */
private fun GraphicsLayerScope.slide(art: CalendarArt, t: Float, width: Float) {
    if (art == BirthArt) translationX = width * (1 - turned(t))
}

/** Il movimento della foto, e di quello che le sta sotto, mentre la casella si apre: la casella è larga [width] e comincia a [left] dal bordo. */
private fun GraphicsLayerScope.reveal(art: CalendarArt, t: Float, left: Float, width: Float) {
    val height = width / art.wide
    when (art) {
        // Esce dalla scatola mentre la scatola scende.
        BirthdayArt -> translationY = height * .12f * (1 - t.part(.3f, .9f))
        // Il retro del francobollo: compare a metà del giro.
        TripArt -> {
            cameraDistance = 16f * density
            rotationY = -90f * (1 - t.part(.3f, .62f))
            alpha = if (t < .3f) 0f else 1f
        }
        // La faccia accanto del cubo, che arriva da destra.
        BirthArt -> {
            cameraDistance = 24f * density
            transformOrigin = TransformOrigin(left / size.width, .5f)
            rotationY = 90f * (1 - turned(t))
            alpha = if (turned(t) > 0f) 1f else 0f
        }
        else -> Unit
    }
}

/** Per la foto a tutto schermo: all'inizio è piccola, dentro la finestra, la porta o la pagina, e si muove con la casella; poi si allarga. */
internal fun Modifier.artReveal(art: CalendarArt, swing: () -> Float, grow: () -> Float): Modifier = this
    .graphicsLayer { slide(art, swing(), Place(art, size).width) }
    .graphicsLayer {
        val place = Place(art, size)
        reveal(art, swing(), place.left, place.width)
    }
    .graphicsLayer {
        val opened = grow()
        val place = Place(art, size)
        scaleX = place.scale + (1 - place.scale) * opened
        scaleY = scaleX
        translationX = (place.center.x - size.width / 2) * (1 - opened)
        translationY = (place.center.y - size.height / 2) * (1 - opened)
        clip = opened < 1f
        shape = GenericShape { size, _ ->
            // Il ritaglio si allarga più in fretta della foto, fino a non tagliare più niente.
            addPath(place.outline(1 + opened * 2.5f), size.center)
        }
    }

/** La casella che si apre, al centro dello schermo: quando la foto si allarga, si allarga e svanisce con lei. */
@Composable
private fun OpeningBox(art: CalendarArt, grow: () -> Float, content: @Composable BoxScope.(width: Dp, height: Dp) -> Unit) {
    BoxWithConstraints(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        val height = maxHeight * OPENING_SCALE
        val width = height * art.wide
        Box(
            Modifier.size(width, height).graphicsLayer {
                val frame = art.photo(CalendarArt.BOX_HEIGHT * art.wide, CalendarArt.BOX_HEIGHT).center
                transformOrigin = TransformOrigin(frame.x / (CalendarArt.BOX_HEIGHT * art.wide), frame.y / CalendarArt.BOX_HEIGHT)
                scaleX = 1 + grow() * .5f
                scaleY = scaleX
            },
        ) { content(width, height) }
    }
}

/** Quello che sta dietro la foto: la carta del francobollo, le pagine del libro, il legno del cubo. */
@Composable
internal fun ArtBehind(art: CalendarArt, box: ArtBox, swing: () -> Float, grow: () -> Float) = OpeningBox(art, grow) { width, height ->
    Box(
        Modifier.fillMaxSize().graphicsLayer { slide(art, swing(), size.width) }.graphicsLayer {
            reveal(art, swing(), 0f, size.width)
            alpha *= 1 - grow()
        },
        contentAlignment = Alignment.Center,
    ) {
        // La scatola del pacco ha la sua ombra: quella della foto si vedrebbe sotto.
        ArtLayer(width, height, shadow = art != BirthdayArt) { w, h -> with(art) { under(w, h, box) } }
    }
}

/** Le parti della casella che si aprono davanti alla foto. */
@Composable
internal fun ArtOpening(art: CalendarArt, box: ArtBox, swing: () -> Float, grow: () -> Float) = OpeningBox(art, grow) { width, height ->
    /** Una parte che svanisce mentre la foto si allarga, con il suo movimento: gira intorno ai bordi della casella anche se il disegno ne esce. */
    @Composable
    fun Part(bleed: Dp = height * .1f, move: GraphicsLayerScope.(t: Float) -> Unit = {}, draw: Pen.(w: Float, h: Float) -> Unit) = Box(
        Modifier.fillMaxSize().graphicsLayer {
            cameraDistance = 16f * density
            move(swing())
            alpha *= 1 - grow()
        },
        contentAlignment = Alignment.Center,
    ) { ArtLayer(width, height, bleed = bleed, draw = draw) }

    /** Una porta che gira sul lato sinistro, a [hinge] dal bordo: superati i novanta gradi se ne vede il dietro, senza scritte. */
    @Composable
    fun Leaf(hinge: Float, angle: (t: Float) -> Float, draw: Pen.(w: Float, h: Float, back: Boolean) -> Unit) {
        for (back in listOf(false, true)) {
            Part(move = { t ->
                val turned = angle(t)
                transformOrigin = TransformOrigin(hinge, .5f)
                rotationY = -turned
                alpha = if ((turned > 90f) == back) 1f else 0f
            }) { w, h -> draw(w, h, back) }
        }
    }

    when (art) {
        AdventArt -> with(AdventArt) {
            Part { w, h -> over(w, h, box) }
            // Le due persiane girano sui loro cardini, ai lati della finestra.
            for (right in listOf(false, true)) {
                Part(move = { t ->
                    transformOrigin = TransformOrigin(if (right) 1f else 0f, .5f)
                    rotationY = (if (right) 118f else -118f) * t.part(.1f, 1f)
                }) { w, h ->
                    val half = w / 2 - AdventArt.EDGE
                    at(if (right) w / 2 + .5f else AdventArt.EDGE, AdventArt.EDGE) { shutter(half - .5f, h - 15, box, right, ajar = false) }
                }
            }
            Part(move = { t -> alpha = 1 - t.part(0f, .2f) }) { w, h ->
                disc(w, h, box)
                sill(w, h, box)
            }
        }

        BirthdayArt -> with(BirthdayArt) {
            Part(move = { t ->
                translationY = size.height * 1.05f * t.part(.35f, 1f)
                alpha = 1 - t.part(.6f, 1f)
            }) { w, h ->
                rect(4f, h * .4f, w - 6, h * .65f, shade, 10f)
                body(w, h, box)
                tag(w, h, box)
            }
            // Il coperchio salta via e gira.
            Part(bleed = height * .3f, move = { t ->
                val up = t.part(.05f, .6f)
                translationY = -size.height * .75f * up
                translationX = size.width * .22f * up
                rotationZ = 34f * up
                alpha = 1 - t.part(.45f, .75f)
            }) { w, h -> lid(w, h, box) }
        }

        WeddingArt -> with(WeddingArt) {
            Part { w, h -> over(w, h, box) }
            Part(move = { t ->
                translationY = size.height * 1.05f * t.part(.5f, 1f)
                alpha = 1 - t.part(.7f, 1f)
            }) { w, h -> pocket(w, h, box, 0f) }
            // La linguetta si alza portandosi via la ceralacca.
            Part(move = { t ->
                transformOrigin = TransformOrigin(.5f, 0f)
                rotationX = 170f * t.part(.05f, .5f)
                alpha = 1 - t.part(.42f, .6f)
            }) { w, h ->
                flap(w, h, box)
                seal(w, h, box)
            }
        }

        TripArt -> with(TripArt) {
            Part(move = { t ->
                rotationY = 90f * ((t / .3f).coerceIn(0f, 1f)).let { it * it }
                alpha = if (t < .3f) 1f else 0f
            }) { w, h -> closed(w, h, box) }
            // Il timbro batte sulla foto.
            Part(move = { t ->
                val down = t.part(.74f, .86f)
                transformOrigin = TransformOrigin(.84f, .73f)
                scaleX = 2.4f - 1.4f * down
                scaleY = scaleX
                alpha = down
            }) { w, h -> over(w, h, box) }
        }

        BirthArt -> Box(Modifier.fillMaxSize().graphicsLayer { translationX = -size.width * turned(swing()) }) {
            Part(move = { t ->
                cameraDistance = 24f * density
                transformOrigin = TransformOrigin(1f, .5f)
                rotationY = -90f * turned(t)
            }) { w, h -> with(art) { closed(w, h, box) } }
        }

        HolidayArt -> with(HolidayArt) {
            Part { w, h -> roof(w, h, box) }
            // Il numero passa dalla porta al tetto.
            Part(move = { t -> alpha = t.part(.5f, 1f) }) { w, h -> over(w, h, box) }
            Leaf(.16f, { t -> 125f * t.part(.05f, 1f) }) { w, h, back -> panel(w, h, box, back) }
        }

        HalloweenArt -> with(HalloweenArt) {
            // Prima il buio, con qualcuno che guarda; poi si accende.
            Part(move = { t -> alpha = 1 - t.part(.68f, .95f) }) { w, h ->
                within(arch(w, h, HalloweenArt.FRAME)) { rect(0f, 0f, w, h, Color.Black) }
                eyes(w * .5f, h * .42f, 1.5f)
                eyes(w * .72f, h * .62f, .9f)
                eyes(w * .33f, h * .68f, .7f)
            }
            Part { w, h -> stone(w, h) }
            // Si socchiude, ci ripensa, poi si spalanca.
            Leaf(.07f, { t -> 26f * t.part(.05f, .25f) - 10f * t.part(.27f, .38f) + 106f * t.part(.42f, .8f) }) { w, h, back -> planks(w, h, box, back) }
        }

        GraduationArt -> with(GraduationArt) {
            Part { w, h -> over(w, h, box) }
            Leaf(0f, { t -> 168f * t.part(.05f, 1f) }) { w, h, back -> if (back) rect(0f, 0f, w - 5, h - 3, cover(box), 6f) else front(w, h, box, ready = false) }
        }
    }
}
