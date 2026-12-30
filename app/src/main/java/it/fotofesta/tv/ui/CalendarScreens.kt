package it.fotofesta.tv.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.CardGiftcard
import androidx.compose.material.icons.rounded.Casino
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.EditCalendar
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Image
import androidx.compose.material.icons.rounded.Movie
import androidx.compose.material.icons.rounded.PhoneAndroid
import androidx.compose.material.icons.rounded.PhotoLibrary
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.onFocusEvent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.min
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import it.fotofesta.tv.R
import it.fotofesta.tv.calendar.CalendarOccasion
import it.fotofesta.tv.calendar.CalendarSession
import it.fotofesta.tv.calendar.CalendarTheme
import it.fotofesta.tv.calendar.CalendarUiState
import it.fotofesta.tv.calendar.SurpriseCalendar
import it.fotofesta.tv.model.FitMode
import it.fotofesta.tv.model.PhotoItem
import java.time.LocalDate
import kotlinx.coroutines.delay

// ---------------------------------------------------------------------------------------------
// Calendario a sorpresa: una casella al giorno, ognuna con una foto o un video
// ---------------------------------------------------------------------------------------------

/** Nome del calendario: quello scritto da chi l'ha preparato, o quello dell'occasione. */
@Composable
internal fun calendarTitle(calendar: SurpriseCalendar): String =
    calendar.title.ifBlank { stringResource(CalendarSession.title(calendar.occasion)) }

/** Il calendario: gli sportelli da aprire, e a tutto schermo quello che c'è dietro. */
@Composable
fun CalendarScreen(
    state: CalendarUiState,
    sound: Boolean,
    picture: (SurpriseCalendar.Box) -> PhotoItem?,
    onOpen: (Int) -> Unit,
    onStep: (Int) -> Unit,
    onReplay: () -> Unit,
    onStopReplay: () -> Unit,
    onPrepare: () -> Unit,
    onAudible: (Boolean) -> Unit,
    onBack: () -> Unit,
) {
    val calendar = state.calendar ?: return
    if (state.shown != null) {
        CalendarViewer(calendar, state.shown, state.replaying, sound, onStep, onStopReplay, onAudible, onBack)
        return
    }
    val waiting = calendar.waiting(state.today)
    CalendarStage(calendar.look, Scene.FULL) {
        if (calendar.look == CalendarTheme.CLASSIC) Garland(lit = waiting.isNotEmpty(), spans = 4, drop = 10.dp, bulbs = 6)
        Column(Modifier.fillMaxSize().padding(start = 48.dp, end = 48.dp, top = 44.dp, bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                SectionTitle(calendarStatus(calendar, state.today), calendarTitle(calendar), modifier = Modifier.weight(1f))
                if (calendar.opened.size > 1) TvButton(stringResource(R.string.calendar_replay), onReplay, icon = Icons.Rounded.PlayArrow)
                TvButton(stringResource(R.string.calendar_prepare), onPrepare, icon = Icons.Rounded.Edit)
                TvButton(stringResource(R.string.action_back), onBack, icon = Icons.AutoMirrored.Rounded.ArrowBack)
            }
            val focus = state.last?.takeIf { it <= calendar.boxes.size } ?: calendar.focus(state.today)
            CalendarGrid(calendar, Modifier.weight(1f)) { box, modifier, spot ->
                val ready = !box.opened && calendar.canOpen(box.number, state.today)
                val inside = remember(box) { if (box.opened) picture(box) else null }
                CalendarDoor(
                    look = calendar.look,
                    box = box,
                    day = calendar.dayOf(box.number),
                    spot = spot,
                    ready = ready,
                    picture = inside,
                    loading = state.opening == box.number,
                    onClick = { onOpen(box.number) },
                    modifier = if (box.number == focus) modifier.initialFocus() else modifier,
                )
            }
        }
    }
}

/** Una riga su cosa si può fare oggi. */
@Composable
private fun calendarStatus(calendar: SurpriseCalendar, today: LocalDate): String {
    val waiting = calendar.waiting(today)
    val next = calendar.upcoming(today)
    return when {
        waiting.size == 1 -> stringResource(R.string.calendar_status_one, waiting.first())
        waiting.size > 1 -> stringResource(R.string.calendar_status_many, waiting.size)
        next != null -> stringResource(R.string.calendar_status_next, next, CalendarSession.day(calendar.dayOf(next)))
        else -> stringResource(R.string.calendar_status_finished)
    }
}

/** Il posto di una casella nella griglia. */
private class DoorSpot(val width: Dp, val height: Dp, val row: Int) {
    val side: Dp get() = min(width, height)
}

