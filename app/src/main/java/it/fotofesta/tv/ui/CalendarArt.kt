package it.fotofesta.tv.ui

import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RadialGradient
import android.graphics.Shader
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Movie
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusEvent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.ClipOp
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.DrawStyle
import androidx.compose.ui.graphics.drawscope.Fill
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import it.fotofesta.tv.calendar.CalendarTheme
import it.fotofesta.tv.model.FitMode
import it.fotofesta.tv.model.PhotoItem

// ---------------------------------------------------------------------------------------------
// Temi del calendario a sorpresa: gli attrezzi per disegnarli. I disegni sono in CalendarThemes.kt,
// le aperture a tutto schermo in CalendarOpening.kt.
// ---------------------------------------------------------------------------------------------

/** Come si disegna una casella. */
internal enum class DoorState { CLOSED, READY, OPENED }

/** Una casella da disegnare. [row] serve a non mettere lo stesso colore in colonna. */
internal class ArtBox(val number: Int, val label: String, val day: String, val row: Int = 0) {
    val index: Int get() = number - 1
}

/**
 * I disegni di un tema. Le caselle si disegnano sempre alte [BOX_HEIGHT], in una misura propria che poi si
 * ingrandisce: così fiocchi, neve e cerniere restano proporzionati con quattro caselle come con trentuno.
 */
internal abstract class CalendarArt(
    /** Colore della riga sopra il titolo. */
    val accent: Color,
    val button: Color,
    val selected: Color,
    /** La luce che esce da una casella che si può aprire. */
    val glow: Color,
    /** Il cielo: in alto, a metà e all'orizzonte. */
    val sky: List<Color>,
    val gap: Dp,
    /** Quanto la casella da aprire esce in alto dal suo posto, in parti della sua altezza: coperchi e linguette non devono coprire il titolo. */
    val rise: Float,
    /** Quanto può essere alta una casella rispetto alla larghezza, e larga rispetto all'altezza. */
    val tall: Float,
    val wide: Float,
) {
    /** Paesaggio, sopra il cielo: la parte bassa dello schermo. */
    abstract fun Pen.land()

    /** Quello che sta appeso in alto. */
    abstract fun Pen.hang()

    abstract fun Pen.closed(w: Float, h: Float, box: ArtBox)
    abstract fun Pen.ready(w: Float, h: Float, box: ArtBox)

    /** Il contorno della casella: lo seguono il bordo bianco e la luce di quando ha il fuoco. */
    open fun silhouette(w: Float, h: Float, box: ArtBox, state: DoorState): Path = Pen.box(0f, 0f, w, h, 10f)

    /** Una casella aperta: prima questo, poi la foto in [photo], poi [over]. */
    abstract fun Pen.under(w: Float, h: Float, box: ArtBox)
    abstract fun Pen.over(w: Float, h: Float, box: ArtBox)
    abstract fun photo(w: Float, h: Float): Rect
    open fun outline(photo: Rect, w: Float): Path = Path().apply { addRoundRect(RoundRect(photo, CornerRadius(4f))) }

    /** Scritte e sfondi usati nelle caselle, con il contrasto minimo che devono avere. */
    abstract val inks: List<Ink>

    /** Sfondo delle schermate con testi e campi: solo la parte scura del cielo. */
    val quietLow: Color get() = lerp(sky[0], sky[1], .5f)

    /** Il fondo dei campi di testo. */
    val field: Color get() = lerp(sky[0], button, .5f)

    companion object {
        const val BOX_HEIGHT = 110f

        fun of(theme: CalendarTheme): CalendarArt? = when (theme) {
            CalendarTheme.ADVENT -> AdventArt
            CalendarTheme.BIRTHDAY -> BirthdayArt
            CalendarTheme.WEDDING -> WeddingArt
            CalendarTheme.TRIP -> TripArt
            CalendarTheme.BIRTH -> BirthArt
            CalendarTheme.HOLIDAY -> HolidayArt
            CalendarTheme.HALLOWEEN -> HalloweenArt
            CalendarTheme.GRADUATION -> GraduationArt
            CalendarTheme.CLASSIC -> null
        }
    }
}

/** Una scritta [text] sopra [paper]: i numeri grandi si leggono con 3, i giorni vogliono 4,5. */
internal class Ink(val text: Color, val paper: Color, val atLeast: Float)

internal fun rgb(value: Int): Color = Color(value or (0xFF shl 24))

