package it.fotofesta.tv.ui

import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RadialGradient
import android.graphics.Shader
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.BringIntoViewSpec
import androidx.compose.foundation.gestures.LocalBringIntoViewSpec
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyGridScope
import androidx.compose.foundation.lazy.grid.LazyGridState
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.onFocusEvent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Paint as ComposePaint
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import it.fotofesta.tv.R

/*
 * L'arredo della festa: il cielo della sera dietro a ogni schermata, il filo con le lampadine, le foto
 * appese nella home e le schede che si accendono con il fuoco. Tutto disegnato, senza immagini, e fermo: su una chiavetta Fire TV un fondale animato toglierebbe fluidità al telecomando.
 */

private val SkyTop = Color(0xFF090F26)
private val SkyLow = Color(0xFF111B3E)

/**
 * Il cielo: blu notte in alto, più chiaro all'orizzonte, con il riverbero di una luce in basso a destra.
 * Con il dithering, perché su molte TV una sfumatura scura si vedrebbe a gradini.
 */
fun Modifier.stage(light: Color = Lights.Coral): Modifier = drawWithCache {
    val w = size.width
    val h = size.height
    val sky = Paint(Paint.DITHER_FLAG).apply {
        shader = LinearGradient(
            0f, 0f, 0f, h,
            intArrayOf(SkyTop.toArgb(), Background.toArgb(), SkyLow.toArgb()), floatArrayOf(0f, .5f, 1f), Shader.TileMode.CLAMP,
        )
    }
    val glow = Paint(Paint.DITHER_FLAG).apply {
        shader = RadialGradient(
            w * .9f, h * 1.12f, (w * .62f).coerceAtLeast(1f),
            intArrayOf(light.copy(alpha = .16f).toArgb(), light.copy(alpha = .05f).toArgb(), light.copy(alpha = 0f).toArgb()),
            floatArrayOf(0f, .5f, 1f), Shader.TileMode.CLAMP,
        )
    }
    onDrawBehind {
        drawContext.canvas.nativeCanvas.run {
            drawRect(0f, 0f, w, h, sky)
            drawRect(0f, 0f, w, h, glow)
        }
    }
}

/** L'alone di una scheda accesa: qualche cornice sempre più larga e leggera, che segue la forma della scheda. */
fun Modifier.halo(light: Color, lit: () -> Boolean): Modifier = drawBehind {
    if (!lit()) return@drawBehind
    val step = 2.4.dp.toPx()
    for (i in HALO_STEPS downTo 1) {
        val spread = i * step
        drawRoundRect(light.copy(alpha = .032f), Offset(-spread, -spread), Size(size.width + 2 * spread, size.height + 2 * spread), CornerRadius(TILE_CORNER.toPx() + spread))
    }
}

private const val HALO_STEPS = 8

/** Dove passa il filo a [x], tra 0 e 1, con [spans] campate che scendono di 1 al centro. */
private fun sag(x: Float, spans: Int): Float {
    val t = (x * spans) % 1f
    return 4 * t * (1 - t)
}

/**
 * Il filo di lampadine in cima allo schermo. Accese durante la festa ([lit]), spente quando non c'è:
 * si capisce da lontano se la TV sta ricevendo foto.
 */
@Composable
fun Garland(lit: Boolean, modifier: Modifier = Modifier, spans: Int = 3, drop: Dp = 22.dp, bulbs: Int = 6) {
    Canvas(modifier.fillMaxWidth().height(drop + 26.dp)) {
        val top = 2.dp.toPx()
        val depth = drop.toPx()
        val wire = Path()
        val steps = spans * 24
        for (i in 0..steps) {
            val x = i / steps.toFloat()
            val y = top + depth * sag(x, spans)
            if (i == 0) wire.moveTo(0f, y) else wire.lineTo(x * size.width, y)
        }
        drawPath(wire, Wire, style = Stroke(1.2.dp.toPx()))
        for (i in 0 until spans * bulbs) {
            val x = (i + .5f) / (spans * bulbs)
            bulb(Offset(x * size.width, top + depth * sag(x, spans)), Lights.of(i), lit)
        }
    }
}

private val Wire = Color(0xFF3B4A80)

private fun DrawScope.bulb(at: Offset, color: Color, lit: Boolean) {
    val r = 3.8.dp.toPx()
    val center = at + Offset(0f, 7.5.dp.toPx())
    if (lit) {
        val halo = r * 4.2f
        drawCircle(Brush.radialGradient(0f to color.copy(alpha = .42f), .4f to color.copy(alpha = .15f), 1f to color.copy(alpha = 0f), center = center, radius = halo), halo, center)
    }
    drawRect(Wire, at - Offset(r * .45f, 0f), Size(r * .9f, 4.dp.toPx()))
    drawCircle(if (lit) color else color.copy(alpha = .22f).compositeOver(SurfaceRaised), r, center)
    if (lit) drawCircle(Color.White.copy(alpha = .75f), r * .36f, center - Offset(r * .28f, r * .3f))
}