/** Le caselle, tutte in una schermata: larghezza e altezza dipendono da quante sono e dal disegno del tema. */
@Composable
private fun CalendarGrid(calendar: SurpriseCalendar, modifier: Modifier = Modifier, box: @Composable (SurpriseCalendar.Box, Modifier, DoorSpot) -> Unit) {
    val art = CalendarArt.of(calendar.look)
    BoxWithConstraints(modifier.fillMaxWidth(), contentAlignment = if (art == null) Alignment.TopCenter else Alignment.Center) {
        val columns = SurpriseCalendar.columns(calendar.boxes.size)
        val rows = (calendar.boxes.size + columns - 1) / columns
        val gap = art?.gap ?: 12.dp
        val widest = min((maxWidth - gap * (columns - 1)) / columns, 230.dp)
        // Sopra la prima riga resta lo spazio per coperchi e linguette; una parte c'è già, sotto il titolo.
        val rise = art?.rise ?: 0f
        val slack = if (art == null) 0.dp else 10.dp
        val height = min((maxHeight + slack - gap * (rows - 1)) / (rows + rise), widest * (art?.tall ?: 1.08f))
        val width = if (art == null) widest else min(widest, height * art.wide)
        // La riga con il fuoco sta sopra le altre: la casella ingrandita e la sua luce coprono le vicine, non il contrario.
        var front by remember { mutableIntStateOf(-1) }
        Column(Modifier.padding(top = (height * rise - slack).coerceAtLeast(0.dp)), verticalArrangement = Arrangement.spacedBy(gap)) {
            calendar.boxes.chunked(columns).forEachIndexed { index, row ->
                Row(
                    Modifier.zIndex(if (index == front) 1f else 0f).onFocusEvent { if (it.hasFocus) front = index },
                    horizontalArrangement = Arrangement.spacedBy(gap),
                ) {
                    var ahead by remember { mutableIntStateOf(-1) }
                    row.forEach { item ->
                        key(item.number) {
                            box(
                                item,
                                Modifier.zIndex(if (item.number == ahead) 1f else 0f).onFocusEvent { if (it.hasFocus) ahead = item.number }.size(width, height),
                                DoorSpot(width, height, index),
                            )
                        }
                    }
                }
            }
        }
    }
}

/**
 * Uno sportello, disegnato come vuole il tema. Senza tema, chiuso ha il numero e il giorno; quando si può
 * aprire ha il bordo acceso e il pacco regalo; aperto mostra quello che c'era dentro.
 */
@Composable
private fun CalendarDoor(
    look: CalendarTheme,
    box: SurpriseCalendar.Box,
    day: LocalDate,
    spot: DoorSpot,
    ready: Boolean,
    picture: PhotoItem?,
    loading: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    mark: (@Composable (focused: Boolean) -> Unit)? = null,
) {
    val light = Lights.of(box.number - 1)
    val label = stringResource(R.string.calendar_box, box.number) + ", " + CalendarSession.day(day) + ", " + stringResource(
        when {
            box.opened -> R.string.calendar_box_opened
            ready -> R.string.calendar_box_ready
            else -> R.string.calendar_box_closed
        },
    )
    val art = CalendarArt.of(look)
    if (art != null) {
        ArtDoor(
            art = art,
            box = remember(box.number, day, spot.row) { ArtBox(box.number, box.number.toString(), CalendarSession.shortDay(day), spot.row) },
            state = if (box.opened) DoorState.OPENED else if (ready) DoorState.READY else DoorState.CLOSED,
            width = spot.width,
            height = spot.height,
            label = label,
            picture = picture,
            loading = loading,
            enabled = enabled,
            onClick = onClick,
            modifier = modifier,
            mark = mark?.let { { it(false) } },
        )
        return
    }
    val side = spot.side
    FocusSurface(
        onClick = onClick,
        modifier = modifier.semantics { contentDescription = label },
        shape = Corners.Medium,
        color = if (ready) lerp(light.unlit(), light, .22f) else light.unlit(),
        border = if (ready) androidx.compose.foundation.BorderStroke(2.dp, light) else null,
        focusScale = 1.07f,
        enabled = enabled,
        light = light,
    ) { focused ->
        Box(Modifier.fillMaxSize()) {
            if (box.opened) {
                if (picture != null) {
                    PhotoContent(picture, FitMode.CROP, Modifier.fillMaxSize().padding(if (focused) 3.dp else 0.dp).clip(Corners.Small), contentDescription = null, placeholder = false)
                } else {
                    Icon(Icons.Rounded.Movie, contentDescription = null, modifier = Modifier.align(Alignment.Center).size(side * .4f))
                }
                Text(
                    box.number.toString(),
                    Modifier.align(Alignment.TopStart).padding(6.dp).background(Color.Black.copy(alpha = .62f), Corners.Small).padding(horizontal = 7.dp, vertical = 1.dp),
                    style = MaterialTheme.typography.titleSmall,
                    color = TextPrimary,
                )
            } else {
                DoorFace(box.number, day, side, light, focused)
                if (loading) {
                    CircularProgressIndicator(Modifier.align(Alignment.TopEnd).padding(9.dp).size(18.dp), color = if (focused) OnLight else light, strokeWidth = 2.dp)
                } else if (mark != null) {
                    Box(Modifier.align(Alignment.TopEnd).padding(9.dp)) { mark(focused) }
                } else if (ready) {
                    Icon(Icons.Rounded.CardGiftcard, contentDescription = null, tint = if (focused) OnLight else light, modifier = Modifier.align(Alignment.TopEnd).padding(9.dp).size(side * .19f))
                }
            }
        }
    }
}

