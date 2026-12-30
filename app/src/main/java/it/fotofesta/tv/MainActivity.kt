package it.fotofesta.tv

import android.Manifest
import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.provider.Settings
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.MediaSessionCompat
import android.support.v4.media.session.PlaybackStateCompat
import android.util.Log
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.viewModels
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowCompat
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.lifecycleScope
import it.fotofesta.tv.files.StoragePermissions
import it.fotofesta.tv.guests.ExtraScreenClient
import it.fotofesta.tv.guests.guestPhotoId
import it.fotofesta.tv.model.AppState
import it.fotofesta.tv.model.BrowserKind
import it.fotofesta.tv.model.Destination
import it.fotofesta.tv.model.GoogleConnectState
import it.fotofesta.tv.model.GuideStep
import it.fotofesta.tv.model.PartyAwards
import it.fotofesta.tv.model.PhotoItem
import it.fotofesta.tv.model.SourceType
import it.fotofesta.tv.model.WhoTookIt
import it.fotofesta.tv.store.StoreReview
import it.fotofesta.tv.store.StoreUpdates
import it.fotofesta.tv.tv.TvFeatures
import it.fotofesta.tv.ui.CalendarBoxScreen
import it.fotofesta.tv.ui.CalendarEditScreen
import it.fotofesta.tv.ui.CalendarPhoneScreen
import it.fotofesta.tv.ui.CalendarPickScreen
import it.fotofesta.tv.ui.CalendarScreen
import it.fotofesta.tv.ui.CalendarSetupScreen
import it.fotofesta.tv.ui.AbsentScreen
import it.fotofesta.tv.ui.Accent
import it.fotofesta.tv.ui.AnnounceScreen
import it.fotofesta.tv.ui.AnywhereScreen
import it.fotofesta.tv.ui.ArtworkScreen
import it.fotofesta.tv.ui.AwardsScreen
import it.fotofesta.tv.ui.BarcodeScreen
import it.fotofesta.tv.ui.BetsScreen
import it.fotofesta.tv.ui.BingoScreen
import it.fotofesta.tv.ui.BookScreen
import it.fotofesta.tv.ui.BuzzerScreen
import it.fotofesta.tv.ui.CameraScreen
import it.fotofesta.tv.ui.ChaptersScreen
import it.fotofesta.tv.ui.CoinsScreen
import it.fotofesta.tv.ui.Corners
import it.fotofesta.tv.ui.CreditsScreen
import it.fotofesta.tv.ui.DevicesActions
import it.fotofesta.tv.ui.DevicesScreen
import it.fotofesta.tv.ui.DifferencesScreen
import it.fotofesta.tv.ui.DoorScreen
import it.fotofesta.tv.ui.DreamScreen
import it.fotofesta.tv.ui.ExtraScreen
import it.fotofesta.tv.ui.FileBrowserScreen
import it.fotofesta.tv.ui.FotoFestaTheme
import it.fotofesta.tv.ui.GamesScreen
import it.fotofesta.tv.ui.GoogleConnectScreen
import it.fotofesta.tv.ui.GuestReviewScreen
import it.fotofesta.tv.ui.GuestWifiScreen
import it.fotofesta.tv.ui.GuestbookScreen
import it.fotofesta.tv.ui.GuestsScreen
import it.fotofesta.tv.ui.GuideScreen
import it.fotofesta.tv.ui.HistoryScreen
import it.fotofesta.tv.ui.HomeScreen
import it.fotofesta.tv.ui.ICloudLinkScreen
import it.fotofesta.tv.ui.LivingQrScreen
import it.fotofesta.tv.ui.LocalReducedMotion
import it.fotofesta.tv.ui.LotteryScreen
import it.fotofesta.tv.ui.MemoryGameScreen
import it.fotofesta.tv.ui.MuseumScreen
import it.fotofesta.tv.ui.MysteryGameScreen
import it.fotofesta.tv.ui.NetworkCheckScreen
import it.fotofesta.tv.ui.OnThisDayScreen
import it.fotofesta.tv.ui.Outline
import it.fotofesta.tv.ui.PartyGamesScreen
import it.fotofesta.tv.ui.PastPartyScreen
import it.fotofesta.tv.ui.PhonePlay
import it.fotofesta.tv.ui.PhoneWallScreen
import it.fotofesta.tv.ui.PhotoMosaicScreen
import it.fotofesta.tv.ui.PinDialog
import it.fotofesta.tv.ui.PlayScreen
import it.fotofesta.tv.ui.PollScreen
import it.fotofesta.tv.ui.PortraitFrame
import it.fotofesta.tv.ui.PuzzleGameScreen
import it.fotofesta.tv.ui.QuizScreen
import it.fotofesta.tv.ui.RecapScreen
import it.fotofesta.tv.ui.RewindScreen
import it.fotofesta.tv.ui.SettingsScreen
import it.fotofesta.tv.ui.ShowsScreen
import it.fotofesta.tv.ui.SkyScreen
import it.fotofesta.tv.ui.SlideshowScreen
import it.fotofesta.tv.ui.SmbLoginScreen
import it.fotofesta.tv.ui.SoundShowScreen
import it.fotofesta.tv.ui.SouvenirScreen
import it.fotofesta.tv.ui.StatsScreen
import it.fotofesta.tv.ui.SurfaceRaised
import it.fotofesta.tv.ui.TeamsScreen
import it.fotofesta.tv.ui.TeletextScreen
import it.fotofesta.tv.ui.TextPrimary
import it.fotofesta.tv.ui.ToastScreen
import it.fotofesta.tv.ui.TombolaCallsScreen
import it.fotofesta.tv.ui.TombolaScreen
import it.fotofesta.tv.ui.TournamentScreen
import it.fotofesta.tv.ui.WhoTookItScreen
import it.fotofesta.tv.ui.partyTitle
import it.fotofesta.tv.ui.projectorBoost
import it.fotofesta.tv.ui.screenAdjust
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    private val viewModel: FotoFestaViewModel by viewModels()
    /** Tasti multimediali e comandi vocali; null se il firmware della TV non lo permette. */
    private var mediaSession: MediaSessionCompat? = null
    /** Falso mentre si mostra solo l'errore dell'avvio precedente: il ViewModel non va toccato. */
    private var started = false
    private var recovering = false

    // Aggiornamenti dallo store (Play Store; sull'Amazon Appstore li gestisce Fire OS).
    private val storeUpdates = StoreUpdates(this)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        StartupDiagnostics.takeLastCrash(this)?.let { report ->
            recovering = true
            StartupDiagnostics.showRecovery(this, report) { recreate() }
            return
        }
        started = true
        WindowCompat.setDecorFitsSystemWindows(window, false)
        // Accessoria: su alcune TV (Xiaomi) il servizio dei tasti multimediali rifiuta la sessione, e
        // non deve impedire all'app di aprirsi.
        mediaSession = runCatching(::createMediaSession)
            .onFailure { Log.w("MainActivity", "MediaSession non disponibile", it) }.getOrNull()
        // Lo stato della MediaSession segue il ViewModel anche quando la UI non si ricompone.
        lifecycleScope.launch {
            viewModel.state
                .map { it.isPlaying to it.photos.getOrNull(it.currentIndex)?.title }
                .distinctUntilChanged()
                .collect { (playing, title) -> updateMediaSession(playing, title) }
        }
        lifecycleScope.launch {
            viewModel.state
                .map { it.destination == Destination.HOME && !it.guests.active }
                .distinctUntilChanged()
                .collect { free -> storeUpdates.setIdle(free) }
        }
        storeUpdates.start()

        setContent {
            FotoFestaTheme {
                val state by viewModel.state.collectAsStateWithLifecycle()
                val setup by viewModel.setup.collectAsStateWithLifecycle()
                val usbPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri ->
                    uri?.let {
                        // Prima si chiude il browser: la navigazione toglierebbe il messaggio di avanzamento.
                        if (viewModel.state.value.destination == Destination.FILE_BROWSER) viewModel.closeBrowser()
                        viewModel.loadUsb(it)
                    }
                }
                val musicPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
                    uri?.let {
                        if (viewModel.state.value.destination == Destination.FILE_BROWSER) viewModel.closeBrowser()
                        viewModel.selectMusic(it, displayName(it))
                    }
                }
                // Il selettore di documenti di Android manca su molte TV: cartelle e brani si scelgono
                // con il browser interno, che chiede il permesso di leggere foto o musica.
                var pendingBrowser by rememberSaveable { mutableStateOf<BrowserKind?>(null) }
                val permissionRequest = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { result ->
                    // Risultato vuoto: richiesta ripetuta (doppia pressione) mentre il dialogo è aperto.
                    // La risposta vera arriva dopo, quindi qui non si decide nulla.
                    if (result.isEmpty()) return@rememberLauncherForActivityResult
                    val kind = pendingBrowser ?: return@rememberLauncherForActivityResult
                    pendingBrowser = null
                    when {
                        StoragePermissions.granted(this@MainActivity, kind) -> viewModel.openBrowser(kind, systemPickerAvailable(kind))
                        // Le foto dei server della rete di casa non chiedono permessi: il browser si apre lo stesso.
                        kind == BrowserKind.PHOTOS -> {
                            viewModel.openBrowser(kind, systemPickerAvailable(kind))
                            viewModel.showStoragePermissionDenied(kind)
                        }
                        // Senza permesso resta il selettore di sistema, se la TV lo ha.
                        systemPickerAvailable(kind) -> launchSystemPicker(kind, { usbPicker.launch(null) }, { musicPicker.launch(arrayOf("audio/*")) })
                        else -> {
                            viewModel.showStoragePermissionDenied(kind)
                            // Rifiutato per sempre: il dialogo non comparirebbe più, si aprono le impostazioni dell'app.
                            if (result.keys.none { shouldShowRequestPermissionRationale(it) }) openAppSettings()
                        }
                    }
                }
                val usbBackupPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri ->
                    uri?.let(viewModel::setUsbBackup)
                }
                // Rete della TV: Android chiede il permesso per i dispositivi Wi‑Fi vicini (13+) o la posizione.
                val hotspotPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { result ->
                    if (result.isEmpty()) return@rememberLauncherForActivityResult
                    if (result.values.all { it }) viewModel.toggleHotspot() else viewModel.showHotspotPermissionDenied()
                }
                fun toggleHotspot() {
                    val missing = hotspotPermissions().filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
                    if (viewModel.state.value.guests.hotspot || missing.isEmpty()) viewModel.toggleHotspot()
                    else hotspotPermission.launch(missing.toTypedArray())
                }
                fun openBrowser(kind: BrowserKind) {
                    val missing = StoragePermissions.missing(this, kind)
                    if (missing.isEmpty()) {
                        viewModel.openBrowser(kind, systemPickerAvailable(kind))
                    } else {
                        pendingBrowser = kind
                        permissionRequest.launch(missing.toTypedArray())
                    }
                }

                BackHandler(enabled = state.destination != Destination.HOME, onBack = viewModel::back)
                // Chiosco: dalla home si esce dall'app solo con il PIN.
                BackHandler(enabled = state.destination == Destination.HOME && state.settings.kiosk && state.pinRequest == null) {
                    if (!viewModel.requestExit()) finish()
                }
                LaunchedEffect(Unit) { viewModel.exitRequests.collect { finish() } }
                LaunchedEffect(Unit) { viewModel.reviewRequests.collect { StoreReview(this@MainActivity).request() } }

                // Lo schermo resta acceso durante slideshow e giochi, ma uno slideshow in pausa
                // (anche per la pausa automatica) lascia che la TV vada in standby. Durante il
                // collegamento a Google il QR e il codice devono restare visibili mentre si usa il telefono.
                val keepScreenOn = when (state.destination) {
                    Destination.SLIDESHOW -> state.isPlaying
                    Destination.MEMORY, Destination.MYSTERY, Destination.PUZZLE, Destination.WHO_TOOK_IT -> true
                    Destination.GOOGLE_CONNECT ->
                        state.google !is GoogleConnectState.Error && state.google !is GoogleConnectState.Complete
                    // Durante la festa il QR deve restare visibile mentre gli invitati lo inquadrano.
                    Destination.GUESTS -> state.guests.active
                    // L'ultimo passo della guida mostra il QR da inquadrare.
                    Destination.GUIDE -> state.guide == GuideStep.QR
                    Destination.GUEST_REVIEW, Destination.AWARDS, Destination.GUESTBOOK, Destination.ANNOUNCE -> true
                    Destination.POLL, Destination.LOTTERY -> true
                    Destination.PARTY_GAMES, Destination.PLAY, Destination.TOURNAMENT, Destination.BETS,
                    Destination.TOAST, Destination.COINS, Destination.BINGO, Destination.TEAMS, Destination.TOMBOLA, Destination.TOMBOLA_CALLS -> true
                    Destination.SHOWS, Destination.RECAP, Destination.SOUVENIR, Destination.BOOK, Destination.REWIND, Destination.BARCODE, Destination.PHOTO_MOSAIC, Destination.CREDITS,
                    Destination.TELETEXT, Destination.SKY, Destination.STATS -> true
                    Destination.ABSENT, Destination.ARTWORK, Destination.SOUND_SHOW, Destination.LIVING_QR, Destination.DREAM,
                    Destination.MUSEUM, Destination.CHAPTERS, Destination.ON_THIS_DAY, Destination.DIFFERENCES,
                    Destination.QUIZ_HOSTS, Destination.QUIZ_KIDS, Destination.QUIZ_SONGS -> true
                    Destination.BUZZER, Destination.CAMERA, Destination.DOOR, Destination.EXTRA_SCREEN, Destination.ANYWHERE, Destination.PHONE_WALL, Destination.NETWORK_CHECK -> true
                    // Il QR per incollare il link dell'album deve restare visibile.
                    Destination.ICLOUD_LINK, Destination.CALENDAR_PHONE -> true
                    // Una casella aperta si guarda con calma, anche se è un video lungo.
                    Destination.CALENDAR -> state.calendar.shown != null
                    else -> false
                }
                DisposableEffect(keepScreenOn) {
                    if (keepScreenOn) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    onDispose {
                        if (keepScreenOn) window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                }

                // Modalità gioco della TV durante i giochi: risposte e disegni arrivano senza ritardo.
                val lowLatency = state.destination in LOW_LATENCY_DESTINATIONS
                DisposableEffect(lowLatency) {
                    TvFeatures.setLowLatency(window, lowLatency)
                    onDispose { if (lowLatency) TvFeatures.setLowLatency(window, false) }
                }

                // Foto Ultra HDR: la finestra chiede al televisore la luminosità piena (Android 14+).
                val hdr = state.settings.hdrPhotos && Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE
                LaunchedEffect(hdr) {
                    window.colorMode = if (hdr) ActivityInfo.COLOR_MODE_HDR else ActivityInfo.COLOR_MODE_DEFAULT
                }

                LaunchedEffect(state.message) {
                    if (state.message != null) {
                        delay(5_000)
                        viewModel.clearMessage()
                    }
                }

                val showAll = !state.settings.essential || state.showAllHubs
                CompositionLocalProvider(LocalReducedMotion provides state.settings.reducedMotion) {
                    Box(
                        Modifier.fillMaxSize()
                            .screenAdjust(state.settings.screenMargin, state.settings.keystone)
                            .background(MaterialTheme.colorScheme.background),
                    ) {
                        when (state.destination) {
                            Destination.HOME -> HomeScreen(
                                state = state,
                                showGoogle = viewModel.showGoogle,
                                onGoogle = viewModel::startGoogleConnect,
                                onGuests = { viewModel.navigate(Destination.GUESTS) },
                                onUsb = { openBrowser(BrowserKind.PHOTOS) },
                                onDemo = viewModel::useDemoAndPlay,
                                onPlay = viewModel::playCurrent,
                                onStartParty = viewModel::startPartyAndPlay,
                                onSettings = { viewModel.navigate(Destination.SETTINGS) },
                                onGames = { viewModel.navigate(Destination.GAMES) },
                                onCalendar = viewModel::openCalendar,
                            )
                            Destination.GUIDE -> GuideScreen(
                                step = state.guide ?: GuideStep.PHOTOS,
                                guests = state.guests,
                                essential = state.settings.essential,
                                showGoogle = viewModel.showGoogle,
                                onGuests = { viewModel.guideTo(GuideStep.PARTY) },
                                onFolder = { openBrowser(BrowserKind.PHOTOS) },
                                onGoogle = viewModel::startGoogleConnect,
                                onStartParty = viewModel::guideStartParty,
                                onBack = viewModel::back,
                                onFinish = viewModel::finishGuide,
                            )
                            Destination.SETTINGS -> SettingsScreen(
                                state = state,
                                onGuide = viewModel::startGuide,
                                onHistory = { viewModel.navigate(Destination.HISTORY) },
                                onCategory = viewModel::setSettingsCategory,
                                onChange = viewModel::updateSettings,
                                onPickMusic = { openBrowser(BrowserKind.MUSIC) },
                                onRemoveMusic = viewModel::removeMusic,
                                onKiosk = viewModel::toggleKiosk,
                                onNetworkCheck = viewModel::openNetworkCheck,
                                onDevices = viewModel::openDevices,
                                onExport = viewModel::exportSetup,
                                onImport = viewModel::importSetup,
                                onDisconnectGoogle = viewModel::disconnectGoogle,
                                onOpenScreensaverSettings = ::openScreensaverSettings,
                                onApproval = viewModel::setGuestApproval,
                                onQrInSlideshow = viewModel::setGuestQrInSlideshow,
                                onWifi = viewModel::openGuestWifi,
                                onRemoveWifi = viewModel::removeGuestWifi,
                                onPickUsbBackup = { launchPicker { usbBackupPicker.launch(null) } },
                                onRemoveUsbBackup = viewModel::removeUsbBackup,
                            )
                            Destination.SLIDESHOW -> Box(Modifier.fillMaxSize().projectorBoost(state.settings.projectorMode)) { PortraitFrame(state.settings.portrait) { SlideshowScreen(
                                state = state.copy(settings = state.settings.forScreen()),
                                upcoming = viewModel.upcomingPhoto(),
                                onBack = viewModel::back,
                                onToggle = viewModel::togglePlayback,
                                onNext = viewModel::next,
                                onPrevious = viewModel::previous,
                                onSettings = { viewModel.pause(); viewModel.navigate(Destination.SETTINGS) },
                                onVideoAudible = viewModel::setVideoAudible,
                                reactions = viewModel.reactions,
                                arrivals = viewModel.arrivals,
                                photoAge = viewModel::photoAge,
                                photoTag = viewModel::photoTag,
                                photoCaption = viewModel::photoCaption,
                                nextBeatIn = viewModel::nextBeatIn,
                                setup = setup,
                                loadLogo = viewModel::partyLogo,
                                loadSponsor = viewModel::partySponsor,
                            ) } }
                            Destination.GAMES -> GamesScreen(
                                // I giochi usano solo le foto: i video si guardano nello slideshow.
                                photoCount = state.photos.count { !it.video },
                                whoTookItPlayable = WhoTookIt.canPlay(state.photos),
                                onBack = { viewModel.navigate(Destination.HOME) },
                                onMemory = { viewModel.navigate(Destination.MEMORY) },
                                onMystery = { viewModel.navigate(Destination.MYSTERY) },
                                onPuzzle = { viewModel.navigate(Destination.PUZZLE) },
                                onWhoTookIt = { viewModel.navigate(Destination.WHO_TOOK_IT) },
                                partyActive = state.guests.active && state.guests.url != null,
                                onPoll = { viewModel.navigate(Destination.POLL) },
                                onLottery = { viewModel.navigate(Destination.LOTTERY) },
                                onDirector = viewModel::startDirector,
                                onQuiet = viewModel::startQuiet,
                                onPartyGames = { viewModel.navigate(Destination.PARTY_GAMES) },
                                onShows = { viewModel.navigate(Destination.SHOWS) },
                                onBuzzer = { viewModel.navigate(Destination.BUZZER) },
                                onCamera = { viewModel.navigate(Destination.CAMERA) },
                                silentDisco = state.silentDisco,
                                onSilentDisco = viewModel::toggleSilentDisco,
                                onPhoneWall = viewModel::startPhoneWall,
                                onMoreGame = { viewModel.navigate(it) },
                                showAll = showAll,
                                onShowAll = viewModel::showAllHubs,
                            )
                            Destination.DEVICES -> DevicesScreen(
                                devices = state.devices,
                                settings = state.settings,
                                partyActive = state.guests.active,
                                actions = DevicesActions(
                                    onSettings = viewModel::updateSettings,
                                    onPairLight = viewModel::pairLight,
                                    onCancelPairing = viewModel::cancelPairing,
                                    onRemoveLight = viewModel::removeLight,
                                    onTestLight = viewModel::testLight,
                                    onChoosePrinter = viewModel::choosePrinter,
                                    onRemovePrinter = viewModel::removePrinter,
                                    onTestPrinter = viewModel::testPrinter,
                                    onReceiptPrinter = viewModel::setReceiptPrinter,
                                    onTestReceipt = viewModel::testReceipt,
                                    onBack = viewModel::back,
                                ),
                            )
                            Destination.NETWORK_CHECK -> NetworkCheckScreen(
                                check = state.networkCheck,
                                guests = state.guests,
                                onRetry = viewModel::runNetworkCheck,
                                onBack = viewModel::back,
                            )
                            Destination.PHONE_WALL -> PhoneWallScreen(
                                wall = state.phoneWall,
                                photo = state.phoneWall?.photoId?.let { id -> state.photos.firstOrNull { it.guestPhotoId == id } },
                                onShow = viewModel::showPhoneWall,
                                onRearrange = viewModel::rearrangePhoneWall,
                                onFinale = viewModel::phoneWallFinale,
                                onBack = viewModel::back,
                            )
                            Destination.BUZZER -> BuzzerScreen(onBack = viewModel::back)
                            Destination.CAMERA -> CameraScreen(
                                camera = viewModel.ipCamera,
                                savedAddress = state.cameraAddress,
                                partyActive = state.guests.active,
                                onSaveAddress = viewModel::saveCameraAddress,
                                onSnapshot = viewModel::addCameraPhoto,
                                onBack = viewModel::back,
                            )
                            Destination.SHOWS -> ShowsScreen(
                                onRewind = { viewModel.navigate(Destination.REWIND) },
                                onBarcode = { viewModel.navigate(Destination.BARCODE) },
                                onMosaic = { viewModel.navigate(Destination.PHOTO_MOSAIC) },
                                onCredits = { viewModel.navigate(Destination.CREDITS) },
                                onTeletext = { viewModel.navigate(Destination.TELETEXT) },
                                onSky = { viewModel.navigate(Destination.SKY) },
                                onStats = { viewModel.navigate(Destination.STATS) },
                                onMore = { if (it == Destination.CALENDAR) viewModel.openCalendar() else viewModel.navigate(it) },
                                enoughPhotos = state.photos.count { !it.video } >= 2,
                                onBack = { viewModel.navigate(Destination.GAMES) },
                                showAll = showAll,
                                onShowAll = viewModel::showAllHubs,
                            )
                            Destination.RECAP -> RecapScreen(
                                recap = state.recap,
                                obstacle = viewModel.recapObstacle(),
                                url = state.guests.url?.replace("/?k=", "/recap?k="),
                                onCreate = viewModel::createRecap,
                                onCancel = viewModel::discardRecap,
                                onAudible = { viewModel.setVideoAudible("recap", it) },
                                onBack = viewModel::back,
                            )
                            Destination.SOUVENIR -> SouvenirScreen(
                                souvenir = state.souvenir,
                                obstacle = viewModel.souvenirObstacle(),
                                url = state.guests.url?.replace("/?k=", "/souvenir?k="),
                                onCreate = viewModel::createSouvenir,
                                onBack = viewModel::back,
                            )
                            Destination.BOOK -> BookScreen(
                                book = state.book,
                                obstacle = viewModel.bookObstacle(),
                                url = state.guests.url?.replace("/?k=", "/book?k="),
                                loadPage = viewModel::bookPage,
                                onCreate = viewModel::createBook,
                                onCancel = viewModel::discardBook,
                                onBack = viewModel::back,
                            )
                            Destination.REWIND -> RewindScreen(remember { state.photos }, onBack = viewModel::back)
                            Destination.BARCODE -> BarcodeScreen(remember { state.photos }, onBack = viewModel::back)
                            Destination.PHOTO_MOSAIC -> PhotoMosaicScreen(remember { state.photos }, onBack = viewModel::back)
                            Destination.CREDITS -> CreditsScreen(
                                title = stringResource(state.settings.template.titleRes),
                                sections = remember { viewModel.credits() },
                                music = state.musicName,
                                onBack = viewModel::back,
                            )
                            Destination.TELETEXT -> TeletextScreen(
                                title = stringResource(state.settings.template.titleRes),
                                messages = state.party.messages,
                                coins = state.play.coins,
                                stats = remember(state.photos, state.party.messages) { viewModel.partyStats() },
                                onBack = viewModel::back,
                            )
                            Destination.SKY -> SkyScreen(viewModel.lotteryCandidates(), state.guests.shown, onBack = viewModel::back)
                            Destination.STATS -> {
                                val stats = remember(state.photos, state.party.messages) { viewModel.partyStats() }
                                StatsScreen(stats, state.photos.firstOrNull { it.id == stats.favorite }, onBack = viewModel::back)
                            }
                            Destination.ABSENT -> AbsentScreen(remember(state.party) { viewModel.absentRoll() }, onBack = viewModel::back)
                            Destination.ARTWORK -> ArtworkScreen(remember { state.photos }, stringResource(state.settings.template.titleRes), onBack = viewModel::back)
                            Destination.SOUND_SHOW -> SoundShowScreen(remember { state.photos }, onBack = viewModel::back)
                            Destination.LIVING_QR -> LivingQrScreen(state.guests.url, remember { state.photos }, onBack = viewModel::back)
                            Destination.DREAM -> DreamScreen(remember { state.photos }, onBack = viewModel::back)
                            Destination.MUSEUM -> MuseumScreen(remember { state.photos }, setup.brand.name.ifBlank { stringResource(state.settings.template.titleRes) }, onBack = viewModel::back)
                            Destination.CHAPTERS -> ChaptersScreen(remember { state.photos }, remember { viewModel.partyChapters() }, onBack = viewModel::back)
                            Destination.ON_THIS_DAY -> {
                                val found by produceState<List<Pair<PhotoItem, Long>>?>(null) { value = viewModel.onThisDay() }
                                OnThisDayScreen(found.orEmpty(), onBack = viewModel::back, loading = found == null)
                            }
                            Destination.DIFFERENCES -> DifferencesScreen(remember { state.photos }, onBack = viewModel::back)
                            Destination.QUIZ_HOSTS, Destination.QUIZ_KIDS, Destination.QUIZ_SONGS -> {
                                val kind = state.destination
                                QuizScreen(
                                    title = stringResource(
                                        when (kind) {
                                            Destination.QUIZ_HOSTS -> R.string.games_quiz_hosts_title
                                            Destination.QUIZ_KIDS -> R.string.games_quiz_kids_title
                                            else -> R.string.games_quiz_songs_title
                                        }
                                    ),
                                    items = remember(kind) { viewModel.buildQuiz(kind) },
                                    emptyText = stringResource(
                                        when (kind) {
                                            Destination.QUIZ_HOSTS -> R.string.quiz_hosts_empty
                                            Destination.QUIZ_KIDS -> R.string.quiz_kids_empty
                                            else -> R.string.quiz_songs_empty
                                        }
                                    ),
                                    phones = phonePlay(state),
                                    loadImage = viewModel::kidPhoto,
                                    onPlayTrack = viewModel::playSnippet,
                                    onStopTrack = viewModel::stopSnippet,
                                    onBack = viewModel::back,
                                )
                            }
                            Destination.PARTY_GAMES -> PartyGamesScreen(
                                partyActive = state.guests.active && state.guests.url != null,
                                play = state.play,
                                onStart = { viewModel.startPlay(it) },
                                onSurprise = viewModel::startSurprise,
                                onTournament = { viewModel.navigate(Destination.TOURNAMENT) },
                                onBets = { viewModel.navigate(Destination.BETS) },
                                onToast = { viewModel.navigate(Destination.TOAST) },
                                onCoins = { viewModel.navigate(Destination.COINS) },
                                onTreasure = viewModel::startTreasure,
                                onLights = viewModel::setLights,
                                onBingo = { viewModel.navigate(Destination.BINGO) },
                                onTeams = { viewModel.navigate(Destination.TEAMS) },
                                onTombola = { viewModel.navigate(Destination.TOMBOLA) },
                                onBack = { viewModel.navigate(Destination.GAMES) },
                                showAll = showAll,
                                onShowAll = viewModel::showAllHubs,
                            )
                            Destination.PLAY -> PlayScreen(
                                play = state.play,
                                url = state.guests.url,
                                photos = viewModel::playPhotos,
                                original = viewModel.playPhoto,
                                onReveal = viewModel::playReveal,
                                onVote = viewModel::playVoting,
                                onAgain = viewModel::playAgain,
                                onBack = viewModel::back,
                                onTick = viewModel::playTick,
                                onDare = viewModel::chooseDare,
                                onLevel = if (viewModel.adultDaresAllowed) viewModel::toggleAdultDares else null,
                                onChangePerson = viewModel::changePerson,
                                onAskGuest = viewModel::askGuest,
                                onVoice = viewModel::toggleGameVoice,
                                onPhoto = viewModel::collectionPhoto,
                            )
                            Destination.TOURNAMENT -> {
                                val photos = remember { state.photos.filterNot { it.video } }
                                TournamentScreen(photos, phonePlay(state), onBack = viewModel::back)
                            }
                            Destination.BETS -> BetsScreen(phonePlay(state), viewModel::lotteryCandidates, viewModel::settleBet, onBack = viewModel::back)
                            Destination.TOAST -> ToastScreen(viewModel::lotteryCandidates, viewModel::announceToast, onBack = viewModel::back)
                            Destination.COINS -> CoinsScreen(state.play.coins, onBack = viewModel::back)
                            Destination.BINGO -> BingoScreen(
                                partyActive = state.guests.active && state.guests.url != null,
                                bingo = state.play.bingo,
                                url = state.guests.url,
                                onStart = viewModel::startBingo,
                                onFinish = viewModel::finishBingo,
                                onBack = viewModel::back,
                            )
                            Destination.TOMBOLA -> TombolaScreen(
                                partyActive = state.guests.active && state.guests.url != null,
                                tombola = state.play.tombola,
                                voice = state.play.gameVoice,
                                url = state.guests.url,
                                onStart = viewModel::startTombola,
                                onDraw = viewModel::drawTombola,
                                onVoice = viewModel::toggleGameVoice,
                                onBack = viewModel::back,
                                calls = setup.tombola,
                                onCalls = { viewModel.navigate(Destination.TOMBOLA_CALLS) },
                            )
                            Destination.TOMBOLA_CALLS -> TombolaCallsScreen(
                                calls = setup.tombola,
                                onStyle = viewModel::setTombolaStyle,
                                onCustom = viewModel::setTombolaCustom,
                                onName = viewModel::setTombolaName,
                                onClear = viewModel::clearTombolaNames,
                                onHear = viewModel::hearTombola,
                                onBack = viewModel::back,
                            )
                            Destination.TEAMS -> TeamsScreen(
                                partyActive = state.guests.active && state.guests.url != null,
                                teams = state.play.teams,
                                url = state.guests.url,
                                onStart = viewModel::startTeams,
                                onPoint = viewModel::addTeamPoint,
                                onFinish = viewModel::finishTeams,
                                onStop = viewModel::stopTeams,
                                onBack = viewModel::back,
                            )
                            Destination.POLL -> PollScreen(phonePlay(state), viewModel::lotteryCandidates) { viewModel.navigate(Destination.GAMES) }
                            Destination.LOTTERY -> LotteryScreen(viewModel::lotteryCandidates) { viewModel.navigate(Destination.GAMES) }
                            // Le partite usano le foto presenti all'apertura del gioco: quelle che arrivano
                            // dagli invitati durante la partita non la fanno ricominciare.
                            Destination.MEMORY -> {
                                val photos = remember { state.photos.filterNot { it.video } }
                                MemoryGameScreen(photos) { viewModel.navigate(Destination.GAMES) }
                            }
                            Destination.MYSTERY -> {
                                val photos = remember { state.photos.filterNot { it.video } }
                                MysteryGameScreen(photos, phonePlay(state)) { viewModel.navigate(Destination.GAMES) }
                            }
                            Destination.PUZZLE -> {
                                val photos = remember { state.photos.filterNot { it.video } }
                                PuzzleGameScreen(photos) { viewModel.navigate(Destination.GAMES) }
                            }
                            Destination.WHO_TOOK_IT -> {
                                val photos = remember { state.photos }
                                WhoTookItScreen(photos, phonePlay(state)) { viewModel.navigate(Destination.GAMES) }
                            }
                            Destination.GOOGLE_CONNECT -> GoogleConnectScreen(
                                state = state.google,
                                onCancel = viewModel::cancelGoogleConnect,
                                onRetry = viewModel::startGoogleConnect,
                                onPlay = viewModel::playCurrent,
                            )
                            Destination.GUESTS -> GuestsScreen(
                                guests = state.guests,
                                // Le ultime foto arrivate, dalla più recente.
                                recent = state.photos.filter { it.source == SourceType.GUESTS }
                                    .sortedByDescending { it.receivedAtMillis ?: 0L }
                                    .take(4),
                                onStart = viewModel::startGuestParty,
                                onEnd = viewModel::requestEndParty,
                                onPlay = viewModel::playCurrent,
                                onReview = { viewModel.navigate(Destination.GUEST_REVIEW) },
                                onAwards = { viewModel.navigate(Destination.AWARDS) },
                                onApproval = viewModel::setGuestApproval,
                                onWifi = viewModel::openGuestWifi,
                                messageCount = state.party.messages.size,
                                pendingMessageCount = state.party.pendingMessages.size,
                                onGuestbook = { viewModel.navigate(Destination.GUESTBOOK) },
                                hostPin = state.party.hostPin,
                                onAnnounce = { viewModel.navigate(Destination.ANNOUNCE) },
                                undevelopedShots = state.party.shotsTaken.takeIf { state.party.undeveloped },
                                onDevelop = viewModel::develop,
                                onRehearsal = viewModel::startRehearsal,
                                onHotspot = ::toggleHotspot,
                                onDoor = { viewModel.navigate(Destination.DOOR) },
                                onExtraScreen = { viewModel.navigate(Destination.EXTRA_SCREEN) },
                                onAnywhere = { viewModel.navigate(Destination.ANYWHERE) },
                                showAll = showAll,
                                onShowAll = viewModel::showAllHubs,
                                keepsHistory = state.settings.partyHistory && !state.settings.noTraces,
                            )
                            Destination.ANYWHERE -> AnywhereScreen(
                                hotspot = state.guests.hotspot,
                                projector = state.settings.projectorMode,
                                light = state.settings.lightMode,
                                onHotspot = ::toggleHotspot,
                                onProjector = { viewModel.updateSettings(state.settings.copy(projectorMode = !state.settings.projectorMode)) },
                                onLight = { viewModel.updateSettings(state.settings.copy(lightMode = !state.settings.lightMode)) },
                                onGo = {
                                    val needsHotspot = !state.guests.hotspot
                                    viewModel.startPartyAnywhere()
                                    if (needsHotspot) toggleHotspot()
                                },
                                onBack = viewModel::back,
                            )
                            Destination.EXTRA_SCREEN -> ExtraScreen(remember { ExtraScreenClient(appServices.lanHttp) }, onBack = viewModel::back)
                            Destination.DOOR -> DoorScreen(state.guests.url, state.party.arrivals, onBack = viewModel::back)
                            Destination.AWARDS -> AwardsScreen(
                                awards = remember(state.photos) { PartyAwards.from(state.photos, viewModel.reactionCounts()) },
                                onBack = { viewModel.navigate(Destination.GUESTS) },
                                // La copia sulla chiavetta: su Fire TV di solito non c'è una porta USB.
                                onCapsule = viewModel::sealCapsule.takeIf { state.usbBackupName != null && !state.settings.noTraces },
                                arrivals = remember(state.party.arrivals) { viewModel.partyArrivals() },
                            )
                            Destination.HISTORY -> HistoryScreen(
                                parties = state.pastParties,
                                enabled = state.settings.partyHistory,
                                onOpen = { viewModel.openPastParty(it.id) },
                                onBack = viewModel::back,
                            )
                            Destination.PAST_PARTY -> state.pastParties.firstOrNull { it.id == state.openPastParty }?.let { party ->
                                val title = partyTitle(party)
                                PastPartyScreen(
                                    party = party,
                                    onPlay = { viewModel.playPastParty(party, title) },
                                    onDelete = { viewModel.deletePastParty(party) },
                                    onBack = viewModel::back,
                                )
                            }
                            Destination.CALENDAR -> CalendarScreen(
                                state = state.calendar,
                                sound = state.settings.videoSound,
                                picture = viewModel.calendar::picture,
                                onOpen = viewModel.calendar::open,
                                onStep = viewModel.calendar::step,
                                onReplay = viewModel.calendar::replay,
                                onStopReplay = viewModel.calendar::stopReplay,
                                onPrepare = { viewModel.navigate(Destination.CALENDAR_EDIT) },
                                onAudible = { viewModel.setVideoAudible("calendar", it) },
                                onBack = viewModel::back,
                            )
                            Destination.CALENDAR_SETUP -> CalendarSetupScreen(
                                calendar = state.calendar.calendar,
                                today = state.calendar.today,
                                collection = state.collection.title,
                                demo = state.collection.source == SourceType.DEMO || state.collection.source == SourceType.GUESTS,
                                onSave = viewModel::planCalendar,
                                onBack = viewModel::back,
                            )
                            Destination.CALENDAR_EDIT -> CalendarEditScreen(
                                state = state.calendar,
                                picture = viewModel.calendar::picture,
                                onBox = viewModel::editCalendarBox,
                                onPhone = viewModel::prepareCalendarFromPhone,
                                onPlan = { viewModel.navigate(Destination.CALENDAR_SETUP) },
                                onDrawAgain = viewModel.calendar::drawAgain,
                                onDelete = viewModel::deleteCalendar,
                                onBack = viewModel::back,
                            )
                            Destination.CALENDAR_BOX -> state.calendar.calendar?.let { calendar ->
                                CalendarBoxScreen(
                                    calendar = calendar,
                                    number = state.calendar.editing,
                                    picture = viewModel.calendar::picture,
                                    onChoose = { viewModel.navigate(Destination.CALENDAR_PICK) },
                                    onSurprise = { viewModel.calendar.surprise(state.calendar.editing) },
                                    onNote = { viewModel.calendar.setNote(state.calendar.editing, it) },
                                    onBack = viewModel::back,
                                )
                            }
                            Destination.CALENDAR_PICK -> CalendarPickScreen(
                                look = state.calendar.calendar?.look ?: it.fotofesta.tv.calendar.CalendarTheme.CLASSIC,
                                number = state.calendar.editing,
                                items = remember(state.collection) { viewModel.calendarCollection() },
                                copying = state.calendar.copying,
                                onPick = viewModel::chooseForCalendar,
                                onBack = viewModel::back,
                            )
                            Destination.CALENDAR_PHONE -> CalendarPhoneScreen(state.calendar, onBack = viewModel::back)
                            Destination.ANNOUNCE -> AnnounceScreen(
                                onAnnounce = { viewModel.announce(it) },
                                onBack = { viewModel.navigate(Destination.GUESTS) },
                            )
                            Destination.GUESTBOOK -> GuestbookScreen(
                                party = state.party,
                                onApprove = viewModel::approveMessage,
                                onDiscard = viewModel::discardMessage,
                                onApproveAll = viewModel::approveAllMessages,
                                onBack = { viewModel.navigate(Destination.GUESTS) },
                            )
                            Destination.GUEST_REVIEW -> GuestReviewScreen(
                                pending = state.guests.pending,
                                onBack = { viewModel.navigate(Destination.GUESTS) },
                                onShow = viewModel::approveGuestPhoto,
                                onDiscard = viewModel::discardGuestPhoto,
                                onApproveAll = viewModel::approveAllGuestPhotos,
                            )
                            Destination.FILE_BROWSER -> FileBrowserScreen(
                                state = state.browser,
                                onOpen = viewModel::browserOpen,
                                onUp = viewModel::browserUp,
                                onUseFolder = viewModel::browserUseFolder,
                                onChooseTrack = viewModel::browserChooseTrack,
                                onUseMusicFolder = viewModel::browserUseMusicFolder,
                                onSystemPicker = {
                                    launchSystemPicker(state.browser.kind, { usbPicker.launch(null) }, { musicPicker.launch(arrayOf("audio/*")) })
                                },
                                onSearchNetwork = viewModel::browserSearchNetwork,
                                onICloud = viewModel::openICloudLink,
                                onSmbAdd = { viewModel.openSmbLogin() },
                                onBack = viewModel::closeBrowser,
                                icloudAlbum = state.icloud.savedName,
                            )
                            Destination.ICLOUD_LINK -> ICloudLinkScreen(
                                state = state.icloud,
                                onSubmit = viewModel::previewICloudAlbum,
                                onUse = viewModel::useICloudAlbum,
                                onBack = viewModel::closeICloudLink,
                            )
                            Destination.SMB_LOGIN -> SmbLoginScreen(
                                state = state.smb,
                                onConnect = viewModel::smbConnect,
                                onBack = viewModel::closeSmbLogin,
                            )
                            Destination.GUEST_WIFI -> GuestWifiScreen(
                                initialName = state.guests.wifiName,
                                initialPassword = state.guests.wifiPassword,
                                onSave = viewModel::saveGuestWifi,
                            )
                        }

                        // Messaggi e avanzamento in sovrimpressione, in basso: in alto coprirebbero
                        // l'intestazione con la sorgente e l'indicatore della festa.
                        if (state.message != null || state.busy) {
                            Column(
                                modifier = Modifier.align(Alignment.BottomCenter)
                                    .padding(bottom = 28.dp)
                                    .widthIn(max = 760.dp)
                                    .shadow(16.dp, Corners.Medium)
                                    .background(SurfaceRaised, Corners.Medium)
                                    .border(1.dp, Outline, Corners.Medium)
                                    .padding(horizontal = 22.dp, vertical = 14.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(10.dp),
                            ) {
                                state.message?.let { message ->
                                    Text(
                                        message,
                                        color = TextPrimary,
                                        style = MaterialTheme.typography.bodyLarge,
                                    )
                                }
                                if (state.busy) {
                                    LinearProgressIndicator(Modifier.width(320.dp), color = Accent, trackColor = TextPrimary.copy(alpha = .2f))
                                }
                            }
                        }

                        // Chiosco: PIN sopra tutto, Indietro lo chiude.
                        state.pinRequest?.let { purpose ->
                            BackHandler(onBack = viewModel::cancelPin)
                            PinDialog(purpose, onSubmit = viewModel::submitPin, onCancel = viewModel::cancelPin)
                        }
                    }
                }
            }
        }
        // Solo nelle build di debug: schermate automatiche nell'emulatore della CI (src/debug).
        // Dopo la schermata di errore l'avvio vero è questo: l'avvio automatico va ancora eseguito.
        if (savedInstanceState == null || savedInstanceState.getBoolean(KEY_RECOVERING)) {
            ScreenshotScenario.start(this, viewModel, intent)
            handleIntent(intent)
        }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        if (recovering) outState.putBoolean(KEY_RECOVERING, true)
    }

    /** Avvio automatico all'accensione e scorciatoie del canale nella schermata Home. */
    private fun handleIntent(intent: Intent?) {
        if (intent == null) return
        if (intent.getBooleanExtra(EXTRA_AUTO_START, false)) {
            viewModel.playCurrent()
            return
        }
        val link = intent.data
        if (intent.action == Intent.ACTION_VIEW && link?.scheme == "fotofesta" && link.host == "open") {
            viewModel.openLink(link.lastPathSegment.orEmpty())
        }
    }

    private fun hotspotPermissions(): List<String> =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) listOf(Manifest.permission.NEARBY_WIFI_DEVICES)
        // Android 12 chiede le due insieme; l'hotspot vuole la posizione precisa.
        else listOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)

    /** Gioco con i telefoni: solo durante la festa, quando la pagina degli invitati è raggiungibile. */
    @Composable
    private fun phonePlay(state: AppState): PhonePlay? {
        val url = state.guests.url?.takeIf { state.guests.active }
        return remember(url) { url?.let { PhonePlay(viewModel.phoneGame, it) } }
    }

    /** Alcune TV non hanno un selettore di documenti: senza questo controllo l'app andrebbe in crash. */
    private fun launchPicker(launch: () -> Unit) {
        try {
            launch()
        } catch (_: ActivityNotFoundException) {
            viewModel.showPickerUnavailable()
        }
    }

    private fun launchSystemPicker(kind: BrowserKind, photos: () -> Unit, music: () -> Unit) =
        launchPicker(if (kind == BrowserKind.PHOTOS) photos else music)

    private fun openAppSettings() {
        try {
            startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)))
        } catch (_: ActivityNotFoundException) {
            // Alcune TV non hanno la pagina dell'app: resta il messaggio con il percorso nelle impostazioni.
        }
    }

    /** La TV ha il selettore di documenti di Android (molte non ce l'hanno). */
    private fun systemPickerAvailable(kind: BrowserKind): Boolean {
        val intent = if (kind == BrowserKind.PHOTOS) {
            Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
        } else {
            Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("audio/*")
        }
        return runCatching { intent.resolveActivity(packageManager) != null }.getOrDefault(false)
    }

    private fun openScreensaverSettings() {
        try {
            startActivity(Intent(Settings.ACTION_DREAM_SETTINGS))
        } catch (_: ActivityNotFoundException) {
            // Alcune Google TV nascondono la scelta del salvaschermo (vedi README).
            viewModel.showScreensaverHelp()
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (started) handleIntent(intent)
    }

    override fun onStart() {
        super.onStart()
        if (!started) return
        runCatching { mediaSession?.isActive = true }
        viewModel.setForeground(true)
    }

    override fun onStop() {
        if (started) {
            // Con l'app in background i tasti multimediali non devono avviare musica senza interfaccia.
            runCatching { mediaSession?.isActive = false }
            if (!isChangingConfigurations) {
                viewModel.pause()
                viewModel.setForeground(false)
                storeUpdates.onLeave()
            }
        }
        super.onStop()
    }

    private fun createMediaSession(): MediaSessionCompat =
        MediaSessionCompat(this, "FotoFestaTV").apply {
            setCallback(object : MediaSessionCompat.Callback() {
                override fun onPlay() = viewModel.playCurrent()
                override fun onPause() = viewModel.pause()
                override fun onSkipToNext() = viewModel.next()
                override fun onSkipToPrevious() = viewModel.previous()
                // Alexa e alcuni telecomandi traducono "avanti" e "indietro" in avanti e indietro veloce.
                override fun onFastForward() = viewModel.next()
                override fun onRewind() = viewModel.previous()
                override fun onStop() = viewModel.pause()
            })
            setSessionActivity(
                PendingIntent.getActivity(
                    this@MainActivity,
                    0,
                    Intent(this@MainActivity, MainActivity::class.java),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                )
            )
        }

    private fun updateMediaSession(playing: Boolean, title: String?) = runCatching {
        val mediaSession = mediaSession ?: return@runCatching
        val actions = PlaybackStateCompat.ACTION_PLAY or PlaybackStateCompat.ACTION_PAUSE or
            PlaybackStateCompat.ACTION_PLAY_PAUSE or PlaybackStateCompat.ACTION_SKIP_TO_NEXT or
            PlaybackStateCompat.ACTION_SKIP_TO_PREVIOUS or PlaybackStateCompat.ACTION_STOP or
            PlaybackStateCompat.ACTION_FAST_FORWARD or PlaybackStateCompat.ACTION_REWIND
        mediaSession.setMetadata(
            MediaMetadataCompat.Builder()
                .putString(MediaMetadataCompat.METADATA_KEY_TITLE, title ?: getString(R.string.app_name))
                .putString(MediaMetadataCompat.METADATA_KEY_DISPLAY_SUBTITLE, getString(R.string.slideshow_session_subtitle))
                .build()
        )
        mediaSession.setPlaybackState(
            PlaybackStateCompat.Builder()
                .setActions(actions)
                .setState(
                    if (playing) PlaybackStateCompat.STATE_PLAYING else PlaybackStateCompat.STATE_PAUSED,
                    PlaybackStateCompat.PLAYBACK_POSITION_UNKNOWN,
                    if (playing) 1f else 0f,
                )
                .build()
        )
    }

    companion object {
        /** Intent dell'avvio automatico all'accensione della TV (BootReceiver). */
        const val EXTRA_AUTO_START = "it.fotofesta.tv.AUTO_START"
        private const val KEY_RECOVERING = "recovering"

        private val LOW_LATENCY_DESTINATIONS = setOf(
            Destination.MEMORY, Destination.MYSTERY, Destination.PUZZLE, Destination.WHO_TOOK_IT, Destination.POLL,
            Destination.PLAY, Destination.TOURNAMENT, Destination.BETS, Destination.BUZZER, Destination.CAMERA,
        )
    }

    private fun displayName(uri: Uri): String? = runCatching {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) cursor.getString(0) else null
        }
    }.getOrNull()

    override fun onDestroy() {
        storeUpdates.stop()
        runCatching { mediaSession?.release() }
        super.onDestroy()
    }
}
