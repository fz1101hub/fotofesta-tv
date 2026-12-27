package it.fotofesta.tv.ui

import it.fotofesta.tv.model.FrameStyle
import it.fotofesta.tv.model.PartyTemplate
import androidx.compose.ui.platform.LocalFocusManager
import android.content.Context
import android.media.ExifInterface
import android.net.Uri
import android.view.KeyEvent
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedContentTransitionScope
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material.icons.rounded.SkipPrevious
import androidx.compose.material.icons.rounded.Celebration
import androidx.compose.material.icons.rounded.Cake
import androidx.compose.material.icons.rounded.WineBar
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.imageLoader
import coil.request.ImageRequest
import coil.size.Precision
import coil.size.Scale
import it.fotofesta.tv.R
import it.fotofesta.tv.guests.PartyPlay
import it.fotofesta.tv.guests.PartyHub
import it.fotofesta.tv.guests.PartySetup
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow
import it.fotofesta.tv.model.AppState
import it.fotofesta.tv.model.FitMode
import it.fotofesta.tv.model.PhotoCaption
import it.fotofesta.tv.model.PhotoItem
import it.fotofesta.tv.model.PhotoRef
import it.fotofesta.tv.model.SlideshowSettings
import it.fotofesta.tv.model.SourceType
import it.fotofesta.tv.model.TransitionType
import it.fotofesta.tv.model.SlideshowLayout
import it.fotofesta.tv.model.mosaicSidePhotos
import it.fotofesta.tv.model.Countdown
import it.fotofesta.tv.model.CountdownEvent
import it.fotofesta.tv.model.CountdownPhase
import java.io.File
import java.text.DateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import androidx.compose.ui.graphics.vector.ImageVector

/** Una foto degli invitati arrivata da poco (o durante lo slideshow) merita i coriandoli. */
private const val FRESH_PHOTO_MS = 60_000L
private const val NEWS_MESSAGES = 5
private const val CONTROLS_TIMEOUT_MS = 5_000L

// Slideshow a ritmo: la foto cambia a inizio battuta (quattro battiti) e pulsa sul battito.
private const val BAR_BEATS = 4
private const val BEAT_MIN_WAIT_MS = 60L
private const val BEAT_PULSE_SCALE = 1.012f
private const val BEAT_PULSE_MS = 240

/**
 * Slideshow a schermo intero. In basso restano sempre titolo, data o mittente, posizione e una
 * sottile barra di avanzamento; i comandi compaiono sopra con OK o le frecce su/giù e si nascondono
 * dopo qualche secondo mentre le foto scorrono. Con i comandi nascosti centro = play/pausa e
 * sinistra/destra = foto precedente/successiva; con i comandi visibili le frecce spostano il fuoco.
 */
