package it.fotofesta.tv

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.util.Log
import androidx.lifecycle.lifecycleScope
import it.fotofesta.tv.calendar.CalendarKeeper
import it.fotofesta.tv.calendar.CalendarOccasion
import it.fotofesta.tv.guests.PartyBingo
import it.fotofesta.tv.guests.PartyHistory
import it.fotofesta.tv.guests.ChoiceState
import it.fotofesta.tv.guests.ComicState
import it.fotofesta.tv.guests.MerchantState
import it.fotofesta.tv.guests.PartyPlay
import it.fotofesta.tv.guests.PastParty
import it.fotofesta.tv.guests.StageState
import it.fotofesta.tv.guests.TableState
import it.fotofesta.tv.guests.TimelineState
import it.fotofesta.tv.guests.guestPhotoId
import it.fotofesta.tv.guests.TombolaCalls
import it.fotofesta.tv.media.PartyBook
import it.fotofesta.tv.media.PartyRecap
import it.fotofesta.tv.model.PartyTemplate
import it.fotofesta.tv.model.RecapPlan
import it.fotofesta.tv.model.SouvenirPlan
import it.fotofesta.tv.model.AppState
import it.fotofesta.tv.model.BrowserKind
import it.fotofesta.tv.model.CountdownEvent
import it.fotofesta.tv.model.FrameStyle
import it.fotofesta.tv.model.GuideStep
import it.fotofesta.tv.model.Destination
import it.fotofesta.tv.model.SettingsCategory
import it.fotofesta.tv.model.SlideshowLayout
import it.fotofesta.tv.network.NetworkMedia
import it.fotofesta.tv.network.NetworkPath
import it.fotofesta.tv.smb.SmbAddress
import it.fotofesta.tv.smb.SmbLocation
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.time.LocalDate
import java.util.Calendar

/**
 * Schermate per gli store e per i controlli nell'emulatore (solo build di debug): con l'extra
 * [EXTRA] l'app apre da sola la schermata dello scenario, con foto demo, foto mandate come dai
 * telefoni degli invitati e le cartelle dei server di prova del computer che ospita l'emulatore.
 * Lo stato si legge in cache/screenshot-status.txt: "ready" quando la schermata è pronta.
 * Vedi scripts/android_screenshots.sh.
 */
object ScreenshotScenario {
    private const val TAG = "FotoFestaShots"
    private const val EXTRA = "fotofesta.screenshot"

    /** Scenario in corso, letto anche dalle schermate dei giochi; null nell'uso normale. */
    var name: String? = null
        private set