/** Matita: forme e scritte in unità del disegno, con i tracciati scritti come nell'SVG. */
internal class Pen(
    private val scope: DrawScope,
    private val measurer: TextMeasurer,
    /** Quanto sarà ingrandito il disegno. */
    private val zoom: Float,
    /** L'ombra delle caselle; trasparente con il fuoco, perché sporcherebbe il bordo bianco. */
    val shade: Color = Color.Black.copy(alpha = .32f),
) {
    fun rect(x: Float, y: Float, w: Float, h: Float, color: Color, r: Float = 0f, line: Float = 0f) =
        scope.drawRoundRect(color, Offset(x, y), Size(w, h), CornerRadius(r), style(line))

    fun circle(x: Float, y: Float, r: Float, color: Color, line: Float = 0f) = scope.drawCircle(color, r, Offset(x, y), style = style(line))

    fun oval(x: Float, y: Float, rx: Float, ry: Float, color: Color) = scope.drawOval(color, Offset(x - rx, y - ry), Size(rx * 2, ry * 2))

    fun fill(d: String, color: Color) = scope.drawPath(path(d), color)

    fun line(d: String, color: Color, width: Float, dash: FloatArray? = null) =
        scope.drawPath(path(d), color, style = Stroke(width, cap = StrokeCap.Round, join = StrokeJoin.Round, pathEffect = dash?.let { PathEffect.dashPathEffect(it) }))

    /** [shape] allargata di [spread] da ogni parte. */
    fun around(shape: Path, spread: Float, color: Color) {
        scope.drawPath(shape, color)
        scope.drawPath(shape, color, style = Stroke(spread * 2, join = StrokeJoin.Round))
    }

    /** Come [line], ma con le estremità tagliate dritte. */
    fun flat(d: String, color: Color, width: Float) = scope.drawPath(path(d), color, style = Stroke(width))

    /** Bagliore rotondo che svanisce verso il bordo. */
    fun glow(x: Float, y: Float, r: Float, color: Color) {
        val paint = Paint(Paint.DITHER_FLAG).apply { shader = RadialGradient(x, y, r, color.toArgb(), color.copy(alpha = 0f).toArgb(), Shader.TileMode.CLAMP) }
        scope.drawContext.canvas.nativeCanvas.drawCircle(x, y, r, paint)
    }

    /** Sfumatura dall'alto in basso, con il dithering: su molte TV una scura si vedrebbe a gradini. */
    fun wash(w: Float, h: Float, colors: List<Color>, stops: FloatArray) {
        val paint = Paint(Paint.DITHER_FLAG).apply { shader = LinearGradient(0f, 0f, 0f, h, colors.map { it.toArgb() }.toIntArray(), stops, Shader.TileMode.CLAMP) }
        scope.drawContext.canvas.nativeCanvas.drawRect(0f, 0f, w, h, paint)
    }

    /** Numero in DynaPuff, centrato in [x] e appoggiato su [base]. */
    fun number(x: Float, base: Float, size: Float, text: String, color: Color) = write(x, base, size, text, color, DynaPuffBold)

    /** Il giorno: mai più piccolo di quanto si legga dal divano, anche con le caselle piccole, a meno che non esca dal suo spazio largo [room]. */
    fun day(x: Float, base: Float, text: String, color: Color, size: Float = 11.5f, room: Float = Float.MAX_VALUE) =
        write(x, base, maxOf(size, SMALLEST_DAY / zoom), text, color, FigtreeSemi, room)

    /** Quanto spazio vuole il giorno: "28. Sept." è largo quasi il doppio di "8 dic". */
    fun dayWidth(text: String, size: Float = 11.5f): Float = if (text.isEmpty()) 0f else measured(text, maxOf(size, SMALLEST_DAY / zoom), FigtreeSemi).size.width.toFloat()

    private fun measured(text: String, size: Float, style: TextStyle) =
        measurer.measure(text, style.copy(fontSize = size.sp), maxLines = 1, softWrap = false, density = Density(1f, 1f))

    private fun write(x: Float, base: Float, size: Float, text: String, color: Color, style: TextStyle, room: Float = Float.MAX_VALUE) {
        if (text.isEmpty()) return
        val natural = measured(text, size, style)
        val layout = if (natural.size.width <= room) natural else measured(text, size * room / natural.size.width, style)
        scope.drawText(layout, color, Offset(x - layout.size.width / 2f, base - layout.firstBaseline))
    }

    /** Disegna spostato in ([x], [y]), girato di [turn] gradi e ingrandito di [zoom] intorno a quel punto. */
    fun at(x: Float, y: Float, turn: Float = 0f, zoom: Float = 1f, draw: Pen.() -> Unit) = scope.withTransform({
        translate(x, y)
        rotate(turn, Offset.Zero)
        scale(zoom, zoom, Offset.Zero)
    }) { draw() }

    fun within(path: Path, draw: Pen.() -> Unit) = scope.clipPath(path) { draw() }

    fun outside(path: Path, draw: Pen.() -> Unit) = scope.clipPath(path, ClipOp.Difference) { draw() }

    private fun style(line: Float): DrawStyle = if (line > 0f) Stroke(line) else Fill

    companion object {
        private const val SMALLEST_DAY = 11f
        private val DynaPuffBold = TextStyle(fontFamily = DynaPuff, fontWeight = FontWeight.SemiBold)
        private val FigtreeSemi = TextStyle(fontFamily = Figtree, fontWeight = FontWeight.SemiBold)

        fun path(d: String): Path = PathParser().parsePathString(d).toPath()

        fun box(x: Float, y: Float, w: Float, h: Float, r: Float = 0f): Path = Path().apply { addRoundRect(RoundRect(Rect(x, y, x + w, y + h), CornerRadius(r))) }
    }
}

