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
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.FocusRequester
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
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/*
 * L'arredo della festa: il cielo della sera dietro a ogni schermata, il filo con le lampadine, le foto
 * appese con le mollette e le schede che si accendono con il fuoco. Tutto disegnato, senza immagini, e
 * fermo: su una chiavetta Fire TV un fondale animato toglierebbe fluidità al telecomando.
 */

private val SkyTop = Color(0xFF090F26)
private val SkyLow = Color(0xFF152048)

/**
 * Il cielo: blu notte in alto, più chiaro all'orizzonte, con il riverbero di una luce in basso a destra.
 * Con il dithering, perché su molte TV una sfumatura scura si vedrebbe a gradini.
 */
fun Modifier.stage(light: Color = Lights.Lilac): Modifier = drawWithCache {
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
            intArrayOf(light.copy(alpha = .34f).toArgb(), light.copy(alpha = .1f).toArgb(), light.copy(alpha = 0f).toArgb()),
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
        drawRoundRect(light.copy(alpha = .06f), Offset(-spread, -spread), Size(size.width + 2 * spread, size.height + 2 * spread), CornerRadius(LARGE_CORNER.toPx() + spread))
    }
}

private const val HALO_STEPS = 8

/**
 * Colore di una scheda spenta: la sua luce, molto scurita, mescolata al blu dei pannelli. Non una
 * semplice trasparenza: il giallo sopra al blu diventerebbe grigio.
 */
fun Color.unlit(): Color = lerp(SurfaceDark, Color(red * .43f, green * .43f, blue * .43f), .8f)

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
        drawPath(wire, Outline, style = Stroke(1.6.dp.toPx()))
        for (i in 0 until spans * bulbs) {
            val x = (i + .5f) / (spans * bulbs)
            bulb(Offset(x * size.width, top + depth * sag(x, spans)), Lights.of(i), lit)
        }
    }
}

private fun DrawScope.bulb(at: Offset, color: Color, lit: Boolean) {
    val r = 4.6.dp.toPx()
    val center = at + Offset(0f, 9.dp.toPx())
    if (lit) {
        val halo = r * 4.2f
        drawCircle(Brush.radialGradient(0f to color.copy(alpha = .6f), .4f to color.copy(alpha = .22f), 1f to color.copy(alpha = 0f), center = center, radius = halo), halo, center)
    }
    drawRect(Outline, at - Offset(r * .5f, 0f), Size(r, 5.dp.toPx()))
    drawCircle(if (lit) color else color.copy(alpha = .28f).compositeOver(SurfaceRaised), r, center)
    if (lit) drawCircle(Color.White.copy(alpha = .75f), r * .36f, center - Offset(r * .28f, r * .3f))
}

/**
 * Una stampa fotografica appesa al filo: bordo bianco, molletta colorata e un po' storta. [caption] è il
 * nome di chi l'ha mandata, scritto sul bordo in basso; [string] è lo spago tra la molletta e il filo.
 */