/** Il numero e il giorno di uno sportello chiuso. */
@Composable
private fun BoxScope.DoorFace(number: Int, day: LocalDate, side: Dp, light: Color, focused: Boolean) {
    Panel(if (focused) OnLight.copy(alpha = .3f) else light.copy(alpha = .34f))
    Column(Modifier.align(Alignment.Center).padding(bottom = side * .04f), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(number.toString(), style = MaterialTheme.typography.headlineLarge.copy(fontSize = (side.value * .38f).sp, lineHeight = (side.value * .42f).sp), color = if (focused) OnLight else TextPrimary, maxLines = 1)
        Text(
            CalendarSession.shortDay(day),
            style = MaterialTheme.typography.bodySmall.copy(fontSize = (side.value * .12f).coerceIn(11f, 18f).sp),
            color = if (focused) OnLight else TextSecondary,
            maxLines = 1,
        )
    }
}

/** La cornice e il pomello che fanno di una casella uno sportello. */
@Composable
private fun Panel(color: Color) {
    Box(
        Modifier.fillMaxSize().drawBehind {
            val inset = size.minDimension * .06f
            drawRoundRect(color, Offset(inset, inset), Size(size.width - 2 * inset, size.height - 2 * inset), CornerRadius(inset), style = Stroke(1.4.dp.toPx()))
            drawCircle(color.copy(alpha = 1f), size.minDimension * .03f, Offset(size.width - inset * 2.2f, size.height / 2))
        },
    )
}

/**
 * Quello che c'è nella casella, a tutto schermo. La prima volta la casella si apre (lo sportello gira sui
 * cardini, salta il coperchio, si alza la linguetta: dipende dal tema), scendono i coriandoli e la foto si
 * allarga fino a riempire la TV; poi arriva la dedica.
 */