/** Colori dei pulsanti e delle etichette, che i temi del calendario adattano al loro sfondo. */
internal class Tints(val button: Color, val selected: Color, val kicker: Color, val field: Color = SurfaceDark, val ghost: Color = Color.Transparent)

internal val LocalTints = androidx.compose.runtime.staticCompositionLocalOf { Tints(SurfaceRaised, AccentFill, Lights.Amber) }

/** Quanto del tema si vede sullo sfondo. */
internal enum class Scene {
    /** Tutto: per la griglia delle caselle. */
    FULL,

    /** Senza le decorazioni in alto, dove ci sono più scritte. */
    LAND,

    /** Solo il cielo scuro: per i campi e i testi lunghi. */
    QUIET,
}

/** Lo sfondo delle schermate del calendario, con i pulsanti dello stesso colore. */
@Composable
internal fun CalendarStage(theme: CalendarTheme, scene: Scene, light: Color = Lights.Rose, content: @Composable BoxScope.() -> Unit) {
    val art = CalendarArt.of(theme)
    if (art == null) {
        Box(Modifier.fillMaxSize().stage(light), content = content)
        return
    }
    val tints = remember(art) { Tints(art.button, art.selected, art.accent, field = art.field, ghost = art.sky[0].copy(alpha = .7f)) }
    CompositionLocalProvider(LocalTints provides tints) {
        Box(Modifier.fillMaxSize()) {
            Backdrop(art, scene)
            content()
        }
    }
}

@Composable
internal fun Backdrop(art: CalendarArt, scene: Scene) {
    val measurer = rememberTextMeasurer()
    // In un livello a parte, che la TV disegna una volta sola: i movimenti del fuoco non lo rifanno.
    Canvas(Modifier.fillMaxSize().graphicsLayer(compositingStrategy = CompositingStrategy.Offscreen)) {
        val zoom = maxOf(size.width / 960f, size.height / 540f)
        val w = 960f
        val h = size.height / zoom
        // Nei riquadri più stretti di una TV si vede la parte destra, dove stanno la luna, il sole e il tocco.
        withTransform({
            translate(size.width - 960f * zoom, 0f)
            scale(zoom, zoom, Offset.Zero)
        }) {
            Pen(this, measurer, zoom / density).run {
                if (scene == Scene.QUIET) {
                    wash(w, h, listOf(art.sky[0], art.quietLow), floatArrayOf(0f, 1f))
                } else {
                    wash(w, h, art.sky, floatArrayOf(0f, .55f, 1f))
                    with(art) {
                        land()
                        if (scene == Scene.FULL) hang()
                    }
                }
            }
        }
    }
}

/** Un disegno grande [width] per [height] che può uscire dai bordi di [bleed], in un livello che si disegna una volta sola. */
@Composable
internal fun ArtLayer(width: Dp, height: Dp, modifier: Modifier = Modifier, bleed: Dp = 12.dp, shadow: Boolean = true, draw: Pen.(w: Float, h: Float) -> Unit) {
    val measurer = rememberTextMeasurer()
    Canvas(modifier.requiredSize(width + bleed * 2, height + bleed * 2).graphicsLayer(compositingStrategy = CompositingStrategy.Offscreen)) {
        val zoom = height.toPx() / CalendarArt.BOX_HEIGHT
        val margin = bleed.toPx()
        val w = width.toPx() / zoom
        withTransform({
            translate(margin, margin)
            scale(zoom, zoom, Offset.Zero)
        }) { (if (shadow) Pen(this, measurer, zoom / density) else Pen(this, measurer, zoom / density, Color.Transparent)).draw(w, CalendarArt.BOX_HEIGHT) }
    }
}