@Composable
fun HangingPrint(
    width: Dp,
    height: Dp,
    tilt: Float,
    peg: Color,
    modifier: Modifier = Modifier,
    caption: String? = null,
    border: Dp = 8.dp,
    string: Dp = 0.dp,
    content: @Composable () -> Unit,
) {
    Box(
        modifier.width(width).graphicsLayer {
            rotationZ = tilt
            transformOrigin = TransformOrigin(.5f, 0f)
        }.drawBehind {
            if (string > 0.dp) drawLine(Outline, Offset(size.width / 2, -string.toPx()), Offset(size.width / 2, 4.dp.toPx()), 1.6.dp.toPx())
        },
        contentAlignment = Alignment.TopCenter,
    ) {
        Column(
            Modifier.padding(top = 9.dp)
                .graphicsLayer {
                    shadowElevation = 16.dp.toPx()
                    shape = RoundedCornerShape(3.dp)
                    clip = true
                }
                .background(PrintPaper)
                .padding(start = border, end = border, top = border),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Box(Modifier.fillMaxWidth().height(height).background(SurfaceRaised)) { content() }
            Box(Modifier.fillMaxWidth().height(if (caption != null) 26.dp else border + 6.dp), contentAlignment = Alignment.Center) {
                if (caption != null) {
                    Text(caption, style = MaterialTheme.typography.titleLarge.copy(fontSize = 13.sp, lineHeight = 16.sp), color = OnFocus, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
        Box(Modifier.size(width = 9.dp, height = 25.dp).background(peg, RoundedCornerShape(2.dp))) {
            Box(Modifier.align(Alignment.Center).fillMaxWidth().height(2.dp).background(Color.Black.copy(alpha = .28f)))
        }
    }
}

private val PrintPaper = Color(0xFFFFFCF5)

/** Il filo dietro una fila di stampe piccole, all'altezza delle mollette. */
fun Modifier.wire(): Modifier = drawBehind {
    val y = 7.dp.toPx()
    drawLine(Outline, Offset(-10.dp.toPx(), y), Offset(size.width + 10.dp.toPx(), y), 1.6.dp.toPx())
}

/**
 * La griglia di giochi e spettacoli, quattro schede per riga. La scheda a fuoco resta sempre intera e
 * staccata dai bordi, e si scorre solo quando serve; dove l'elenco continua, le schede sfumano nel cielo.
 * [bleed]: la griglia arriva al bordo dello schermo e in basso non serve sfumare.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun LampGrid(state: LazyGridState, modifier: Modifier = Modifier, bleed: Boolean = true, titled: Boolean = false, content: LazyGridScope.() -> Unit) {
    val density = LocalDensity.current
    val bottom = if (bleed) 36.dp else 26.dp
    // Sopra alla prima riga di un gruppo resta visibile anche il suo titolo.
    val top = if (titled) GRID_TITLE else GRID_TOP
    val keepVisible = remember(density, bottom, top) {
        with(density) { KeepVisible(top.toPx(), bottom.toPx() - 1f) }
    }
    CompositionLocalProvider(LocalBringIntoViewSpec provides keepVisible) {
        LazyVerticalGrid(
            columns = GridCells.Fixed(4),
            modifier = modifier.fillMaxWidth().wider(GRID_SIDE - 6.dp).fadeEdges(top = { state.canScrollBackward }, bottom = { !bleed && state.canScrollForward }),
            state = state,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
            contentPadding = PaddingValues(start = GRID_SIDE, top = GRID_TOP, end = GRID_SIDE, bottom = bottom),
            content = content,
        )
    }
}

private val GRID_TOP = 20.dp
private val GRID_TITLE = 52.dp
private val GRID_SIDE = 26.dp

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
 * Il fuoco dopo "Mostra tutto" in una [LampGrid]: sulla prima scheda nuova che si può usare ([firstNew]),
 * con la riga di prima ancora in vista.
 */
@Composable
fun rememberGridExpandFocus(expanded: Boolean, grid: LazyGridState, firstNew: Int?): FocusRequester {
    val row = with(LocalDensity.current) { (LAMP_TILE_HEIGHT + 14.dp).roundToPx() }
    val target by rememberUpdatedState(firstNew)
    return rememberExpandFocus(expanded) { target?.let { grid.scrollToItem(it, -row) } }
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

/**
 * Scheda di un gioco o di uno spettacolo: spenta mostra il nome e un disegno grande; con il fuoco si
 * accende come una lampadina e racconta di cosa si tratta. Se non si può usare ([enabled] falso) la
 * descrizione, che dice cosa manca, si legge sempre.
 */
@Composable
fun LampTile(
    title: String,
    body: String,
    icon: ImageVector,
    light: Color,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    FocusSurface(
        onClick = onClick,
        modifier = modifier.height(LAMP_TILE_HEIGHT),
        shape = Corners.Large,
        color = light.unlit(),
        enabled = enabled,
        light = light,
    ) { focused ->
        Box(Modifier.fillMaxSize()) {
            // Il disegno esce dalla scheda in basso a destra; acceso, o se la scheda non si può usare, si fa da parte per il testo.
            Icon(
                icon,
                contentDescription = null,
                tint = if (focused) OnLight.copy(alpha = .1f) else if (enabled) light else light.copy(alpha = .3f),
                modifier = Modifier.align(Alignment.BottomEnd).offset(x = 12.dp, y = 14.dp).size(86.dp).graphicsLayer { rotationZ = -10f },
            )
            Column(Modifier.fillMaxSize().padding(horizontal = 15.dp, vertical = 12.dp)) {
                Text(title, style = MaterialTheme.typography.titleLarge.copy(fontSize = 17.sp, lineHeight = 20.sp), maxLines = 3, overflow = TextOverflow.Ellipsis)
                // Trasparente e non assente: il lettore di schermo legge la descrizione anche senza fuoco.
                Text(
                    body,
                    Modifier.padding(top = 4.dp).weight(1f, fill = false).graphicsLayer { alpha = if (focused || !enabled) 1f else 0f },
                    style = MaterialTheme.typography.bodySmall.copy(fontSize = 12.5.sp, lineHeight = 15.5.sp),
                    maxLines = 4,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

private val LAMP_TILE_HEIGHT = 124.dp