@Composable
fun SlideshowScreen(
    state: AppState,
    upcoming: PhotoItem?,
    onBack: () -> Unit,
    onToggle: () -> Unit,
    onNext: () -> Unit,
    onPrevious: () -> Unit,
    onSettings: () -> Unit,
    onVideoAudible: (String, Boolean) -> Unit,
    /** Reazioni appena arrivate dai telefoni, da animare durante la festa. */
    reactions: Flow<PartyHub.ReactionEvent> = emptyFlow(),
    /** Invitati appena arrivati dal QR dell'ingresso. */
    arrivals: Flow<PartyHub.Arrival> = emptyFlow(),
    /** "Foto che invecchiano": quanto è ingiallita ogni foto (0–1). */
    photoAge: (PhotoItem) -> Float = { 0f },
    /** Perché la foto è nata in un gioco ("Missione: un brindisi"), se c'è. */
    photoTag: (PhotoItem) -> String? = { null },
    photoCaption: (PhotoItem) -> PartyPlay.Caption? = { null },
    /** Slideshow a ritmo: millisecondi al prossimo battito (ogni N battiti) dopo un minimo; null senza ritmo. */
    nextBeatIn: (minMs: Long, every: Int) -> Long? = { _, _ -> null },
    /** Nome, logo, scaletta e sponsor della festa, preparati dalla regia. */
    setup: PartySetup.State = PartySetup.State(),
    loadLogo: () -> ByteArray? = { null },
    loadSponsor: (String) -> ByteArray? = { null },
) {
    val photo = state.photos.getOrNull(state.currentIndex)
    val screenFocus = remember { FocusRequester() }
    val playFocus = remember { FocusRequester() }
    var screenFocused by remember { mutableStateOf(false) }
    var controlsVisible by remember { mutableStateOf(true) }
    var interactions by remember { mutableIntStateOf(0) }
    var focusControlsRequest by remember { mutableIntStateOf(0) }
    var viewport by remember { mutableStateOf(IntSize.Zero) }
    // Mosaico: le foto mostrate di recente, dalla più recente, per le caselle accanto a quella grande.
    var recentIds by remember { mutableStateOf(emptyList<String>()) }
    val lastShownId = remember { arrayOfNulls<String>(1) }
    LaunchedEffect(photo?.id) {
        val previous = lastShownId[0]
        if (previous != null && previous != photo?.id) recentIds = (listOf(previous) + recentIds).distinct().take(MOSAIC_HISTORY)
        lastShownId[0] = photo?.id
    }
    // I video si guardano a schermo intero anche con il mosaico.
    val mosaic = state.settings.layout == SlideshowLayout.MOSAIC && state.photos.size > 1 && photo?.video != true
    val stack = state.settings.layout == SlideshowLayout.STACK && photo?.video != true
    // Coriandoli: una foto degli invitati appena arrivata o una reazione 🎉.
    var confetti by remember { mutableIntStateOf(0) }
    val openedAt = remember { System.currentTimeMillis() }
    val celebrated = remember { HashSet<String>() }
    LaunchedEffect(photo?.id) {
        val fresh = photo != null && photo.source == SourceType.GUESTS && (photo.receivedAtMillis ?: 0L) > openedAt - FRESH_PHOTO_MS
        if (state.settings.confetti && fresh && celebrated.add(photo!!.id)) confetti++
    }
    LaunchedEffect(reactions, state.settings.confetti) {
        if (state.settings.confetti) reactions.collect { if (it.reaction == PartyHub.Reaction.PARTY) confetti++ }
    }

    val focusManager = LocalFocusManager.current

    fun showControls(focusBar: Boolean) {
        controlsVisible = true
        if (focusBar) focusControlsRequest++
    }

    fun hideControls() {
        controlsVisible = false
        runCatching { screenFocus.requestFocus() }
    }

    LaunchedEffect(Unit) { runCatching { screenFocus.requestFocus() } }
    LaunchedEffect(focusControlsRequest) {
        if (focusControlsRequest > 0) runCatching { playFocus.requestFocus() }
    }
    LaunchedEffect(controlsVisible, interactions, state.isPlaying) {
        if (controlsVisible && state.isPlaying) {
            delay(CONTROLS_TIMEOUT_MS)
            hideControls()
        }
    }
    // Il conteggio riparte solo a un cambio di foto voluto (slideTick), non quando l'indice si sposta
    // o il numero di foto cambia perché arrivano o spariscono foto degli invitati.
    // Un video si guarda fino alla fine: lo slideshow va avanti quando finisce (VideoSlide).
    val canAdvance = state.photos.size > 1
    val showingVideo = photo?.video == true
    LaunchedEffect(state.isPlaying, state.slideTick, state.settings.intervalSeconds, canAdvance, showingVideo) {
        if (state.isPlaying && canAdvance && !showingVideo) {
            val interval = state.settings.intervalSeconds * 1_000L
            // A ritmo, la foto cambia al primo inizio di battuta dopo la durata scelta.
            delay(nextBeatIn(interval, BAR_BEATS) ?: interval)
            onNext()
        }
    }
    // Sul battito la foto si allarga appena e torna: niente con movimento ridotto o modalità leggera.
    val beatPulse = remember { Animatable(1f) }
    val pulsing = state.settings.beatSync && state.isPlaying && !state.settings.reducedMotion && !state.settings.lightMode
    LaunchedEffect(pulsing) {
        if (!pulsing) {
            beatPulse.snapTo(1f)
            return@LaunchedEffect
        }
        while (true) {
            val wait = nextBeatIn(BEAT_MIN_WAIT_MS, 1)
            if (wait == null) {
                delay(1_000)
                continue
            }
            delay(wait)
            beatPulse.snapTo(BEAT_PULSE_SCALE)
            launch { beatPulse.animateTo(1f, tween(BEAT_PULSE_MS)) }
        }
    }
    PrefetchPhoto(upcoming?.takeUnless { it.video }, state.settings.fitMode, viewport)
    // Indietro dai pulsanti riporta prima il focus sulla foto (nascondendo i controlli); poi esce.
    BackHandler(enabled = !screenFocused) { hideControls() }

    Box(
        Modifier.fillMaxSize()
            .background(Color.Black)
            .onSizeChanged { viewport = it }
            .onPreviewKeyEvent { event ->
                if (event.type == KeyEventType.KeyDown) interactions++
                // TV in verticale: tra i pulsanti le frecce vanno tradotte (sulla foto le usa lo slideshow).
                val direction = if (state.settings.portrait && !screenFocused) portraitDirection(event.nativeKeyEvent.keyCode) else null
                if (direction != null && event.type == KeyEventType.KeyDown) focusManager.moveFocus(direction)
                direction != null
            }
            .onKeyEvent { event ->
                if (event.type != KeyEventType.KeyDown) return@onKeyEvent false
                when (event.nativeKeyEvent.keyCode) {
                    // Un tasto tenuto premuto genera ripetizioni: si commuta solo alla prima pressione.
                    KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE -> { if (event.nativeKeyEvent.repeatCount == 0) onToggle(); true }
                    KeyEvent.KEYCODE_MEDIA_PLAY -> { if (!state.isPlaying) onToggle(); true }
                    KeyEvent.KEYCODE_MEDIA_PAUSE -> { if (state.isPlaying) onToggle(); true }
                    KeyEvent.KEYCODE_MEDIA_PREVIOUS, KeyEvent.KEYCODE_MEDIA_REWIND -> { onPrevious(); true }
                    KeyEvent.KEYCODE_MEDIA_NEXT, KeyEvent.KEYCODE_MEDIA_FAST_FORWARD -> { onNext(); true }
                    // Pulsante Bluetooth da tavolo (gli scatti a distanza mandano "fotocamera" o "volume su").
                    KeyEvent.KEYCODE_CAMERA, KeyEvent.KEYCODE_VOLUME_UP -> if (state.settings.tableButton) {
                        if (event.nativeKeyEvent.repeatCount == 0) {
                            onNext()
                            confetti++
                        }
                        true
                    } else false
                    // Le frecce agiscono sullo slideshow solo quando il focus non è sui pulsanti.
                    KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_ENTER ->
                        screenFocused.also { if (it && event.nativeKeyEvent.repeatCount == 0) onToggle() }
                    KeyEvent.KEYCODE_DPAD_LEFT -> screenFocused.also { if (it) onPrevious() }
                    KeyEvent.KEYCODE_DPAD_RIGHT -> screenFocused.also { if (it) onNext() }
                    KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_DPAD_DOWN ->
                        screenFocused.also { if (it) showControls(focusBar = true) }
                    // Tasto Menu (≡, telecomandi Fire TV): la prima volta mostra i comandi, la seconda le impostazioni.
                    KeyEvent.KEYCODE_MENU -> {
                        if (event.nativeKeyEvent.repeatCount == 0) {
                            if (screenFocused) showControls(focusBar = true) else onSettings()
                        }
                        true
                    }
                    else -> false
                }
            }
            .focusRequester(screenFocus)
            .onFocusChanged { screenFocused = it.isFocused }
            .focusable()
    ) {
        if (photo != null && mosaic) {
            MosaicSlide(photo, mosaicSidePhotos(state.photos, state.currentIndex, recentIds), state, photoAge, Modifier.fillMaxSize())
        } else if (photo != null && stack) {
            val previous = recentIds.mapNotNull { id -> state.photos.firstOrNull { it.id == id && !it.video } }
            StackSlide(photo, previous, state.settings.filter, Modifier.fillMaxSize())
        } else if (photo != null) {
            AnimatedContent(
                targetState = photo,
                transitionSpec = {
                    if (state.settings.reducedMotion) {
                        EnterTransition.None togetherWith ExitTransition.None
                    } else when (state.settings.transition) {
                        TransitionType.FADE -> fadeIn(tween(750)) togetherWith fadeOut(tween(750))
                        TransitionType.SLIDE -> slideIntoContainer(
                            AnimatedContentTransitionScope.SlideDirection.Left,
                            tween(650),
                        ) togetherWith slideOutOfContainer(
                            AnimatedContentTransitionScope.SlideDirection.Left,
                            tween(650),
                        )
                        TransitionType.ZOOM -> (fadeIn(tween(700)) + scaleIn(tween(700), initialScale = .94f)) togetherWith
                            (fadeOut(tween(700)) + scaleOut(tween(700), targetScale = 1.04f))
                        // Il cambio è netto: la "neve" di ZappingOverlay copre il passaggio.
                        TransitionType.ZAPPING -> EnterTransition.None togetherWith ExitTransition.None
                    }
                },
                label = "slideTransition",
                modifier = Modifier.fillMaxSize().graphicsLayer {
                    scaleX = beatPulse.value
                    scaleY = beatPulse.value
                },
            ) { item ->
                if (item.video) {
                    VideoSlide(
                        item,
                        state.settings.fitMode,
                        active = item.id == photo.id,
                        playing = state.isPlaying,
                        sound = state.settings.videoSound,
                        // Unico elemento della raccolta: il video ricomincia da capo.
                        loop = !canAdvance,
                        onEnded = { if (canAdvance) onNext() },
                        onAudible = { audible -> onVideoAudible(item.id, audible) },
                        modifier = Modifier.fillMaxSize(),
                    )
                } else {
                    SlidePhoto(
                        item,
                        state.settings,
                        playing = state.isPlaying,
                        // Copre anche la transizione verso la foto successiva, così il movimento non si ferma.
                        durationMillis = state.settings.intervalSeconds * 1_000 + 800,
                        modifier = Modifier.fillMaxSize().aging(photoAge(item)).photoFilter(state.settings.filter),
                    )
                }
            }
        } else if (state.guests.active) {
            WaitingForGuests(state.guests, Modifier.align(Alignment.Center))
        } else {
            Text(
                stringResource(R.string.slideshow_empty),
                Modifier.align(Alignment.Center),
                style = MaterialTheme.typography.titleLarge,
                color = TextPrimary,
            )
        }

        if (photo != null) {
            // Ombra in basso per la didascalia, leggibile anche su foto chiare.
            Box(
                Modifier.align(Alignment.BottomCenter).fillMaxWidth().fillMaxHeight(.42f).background(
                    Brush.verticalGradient(
                        0f to Color.Transparent,
                        .45f to Color.Black.copy(alpha = .35f),
                        1f to Color.Black.copy(alpha = .82f),
                    )
                )
            )
        }

        val logo = rememberPartyImage(setup.brand.hasLogo to setup.brand.logoStamp) { if (setup.brand.hasLogo) loadLogo() else null }
        if (photo != null) EventFrame(state.settings.frameStyle, setup.brand, logo, state.settings.template.theme)
        // La cornice mette in alto al centro nome e logo dell'evento: il resto in alto parte più in basso.
        val framed = photo != null && state.settings.frameStyle != FrameStyle.NONE && (setup.brand.hasLogo || setup.brand.name.isNotBlank())
        val top = if (framed) 84.dp else 27.dp
        ScheduleBadge(setup.schedule, Modifier.align(Alignment.TopEnd).padding(end = 48.dp, top = if (state.settings.showClock) 84.dp else 27.dp))

        if (photo != null && state.guests.active && state.guests.qrInSlideshow) {
            SlideshowGuestQr(state.guests, Modifier.align(Alignment.TopStart).padding(start = 48.dp, end = 48.dp, top = top))
        }

        if (state.settings.showClock) {
            Box(
                Modifier.align(Alignment.TopEnd)
                    .padding(horizontal = 48.dp, vertical = 27.dp)
                    .background(Background.copy(alpha = .6f), RoundedCornerShape(10.dp))
                    .padding(horizontal = 14.dp, vertical = 6.dp)
            ) { ClockText() }
        }

        val partyTitle = stringResource(state.settings.template.titleRes)
        val news = state.settings.newsMode && photo != null
        if (news) {
            val ticker = state.party.messages.takeLast(NEWS_MESSAGES).asReversed().map { message ->
                message.name?.let { "$it: ${message.text}" } ?: message.text
            } + listOfNotNull(
                state.guests.shown.takeIf { it > 0 }?.let { quantityStringResource(R.plurals.news_photos, it) },
                state.play.coins.firstOrNull()?.let { stringResource(R.string.news_richest, it.name) },
            )
            NewsOverlay(partyTitle, photoCaption(photo!!)?.text ?: photoTag(photo) ?: photo.sender?.let { stringResource(R.string.guest_photo_from, it) }, ticker)
        }

        // In alto al centro, uno sotto l'altro: conto alla rovescia, regista di turno, foto di un gioco.
        val countdown = if (state.settings.countdown) rememberCountdownPhase(state.settings) else CountdownPhase.Hidden
        Column(
            Modifier.align(Alignment.TopCenter).padding(top = top),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            (countdown as? CountdownPhase.Showing)?.let { CountdownChip(it, state.settings.countdownEvent) }
            if (state.guests.active) {
                DirectorBadge(state.party.director)
                photo?.let(photoTag)?.let { GameTagBadge(it) }
            }
        }

        if (state.guests.active) {
            // Sotto il QR (alto 106 dp), che deve restare leggibile.
            if (state.settings.phoneMessages) MessageBanner(state.party.messages, top = top + 118.dp)
            if (state.settings.phoneReactions) ReactionsOverlay(reactions)
            if (state.party.undeveloped) DisposableBadge(state.party.shotsTaken)
            QuietOverlay(state.party.quietUntilMillis)
            AnnouncementOverlay(state.party.announcement)
            state.play.treasureUrl?.let { TreasureOverlay(it) }
            ArrivalOverlay(arrivals)
        }

        CountdownOverlay(countdown, state.settings.countdownEvent)

        if (photo != null && state.settings.transition == TransitionType.ZAPPING && !state.settings.reducedMotion) {
            ZappingOverlay(photo.id, state.currentIndex + 1)
        }
        if (state.settings.confetti) ConfettiOverlay(confetti, state.settings.template.takeIf { it != PartyTemplate.NONE }?.theme)
        if (state.settings.openingTitles) OpeningTitles(partyTitle, rememberTodayText())
        if (photo != null && state.settings.rivalParty) RivalPartyOverlay(state.slideTick)
        // Con il rullino usa e getta le foto arrivano ma non si vedono: la TV non si lamenta.
        if (photo != null && state.settings.boredTv && state.guests.active && !state.party.undeveloped) {
            val lastGuestPhoto = remember(state.photos) { state.photos.maxOfOrNull { it.receivedAtMillis ?: 0L } ?: 0L }
            BoredTvOverlay(lastGuestPhoto, Modifier.align(Alignment.BottomEnd).padding(end = 48.dp, bottom = 120.dp))
        }
        SponsorOverlay(state.slideTick, state.settings.sponsorEvery, setup.sponsors, loadSponsor)

        Column(
            Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(start = 48.dp, end = 48.dp, bottom = if (news) NEWS_HEIGHT else 32.dp),
        ) {
            AnimatedVisibility(
                visible = controlsVisible || !state.isPlaying,
                enter = fadeIn(tween(200)),
                exit = fadeOut(tween(400)),
            ) {
                val toggleLabel = stringResource(if (state.isPlaying) R.string.slideshow_pause else R.string.slideshow_resume)
                val toggleIcon = if (state.isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow
                // In verticale la riga è larga la metà: solo icone.
                if (state.settings.portrait) Row(Modifier.fillMaxWidth().padding(bottom = 18.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    TvIconButton(stringResource(R.string.action_back), onBack, Icons.AutoMirrored.Rounded.ArrowBack)
                    TvIconButton(stringResource(R.string.slideshow_previous), onPrevious, Icons.Rounded.SkipPrevious)
                    TvIconButton(toggleLabel, onToggle, toggleIcon, modifier = Modifier.focusRequester(playFocus))
                    TvIconButton(stringResource(R.string.slideshow_next), onNext, Icons.Rounded.SkipNext)
                    TvIconButton(stringResource(R.string.action_settings), onSettings, Icons.Rounded.Settings)
                } else Row(Modifier.fillMaxWidth().padding(bottom = 18.dp), verticalAlignment = Alignment.CenterVertically) {
                    TvButton(stringResource(R.string.action_back), onBack, icon = Icons.AutoMirrored.Rounded.ArrowBack)
                    Spacer(Modifier.width(12.dp))
                    TvIconButton(stringResource(R.string.slideshow_previous), onPrevious, Icons.Rounded.SkipPrevious)
                    Spacer(Modifier.width(12.dp))
                    TvButton(
                        toggleLabel,
                        onToggle,
                        modifier = Modifier.focusRequester(playFocus),
                        icon = toggleIcon,
                    )
                    Spacer(Modifier.width(12.dp))
                    TvIconButton(stringResource(R.string.slideshow_next), onNext, Icons.Rounded.SkipNext)
                    Spacer(Modifier.weight(1f))
                    TvButton(stringResource(R.string.action_settings), onSettings, icon = Icons.Rounded.Settings)
                }
            }
            // Con il TG il titolo della foto è già nella fascia rossa.
            if (photo != null && !news) {
                photoCaption(photo)?.let {
                    WinningCaption(it.text, it.name, Modifier.align(Alignment.CenterHorizontally).padding(bottom = 14.dp))
                }
                Caption(photo, state)
                // La barra misura il tempo di una foto; un video dura quanto dura.
                if (!photo.video) {
                    Spacer(Modifier.height(10.dp))
                    SlideProgress(state)
                }
            }
        }
    }
}

/** A che punto è il conto alla rovescia, aggiornato a ogni secondo. */
@Composable
private fun rememberCountdownPhase(settings: SlideshowSettings): CountdownPhase {
    val phase by produceState<CountdownPhase>(CountdownPhase.Hidden, settings.countdownMinutes) {
        while (true) {
            val now = System.currentTimeMillis()
            value = Countdown.phase(now, settings.countdownMinutes, TimeZone.getDefault().getOffset(now))
            // Al cambio di secondo, così i numeri scorrono con l'orologio.
            delay(1_000 - now % 1_000)
        }
    }
    return phase
}

/** Nell'ultima ora: un'etichetta con il tempo che manca. */
@Composable
private fun CountdownChip(phase: CountdownPhase.Showing, event: CountdownEvent) {
    Row(
        Modifier
            .background(Background.copy(alpha = .72f), RoundedCornerShape(12.dp))
            .padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(event.icon, contentDescription = null, tint = Accent, modifier = Modifier.size(22.dp))
        Text(
            stringResource(R.string.countdown_in, stringResource(event.labelRes), Countdown.format(phase.seconds)),
            style = MaterialTheme.typography.titleMedium,
            color = TextPrimary,
        )
    }
}

/** Negli ultimi secondi numeri grandi a tutto schermo, poi il messaggio del momento. */
@Composable
private fun BoxScope.CountdownOverlay(phase: CountdownPhase, event: CountdownEvent) {
    when (val current = phase) {
        CountdownPhase.Hidden, is CountdownPhase.Showing -> Unit
        is CountdownPhase.Final -> Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = .55f)), contentAlignment = Alignment.Center) {
            Text(
                current.seconds.toString(),
                style = MaterialTheme.typography.displayLarge.copy(fontSize = 200.sp, fontWeight = FontWeight.Bold),
                color = TextPrimary,
            )
        }
        CountdownPhase.Celebrate -> Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = .55f)), contentAlignment = Alignment.Center) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(18.dp)) {
                Icon(event.icon, contentDescription = null, tint = Accent, modifier = Modifier.size(96.dp))
                Text(
                    stringResource(event.messageRes),
                    style = MaterialTheme.typography.displayLarge.copy(fontWeight = FontWeight.Bold),
                    color = TextPrimary,
                )
            }
        }
    }
}