@Composable
private fun CalendarViewer(
    calendar: SurpriseCalendar,
    shown: CalendarUiState.Shown,
    replaying: Boolean,
    sound: Boolean,
    onStep: (Int) -> Unit,
    onStopReplay: () -> Unit,
    onAudible: (Boolean) -> Unit,
    onClose: () -> Unit,
) {
    val box = calendar.box(shown.number) ?: return
    val day = calendar.dayOf(shown.number)
    val art = CalendarArt.of(calendar.look)
    val reduced = LocalReducedMotion.current
    val animated = shown.fresh && !reduced
    val swing = remember(shown) { Animatable(if (animated) 0f else 1f) }
    val grow = remember(shown) { Animatable(if (animated) 0f else 1f) }
    val appear = remember(shown) { Animatable(if (animated) 1f else 0f) }
    var confetti by remember(shown) { mutableIntStateOf(0) }
    /** La foto riempie lo schermo: la casella non c'è più. */
    val filled by remember(shown) { derivedStateOf { grow.value == 1f } }
    val step by rememberUpdatedState(onStep)
    LaunchedEffect(shown) {
        if (animated) {
            delay(450)
            confetti = shown.number
            // I temi hanno più movimenti in fila, ognuno con la sua partenza dolce: il tempo scorre uguale.
            swing.animateTo(1f, if (art == null) tween(1_150, easing = FastOutSlowInEasing) else tween(openingMs(art), easing = LinearEasing))
            grow.animateTo(1f, tween(750, easing = FastOutSlowInEasing))
        } else {
            appear.animateTo(1f, tween(if (reduced) 0 else 350))
        }
    }
    LaunchedEffect(shown, replaying) {
        if (replaying && !shown.item.video) {
            delay(REPLAY_MS)
            step(1)
        }
    }
    Box(
        // Intorno allo sportello, la luce della sua casella.
        Modifier.fillMaxSize().then(if (animated && art == null) Modifier.stage(Lights.of(shown.number - 1)) else Modifier.background(Color.Black))
            .onPreviewKeyEvent { event ->
                val delta = when (event.nativeKeyEvent.keyCode) {
                    android.view.KeyEvent.KEYCODE_DPAD_LEFT, android.view.KeyEvent.KEYCODE_MEDIA_PREVIOUS -> -1
                    android.view.KeyEvent.KEYCODE_DPAD_RIGHT, android.view.KeyEvent.KEYCODE_MEDIA_NEXT -> 1
                    android.view.KeyEvent.KEYCODE_DPAD_CENTER, android.view.KeyEvent.KEYCODE_ENTER -> 0
                    else -> return@onPreviewKeyEvent false
                }
                // Lo sportello si apre alla pressione di OK: il rilascio di quella stessa pressione non deve richiuderlo.
                if (event.type == KeyEventType.KeyDown && event.nativeKeyEvent.repeatCount == 0) {
                    if (delta == 0) {
                        if (filled) onClose()
                    } else {
                        onStopReplay()
                        onStep(delta)
                    }
                }
                true
            }
            .initialFocus()
            .focusable(),
        contentAlignment = Alignment.Center,
    ) {
        val opening = animated && !filled
        val face = remember(calendar, shown.number) { ArtBox(shown.number, shown.number.toString(), CalendarSession.shortDay(day), (shown.number - 1) / SurpriseCalendar.columns(calendar.boxes.size)) }
        if (opening && art != null) {
            Backdrop(art, Scene.LAND)
            ArtBehind(art, face, { swing.value }, { grow.value })
        }
        key(shown.item.id) {
            Box(
                Modifier.fillMaxSize().graphicsLayer {
                    alpha = appear.value
                    if (art == null) {
                        val scale = DOOR_SCALE + (1f - DOOR_SCALE) * grow.value
                        scaleX = scale
                        scaleY = scale
                        shape = RoundedCornerShape((24 * (1f - grow.value)).dp)
                        clip = grow.value < 1f
                    }
                }.then(if (animated && art != null) Modifier.artReveal(art, { swing.value }, { grow.value }) else Modifier),
            ) {
                if (shown.item.video) {
                    VideoSlide(
                        shown.item,
                        FitMode.CONTAIN,
                        active = filled,
                        playing = true,
                        sound = sound,
                        loop = false,
                        onEnded = { if (replaying) step(1) },
                        onAudible = onAudible,
                        modifier = Modifier.fillMaxSize(),
                    )
                } else {
                    BlurredBackdrop(shown.item, Modifier.fillMaxSize())
                    PhotoContent(shown.item, FitMode.CONTAIN, Modifier.fillMaxSize(), contentDescription = box.note)
                }
            }
        }
        if (opening && art != null) {
            ArtOpening(art, face, { swing.value }, { grow.value })
        } else if (opening) {
            OpeningDoor(shown.number, swing.value, 1f - grow.value)
        }
        if (filled) {
            CalendarCaption(stringResource(R.string.calendar_box_day, shown.number, CalendarSession.day(day)), box.note, Modifier.align(Alignment.BottomCenter))
        }
        ConfettiOverlay(confetti, calendar.look.confetti)
    }
}

/** Lo sportello grande, che gira sul lato sinistro fino a mostrare la foto. */
@Composable
private fun OpeningDoor(number: Int, swing: Float, alpha: Float) {
    val light = Lights.of(number - 1)
    Box(
        Modifier.fillMaxSize(DOOR_SCALE).graphicsLayer {
            transformOrigin = TransformOrigin(0f, .5f)
            rotationY = -112f * swing
            cameraDistance = 16f * density
            this.alpha = alpha
        }.clip(RoundedCornerShape(14.dp)).background(Brush.linearGradient(listOf(light, lerp(light, Color.Black, .28f)))),
        contentAlignment = Alignment.Center,
    ) {
        Panel(OnLight.copy(alpha = .35f))
        // Oltre i novanta gradi si vede il dietro dello sportello: lì il numero sarebbe scritto al contrario.
        if (swing < .8f) Text(number.toString(), style = MaterialTheme.typography.displayLarge.copy(fontSize = 150.sp, lineHeight = 160.sp), color = OnLight)
    }
}