/** Una casella a tema, senza telecomando: anche per l'anteprima di quando si sceglie l'aspetto. */
@Composable
internal fun ArtBoxFace(art: CalendarArt, box: ArtBox, state: DoorState, width: Dp, height: Dp, picture: PhotoItem? = null, shadow: Boolean = true) {
    Box(Modifier.size(width, height), contentAlignment = Alignment.Center) {
        when (state) {
            DoorState.CLOSED -> ArtLayer(width, height, shadow = shadow) { w, h -> with(art) { closed(w, h, box) } }
            // Coperchi, linguette e luce escono dalla casella.
            DoorState.READY -> ArtLayer(width, height, bleed = height * .45f, shadow = shadow) { w, h -> with(art) { ready(w, h, box) } }
            DoorState.OPENED -> {
                ArtLayer(width, height, shadow = shadow) { w, h -> with(art) { under(w, h, box) } }
                val unit = height / CalendarArt.BOX_HEIGHT
                val w = width / unit
                val frame = remember(art, w) { art.photo(w, CalendarArt.BOX_HEIGHT) }
                val shape = remember(art, w) {
                    androidx.compose.foundation.shape.GenericShape { size, _ ->
                        val zoom = size.width / frame.width
                        addPath(art.outline(frame, w).apply {
                            translate(Offset(-frame.left, -frame.top))
                            transform(androidx.compose.ui.graphics.Matrix().apply { scale(zoom, zoom) })
                        })
                    }
                }
                Box(
                    Modifier.align(Alignment.TopStart).offset(unit * frame.left, unit * frame.top).size(unit * frame.width, unit * frame.height).clip(shape).background(OnLight),
                    contentAlignment = Alignment.Center,
                ) {
                    if (picture != null) {
                        PhotoContent(picture, FitMode.CROP, Modifier.fillMaxSize(), contentDescription = null, placeholder = false)
                    } else {
                        Icon(Icons.Rounded.Movie, contentDescription = null, tint = TextPrimary, modifier = Modifier.size(height * .3f))
                    }
                }
                ArtLayer(width, height) { w2, h -> with(art) { over(w2, h, box) } }
            }
        }
    }
}

/** Una casella a tema da scegliere con il telecomando: con il fuoco cresce e prende il bordo bianco e la luce del tema. */
@Composable
internal fun ArtDoor(
    art: CalendarArt,
    box: ArtBox,
    state: DoorState,
    width: Dp,
    height: Dp,
    label: String,
    picture: PhotoItem?,
    loading: Boolean,
    enabled: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    mark: (@Composable () -> Unit)? = null,
) {
    // Come in FocusSurface: se si disabilita mentre ha il fuoco nessuno avvisa che l'ha perso.
    var focused by remember(enabled) { mutableStateOf(false) }
    val scale by animateFloatAsState(if (focused) 1.08f else 1f, if (LocalReducedMotion.current) snap() else spring(), label = "focusScale")
    Box(
        modifier
            .semantics { contentDescription = label }
            .graphicsLayer {
                scaleX = scale
                scaleY = scale
            }
            .graphicsLayer { alpha = if (enabled) 1f else .55f }
            .onFocusEvent { focused = it.isFocused }
            .clickable(interactionSource = null, indication = null, enabled = enabled, role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        if (focused || state == DoorState.READY) Halo(art, box, state, width, height, focused)
        ArtBoxFace(art, box, state, width, height, picture, shadow = !focused)
        if (loading) {
            Box(Modifier.align(Alignment.TopEnd).padding(5.dp).background(OnLight.copy(alpha = .75f), CircleShape).padding(5.dp)) {
                CircularProgressIndicator(Modifier.size(16.dp), color = FocusWhite, strokeWidth = 2.dp)
            }
        } else if (mark != null) {
            Box(Modifier.align(Alignment.TopEnd)) { mark() }
        }
    }
}

/** La luce intorno alla sagoma e, con il fuoco, il bordo bianco staccato da un filo scuro: si vede su ogni sfondo e su ogni colore. */
@Composable
private fun Halo(art: CalendarArt, box: ArtBox, state: DoorState, width: Dp, height: Dp, focused: Boolean) {
    val unit = height / CalendarArt.BOX_HEIGHT
    ArtLayer(width, height, bleed = 30.dp + height * if (state == DoorState.READY) .35f else .1f) { w, h ->
        val shape = art.silhouette(w, h, box, state)
        for (step in (if (focused) 20 else 12) downTo 1) around(shape, step * (1.3.dp / unit), art.glow.copy(alpha = .038f))
        if (focused) {
            around(shape, 5.5.dp / unit, FocusWhite)
            around(shape, 2.4.dp / unit, art.sky[0])
        }
    }
}