/**
 * Una stampa fotografica appesa al filo con una molletta di legno, appena storta. [caption] è il nome di
 * chi l'ha mandata, scritto sul bordo in basso; [string] è lo spago tra la molletta e il filo.
 */
@Composable
fun HangingPrint(
    width: Dp,
    height: Dp,
    tilt: Float,
    modifier: Modifier = Modifier,
    caption: String? = null,
    string: Dp = 0.dp,
    content: @Composable () -> Unit,
) {
    Box(
        modifier.width(width).graphicsLayer {
            rotationZ = tilt
            transformOrigin = TransformOrigin(.5f, 0f)
        }.drawBehind {
            if (string > 0.dp) drawLine(Wire, Offset(size.width / 2, -string.toPx()), Offset(size.width / 2, 4.dp.toPx()), 1.2.dp.toPx())
        },
        contentAlignment = Alignment.TopCenter,
    ) {
        Column(
            Modifier.padding(top = 8.dp)
                .graphicsLayer {
                    shadowElevation = 12.dp.toPx()
                    shape = RoundedCornerShape(4.dp)
                    clip = true
                }
                .background(PrintPaper)
                .padding(start = PRINT_BORDER, end = PRINT_BORDER, top = PRINT_BORDER),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Box(Modifier.fillMaxWidth().height(height).background(SurfaceRaised)) { content() }
            Box(Modifier.fillMaxWidth().height(if (caption != null) 24.dp else PRINT_BORDER), contentAlignment = Alignment.Center) {
                if (caption != null) {
                    Text(caption, style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold), color = OnFocus, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
        Box(Modifier.size(width = 7.dp, height = 20.dp).background(PegWood, RoundedCornerShape(2.dp))) {
            Box(Modifier.align(Alignment.Center).fillMaxWidth().height(1.5.dp).background(Color.Black.copy(alpha = .25f)))
        }
    }
}

private val PRINT_BORDER = 7.dp
private val PrintPaper = Color(0xFFFFFCF5)
private val PegWood = Color(0xFFE3C08F)

/**
 * La griglia di giochi e spettacoli, quattro schede per riga. La scheda a fuoco resta sempre intera e
 * staccata dai bordi, e si scorre solo quando serve; dove l'elenco continua, le schede sfumano nel cielo.
 * [bleed]: la griglia arriva al bordo dello schermo e in basso non serve sfumare.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun LampGrid(state: LazyGridState, modifier: Modifier = Modifier, bleed: Boolean = true, content: LazyGridScope.() -> Unit) {
    val density = LocalDensity.current
    val bottom = if (bleed) 36.dp else 26.dp
    val keepVisible = remember(density, bottom) {
        with(density) { KeepVisible(GRID_TOP.toPx(), bottom.toPx() - 1f) }
    }
    CompositionLocalProvider(LocalBringIntoViewSpec provides keepVisible) {
        LazyVerticalGrid(
            columns = GridCells.Fixed(4),
            modifier = modifier.fillMaxWidth().wider(GRID_SIDE).fadeEdges(top = { state.canScrollBackward }, bottom = { !bleed && state.canScrollForward }),
            state = state,
            horizontalArrangement = Arrangement.spacedBy(GRID_GAP),
            verticalArrangement = Arrangement.spacedBy(GRID_GAP),
            contentPadding = PaddingValues(start = GRID_SIDE, top = GRID_TOP, end = GRID_SIDE, bottom = bottom),
            content = content,
        )
    }
}

private val GRID_TOP = 20.dp
private val GRID_SIDE = 24.dp
private val GRID_GAP = 14.dp

/** Più larga dello spazio che ha, di [side] per parte: l'alone delle schede ai lati non viene tagliato. */
private fun Modifier.wider(side: Dp): Modifier = layout { measurable, constraints ->
    val extra = side.roundToPx()
    val width = constraints.maxWidth + 2 * extra
    val placeable = measurable.measure(constraints.copy(minWidth = width, maxWidth = width))
    layout(constraints.maxWidth, placeable.height) { placeable.place(-extra, 0) }
}

/** Fa svanire i bordi dove l'elenco continua, qualunque cosa ci sia dietro. */
private fun Modifier.fadeEdges(top: () -> Boolean, bottom: () -> Boolean): Modifier = drawWithContent {
    if (!top() && !bottom()) {
        drawContent()
        return@drawWithContent
    }
    val h = 24.dp.toPx()
    val canvas = drawContext.canvas
    canvas.saveLayer(Rect(Offset.Zero, size), ComposePaint())
    drawContent()
    if (top()) {
        drawRect(Brush.verticalGradient(0f to Color.Transparent, 1f to Color.Black, endY = h), size = Size(size.width, h), blendMode = BlendMode.DstIn)
    }
    if (bottom()) {
        drawRect(
            Brush.verticalGradient(0f to Color.Black, 1f to Color.Transparent, startY = size.height - h, endY = size.height),
            Offset(0f, size.height - h), Size(size.width, h), blendMode = BlendMode.DstIn,
        )
    }
    canvas.restore()
}

/**
 * Il fuoco dopo "Mostra tutto" in una [LampGrid]: sulla prima scheda nuova ([firstNew]), con la riga di prima
 * ancora in vista.
 */
@Composable
fun rememberGridExpandFocus(expanded: Boolean, grid: LazyGridState, firstNew: Int): FocusRequester {
    val row = with(LocalDensity.current) { (LAMP_TILE_HEIGHT + GRID_GAP).roundToPx() }
    return rememberExpandFocus(expanded) { grid.scrollToItem(firstNew, -row) }
}

/** "Mostra tutto" e la scheda che ne prende il posto sono due schede diverse, non la stessa che cambia. */
fun lampKey(index: Int, showAll: Boolean, mainSize: Int): Any = if (!showAll && index == mainSize) "all" else index

/** Scorre il minimo per tenere la scheda a fuoco dentro ai margini, uguale su ogni TV e chiavetta. */
@OptIn(ExperimentalFoundationApi::class)
private class KeepVisible(private val before: Float, private val after: Float) : BringIntoViewSpec {
    override fun calculateScrollDistance(offset: Float, size: Float, containerSize: Float): Float = when {
        offset < before -> offset - before
        offset + size > containerSize - after -> offset + size - (containerSize - after)
        else -> 0f
    }
}

/** La descrizione della scheda a fuoco: sta in cima alla griglia, sempre nello stesso posto. */
@Stable
class LampHint {
    var text by mutableStateOf<String?>(null)
        private set

    fun show(body: String, focused: Boolean) {
        if (focused) text = body else if (text == body) text = null
    }
}

/** Titolo di una griglia di schede, "Indietro" e sotto la descrizione della scheda a fuoco, o [subtitle]. */
@Composable
fun LampHeader(kicker: String, title: String, subtitle: String, hint: LampHint, onBack: () -> Unit, backModifier: Modifier = Modifier) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(Modifier.fillMaxWidth()) {
            SectionTitle(kicker, title, modifier = Modifier.weight(1f))
            Spacer(Modifier.width(16.dp))
            TvButton(stringResource(R.string.action_back), onBack, modifier = backModifier, icon = Icons.AutoMirrored.Rounded.ArrowBack)
        }
        Text(
            hint.text ?: subtitle,
            style = MaterialTheme.typography.bodyLarge.copy(fontSize = 16.sp),
            color = TextSecondary,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

/**
 * Scheda di un gioco o di uno spettacolo: icona e nome. Con il fuoco si accende come una lampadina e la
 * sua descrizione compare in [hint]. Se per ora non si può usare ([available] falso) prende il fuoco lo
 * stesso ma resta spenta, e la descrizione dice cosa manca.
 */
@Composable
fun LampTile(
    title: String,
    body: String,
    icon: ImageVector,
    light: Color,
    hint: LampHint,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    available: Boolean = true,
) {
    FocusSurface(
        onClick = { if (available) onClick() },
        modifier = modifier.height(LAMP_TILE_HEIGHT).onFocusEvent { hint.show(body, it.hasFocus) },
        shape = RoundedCornerShape(TILE_CORNER),
        color = SurfaceDark,
        focusScale = 1.04f,
        light = if (available) light else Outline,
    ) { focused ->
        Column(
            // Il lettore di schermo legge anche la descrizione, che a video sta in cima.
            Modifier.fillMaxSize().clearAndSetSemantics {
                contentDescription = "$title. $body"
                if (!available) disabled()
            }.padding(horizontal = 14.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.SpaceBetween,
        ) {
            val dim = if (available) 1f else .5f
            Icon(icon, contentDescription = null, tint = if (!available) TextSecondary.copy(alpha = dim) else if (focused) OnAccent else light, modifier = Modifier.size(26.dp))
            Text(
                title,
                style = MaterialTheme.typography.titleMedium.copy(lineHeight = 19.sp),
                color = if (focused && available) OnAccent else TextPrimary.copy(alpha = if (focused) 1f else dim),
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

/** L'arrotondamento di tutte le schede che si accendono. */
val TILE_CORNER = 16.dp
private val LAMP_TILE_HEIGHT = 98.dp