@Composable
private fun CalendarCaption(day: String, note: String?, modifier: Modifier = Modifier) {
    Column(
        modifier.fillMaxWidth().background(Brush.verticalGradient(listOf(Color.Transparent, Color.Black.copy(alpha = .82f)))).padding(start = 56.dp, end = 56.dp, top = 56.dp, bottom = 34.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Kicker(day)
        if (note != null) Text(note, style = MaterialTheme.typography.headlineMedium, color = TextPrimary, maxLines = 4, overflow = TextOverflow.Ellipsis)
    }
}

/** Per cosa si contano i giorni, il nome, l'ultima casella, quante sono e l'aspetto. Con [calendar] cambia quello che c'è. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun CalendarSetupScreen(
    calendar: SurpriseCalendar?,
    today: LocalDate,
    collection: String,
    demo: Boolean,
    onSave: (CalendarOccasion, String, LocalDate, Int, CalendarTheme?) -> Unit,
    onBack: () -> Unit,
) {
    var occasion by rememberSaveable { mutableStateOf(calendar?.occasion ?: CalendarOccasion.ADVENT) }
    var title by rememberSaveable { mutableStateOf(calendar?.title.orEmpty()) }
    var last by rememberSaveable { mutableLongStateOf((calendar?.lastDay ?: occasion.suggestedLastDay(today)).toEpochDay()) }
    var count by rememberSaveable { mutableIntStateOf(calendar?.boxes?.size ?: occasion.boxes) }
    var theme by rememberSaveable { mutableStateOf(calendar?.theme) }
    val lastDay = LocalDate.ofEpochDay(last)
    val firstDay = lastDay.minusDays(count - 1L)
    fun move(days: Long) {
        last = (last + days).coerceIn(minOf(today.toEpochDay(), calendar?.lastDay?.toEpochDay() ?: Long.MAX_VALUE), today.toEpochDay() + SurpriseCalendar.MAX_DAYS_AHEAD)
    }
    CalendarStage(theme ?: occasion.theme, Scene.QUIET) {
        Column(Modifier.fillMaxSize().padding(horizontal = 48.dp, vertical = 24.dp), verticalArrangement = Arrangement.spacedBy(if (calendar == null) 12.dp else 20.dp)) {
            Row(Modifier.fillMaxWidth()) {
                SectionTitle(
                    stringResource(R.string.calendar_name),
                    stringResource(if (calendar == null) R.string.calendar_new else R.string.calendar_change),
                    if (calendar == null) stringResource(R.string.calendar_intro) else null,
                    modifier = Modifier.weight(1f),
                )
                Spacer(Modifier.width(16.dp))
                TvButton(stringResource(R.string.action_back), onBack, icon = Icons.AutoMirrored.Rounded.ArrowBack)
            }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                CalendarOccasion.entries.forEach { choice ->
                    TvButton(
                        stringResource(CalendarSession.name(choice)),
                        {
                            // Data e caselle già scelte per un calendario in corso non si toccano.
                            if (calendar == null && choice != occasion) {
                                last = choice.suggestedLastDay(today).toEpochDay()
                                count = choice.boxes
                            }
                            // Cambiando occasione si riparte dal suo aspetto: quello scelto prima era per un'altra.
                            if (choice != occasion) theme = null
                            occasion = choice
                        },
                        modifier = if (calendar == null && choice == CalendarOccasion.ADVENT) Modifier.initialFocus() else Modifier,
                        selected = choice == occasion,
                    )
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(32.dp)) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    TvTextField(
                        title,
                        { title = it.take(SurpriseCalendar.MAX_TITLE) },
                        stringResource(R.string.calendar_title_field),
                        Modifier.fillMaxWidth(),
                        placeholder = stringResource(CalendarSession.title(occasion)),
                        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
                    )
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            Kicker(stringResource(R.string.calendar_last_day), Modifier.alignByBaseline())
                            Text(CalendarSession.day(lastDay), Modifier.alignByBaseline(), style = MaterialTheme.typography.titleSmall, color = TextPrimary, maxLines = 1)
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            listOf(-30L, -7L, -1L, 1L, 7L, 30L).forEach { step -> TvButton(if (step < 0) "−${-step}" else "+$step", { move(step) }) }
                        }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                        Kicker(stringResource(R.string.calendar_boxes), Modifier.padding(end = 6.dp))
                        TvIconButton(stringResource(R.string.calendar_fewer), { count = (count - 1).coerceAtLeast(1) }, Icons.Rounded.Remove)
                        Box(Modifier.width(44.dp), contentAlignment = Alignment.Center) {
                            Text(count.toString(), style = MaterialTheme.typography.titleMedium, color = TextPrimary, maxLines = 1)
                        }
                        TvIconButton(stringResource(R.string.calendar_more), { count = (count + 1).coerceAtMost(SurpriseCalendar.MAX_BOXES) }, Icons.Rounded.Add)
                    }
                    Text(
                        stringResource(R.string.calendar_first_day, CalendarSession.day(firstDay)) + when {
                            calendar != null -> ""
                            demo -> "\n" + stringResource(R.string.calendar_from_demo)
                            else -> "\n" + stringResource(R.string.calendar_from_collection, collection)
                        },
                        style = MaterialTheme.typography.bodyMedium,
                        color = TextSecondary,
                    )
                }
                Column(Modifier.width(340.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    LookPicker(occasion, theme, lastDay) { theme = it }
                    TvButton(
                        stringResource(if (calendar == null) R.string.calendar_create else R.string.calendar_save),
                        { onSave(occasion, title, lastDay, count, theme) },
                        modifier = (if (calendar != null) Modifier.initialFocus() else Modifier).fillMaxWidth(),
                        icon = Icons.Rounded.Check,
                        selected = true,
                    )
                }
            }
        }
    }
}

/** L'aspetto del calendario: tre caselle di prova e le frecce per sfogliarli. Si parte da quello dell'occasione. */
@Composable
private fun LookPicker(occasion: CalendarOccasion, theme: CalendarTheme?, lastDay: LocalDate, onTheme: (CalendarTheme?) -> Unit) {
    val choices = listOf<CalendarTheme?>(null) + CalendarTheme.entries
    val look = theme ?: occasion.theme
    val art = CalendarArt.of(look)
    fun turn(step: Int) = onTheme(choices[(choices.indexOf(theme) + step).mod(choices.size)])
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Kicker(stringResource(R.string.calendar_theme))
        Box(Modifier.fillMaxWidth().height(124.dp).clip(Corners.Large).then(if (art == null) Modifier.stage(Lights.Rose) else Modifier), contentAlignment = Alignment.Center) {
            if (art != null) Backdrop(art, Scene.LAND)
            val height = 76.dp
            Row(Modifier.padding(top = if (art == WeddingArt || art == BirthdayArt) 14.dp else 0.dp), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                for (index in 0..2) {
                    val day = lastDay.minusDays(2L - index)
                    if (art == null) {
                        val light = Lights.of(index)
                        Box(Modifier.size(height, height).clip(Corners.Medium).background(if (index == 0) lerp(light.unlit(), light, .22f) else light.unlit())) { DoorFace(index + 1, day, height, light, focused = false) }
                    } else {
                        ArtBoxFace(art, ArtBox(index + 1, "${index + 1}", CalendarSession.shortDay(day)), if (index == 0) DoorState.READY else DoorState.CLOSED, min(height * art.wide, height / art.tall * 1.05f), height)
                    }
                }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            TvIconButton(stringResource(R.string.calendar_theme_previous), { turn(-1) }, Icons.Rounded.ChevronLeft)
            Text(
                if (theme == null) stringResource(R.string.calendar_theme_auto, stringResource(CalendarSession.name(look))) else stringResource(CalendarSession.name(theme)),
                Modifier.weight(1f).padding(horizontal = 8.dp),
                style = MaterialTheme.typography.titleSmall,
                color = TextPrimary,
                textAlign = TextAlign.Center,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            TvIconButton(stringResource(R.string.calendar_theme_next), { turn(1) }, Icons.Rounded.ChevronRight)
        }
    }
}

/** Le caselle da preparare: quali sono scelte e quali restano una sorpresa anche per chi prepara. */
@Composable
fun CalendarEditScreen(
    state: CalendarUiState,
    picture: (SurpriseCalendar.Box) -> PhotoItem?,
    onBox: (Int) -> Unit,
    onPhone: () -> Unit,
    onPlan: () -> Unit,
    onDrawAgain: () -> Unit,
    onDelete: () -> Unit,
    onBack: () -> Unit,
) {
    val calendar = state.calendar ?: return
    var armed by remember { mutableStateOf(false) }
    LaunchedEffect(armed) {
        if (armed) {
            delay(4_000)
            armed = false
        }
    }
    CalendarStage(calendar.look, Scene.LAND) { Column(Modifier.fillMaxSize().padding(horizontal = 48.dp, vertical = 30.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        val chosen = calendar.boxes.count { it.chosen }
        val ready = calendar.boxes.count { it.media != null }
        SectionTitle(
            calendarTitle(calendar),
            stringResource(R.string.calendar_prepare_title),
            if (state.filling) stringResource(R.string.calendar_filling, ready, calendar.boxes.size) else stringResource(R.string.calendar_counts, chosen, calendar.boxes.size - chosen),
        )
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            TvButton(stringResource(R.string.calendar_done), onBack, modifier = Modifier.initialFocus(), icon = Icons.Rounded.Check, selected = true)
            TvButton(stringResource(R.string.calendar_from_phone), onPhone, icon = Icons.Rounded.PhoneAndroid)
            TvButton(stringResource(R.string.calendar_plan), onPlan, icon = Icons.Rounded.EditCalendar)
            TvButton(stringResource(R.string.calendar_draw_again), onDrawAgain, icon = Icons.Rounded.Casino, enabled = !state.filling)
            TvButton(
                stringResource(if (armed) R.string.calendar_delete_confirm else R.string.calendar_delete),
                { if (armed) onDelete() else armed = true },
                icon = Icons.Rounded.Delete,
                selected = armed,
                ghost = !armed,
            )
        }
        CalendarGrid(calendar, Modifier.weight(1f)) { box, modifier, spot ->
            CalendarDoor(
                look = calendar.look,
                box = box,
                day = calendar.dayOf(box.number),
                spot = spot,
                ready = false,
                picture = remember(box) { if (box.opened) picture(box) else null },
                loading = false,
                onClick = { onBox(box.number) },
                modifier = modifier,
                enabled = !box.opened,
                mark = { focused ->
                    // Le sorprese non dicono nemmeno se sono già state pescate.
                    val icon = when {
                        box.chosen -> if (box.media?.video == true) Icons.Rounded.Movie else Icons.Rounded.Image
                        box.note != null -> Icons.Rounded.Favorite
                        else -> null
                    }
                    if (icon != null && calendar.look != CalendarTheme.CLASSIC) {
                        // Sui disegni dei temi un'icona da sola si perderebbe.
                        Icon(icon, contentDescription = null, tint = OnLight, modifier = Modifier.padding(3.dp).background(FocusWhite, CircleShape).padding(4.dp).size(spot.side * .15f))
                    } else if (icon != null) {
                        Icon(icon, contentDescription = null, tint = if (focused) OnLight else Lights.of(box.number - 1), modifier = Modifier.size(spot.side * .19f))
                    }
                },
            )
        }
    } }
}

/** Una casella da preparare: foto o video, dedica, o di nuovo una sorpresa. */
@Composable
fun CalendarBoxScreen(
    calendar: SurpriseCalendar,
    number: Int,
    picture: (SurpriseCalendar.Box) -> PhotoItem?,
    onChoose: () -> Unit,
    onSurprise: () -> Unit,
    onNote: (String) -> Unit,
    onBack: () -> Unit,
) {
    val box = calendar.box(number) ?: return
    val light = Lights.of(number - 1)
    var note by rememberSaveable(number) { mutableStateOf(box.note.orEmpty()) }
    // Si salva anche uscendo con Indietro, senza cercare un pulsante.
    val save by rememberUpdatedState { if (note.trim() != box.note.orEmpty()) onNote(note) }
    DisposableEffect(number) { onDispose { save() } }
    val art = CalendarArt.of(calendar.look)
    CalendarStage(calendar.look, Scene.QUIET, light) { Row(Modifier.fillMaxSize().padding(horizontal = 48.dp, vertical = 36.dp), horizontalArrangement = Arrangement.spacedBy(36.dp)) {
        Box(Modifier.weight(1f).fillMaxHeight().clip(Corners.Large).background(if (box.chosen) Color.Black else if (art == null) light.unlit() else Color.Transparent), contentAlignment = Alignment.Center) {
            val inside = remember(box) { if (box.chosen) picture(box) else null }
            when {
                inside != null -> PhotoContent(inside, FitMode.CONTAIN, Modifier.fillMaxSize(), contentDescription = null)
                box.chosen -> Icon(Icons.Rounded.Movie, contentDescription = null, tint = light, modifier = Modifier.size(120.dp))
                art != null -> {
                    Backdrop(art, Scene.LAND)
                    ArtBoxFace(art, ArtBox(number, "?", CalendarSession.shortDay(calendar.dayOf(number))), DoorState.CLOSED, min(250.dp * art.wide, 250.dp / art.tall * 1.05f), 250.dp)
                }
                else -> {
                    Panel(light.copy(alpha = .34f))
                    Text("?", style = MaterialTheme.typography.displayLarge.copy(fontSize = 150.sp, lineHeight = 160.sp), color = light)
                }
            }
        }
        Column(Modifier.width(400.dp).fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            SectionTitle(
                CalendarSession.day(calendar.dayOf(number)),
                stringResource(R.string.calendar_box, number),
                stringResource(if (box.chosen) R.string.calendar_box_chosen else R.string.calendar_box_surprise),
            )
            TvButton(stringResource(if (box.chosen) R.string.calendar_choose_other else R.string.calendar_choose), onChoose, Modifier.fillMaxWidth().initialFocus(), icon = Icons.Rounded.PhotoLibrary)
            if (box.chosen) TvButton(stringResource(R.string.calendar_surprise_again), onSurprise, Modifier.fillMaxWidth(), icon = Icons.Rounded.Casino)
            TvTextField(
                note,
                { note = it.take(SurpriseCalendar.MAX_NOTE) },
                stringResource(R.string.calendar_note),
                Modifier.fillMaxWidth(),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions(onDone = { save(); defaultKeyboardAction(ImeAction.Done) }),
            )
            PhoneKeyboardHint()
            TvButton(stringResource(R.string.calendar_done), onBack, icon = Icons.Rounded.Check, selected = true)
        }
    } }
}

/** Le foto e i video della raccolta in uso, da mettere in una casella. */
@Composable
fun CalendarPickScreen(look: CalendarTheme, number: Int, items: List<PhotoItem>, copying: Boolean, onPick: (PhotoItem) -> Unit, onBack: () -> Unit) {
    CalendarStage(look, Scene.QUIET) { Column(Modifier.fillMaxSize().padding(start = 48.dp, end = 48.dp, top = 32.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(Modifier.fillMaxWidth()) {
            SectionTitle(stringResource(R.string.calendar_box, number), stringResource(R.string.calendar_pick_title), modifier = Modifier.weight(1f))
            Spacer(Modifier.width(16.dp))
            TvButton(stringResource(R.string.action_back), onBack, modifier = if (items.isEmpty()) Modifier.initialFocus() else Modifier, icon = Icons.AutoMirrored.Rounded.ArrowBack)
        }
        Box(Modifier.weight(1f).fillMaxWidth()) {
            LazyVerticalGrid(
                GridCells.Fixed(5),
                horizontalArrangement = Arrangement.spacedBy(14.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp),
                contentPadding = PaddingValues(start = 8.dp, end = 8.dp, top = 10.dp, bottom = 32.dp),
            ) {
                itemsIndexed(items, key = { _, item -> item.id }) { index, item ->
                    FocusSurface(
                        onClick = { onPick(item) },
                        modifier = (if (index == 0) Modifier.initialFocus() else Modifier).fillMaxWidth().aspectRatio(4f / 3f),
                        shape = Corners.Medium,
                        color = SurfaceDark,
                        light = Lights.of(index),
                    ) { focused ->
                        Box(Modifier.fillMaxSize().padding(if (focused) 3.dp else 0.dp).clip(Corners.Small)) {
                            if (item.video) {
                                Column(Modifier.align(Alignment.Center).padding(8.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                    Icon(Icons.Rounded.Movie, contentDescription = null, modifier = Modifier.size(34.dp))
                                    Text(item.title, style = MaterialTheme.typography.bodySmall, maxLines = 2, overflow = TextOverflow.Ellipsis)
                                }
                            } else {
                                PhotoContent(item, FitMode.CROP, Modifier.fillMaxSize(), placeholder = false)
                            }
                        }
                    }
                }
            }
            if (copying) {
                Row(
                    Modifier.align(Alignment.Center).background(SurfaceRaised, Corners.Medium).border(1.dp, Outline, Corners.Medium).padding(horizontal = 26.dp, vertical = 18.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    CircularProgressIndicator(Modifier.size(28.dp), color = Accent)
                    Text(stringResource(R.string.calendar_copying), style = MaterialTheme.typography.titleMedium, color = TextPrimary)
                }
            }
        }
    } }
}

/** Il QR della pagina con cui preparare le caselle dal telefono. */
@Composable
fun CalendarPhoneScreen(state: CalendarUiState, onBack: () -> Unit) {
    val calendar = state.calendar ?: return
    CalendarStage(calendar.look, Scene.QUIET) { Column(Modifier.fillMaxSize().padding(horizontal = 48.dp, vertical = 36.dp), verticalArrangement = Arrangement.spacedBy(24.dp)) {
        SectionTitle(calendarTitle(calendar), stringResource(R.string.calendar_phone_title))
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(40.dp)) {
            when (val url = state.pageUrl) {
                null -> CircularProgressIndicator(color = Accent)
                "" -> Unit
                else -> QrCode(url, stringResource(R.string.calendar_phone_qr), padding = 16.dp, size = 250.dp)
            }
            Column(Modifier.widthIn(max = 470.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                if (state.pageUrl == "") {
                    Text(stringResource(R.string.error_google_no_network), style = MaterialTheme.typography.bodyLarge, color = TextPrimary)
                } else {
                    Text(stringResource(R.string.calendar_phone_body), style = MaterialTheme.typography.bodyLarge, color = TextPrimary)
                    Text(stringResource(R.string.calendar_phone_network), style = MaterialTheme.typography.bodyMedium, color = TextSecondary)
                    val chosen = calendar.boxes.count { it.chosen }
                    Text(stringResource(R.string.calendar_counts, chosen, calendar.boxes.size - chosen), style = MaterialTheme.typography.titleMedium, color = LocalTints.current.kicker)
                }
                TvButton(stringResource(R.string.calendar_done), onBack, modifier = Modifier.initialFocus(), icon = Icons.Rounded.Check, selected = true)
            }
        }
    } }
}

private const val DOOR_SCALE = .56f
private const val REPLAY_MS = 8_000L
