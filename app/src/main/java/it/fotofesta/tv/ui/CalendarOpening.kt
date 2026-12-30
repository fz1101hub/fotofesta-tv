package it.fotofesta.tv.ui

import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.shape.GenericShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.GraphicsLayerScope
import androidx.compose.ui.graphics.Matrix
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

/** Il movimento della foto (e della carta che le sta sotto) mentre la casella si apre. */
private fun GraphicsLayerScope.reveal(art: CalendarArt, t: Float) {
    when (art) {
        // Esce dalla scatola mentre la scatola scende.
        BirthdayArt -> translationY = size.height * .16f * (1 - t.part(.3f, .9f))
        // Il retro del francobollo: compare a metà del giro.
        TripArt -> {
            cameraDistance = 16f * density
            rotationY = -90f * (1 - t.part(.3f, .62f))
            alpha = if (t < .3f) 0f else 1f
        }
        // La faccia accanto del cubo, che arriva da destra.
        BirthArt -> {
            val turned = t.part(0f, 1f)
            cameraDistance = 24f * density
            transformOrigin = TransformOrigin(0f, .5f)
            translationX = size.width * (1 - turned)
            rotationY = 90f * (1 - turned)
        }
        else -> Unit
    }
}

/** Per la foto a tutto schermo: si muove con la casella, e all'inizio se ne vede solo la parte che sta nella finestra, nella porta o sulle pagine. */
internal fun Modifier.artReveal(art: CalendarArt, swing: () -> Float, grow: () -> Float): Modifier = graphicsLayer {
    reveal(art, swing())
    val opened = grow()
    clip = opened < 1f
    if (opened < 1f) {
        shape = GenericShape { size, _ ->
            val unit = size.height / CalendarArt.BOX_HEIGHT
            val w = size.width / unit
            val frame = art.photo(w, CalendarArt.BOX_HEIGHT)
            // Il ritaglio si allarga più in fretta della foto, fino a non tagliare più niente.
            val wider = 1 + opened * 3f
            addPath(
                art.outline(frame, w).apply {
                    translate(-frame.center)
                    transform(Matrix().apply { scale(unit * wider, unit * wider) })
                    translate(frame.center * unit)
                },
            )
        }
    }
}

/** Quello che sta dietro la foto: la carta del francobollo, le pagine del libro, il legno del cubo. */
@Composable
internal fun BoxScope.ArtBehind(art: CalendarArt, box: ArtBox, width: Dp, height: Dp, swing: () -> Float, grow: () -> Float) {
    ArtLayer(
        width, height,
        Modifier.align(Alignment.Center).graphicsLayer {
            reveal(art, swing())
            alpha *= 1 - grow()
        },
    ) { w, h -> with(art) { under(w, h, box) } }
}

/** Le parti della casella che si aprono davanti alla foto. */
@Composable
internal fun BoxScope.ArtOpening(art: CalendarArt, box: ArtBox, width: Dp, height: Dp, swing: () -> Float, grow: () -> Float) {
    /** Una parte che svanisce mentre la foto si allarga, con il suo movimento. */
    @Composable
    fun Part(bleed: Dp = height * .1f, move: GraphicsLayerScope.(t: Float) -> Unit = {}, draw: Pen.(w: Float, h: Float) -> Unit) = ArtLayer(
        width, height,
        Modifier.align(Alignment.Center).graphicsLayer {
            cameraDistance = 16f * density
            move(swing())
            alpha *= 1 - grow()
        },
        bleed, draw,
    )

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
                    at(if (right) w / 2 else AdventArt.EDGE, AdventArt.EDGE) { shutter(half, h - 15, box, right, ajar = false) }
                }
            }
            Part(move = { t -> alpha = 1 - t.part(0f, .2f) }) { w, h -> disc(w, h, box) }
        }

        BirthdayArt -> with(BirthdayArt) {
            Part(move = { t ->
                translationY = size.height * 1.05f * t.part(.35f, 1f)
                alpha = 1 - t.part(.6f, 1f)
            }) { w, h ->
                body(w, h, box)
                tag(w, h, box)
            }
            // Il coperchio salta via e gira.
            Part(bleed = height * .3f, move = { t ->
                val up = t.part(.05f, .6f)
                translationY = -size.height * .75f * up
                translationX = size.width * .22f * up
                rotationZ = 34f * up
                alpha = 1 - t.part(.4f, .7f)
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

        BirthArt -> Part(move = { t ->
            val turned = t.part(0f, 1f)
            cameraDistance = 24f * density
            transformOrigin = TransformOrigin(1f, .5f)
            translationX = -size.width * turned
            rotationY = -90f * turned
        }) { w, h -> with(art) { closed(w, h, box) } }

        HolidayArt -> with(HolidayArt) {
            Part { w, h -> over(w, h, box) }
            Part(move = { t ->
                transformOrigin = TransformOrigin(.16f, .5f)
                rotationY = -115f * t.part(.05f, 1f)
            }) { w, h -> panel(w, h, box) }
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
            Part(move = { t ->
                transformOrigin = TransformOrigin(.05f, .5f)
                // Si socchiude, ci ripensa, poi si spalanca.
                rotationY = -20f * t.part(.05f, .25f) + 7f * t.part(.27f, .38f) - 99f * t.part(.42f, .8f)
            }) { w, h -> planks(w, h, box) }
        }

        GraduationArt -> with(GraduationArt) {
            Part { w, h -> over(w, h, box) }
            // Superati i novanta gradi della copertina si vede il dietro, senza scritte.
            for (inside in listOf(false, true)) {
                Part(move = { t ->
                    val angle = 168f * t.part(.05f, 1f)
                    transformOrigin = TransformOrigin(0f, .5f)
                    rotationY = -angle
                    alpha = if ((angle > 90f) == inside) 1f else 0f
                }) { w, h -> if (inside) rect(0f, 0f, w - 5, h - 3, cover(box), 6f) else front(w, h, box, ready = false) }
            }
        }
    }
}