private val CountdownEvent.icon: ImageVector
    get() = when (this) {
        CountdownEvent.MIDNIGHT -> Icons.Rounded.Celebration
        CountdownEvent.CAKE -> Icons.Rounded.Cake
        CountdownEvent.TOAST -> Icons.Rounded.WineBar
        CountdownEvent.SURPRISE -> Icons.Rounded.AutoAwesome
    }

/** Foto ricordate per il mosaico: un po' più di quelle mostrate, se alcune spariscono dalla raccolta. */
private const val MOSAIC_HISTORY = 6

/** Mosaico: la foto attuale in grande a sinistra, accanto in colonna le ultime mostrate. */
@Composable
private fun MosaicSlide(photo: PhotoItem, side: List<PhotoItem>, state: AppState, photoAge: (PhotoItem) -> Float, modifier: Modifier = Modifier) {
    val motion = !state.settings.reducedMotion
    Row(modifier.padding(10.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        AnimatedContent(
            targetState = photo,
            transitionSpec = {
                if (motion) fadeIn(tween(750)) togetherWith fadeOut(tween(750)) else EnterTransition.None togetherWith ExitTransition.None
            },
            label = "mosaicMain",
            modifier = Modifier.weight(2f).fillMaxHeight().clip(RoundedCornerShape(14.dp)),
        ) { item ->
            SlidePhoto(
                item,
                state.settings,
                playing = state.isPlaying,
                durationMillis = state.settings.intervalSeconds * 1_000 + 800,
                modifier = Modifier.fillMaxSize().aging(photoAge(item)).photoFilter(state.settings.filter),
            )
        }
        Column(Modifier.weight(1f).fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            side.forEachIndexed { index, item ->
                AnimatedContent(
                    targetState = item,
                    transitionSpec = {
                        if (motion) fadeIn(tween(750)) togetherWith fadeOut(tween(750)) else EnterTransition.None togetherWith ExitTransition.None
                    },
                    label = "mosaicSide$index",
                    modifier = Modifier.weight(1f).fillMaxWidth().clip(RoundedCornerShape(14.dp)),
                ) { tile ->
                    PhotoContent(
                        tile,
                        FitMode.CROP,
                        Modifier.fillMaxSize().aging(photoAge(tile)).photoFilter(state.settings.filter),
                        contentDescription = null,
                        placeholder = false,
                    )
                }
            }
        }
    }
}

/**
 * Foto dello slideshow (e del salvaschermo). Con lo sfondo sfocato la foto resta intera e le bande
 * ai lati mostrano la stessa foto ingrandita e sfocata; il movimento lento riguarda solo la foto.
 */
@Composable
fun SlidePhoto(
    photo: PhotoItem,
    settings: SlideshowSettings,
    playing: Boolean,
    durationMillis: Int,
    modifier: Modifier = Modifier,
) {
    val panoramas = settings.panoramas && !settings.reducedMotion
    var aspect by remember(photo.id) { mutableFloatStateOf(0f) }
    Box(modifier) {
        if (settings.fitMode == FitMode.BLUR) BlurredBackdrop(photo, Modifier.fillMaxSize())
        KenBurnsPhoto(
            photo,
            settings.fitMode,
            enabled = settings.kenBurns && !settings.reducedMotion,
            playing = playing,
            durationMillis = durationMillis,
            modifier = Modifier.fillMaxSize(),
            onAspect = if (panoramas) { value -> aspect = value } else null,
        )
        if (panoramas && aspect >= PANORAMA_ASPECT) {
            PanoramaPhoto(photo, aspect, playing, durationMillis, Modifier.fillMaxSize())
        }
        if (settings.motionPhotos) MotionClip(photo, settings.fitMode, playing, Modifier.fillMaxSize())
    }
}

/** Titolo (nome significativo, cartella o mittente), data o ora di arrivo, posizione nella raccolta. */
@Composable
private fun Caption(photo: PhotoItem, state: AppState) {
    val context = LocalContext.current
    val date by produceState<String?>(null, photo.id) {
        value = withContext(Dispatchers.IO) { photoDateText(context, photo) }
    }
    val title = when (photo.source) {
        SourceType.GUESTS, SourceType.PAST_PARTY -> photo.sender?.let { stringResource(R.string.guest_photo_from, it) } ?: stringResource(R.string.guest_photo)
        SourceType.DEMO -> photo.title
        // Album iCloud: la didascalia scritta su iPhone, altrimenti chi l'ha aggiunta all'album.
        SourceType.ICLOUD -> photo.title.ifBlank { null } ?: photo.sender?.let { stringResource(R.string.guest_photo_from, it) }
        else -> PhotoCaption.title(photo.title, (photo.ref as? PhotoRef.LocalFile)?.let { File(it.path).parentFile?.name })
    }
    val received = photo.receivedAtMillis?.let { stringResource(R.string.slideshow_received_at, rememberTimeText(it)) }
    val detail = listOfNotNull(date, received).joinToString(" · ").takeIf(String::isNotEmpty)
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
        Column(Modifier.weight(1f)) {
            if (title != null) {
                Text(title, style = MaterialTheme.typography.titleLarge, color = TextPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            if (detail != null) {
                Text(detail, style = MaterialTheme.typography.bodyMedium, color = TextSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        Spacer(Modifier.width(20.dp))
        state.sleepAtMillis?.let { sleepAt ->
            Text(
                stringResource(R.string.slideshow_sleep_at, rememberTimeText(sleepAt)),
                style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold),
                color = Accent,
                maxLines = 1,
            )
            Spacer(Modifier.width(16.dp))
        }
        Text(
            "${state.currentIndex + 1} / ${state.photos.size}",
            style = MaterialTheme.typography.bodyMedium.copy(fontFeatureSettings = "tnum"),
            color = TextSecondary,
            maxLines = 1,
        )
    }
}

/** Barra sottile che si riempie fino al cambio di foto; ferma e vuota in pausa. */
@Composable
private fun SlideProgress(state: AppState) {
    val progress = remember { Animatable(0f) }
    val running = state.isPlaying && state.photos.size > 1
    LaunchedEffect(state.slideTick, running, state.settings.intervalSeconds) {
        progress.snapTo(0f)
        if (running) progress.animateTo(1f, tween(state.settings.intervalSeconds * 1_000, easing = LinearEasing))
    }
    Box(Modifier.fillMaxWidth().height(3.dp).clip(CircleShape).background(TextPrimary.copy(alpha = .22f))) {
        Box(Modifier.fillMaxHeight().fillMaxWidth(progress.value).background(Accent))
    }
}

/** Data di scatto letta dai dati EXIF delle foto su disco, nel formato lungo della lingua della TV. */
private fun photoDateText(context: Context, photo: PhotoItem): String? = runCatching {
    val exif = when (val ref = photo.ref) {
        is PhotoRef.LocalFile -> ExifInterface(ref.path)
        is PhotoRef.LocalUri -> context.contentResolver.openInputStream(Uri.parse(ref.value))?.use { ExifInterface(it) }
        else -> null
    } ?: return@runCatching null
    val (year, month, day) = PhotoCaption.parseExifDate(
        exif.getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL) ?: exif.getAttribute(ExifInterface.TAG_DATETIME)
    ) ?: return@runCatching null
    val calendar = Calendar.getInstance().apply { set(year, month - 1, day, 12, 0, 0) }
    DateFormat.getDateInstance(DateFormat.LONG, Locale.getDefault()).format(calendar.time)
}.getOrNull()

/** Orario [epochMillis] nel formato 12/24 h del sistema. */
@Composable
private fun rememberTimeText(epochMillis: Long): String {
    val context = LocalContext.current
    return remember(context, epochMillis) {
        android.text.format.DateFormat.getTimeFormat(context).format(Date(epochMillis))
    }
}

/** Ora corrente nel formato 12/24 h del sistema, aggiornata allo scoccare di ogni minuto. */
@Composable
internal fun rememberCurrentTime(): String {
    val context = LocalContext.current
    val format = remember(context) { android.text.format.DateFormat.getTimeFormat(context) }
    var text by remember { mutableStateOf(format.format(Date())) }
    LaunchedEffect(format) {
        while (true) {
            text = format.format(Date())
            delay(60_000L - System.currentTimeMillis() % 60_000L)
        }
    }
    return text
}

/** Precarica la foto successiva alla risoluzione dello schermo, così la transizione non mostra caricamenti. */
@Composable
private fun PrefetchPhoto(photo: PhotoItem?, fitMode: FitMode, viewport: IntSize) {
    val context = LocalContext.current
    LaunchedEffect(photo?.id, fitMode, viewport) {
        if (photo == null || viewport == IntSize.Zero) return@LaunchedEffect
        context.imageLoader.enqueue(
            ImageRequest.Builder(context)
                .data(photo.ref.coilModel())
                .size(viewport.width, viewport.height)
                .scale(if (fitMode == FitMode.CROP) Scale.FILL else Scale.FIT)
                .precision(Precision.INEXACT)
                .build()
        )
    }
}