    fun start(activity: MainActivity, viewModel: FotoFestaViewModel, intent: Intent) {
        val scenario = intent.getStringExtra(EXTRA) ?: return
        name = scenario
        val status = File(activity.cacheDir, "screenshot-status.txt")
        status.writeText("running")
        val run = Run(activity, viewModel, intent)
        activity.lifecycleScope.launch {
            try {
                run.play(scenario)
                status.writeText("ready")
                Log.i(TAG, "$scenario pronto")
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (failure: Throwable) {
                Log.e(TAG, "$scenario non riuscito", failure)
                status.writeText("error: ${failure.message ?: failure.javaClass.simpleName}")
            }
        }
    }

    private val PEOPLE = listOf("Giulia", "Marco", "Alessandra e Francesca", "Sara")
    private val EXTRAS = listOf("Nonna Pina", "Zio Carlo", "Davide", "Elena", "Tommaso")

    private class Run(private val activity: MainActivity, private val vm: FotoFestaViewModel, intent: Intent) {
        private val services = activity.appServices
        private val smbHost = SmbAddress.parse(intent.getStringExtra("fotofesta.smb") ?: "10.0.2.2:4450")?.copy(share = "", path = "")
            ?: error("Indirizzo SMB non valido")
        private val smbUser = intent.getStringExtra("fotofesta.smb_user").orEmpty()
        private val smbPassword = intent.getStringExtra("fotofesta.smb_password").orEmpty()
        private val smbShare = intent.getStringExtra("fotofesta.smb_share") ?: "Foto"
        private val dlnaLocation = intent.getStringExtra("fotofesta.dlna") ?: "http://10.0.2.2:8200/rootDesc.xml"
        private val dlnaUdn = intent.getStringExtra("fotofesta.dlna_udn") ?: "uuid:fotofesta-nas-di-prova"
        private var uploads = 0

        suspend fun play(scenario: String) {
            // La prima apertura mostrerebbe la guida in Essenziale: qui servono tutte le voci, salvo in "guide_*" ed "essential_*".
            if (vm.state.value.guide != null) vm.finishGuide()
            setEssential(scenario.startsWith("guide_") || scenario.startsWith("essential_"))
            when (scenario) {
                "guide_photos" -> {
                    fresh()
                    vm.startGuide()
                }
                "guide_party" -> {
                    fresh()
                    vm.startGuide()
                    vm.guideTo(GuideStep.PARTY)
                }
                "guide_qr" -> {
                    fresh()
                    vm.startGuide()
                    vm.guideStartParty()
                    until("QR della guida", 30_000) { it.guests.url != null }
                }
                "essential_games" -> {
                    party(listOf("Giulia", "Marco", "Sara"))
                    vm.navigate(Destination.GAMES)
                }
                "essential_shows" -> {
                    party(listOf("Giulia", "Marco", "Sara"))
                    vm.navigate(Destination.SHOWS)
                }
                "recap_setup" -> {
                    party(listOf("Giulia", "Marco", "Sara"))
                    vm.navigate(Destination.RECAP)
                }
                // Feste passate vere, salvate e rilette come a fine festa.
                "history", "history_party" -> {
                    demo()
                    pastParties()
                    if (scenario == "history") vm.navigate(Destination.HISTORY)
                    else {
                        until("feste passate") { it.pastParties.isNotEmpty() }
                        vm.openPastParty(vm.state.value.pastParties.first().id)
                    }
                }
                "calendar_setup", "calendar_new", "calendar_edit", "calendar_box", "calendar_box_chosen", "calendar_pick", "calendar_phone",
                "calendar", "calendar_home", "calendar_short", "calendar_finished", "calendar_note", "calendar_door" -> calendar(scenario.removePrefix("calendar").removePrefix("_"))
                in CalendarOccasion.entries.flatMap { listOf(themed(it), themed(it) + "_open") } -> themedCalendar(scenario)
                // Fa davvero un video: prova il codificatore dell'emulatore.
                "recap_ready" -> {
                    party(listOf("Giulia", "Marco", "Sara"))
                    vm.navigate(Destination.RECAP)
                    vm.createRecap(RecapPlan.Length.SHORT, music = true)
                    until("video ricordo", 170_000) {
                        check(it.recap !is PartyRecap.State.Failed) { "video ricordo: ${it.recap}" }
                        it.recap is PartyRecap.State.Ready
                    }
                }
                // Fumetto e copertina disegnati davvero, con le foto della festa di prova.
                "souvenir_comic", "souvenir_cover" -> {
                    party(listOf("Giulia", "Marco", "Sara"))
                    vm.navigate(Destination.SOUVENIR)
                    vm.createSouvenir(if (scenario == "souvenir_comic") SouvenirPlan.Kind.COMIC else SouvenirPlan.Kind.COVER)
                    until("fumetto o copertina", 30_000) {
                        check(it.souvenir.problem == null) { "ricordo: ${it.souvenir.problem}" }
                        it.souvenir.ready != null
                    }
                }
                // Fotolibro impaginato davvero, con abbastanza foto per più pagine e le dediche.
                "book_ready" -> {
                    fullParty()
                    repeat(6) { upload(PEOPLE[it % PEOPLE.size], portrait = it % 2 == 1) }
                    until("altre foto") { it.guests.shown >= PEOPLE.size + 6 }
                    vm.navigate(Destination.BOOK)
                    vm.createBook()
                    until("fotolibro", 60_000) {
                        check(it.book !is PartyBook.State.Failed) { "fotolibro: ${it.book}" }
                        it.book is PartyBook.State.Ready
                    }
                }
                "essential_settings" -> {
                    fresh()
                    vm.setSettingsCategory(SettingsCategory.TV)
                    vm.navigate(Destination.SETTINGS)
                }
                "home" -> {
                    demo()
                    vm.back()
                }
                "slideshow" -> demo()
                "settings" -> {
                    fresh()
                    vm.setSettingsCategory(SettingsCategory.SLIDESHOW)
                    vm.navigate(Destination.SETTINGS)
                }
                "settings_party" -> {
                    fresh()
                    vm.setSettingsCategory(SettingsCategory.PARTY)
                    vm.navigate(Destination.SETTINGS)
                }
                "games" -> {
                    demo()
                    vm.navigate(Destination.GAMES)
                }
                "memory", "mystery", "puzzle", "puzzle_game" -> {
                    demo()
                    vm.navigate(Destination.GAMES)
                    vm.navigate(
                        when (scenario) {
                            "memory" -> Destination.MEMORY
                            "mystery" -> Destination.MYSTERY
                            else -> Destination.PUZZLE
                        }
                    )
                }
                // Con otto foto c'è anche il livello medio.
                "memory_teams" -> {
                    party(PEOPLE)
                    eightPhotos()
                    vm.navigate(Destination.GAMES)
                    vm.navigate(Destination.MEMORY)
                }
                "guests" -> {
                    demo()
                    vm.navigate(Destination.GUESTS)
                }
                "party" -> {
                    party(listOf("Giulia", "Marco", "Sara"))
                    vm.navigate(Destination.GUESTS)
                }
                "guest_slideshow" -> {
                    party(emptyList())
                    vm.startPartyAndPlay()
                    upload("Giulia", portrait = true)
                    upload("Marco", portrait = false)
                    until("foto degli invitati") { it.guests.shown >= 2 }
                    delay(4_000)
                }
                "who_game", "who_phone" -> {
                    party(listOf("Giulia", "Marco", "Sara"))
                    vm.navigate(Destination.GAMES)
                    vm.navigate(Destination.WHO_TOOK_IT)
                    if (scenario == "who_phone") answerFromPhones()
                }
                "awards" -> {
                    party(listOf("Giulia", "Marco", "Giulia", "Sara"))
                    vm.navigate(Destination.AWARDS)
                }
                "review" -> {
                    party(emptyList())
                    vm.setGuestApproval(true)
                    until("approvazione") { it.guests.approval }
                    upload("Sara", portrait = true)
                    upload("Luca", portrait = false)
                    until("foto da approvare") { it.guests.pending.size >= 2 }
                    vm.navigate(Destination.GUEST_REVIEW)
                }
                "browser", "browser_saved" -> {
                    fresh()
                    vm.openBrowser(BrowserKind.PHOTOS, systemPickerAvailable = false)
                    until("browser") { !it.browser.loading && !it.browser.searchingNetwork }
                }
                "icloud" -> {
                    fresh()
                    vm.openBrowser(BrowserKind.PHOTOS, systemPickerAvailable = false)
                    vm.openICloudLink()
                    until("QR per il link") { it.icloud.pairingUrl != null }
                }
                "smb_login" -> {
                    fresh()
                    vm.openBrowser(BrowserKind.PHOTOS, systemPickerAvailable = false)
                    vm.openSmbLogin(smbHost)
                }
                "smb_error" -> {
                    fresh()
                    vm.openBrowser(BrowserKind.PHOTOS, systemPickerAvailable = false)
                    vm.openSmbLogin(smbHost)
                    vm.smbConnect(smbAddress(), smbUser, smbPassword + "-sbagliata")
                    until("errore di accesso", 40_000) { it.smb.errorRes != null && !it.smb.loading }
                }
                "smb_shares" -> smbShares()
                "smb_folder" -> smbFolder()
                "smb_slideshow" -> {
                    smbFolder()
                    useFolderAndPlay()
                }
                "smb_video" -> {
                    smbFolder()
                    useFolderAndPlay()
                    showVideo()
                }
                "dlna" -> dlna(folder = false)
                "dlna_folder" -> dlna(folder = true)
                "dlna_slideshow" -> {
                    dlna(folder = true)
                    useFolderAndPlay()
                }
                "dlna_video" -> {
                    dlna(folder = true)
                    useFolderAndPlay()
                    showVideo()
                }
                "mosaic" -> {
                    vm.updateSettings(vm.state.value.settings.copy(layout = SlideshowLayout.MOSAIC, intervalSeconds = 5, lightMode = false))
                    demo()
                    // Dopo due cambi di foto le caselle accanto sono piene.
                    until("mosaico", 30_000) { it.slideTick >= 3 }
                    delay(2_000)
                }
                "countdown" -> {
                    // Il conto alla rovescia compare nell'ultima ora.
                    val now = Calendar.getInstance()
                    val target = (now.get(Calendar.HOUR_OF_DAY) * 60 + now.get(Calendar.MINUTE) + 35) % (24 * 60)
                    vm.updateSettings(
                        vm.state.value.settings.copy(
                            layout = SlideshowLayout.SINGLE,
                            countdown = true,
                            countdownMinutes = target,
                            countdownEvent = CountdownEvent.CAKE,
                        )
                    )
                    demo()
                }
                "event_frame" -> {
                    // Slideshow con tutto quello che sta in alto: fascia dell'evento, QR, conto alla rovescia, dedica.
                    fullParty()
                    services.partySetup.setLogo(guestPhoto(portrait = false))
                    val now = Calendar.getInstance()
                    vm.updateSettings(
                        vm.state.value.settings.copy(
                            frameStyle = FrameStyle.BAND,
                            countdown = true,
                            countdownMinutes = (now.get(Calendar.HOUR_OF_DAY) * 60 + now.get(Calendar.MINUTE) + 35) % (24 * 60),
                            countdownEvent = CountdownEvent.CAKE,
                        )
                    )
                    vm.startPartyAndPlay()
                }
                // Slideshow di una festa a tema: cornice, simboli e colori.
                "theme_halloween", "theme_christmas" -> {
                    fullParty()
                    vm.applyTemplate(PartyTemplate.valueOf(scenario.removePrefix("theme_").uppercase()))
                    vm.startPartyAndPlay()
                }
                else -> when {
                    scenario.startsWith("wave_") -> wave(Destination.valueOf(scenario.removePrefix("wave_").uppercase()))
                    scenario == "caption_slideshow" -> {
                        playGame(PartyPlay.Kind.CAPTION)
                        val captioned = vm.playPhoto?.id
                        vm.startPartyAndPlay()
                        fun current() = vm.state.value.let { it.photos.getOrNull(it.currentIndex)?.id }
                        repeat(vm.state.value.photos.size * 2) { if (current() != captioned) vm.next() }
                        check(current() == captioned) { "La foto con la didascalia non è nello slideshow" }
                    }
                    // Un gioco con le foto in un momento preciso: "photo_merchant_draw".
                    scenario.startsWith("photo_") -> scenario.removePrefix("photo_").split('_').let { (kind, moment) ->
                        playGame(PartyPlay.Kind.valueOf(kind.uppercase()), moment)
                    }
                    scenario.startsWith("play_") -> playGame(PartyPlay.Kind.valueOf(scenario.removePrefix("play_").uppercase()))
                    scenario.startsWith("settings_") -> {
                        fresh()
                        vm.setSettingsCategory(SettingsCategory.valueOf(scenario.removePrefix("settings_").uppercase()))
                        vm.navigate(Destination.SETTINGS)
                    }
                    else -> error("Scenario sconosciuto: $scenario")
                }
            }
            // Messaggi e avanzamento in sovrimpressione non devono finire nelle schermate.
            until("fine caricamento") { !it.busy }
            vm.clearMessage()
        }

        private fun setEssential(value: Boolean) {
            val settings = vm.state.value.settings
            if (settings.essential != value) vm.updateSettings(settings.copy(essential = value))
        }

        /** Nessuna festa in corso e nessun messaggio, come all'apertura dell'app. */
        private suspend fun fresh() {
            val party = services.guests.state.value
            if (party.approval) vm.setGuestApproval(false)
            if (party.active) vm.endGuestParty()
            // La festa finisce sul suo thread e la raccolta dell'app la segue poco dopo: un gioco
            // aperto prima prenderebbe la raccolta della festa (vuota con le foto demo).
            until("fine della festa") {
                val guests = services.guests.state.value
                !guests.active && !guests.approval && !it.guests.active && !it.guests.approval
            }
            vm.clearMessage()
        }

        /** Foto demo nello slideshow. */
        private suspend fun demo() {
            fresh()
            vm.useDemoAndPlay()
            until("slideshow") { it.destination == Destination.SLIDESHOW }
        }

        /** Calendario a sorpresa con le foto demo: oggi tocca alla casella 8 di 24, e la 5 è rimasta indietro. */
        private suspend fun calendar(screen: String) {
            demo()
            vm.back()
            val today = LocalDate.now()
            val keeper = services.calendar
            val photos = vm.calendarCollection().filterNot { it.video }
            withContext(Dispatchers.IO) { keeper.store.delete() }
            if (screen != "setup") {
                withContext(Dispatchers.IO) {
                    when (screen) {
                        "short", "finished" -> keeper.store.plan(CalendarOccasion.BIRTHDAY, "", today.plusDays(if (screen == "short") 3 else 0), 7)
                        else -> keeper.store.plan(CalendarOccasion.ADVENT, "", today.plusDays(16), 24)
                    }
                    if (screen != "new") {
                        keeper.store.setNote(8, "La prima neve insieme: vi ricordate che freddo?")
                        keeper.store.setNote(12, "Ancora dodici giorni!")
                        if (screen !in listOf("short", "finished")) {
                            check(keeper.choose(10, photos.first()) == CalendarKeeper.Result.OK) { "foto non messa nella casella" }
                        }
                        val opened = when (screen) {
                            "short" -> listOf(1, 2, 3)
                            "finished" -> (1..7).toList()
                            else -> listOf(1, 2, 3, 4, 6, 7)
                        }
                        opened.forEach { check(keeper.open(it, photos) != null) { "casella $it non aperta" } }
                    }
                }
                until("calendario") { it.calendar.calendar == keeper.store.calendar.value }
            } else {
                until("nessun calendario") { it.calendar.calendar == null }
            }
            when (screen) {
                "home" -> Unit
                "new", "edit" -> vm.navigate(Destination.CALENDAR_EDIT)
                "box" -> vm.editCalendarBox(12)
                "box_chosen" -> vm.editCalendarBox(10)
                "pick" -> {
                    vm.editCalendarBox(12)
                    vm.navigate(Destination.CALENDAR_PICK)
                }
                "phone" -> {
                    vm.prepareCalendarFromPhone()
                    until("indirizzo della pagina", 30_000) { !it.calendar.pageUrl.isNullOrEmpty() }
                }
                else -> vm.openCalendar()
            }
            if (screen == "note" || screen == "door") {
                vm.calendar.open(8)
                until("casella aperta") { it.calendar.shown != null }
            }
        }

        private fun themed(occasion: CalendarOccasion) = "calendar_look_" + occasion.name.lowercase()

        /** Il calendario di un'occasione con il suo aspetto; con "_open" si apre la casella di oggi. */
        private suspend fun themedCalendar(scenario: String) {
            val occasion = CalendarOccasion.entries.first { scenario.removeSuffix("_open") == themed(it) }
            demo()
            vm.back()
            val keeper = services.calendar
            val photos = vm.calendarCollection().filterNot { it.video }
            val opened = if (occasion.boxes > 12) 9 else 4
            withContext(Dispatchers.IO) {
                keeper.store.delete()
                keeper.store.plan(occasion, "", LocalDate.now().plusDays(occasion.boxes - opened - 1L), occasion.boxes)
                (1..opened).forEach { check(keeper.open(it, photos) != null) { "casella $it non aperta" } }
            }
            until("calendario") { it.calendar.calendar == keeper.store.calendar.value }
            vm.openCalendar()
            if (scenario.endsWith("_open")) {
                vm.calendar.open(opened + 1)
                until("casella aperta") { it.calendar.shown != null }
            }
        }

        /** Festa piena: foto, arrivi, dediche, reazioni, scaletta, invitati attesi e quiz. Un nome è lungo apposta. */
        private suspend fun fullParty() {
            val setup = services.partySetup
            setup.setName("Festa di Giulia e Marco")
            setup.setSchedule("19:30 Aperitivo in giardino\n21:00 Cena\n23:30 Torta e brindisi")
            setup.setGuestList(PEOPLE.joinToString("\n") + "\nNonna Pina\nZio Carlo")
            setup.setQuiz(
                "Dove si sono conosciuti Giulia e Marco? | A un concerto | Al mare | A scuola | In treno\n" +
                    "Chi dei due cucina meglio? | Marco | Giulia | Nessuno dei due"
            )
            if (setup.state.value.kids.isEmpty()) PEOPLE.take(3).forEach { setup.addKid(it, guestPhoto(portrait = false)) }
            party(PEOPLE)
            val hub = services.partyHub
            val messages = listOf("Auguri a tutti, che serata!", "Vi vogliamo un mondo di bene, ci vediamo in pista fra dieci minuti con le scarpe comode")
            PEOPLE.forEachIndexed { index, name ->
                val player = "telefono-prova-$index"
                hub.handle(mapOf("type" to "arrive", "player" to player, "name" to name))
                messages.getOrNull(index)?.let { hub.handle(mapOf("type" to "message", "player" to player, "name" to name, "text" to it)) }
            }
            vm.state.value.photos.firstOrNull { it.guestPhotoId != null }?.let { photo ->
                hub.showing(photo.guestPhotoId)
                PEOPLE.indices.forEach { hub.react("telefono-prova-$it", it, PEOPLE[it]) }
            }
        }

        /** Una schermata delle ondate 1-12 con la festa piena. */
        private suspend fun wave(destination: Destination) {
            fullParty()
            when (destination) {
                Destination.PHONE_WALL -> vm.startPhoneWall()
                Destination.NETWORK_CHECK -> vm.openNetworkCheck()
                Destination.GUEST_WIFI -> vm.openGuestWifi()
                Destination.BINGO -> {
                    vm.startBingo()
                    // Tre giri: chi ne segna tre in fila, chi meno; tra una casella e l'altra serve una pausa.
                    listOf(listOf(0, 3, 1, 8), listOf(4, 5, 2, 1), listOf(8, 7, 6, 3)).forEachIndexed { round, cells ->
                        cells.forEachIndexed { index, cell -> if (round <= 3 - index) phone(index, "command" to "bingo", "target" to "$cell") }
                        delay(PartyBingo.MARK_GAP_MS + 200)
                    }
                    vm.navigate(destination)
                }
                Destination.TOMBOLA_CALLS -> {
                    tombolaNames()
                    vm.navigate(destination)
                }
                Destination.TOMBOLA -> {
                    tombolaNames()
                    vm.startTombola()
                    PEOPLE.indices.forEach { index -> phone(index, "command" to "tombola", "target" to "${1 + index % 3}") }
                    // Fino al terno: si vedono premi vinti, premio in palio e tabellone a metà.
                    while (services.partyPlay.tombola.state()!!.wins.size < 2) services.partyPlay.drawTombola()
                    vm.navigate(destination)
                }
                Destination.TEAMS -> {
                    vm.startTeams(activity.getString(R.string.teams_set_couple).split('|'))
                    PEOPLE.indices.forEach { phone(it, "command" to "team", "target" to "${it % 2}") }
                    listOf(7, 9, 5, 2).forEachIndexed { index, coins -> services.partyPlay.award("telefono-prova-$index", coins) }
                    vm.navigate(destination)
                }
                else -> vm.navigate(destination)
            }
            until("schermata $destination") { it.destination == destination }
        }

        /** I giochi con tante carte vogliono otto foto diverse: le stesse della festa di prova, girate nell'altro verso. */
        private suspend fun eightPhotos() {
            PEOPLE.forEachIndexed { index, sender -> upload(sender, portrait = index % 2 != 0) }
            until("otto foto") { it.guests.shown >= PEOPLE.size * 2 }
        }

        private suspend fun playGame(kind: PartyPlay.Kind, moment: String = "") {
            fullParty()
            if (kind in setOf(PartyPlay.Kind.MERCHANT, PartyPlay.Kind.CLUE, PartyPlay.Kind.TALK, PartyPlay.Kind.TIMELINE)) eightPhotos()
            // Un villaggio più grande della festa di prova.
            if (kind == PartyPlay.Kind.WOLVES) EXTRAS.forEachIndexed { index, name -> services.partyHub.join("telefono-prova-${PEOPLE.size + index}", name) }
            // La patata, il mimo e altri giochi vogliono i telefoni con la pagina aperta.
            services.partyHub.participants().forEach { services.partyPlay.phoneJson(it.player) }
            // Le foto demo non hanno la data: per "Prima o dopo?" se ne inventa una a testa.
            val dated = vm.state.value.photos.filterNot { it.video }.mapIndexed { index, photo -> "${photo.id}=${1_325_000_000_000L + index * 17_000_000_000L}" }
            check(vm.startPlay(kind, askGuest = false, dated = dated)) { "Il gioco $kind non parte" }
            until("gioco $kind") { it.destination == Destination.PLAY }
            when (kind) {
                PartyPlay.Kind.CAPTION -> {
                    listOf("Chi ha preso l'ultima fetta?", "Il momento esatto in cui è finito il vino", "Io dopo il terzo bis").forEachIndexed { index, line -> phone(index, "text" to line) }
                    vm.playVoting()
                    // Lo stesso telefono aspetta un attimo tra un invio e l'altro.
                    delay(PartyPlay.ENTRY_GAP_MS + 200)
                    val best = services.partyPlay.current()!!.entries.first { it.name == PEOPLE[1] }.id
                    listOf(0, 2, 3).forEach { phone(it, "command" to "vote", "target" to best) }
                    vm.playReveal()
                }
                PartyPlay.Kind.TRUTHS -> {
                    val teller = PEOPLE.indexOf(services.partyPlay.current()!!.special!!.name)
                    phone(teller, "command" to "truths", "s1" to "Ho nuotato con i delfini in Messico", "s2" to "Parlo sei lingue, più il dialetto della nonna", "s3" to "Sono nata in treno tra Bologna e Firenze", "lie" to "2")
                    PEOPLE.indices.filter { it != teller }.forEachIndexed { turn, index -> phone(index, "command" to "vote", "target" to "${turn % 2}") }
                    vm.playReveal()
                }
                PartyPlay.Kind.LIKELY -> {
                    PEOPLE.indices.forEach { phone(it, "command" to "vote", "target" to PEOPLE[if (it == 0) 2 else 1]) }
                    vm.playReveal()
                }
                PartyPlay.Kind.CITIES -> {
                    val letter = services.partyPlay.current()!!.secret.orEmpty()
                    // Parole inventate che cominciano con la lettera uscita: contano la tabella e i punti.
                    val words = listOf(listOf("ara", "edia", "iena", "cimmia", "almone"), listOf("ilvia", "copa", "iena", "erpente", "ushi"), listOf("ara", "tufa", "avona", "", "alame"), listOf("imone", "", "assari", "quizzo", "almone"))
                    PEOPLE.indices.forEach { index ->
                        val answers = words[index % words.size].mapIndexedNotNull { category, end -> if (end.isEmpty()) null else "c$category" to letter + end }
                        phone(index, "command" to "cities", *answers.toTypedArray())
                    }
                    vm.playVoting()
                    delay(PartyPlay.CITIES_GRACE_MS + 300)
                    vm.playTick()
                    listOf(0, 1).forEach { phone(it, "command" to "contest", "target" to "3-3") }
                    vm.playReveal()
                }
                PartyPlay.Kind.DARE -> {
                    val name = services.partyPlay.current()!!.special!!.name
                    vm.chooseDare(true)
                    PEOPLE.indices.filter { PEOPLE[it] != name }.forEachIndexed { turn, index -> phone(index, "command" to "vote", "target" to if (turn == 0) PartyPlay.NAY else PartyPlay.AYE) }
                }
                PartyPlay.Kind.RATHER -> {
                    listOf(1, 0, 1, 1).forEachIndexed { index, side -> phone(index, "command" to "vote", "target" to "$side") }
                    vm.playReveal()
                }
                PartyPlay.Kind.CLOSEST -> {
                    listOf("150", "2.000", "320", "75").forEachIndexed { index, number -> phone(index, "command" to "number", "target" to number) }
                    vm.playReveal()
                }
                PartyPlay.Kind.KNOW -> {
                    phone(0, "command" to "me")
                    listOf(2, 2, 1, 2).forEachIndexed { index, answer -> phone(index, "command" to "vote", "target" to "$answer") }
                    vm.playReveal()
                }
                PartyPlay.Kind.DICTIONARY -> {
                    listOf("Un ballo di gruppo che finisce sempre male", "Il rumore del frigo di notte", "Chi arriva tardi e mangia per primo").forEachIndexed { index, text -> phone(index, "text" to text) }
                    vm.playVoting()
                    val invented = (services.partyPlay.current()!!.table as ChoiceState).options.first { it.text.startsWith("Il rumore") }.id
                    listOf(0, 2, 3).forEach { phone(it, "command" to "vote", "target" to invented) }
                    vm.playReveal()
                }
                PartyPlay.Kind.TABOO -> {
                    val describer = PEOPLE.indexOf(services.partyPlay.current()!!.special!!.name)
                    repeat(2) {
                        delay(PartyPlay.MIME_GAP_MS + 100)
                        phone(describer, "command" to "guessed")
                    }
                }
                PartyPlay.Kind.MERCHANT -> {
                    phone(0, "command" to "bid", "target" to "2")
                    phone(1, "command" to "bid", "target" to "3")
                    if (moment == "draw") {
                        // Un'offerta per ogni carta, chiusa subito dalla TV, poi l'estrazione fino alla terza carta.
                        var sold = -1
                        waitGame(100_000) {
                            val table = it as MerchantState
                            val lot = table.lot
                            if (table.phase == MerchantState.Phase.SALE && lot != null && lot != sold && !table.sold) {
                                sold = lot
                                services.partyPlay.handle(mapOf("player" to "telefono-prova-${sold % PEOPLE.size}", "round" to services.partyPlay.current()!!.round, "command" to "bid", "target" to "1"))
                            }
                            if (table.phase == MerchantState.Phase.SALE) vm.playVoting()
                            table.phase == MerchantState.Phase.DRAW && table.cards.count { card -> card.out } >= 3
                        }
                    }
                }
                PartyPlay.Kind.TALK, PartyPlay.Kind.DUB -> {
                    if (moment != "ready") {
                        val performers = (services.partyPlay.current()!!.table as StageState).performers
                        val steps = if (kind == PartyPlay.Kind.TALK && moment != "vote") 2 else (services.partyPlay.current()!!.table as StageState).media.size
                        val speaker = PEOPLE.indexOf(performers.first())
                        repeat(steps + if (moment == "vote") 1 else 0) { step ->
                            delay(PartyPlay.ENTRY_GAP_MS + 200)
                            phone(speaker, "command" to "go", "target" to "$step")
                        }
                        if (moment == "vote") PEOPLE.indices.filter { PEOPLE[it] !in performers }.take(1).forEach { phone(it, "command" to "vote", "target" to "3") }
                    }
                }
                PartyPlay.Kind.TIMELINE -> {
                    repeat(if (moment == "result") 1 else 2) { level ->
                        if (level > 0) waitGame(15_000) { (it as TimelineState).phase == TimelineState.Phase.GUESS && it.round == level + 1 }
                        PEOPLE.indices.forEach { index ->
                            val gaps = JSONObject(services.partyPlay.phoneJson("telefono-prova-$index")).getJSONObject("game").getJSONArray("gaps")
                            phone(index, "command" to "vote", "target" to gaps.getJSONObject(index % gaps.length()).getString("id"))
                        }
                    }
                    if (moment != "result") waitGame(15_000) { (it as TimelineState).phase == TimelineState.Phase.GUESS && it.round == 3 }
                }
                PartyPlay.Kind.CLUE -> {
                    val teller = PEOPLE.indexOf(services.partyPlay.current()!!.special!!.name)
                    phone(teller, "command" to "clue", "target" to "2", "text" to "Il silenzio prima della torta")
                    val others = PEOPLE.indices.filter { it != teller }
                    (if (moment == "vote") others.take(1) else others).forEach { phone(it, "command" to "vote", "target" to if (it % 2 == 0) "2" else "5") }
                    if (moment != "vote") vm.playReveal()
                }
                PartyPlay.Kind.COMIC -> {
                    if (moment != "write") {
                        listOf("E infatti era finita la pizza.", "Chiamate la nonna, lei sa cosa fare!", "Nessuno saprà mai che siamo stati noi, a parte tutti quelli che guardano la TV").forEachIndexed { index, line -> phone(index, "text" to line) }
                        vm.playVoting()
                        delay(PartyPlay.ENTRY_GAP_MS + 200)
                        val best = (services.partyPlay.current()!!.table as ComicState).options.first { it.text.startsWith("Chiamate") }.id
                        listOf(0, 2, 3).forEach { phone(it, "command" to "vote", "target" to best) }
                        if (moment != "vote") vm.playReveal()
                    }
                }
                PartyPlay.Kind.WOLVES -> {
                    (PEOPLE + EXTRAS).indices.forEach { phone(it, "command" to "seen") }
                    vm.playTick()
                    listOf(0, 1, 2).forEach { index ->
                        val target = org.json.JSONObject(services.partyPlay.phoneJson("telefono-prova-$index")).getJSONObject("game").getJSONArray("options").getJSONObject(0).getString("id")
                        phone(index, "command" to "wolves", "target" to target)
                    }
                }
                else -> Unit
            }
        }

        /** Aspetta che il gioco al tavolo arrivi a [reached], mandandolo avanti come fa la TV. */
        private suspend fun waitGame(millis: Long, reached: (TableState) -> Boolean) {
            val done = withTimeoutOrNull(millis) {
                while (services.partyPlay.current()?.table?.let(reached) != true) {
                    vm.playTick()
                    delay(300)
                }
                true
            }
            check(done == true) { "Il gioco non arriva alla fase voluta" }
        }

        /** Smorfia napoletana e qualche descrizione scritta per la festa. */
        private fun tombolaNames() {
            services.partySetup.setTombolaStyle(TombolaCalls.Style.SMORFIA)
            services.partySetup.setTombolaNames("22 Zio Carlo dopo il brindisi\n47 La nonna che bara\n77 Le gambe di zia Pina\n90 La paura del conto")
        }

        /** Un comando dei giochi, come dalla pagina del telefono di prova numero [index]. */
        private fun phone(index: Int, vararg fields: Pair<String, String>) {
            val round = services.partyPlay.current()?.round.orEmpty()
            val status = services.partyPlay.handle(mapOf("player" to "telefono-prova-$index", "round" to round, *fields)).first
            check(status == 200) { "Il telefono $index ha ricevuto $status per ${fields.toList()}" }
        }

        /** Festa con le foto demo come raccolta e le foto mandate da [senders], una a testa. */
        private suspend fun party(senders: List<String>) {
            demo()
            vm.back()
            vm.startGuestParty()
            until("indirizzo per gli invitati", 30_000) { it.guests.active && it.guests.url != null }
            senders.forEachIndexed { index, sender -> upload(sender, portrait = index % 2 == 0) }
            if (senders.isNotEmpty()) until("foto degli invitati") { it.guests.shown >= senders.size }
        }

        /**
         * Manda una foto come la pagina per i telefoni: POST /photos con la chiave del QR. La festa è
         * in HTTP in chiaro sulla rete di casa, che la configurazione di rete dell'app permette solo
         * a LanHttp.
         */
        /** Quattro feste passate, dalla più vecchia; l'ultima ha dediche e classifiche. */
        private suspend fun pastParties() = withContext(Dispatchers.IO) {
            val names = listOf("Giulia", "Marco", "Sara", "Giulia", "Alessandra Bartolomei")
            services.history.parties.value.forEach { services.history.delete(it.id) }
            listOf("Capodanno in terrazza", "", "Laurea di Sara", "I 40 anni di Marco").forEachIndexed { index, name ->
                val end = System.currentTimeMillis() - (4 - index) * 20L * 24 * 60 * 60 * 1000
                val last = index == 3
                services.history.save(
                    name = name,
                    startedAtMillis = end - 5 * 60 * 60 * 1000,
                    endedAtMillis = end,
                    shots = names.mapIndexed { shot, sender ->
                        val bytes = guestPhoto(portrait = (shot + index) % 2 == 0)
                        PartyHistory.Shot(sender, end - (5 - shot) * 60_000L, if (shot == index) 6 else 0, bytes.size.toLong()) { bytes }
                    },
                    messages = if (!last) emptyList() else listOf(
                        PastParty.Message("Auguri Marco, altri cento di questi giorni!", "Giulia"),
                        PastParty.Message("La torta era buonissima. Grazie per la serata, ci voleva proprio: alla prossima!", "Alessandra Bartolomei"),
                        PastParty.Message("Evviva!", null),
                    ),
                    quiz = if (last) listOf(PastParty.Rank("Sara", 420), PastParty.Rank("Giulia", 310)) else emptyList(),
                    coins = if (last) listOf(PastParty.Rank("Marco", 85), PastParty.Rank("Sara", 60)) else emptyList(),
                )
            }
        }

        private suspend fun upload(sender: String, portrait: Boolean) {
            val url = vm.state.value.guests.url ?: error("La festa non ha un indirizzo")
            val bytes = guestPhoto(portrait)
            withContext(Dispatchers.IO) {
                val headers = mapOf("X-FotoFesta-Key" to key(url), "X-FotoFesta-Sender" to sender, "Content-Type" to "image/jpeg")
                services.lanHttp.post(base(url) + "/photos", headers, bytes).use { response ->
                    check(response.isSuccessful) { "Foto di $sender rifiutata: ${response.status}" }
                }
            }
        }

        /** Foto demo diversa a ogni invio; verticale come quelle dei telefoni, o orizzontale. */
        private fun guestPhoto(portrait: Boolean): ByteArray {
            val pictures = listOf(R.drawable.demo_birthday, R.drawable.demo_mountains, R.drawable.demo_picnic, R.drawable.demo_coast)
            val picture = pictures[uploads++ % pictures.size]
            val source = BitmapFactory.decodeResource(activity.resources, picture)
            val bitmap = if (portrait) {
                val width = minOf(source.width, source.height * 3 / 4)
                Bitmap.createBitmap(source, (source.width - width) / 2, 0, width, source.height)
            } else {
                source
            }
            return ByteArrayOutputStream().use { out ->
                bitmap.compress(Bitmap.CompressFormat.JPEG, 88, out)
                out.toByteArray()
            }
        }

        /** Due invitati rispondono dal telefono alla domanda del gioco, come la pagina della festa. */
        private suspend fun answerFromPhones() {
            val url = vm.state.value.guests.url ?: error("La festa non ha un indirizzo")
            val round = withTimeoutOrNull(30_000) {
                var current: String? = null
                while (current == null) {
                    current = withContext(Dispatchers.IO) {
                        services.lanHttp.get(base(url) + "/game", mapOf("X-FotoFesta-Key" to key(url))).use { response ->
                            JSONObject(response.bytes(64 * 1024).toString(Charsets.UTF_8))
                                .optString("round").takeIf { it.isNotEmpty() && it != "null" }
                        }
                    }
                    if (current == null) delay(500)
                }
                current
            } ?: error("Nessuna domanda per i telefoni")
            listOf(Triple("telefono-giulia", "Giulia", 0), Triple("telefono-marco", "Marco", 1)).forEach { (player, nickname, choice) ->
                withContext(Dispatchers.IO) {
                    val form = "round=$round&choice=$choice&player=$player&name=$nickname".toByteArray()
                    val headers = mapOf("X-FotoFesta-Key" to key(url), "Content-Type" to "application/x-www-form-urlencoded")
                    services.lanHttp.post(base(url) + "/game/answer", headers, form).use { response ->
                        check(response.isSuccessful) { "Risposta di $nickname rifiutata: ${response.status}" }
                    }
                }
            }
            // La schermata mostra la risposta giusta dopo due risposte (WhoTookItScreen).
            delay(3_000)
        }

        private fun smbAddress(): String = "${smbHost.host}:${smbHost.port}"

        /** Elenco delle condivisioni del computer di prova, dopo l'accesso con utente e password. */
        private suspend fun smbShares() {
            fresh()
            vm.openBrowser(BrowserKind.PHOTOS, systemPickerAvailable = false)
            vm.openSmbLogin(smbHost)
            vm.smbConnect(smbAddress(), smbUser, smbPassword)
            val server = SmbLocation(smbHost.host, smbHost.port).browserPath
            until("condivisioni", 40_000) {
                it.smb.errorRes?.let { message -> error("Accesso non riuscito: ${activity.getString(message)}") }
                it.destination == Destination.FILE_BROWSER && it.browser.directory == server && !it.browser.loading
            }
        }

        private suspend fun smbFolder() {
            smbShares()
            val share = SmbLocation(smbHost.host, smbHost.port, smbShare).browserPath
            vm.browserOpen(share)
            until("cartella condivisa", 40_000) { it.browser.directory == share && !it.browser.loading }
        }

        /** Server DLNA di prova, aggiunto con l'indirizzo: nell'emulatore la ricerca in multicast non arriva. */
        private suspend fun dlna(folder: Boolean) {
            fresh()
            withContext(Dispatchers.IO) { services.networkMedia.find(dlnaUdn, dlnaLocation) }
                ?: error("Server DLNA di prova non raggiungibile: $dlnaLocation")
            vm.openBrowser(BrowserKind.PHOTOS, systemPickerAvailable = false)
            val root = NetworkPath.of(dlnaUdn, NetworkMedia.ROOT)
            vm.browserOpen(root)
            until("cartella principale del server", 30_000) { it.browser.directory == root && !it.browser.loading }
            if (!folder) return
            val party = vm.state.value.browser.folders.firstOrNull() ?: error("Il server non ha cartelle")
            vm.browserOpen(party.path)
            until("cartella del server", 30_000) { it.browser.directory == party.path && !it.browser.loading }
        }

        /** "Usa questa cartella", poi lo slideshow della raccolta appena letta. */
        private suspend fun useFolderAndPlay() {
            vm.browserUseFolder()
            until("raccolta letta", 60_000) { it.destination == Destination.HOME && !it.busy }
            vm.playCurrent()
            until("slideshow") { it.destination == Destination.SLIDESHOW }
            delay(4_000)
        }

        /** Avanza fino al primo video della raccolta e lo lascia andare per qualche secondo. */
        private suspend fun showVideo() {
            val photos = vm.state.value.photos
            check(photos.any { it.video }) { "Nessun video nella raccolta (${photos.size} elementi)" }
            repeat(photos.size) {
                if (vm.state.value.let { state -> state.photos.getOrNull(state.currentIndex)?.video } == true) {
                    delay(6_000)
                    return
                }
                vm.next()
                delay(300)
            }
            error("Video non raggiunto")
        }

        private suspend fun until(what: String, timeoutMs: Long = 20_000, condition: (AppState) -> Boolean) {
            withTimeoutOrNull(timeoutMs) { vm.state.first(condition) } ?: error("Tempo scaduto: $what")
        }

        private fun base(url: String): String = Uri.parse(url).let { "${it.scheme}://${it.encodedAuthority}" }

        private fun key(url: String): String = Uri.parse(url).getQueryParameter("k") ?: error("Chiave mancante")
    }
}
