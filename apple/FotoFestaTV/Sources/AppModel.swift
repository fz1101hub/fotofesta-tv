import FotoFestaCore
import Foundation
import Observation

/// Chiave delle impostazioni in UserDefaults, fuori dalla classe: la legge anche la coda del server
/// degli invitati.
private let slideshowSettingsKey = "slideshowSettings"

enum Route: Hashable {
    case slideshow, settings, games, memory, mystery, puzzle, whoTookIt, poll, lottery, googleConnect, guests, guestReview, guestWifi, awards, guestbook, announce, library, network
    case partyGames, play, tournament, bets, toast, coins, bingo, teams, tombola, tombolaCalls
    case shows, recap, souvenir, book, rewind, barcode, photoMosaic, credits, teletext, sky, stats
    case door, phoneWall
    case absent, artwork, soundShow, livingQR, dream, museum, chapters, onThisDay, differences, quizHosts, quizKids
    case devices, photoBooth
    case history, pastParty(String)
    case calendar, calendarOpen, calendarEdit, calendarSetup, calendarBox(Int), calendarPick(Int), calendarPhone
}

/// Da dove vengono le foto della raccolta mostrata nella home.
enum CollectionSource: Equatable {
    case demo, google, guests, library, network, past
}

/// Passi della guida iniziale.
enum GuideStep: Int, CaseIterable {
    case photos, party, qr
}

/// Cartella di un server di rete aperta nel browser, con il percorso dalla cartella principale.
struct NetworkBrowse: Equatable {
    struct Crumb: Equatable {
        let id: String
        let title: String
    }

    let server: MediaServer
    var trail: [Crumb]
    var folders: [MediaContainer] = []
    var photosHere = 0
}

enum GoogleState: Equatable {
    case idle
    case working(ImportStep?)
    case failed(String)
    /// `expiresAt`: fino a quando Google rende disponibili le foto scelte, se noto.
    case complete(Int, expiresAt: Date?)
}

/// Stato dell'app Apple TV: raccolta attiva, impostazioni, riproduzione e collegamento Google Foto.
@MainActor
@Observable
final class AppModel {
    var path: [Route] = []
    #if os(macOS)
    /// Richieste dei menu e delle schermate alla finestra principale: aprire Impostazioni, chiudere la festa.
    var wantsSettings = false
    var confirmsEnd = false
    #endif
    /// Raccolta mostrata: quella scelta (demo o Google) più le foto approvate degli invitati.
    private(set) var photos: [Photo]
    private(set) var sourceLabel: String
    /// Nome della raccolta per la home (Google Foto, foto demo, foto degli invitati) e sua origine.
    private(set) var collectionTitle = ""
    private(set) var collectionSource: CollectionSource = .demo
    /// Foto della raccolta scelta, senza quelle degli invitati aggiunte durante la festa.
    private(set) var collectionCount = 0
    private(set) var currentIndex = 0
    /// Cresce a ogni cambio di foto voluto (successiva, precedente, nuova raccolta). Il cambio
    /// automatico si basa su questo e non sull'indice, che si sposta quando arrivano o spariscono
    /// foto degli invitati anche se la foto mostrata resta la stessa.
    private(set) var slideTick = 0
    private(set) var isPlaying = false
    private(set) var googleState: GoogleState = .idle
    private(set) var sleepAt: Date?
    private(set) var message: String?
    private(set) var settings: SlideshowSettings
    /// Libreria Foto (Foto di iCloud): permesso, album e lettura in corso.
    private(set) var libraryAccess: PhotoLibrary.Access = PhotoLibrary.access
    private(set) var libraryAlbums: [LibraryAlbum] = []
    private(set) var libraryLoading = false
    /// Cartelle di rete (DLNA): server trovati, cartella aperta e lettura in corso.
    private(set) var networkServers: [MediaServer] = []
    private(set) var networkSearching = false
    private(set) var networkBrowse: NetworkBrowse?
    private(set) var networkLoading = false
    private(set) var networkSaved: NetworkFolder?

    static let demoPhotos: [Photo] = [
        Photo(id: "demo:coast", title: L("demo.coast"), source: .bundled(fileName: "demo_coast.jpg")),
        Photo(id: "demo:picnic", title: L("demo.picnic"), source: .bundled(fileName: "demo_picnic.jpg")),
        Photo(id: "demo:mountains", title: L("demo.mountains"), source: .bundled(fileName: "demo_mountains.jpg")),
        Photo(id: "demo:birthday", title: L("demo.birthday"), source: .bundled(fileName: "demo_birthday.jpg")),
    ]

    /// Passo della guida iniziale, al posto della home; nil quando non è aperta.
    private(set) var guide: GuideStep?
    /// "Mostra tutto" in giochi e spettacoli: vale fino alla chiusura dell'app.
    var showAllHubs = false
    var showsEverything: Bool { !settings.essential || showAllHubs }

    /// Prima apertura dopo l'installazione. Va letta prima di `google`, che segna il Portachiavi.
    private let firstLaunch = ["slideshowSettings", "lastSource", "keychainOwnedByThisInstall", "guidePending"]
        .allSatisfy { UserDefaults.standard.object(forKey: $0) == nil }
    private let defaults = UserDefaults.standard
    private let order = PlaybackOrder()
    private let google = GoogleServices.shared
    /// Festa con le foto degli invitati.
    let guests = GuestParty()
    /// Luci, stampanti e fotocamere della festa.
    let devices = PartyDevices()
    /// Calendario a sorpresa.
    let calendar = CalendarSession()
    #if os(macOS)
    /// Fotocamera con il cavo USB e cartella a caldo del Mac.
    let usbCameras = USBCameras()
    let hotFolder = HotFolder()
    let music = MacMusic()
    private(set) var usbCameraEnabled = UserDefaults.standard.bool(forKey: "usbCamera")
    #endif
    @ObservationIgnored private var basePhotos: [Photo]
    @ObservationIgnored private var baseLabel: String
    @ObservationIgnored private var baseIsDemo: Bool
    /// Sorgente e nome della raccolta scelta, per la home.
    @ObservationIgnored private var baseSource: CollectionSource = .demo
    @ObservationIgnored private var baseTitle = ""
    @ObservationIgnored private var libraryTask: Task<Void, Never>?
    @ObservationIgnored private var libraryReload: Task<Void, Never>?
    @ObservationIgnored private var libraryWatcher: PhotoLibraryWatcher?
    @ObservationIgnored private var networkTask: Task<Void, Never>?
    @ObservationIgnored private var networkSearchTask: Task<Void, Never>?
    /// Server multimediali della rete di casa. Le foto si chiedono nella versione che basta a uno
    /// schermo 4K (se il server ne offre più d'una): la riduzione finale la fa ImageLoader.
    @ObservationIgnored private let networkMedia: NetworkMedia = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 20
        return NetworkMedia(
            http: URLSessionHTTPClient(
                session: URLSession(configuration: configuration),
                maxBytes: 8 * 1024 * 1024,
                allowRedirect: { LANAddress.isLocal($0) }
            ),
            screen: ScreenSize(longEdge: 3840, shortEdge: 2160)
        )
    }()
    @ObservationIgnored private var guestPhotos: [Photo] = []
    @ObservationIgnored private var guestPartyActive = false
    @ObservationIgnored private var guestsDeveloped = true
    @ObservationIgnored private let freshPhotos = FreshPhotos()
    /// Foto approvate già viste; nil finché le foto di una festa interrotta non sono state riprese.
    @ObservationIgnored private var knownGuestIDs: Set<String>?
    @ObservationIgnored private var googleTask: Task<Void, Never>?
    @ObservationIgnored private var cleanupTask: Task<Void, Never>?
    /// Identifica il collegamento in corso: i passi di un collegamento annullato vengono ignorati.
    @ObservationIgnored private var connectionID = UUID()
    @ObservationIgnored private var sleepTask: Task<Void, Never>?
    @ObservationIgnored private var sleepTaskMinutes = 0
    @ObservationIgnored private var messageTask: Task<Void, Never>?
    /// Passaggi di ogni foto sullo schermo, per "Foto che invecchiano".
    @ObservationIgnored private var showCounts: [String: Int] = [:]
    @ObservationIgnored private var lastShownPhoto: Photo?
    @ObservationIgnored private var quietTask: Task<Void, Never>?
    @ObservationIgnored private var rehearsalTask: Task<Void, Never>?
    /// Foto degli invitati già passate a stampe e copie (nil finché la festa interrotta non è ripresa).
    @ObservationIgnored private var printedGuestIDs: Set<String>?
    /// Una fila per stampante: quella delle foto spenta non deve fermare gli scontrini.
    @ObservationIgnored private let photoPrints = PrintLine()
    @ObservationIgnored private let receiptPrints = PrintLine()
    /// Prova generale in corso, con telefoni simulati.
    private(set) var rehearsal = false
    /// Tastierino del chiosco aperto e per cosa.
    var pinRequest: PinPurpose?
    /// Ultimo sblocco del chiosco: le schermate protette si riaprono senza PIN per qualche minuto.
    var kioskUnlockedUntil = Date.distantPast
    @ObservationIgnored let kioskLock = KioskLock()
    @ObservationIgnored var venueClock: Task<Void, Never>?
    @ObservationIgnored var announcedSlots: Set<String> = []
    @ObservationIgnored var lastResetDay = -1
    @ObservationIgnored let speaker = AnnouncementSpeaker()
    /// Falso finché la finestra non lo dice (RootView): così il primo `setForeground(true)` accende il server.
    @ObservationIgnored private var foreground = false
    /// Passaggi (meno due per ogni reazione) perché una foto sia del tutto ingiallita.
    static let agingSteps = 8
    static let rehearsalTime: TimeInterval = 120

    private static let settingsKey = slideshowSettingsKey
    private static let sourceKey = "lastSource"
    private static let libraryAlbumKey = "libraryAlbumID"
    private static let libraryTitleKey = "libraryAlbumTitle"
    private static let networkFolderKey = "networkFolder"
    private static let guideKey = "guidePending"

    init() {
        let storedSettings = Self.storedSettings()
        settings = storedSettings
        ImageLoader.hdr = storedSettings.hdrPhotos
        var initialPhotos = Self.demoPhotos
        var initialLabel = L("source.demo")
        var initialMessage: String?
        let savedSelection = GoogleServices.shared.selections.current()
        if UserDefaults.standard.string(forKey: Self.sourceKey) == "google" {
            // La scadenza la verifica Google al primo caricamento: l'orologio del dispositivo può
            // essere sbagliato all'accensione.
            if let savedSelection {
                initialPhotos = savedSelection.photos
                initialLabel = L("source.google", savedSelection.items.count)
            } else {
                // Selezione persa, o salvata da una versione che scaricava le foto.
                UserDefaults.standard.set("demo", forKey: Self.sourceKey)
                initialMessage = L("error.google_selection_gone")
            }
        }
        photos = initialPhotos
        sourceLabel = initialLabel
        basePhotos = initialPhotos
        baseLabel = initialLabel
        baseIsDemo = initialPhotos == Self.demoPhotos
        baseSource = baseIsDemo ? .demo : .google
        baseTitle = baseIsDemo ? L("collection.demo") : L("home.google_title")
        order.reset(count: initialPhotos.count, shuffle: settings.shuffle)
        updateCollectionInfo()
        if let initialMessage { showMessage(initialMessage) }
        // Selezione rimasta da una sorgente abbandonata: non verrà più usata.
        if savedSelection != nil, UserDefaults.standard.string(forKey: Self.sourceKey) != "google" {
            discardGoogleSelection()
        }
        // Le versioni precedenti scaricavano le foto Google in Caches: ora si caricano da Google.
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        Task.detached(priority: .utility) { PhotosPicker.deleteLegacyDownloads(in: caches) }
        Task { [weak self, google] in
            await google.stream.setOnSelectionGone { [weak self] sessionID, reason in
                Task { @MainActor [weak self] in self?.handleSelectionGone(sessionID: sessionID, reason: reason) }
            }
            // Una selezione persa prima che il gestore fosse registrato: si allinea subito la schermata.
            self?.reconcileLostSelection()
        }
        #if os(macOS)
        music.onFailure = { [weak self] in self?.showMessage(L("message.music_error")) }
        speaker.onSpeaking = { [music] in music.setSpeaking($0) }
        #endif
        calendar.collection = { [weak self] in self?.calendarCollection ?? [] }
        calendar.isDemo = { [weak self] in self?.baseIsDemo ?? true }
        calendar.message = { [weak self] in self?.showMessage($0) }
        calendar.onShow = { [weak self] in
            guard let self else { return false }
            if path.last == .calendar { path.append(.calendarOpen) }
            return path.last == .calendarOpen
        }
        guests.onChange = { [weak self] in self?.guestsChanged() }
        guests.onHistorySaved = { [weak self] saved in self?.showMessage(L(saved ? "message.history_saved" : "message.guests_ended")) }
        order.skip = { [weak self] index in
            guard let self, self.photos.indices.contains(index), case let .guest(id) = self.photos[index].source else { return false }
            return self.guests.skippedPhotos.contains(id)
        }
        guests.onArrival = { [weak self] arrival in
            self?.showMessage(L("arrival.message", arrival.name, arrival.order))
            if self?.settings.partyLights == true { self?.devices.flash() }
        }
        guests.onPlay = { [weak self] game in self?.followTable(game) }
        guests.onBingo = { [weak self] news in
            self?.celebrate(L(news.full ? "bingo.news_full" : "bingo.news_line", news.name))
        }
        guests.onSong = { [weak self] song in
            self?.showMessage(song.name.map { L("song.message_named", $0, song.text) } ?? L("song.message", song.text))
        }
        guests.onAnnouncement = { [weak self] announcement in self?.announcementArrived(announcement) }
        guests.recap.onReady = { [weak self] in
            if self?.path.last != .recap { self?.showMessage(L("recap.ready_message")) }
        }
        guests.book.onReady = { [weak self] in
            if self?.path.last != .book { self?.showMessage(L("book.ready_message")) }
        }
        guestsChanged()
        // Regia dal telefono e regista di turno: i comandi arrivano dalla coda del server.
        let run: @Sendable (PartyCommand) -> Void = { [weak self] command in
            Task { @MainActor [weak self] in self?.execute(command) }
        }
        guests.hostRemote.setOnCommand(run)
        guests.partyHub.setOnDirectorCommand(run)
        guests.hostStatus = { [weak self] in self?.hostStatus() ?? HostRemote.Status() }
        if UserDefaults.standard.string(forKey: Self.sourceKey) == "library" { restoreLibraryAlbum() }
        networkSaved = UserDefaults.standard.data(forKey: Self.networkFolderKey).flatMap { try? JSONDecoder().decode(NetworkFolder.self, from: $0) }
        if UserDefaults.standard.string(forKey: Self.sourceKey) == "network", let folder = networkSaved { restoreNetworkFolder(folder) }
        if firstLaunch {
            defaults.set(true, forKey: Self.guideKey)
            updateSettings { $0.essential = true }
        }
        if defaults.bool(forKey: Self.guideKey), !settings.alwaysParty { guide = .photos }
        startVenueClock()
        IntentTarget.model = self
        // Festa sempre attiva (locali, uso fisso): parte da sola all'apertura dell'app.
        if settings.alwaysParty {
            // Dopo la ripresa: una festa vecchia di un giorno prima si chiude, poi si riparte.
            Task { @MainActor [weak self] in
                await self?.guests.waitUntilReady()
                self?.startPartyAndPlay()
            }
        }
    }

    /// Impostazioni salvate; usate anche dalla coda del server degli invitati (adattamento delle foto).
    nonisolated static func storedSettings() -> SlideshowSettings {
        UserDefaults.standard.data(forKey: slideshowSettingsKey)
            .flatMap { try? JSONDecoder().decode(SlideshowSettings.self, from: $0) } ?? SlideshowSettings()
    }

    /// Modifica e salva le impostazioni, aggiornando ordine e pausa automatica se necessario.
    func updateSettings(_ change: (inout SlideshowSettings) -> Void) {
        let old = settings
        change(&settings)
        guard settings != old else { return }
        if let data = try? JSONEncoder().encode(settings) { defaults.set(data, forKey: Self.settingsKey) }
        ImageLoader.hdr = settings.hdrPhotos
        if old.shuffle != settings.shuffle { order.reset(count: photos.count, shuffle: settings.shuffle, current: currentIndex) }
        if old.sleepTimerMinutes != settings.sleepTimerMinutes { syncSleepTimer(restart: true) }
        if old.videos != settings.videos { applyCollection(restart: false) }
        if old.ftpServer != settings.ftpServer { syncDevices() }
    }

    func showMessage(_ text: String) {
        message = text
        messageTask?.cancel()
        messageTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard let self, !Task.isCancelled else { return }
            self.message = nil
        }
    }

    #if os(macOS)
    /// La musica accompagna lo slideshow che va avanti, tranne durante i video con l'audio.
    var musicWanted: Bool {
        isPlaying && path.last == .slideshow && !(settings.videoSound && currentPhoto?.isVideo == true)
    }
    #endif

    var currentPhoto: Photo? { photos.indices.contains(currentIndex) ? photos[currentIndex] : nil }

    /// Le foto della raccolta senza i video, per giochi e sfondi.
    var stillPhotos: [Photo] { photos.filter { !$0.isVideo } }

    var upcomingPhoto: Photo? {
        if let fresh = freshPhotos.peek(photos, currentIndex: currentIndex) { return photos[fresh] }
        let from = freshPhotos.peekResume(photos) ?? currentIndex
        return order.peekNext(after: from).flatMap { photos.indices.contains($0) ? photos[$0] : nil }
    }

    var isGoogleConfigured: Bool { google.auth.isConfigured }

    /// Informativa privacy pubblicata (chiave PrivacyPolicyURL di Info.plist); nil finché resta il segnaposto.
    let privacyPolicyURL: String? = {
        guard let url = Bundle.main.object(forInfoDictionaryKey: "PrivacyPolicyURL") as? String,
              url.hasPrefix("https://"), !url.contains("EXAMPLE") else { return nil }
        return url
    }()

    // MARK: - Guida iniziale

    /// Dalle impostazioni: la guida dall'inizio.
    func startGuide() {
        guide = .photos
        path = []
    }

    func guideTo(_ step: GuideStep) {
        if guide != nil { guide = step }
    }

    func guideStartParty() {
        if !guests.active { startGuestParty() }
        guideTo(.qr)
    }

    /// Fine della guida, o saltata: non torna più da sola. `thenPlay`: parte lo slideshow con il QR.
    func finishGuide(thenPlay: Bool = false) {
        defaults.set(false, forKey: Self.guideKey)
        guide = nil
        if thenPlay { startPartyAndPlay() }
    }

    // MARK: - Riproduzione

    func startDemo() {
        cancelGoogle()
        cancelLibraryLoad()
        cancelNetworkLoad()
        defaults.set("demo", forKey: Self.sourceKey)
        show(Self.demoPhotos, label: L("source.demo"), isDemo: true)
        discardGoogleSelection()
        play()
    }

    func play() {
        // Durante la festa lo slideshow parte anche vuoto: mostra il QR in attesa della prima foto.
        guard !photos.isEmpty || guests.active else {
            showMessage(L("message.choose_source"))
            return
        }
        // Foto di Google scelte durante la guida: prima i passi che mancano, poi lo slideshow.
        if guide != nil, path.last == .googleConnect {
            path = []
            return
        }
        isPlaying = true
        if path.last != .slideshow {
            #if os(macOS)
            // Uscendo dallo slideshow si torna alla voce della barra laterale da cui si è partiti.
            path = section == .home ? [.slideshow] : Array(path.prefix(1)) + [.slideshow]
            #else
            path = [.slideshow]
            #endif
        }
        syncSleepTimer(restart: false)
    }

    func pause() {
        isPlaying = false
        syncSleepTimer(restart: false)
    }

    /// Una schermata indietro. Sul Mac `dismiss` nella radice di una voce chiuderebbe la finestra.
    func goBack() {
        if path.last == .slideshow { pause() }
        if !path.isEmpty { path.removeLast() }
    }

    func togglePlayback() {
        isPlaying ? pause() : play()
    }

    /// Le foto appena mandate dagli invitati passano davanti, poi si riprende dal punto lasciato.
    func next() {
        guard !photos.isEmpty else { return }
        if let fresh = freshPhotos.take(photos, currentIndex: currentIndex) {
            currentIndex = fresh
        } else if let resumed = freshPhotos.resume(photos, next: { [order] in order.next(after: $0) }) {
            currentIndex = resumed
        } else {
            currentIndex = order.next(after: currentIndex)
        }
        slideTick += 1
    }

    func previous() {
        guard !photos.isEmpty else { return }
        currentIndex = freshPhotos.takeResume(photos) ?? order.previous(before: currentIndex)
        slideTick += 1
    }

    // MARK: - Google Foto

    func startGoogleConnect() {
        if path.last != .googleConnect { path.append(.googleConnect) }
        guard google.auth.isConfigured else {
            googleState = .failed(L("error.google_not_configured"))
            return
        }
        cancelGoogle()
        googleState = .working(nil)
        let connection = UUID()
        connectionID = connection
        // Una cancellazione ancora in corso ("Disconnetti e cancella") deve finire prima del nuovo collegamento.
        let cleanup = cleanupTask
        googleTask = Task { [weak self, google] in
            await cleanup?.value
            if Task.isCancelled { return }
            do {
                let result = try await google.importFlow.run { [weak self] step in
                    Task { @MainActor [weak self] in
                        self?.applyStep(step, connection: connection)
                    }
                }
                guard let self else { return }
                guard !Task.isCancelled else {
                    // Annullato a selezione appena fatta: la sessione non verrà usata.
                    Self.deleteSession(result.selection.sessionID, google: google)
                    return
                }
                self.applyImport(result)
            } catch {
                guard let self, !Task.isCancelled, !(error is CancellationError) else { return }
                self.googleState = .failed(Self.describe(error))
            }
        }
    }

    /// Salva la nuova selezione (solo identificativi e nomi) e la mostra; chiude la sessione precedente.
    /// Nessuna sospensione: "Disconnetti e cancella" non può inserirsi a metà. Lo stream si accorge da
    /// solo del cambio di sessione.
    private func applyImport(_ result: GoogleImportFlow.Result) {
        cancelLibraryLoad()
        cancelNetworkLoad()
        let previous = google.selections.current()
        google.selections.save(result.selection)
        defaults.set("google", forKey: Self.sourceKey)
        show(result.selection.photos, label: L("source.google", result.selection.items.count), isDemo: false)
        googleState = .complete(result.selection.items.count, expiresAt: result.selection.expiresAt)
        showMessage(result.skipped > 0 ? L("message.google_skipped", result.skipped) : L("message.google_ready"))
        if let previous, previous.sessionID != result.selection.sessionID {
            Self.deleteSession(previous.sessionID, google: google)
        }
    }

    /// Chiude una sessione Picker presso Google, in background e senza attendere l'esito.
    private nonisolated static func deleteSession(_ sessionID: String, google: GoogleServices) {
        Task.detached {
            await google.picker.deleteSession(token: { try await AppModel.requireToken(google.auth) }, sessionID: sessionID)
        }
    }

    /// L'utente è passato a un'altra sorgente: la selezione Google non verrà più usata (il pulsante
    /// Google Foto ne crea sempre una nuova), quindi si cancella e si chiude la sessione presso Google.
    private func discardGoogleSelection() {
        guard let selection = google.selections.current() else { return }
        google.selections.clear()
        Self.deleteSession(selection.sessionID, google: google)
    }

    private nonisolated static func requireToken(_ auth: GoogleAuth) async throws -> String {
        guard let token = try await auth.validAccessToken() else { throw FotoFestaError.sessionExpired }
        return token
    }

    private func applyStep(_ step: ImportStep, connection: UUID) {
        // Dopo un annullamento lo stato non è più "working", o appartiene a un nuovo collegamento:
        // i passi del collegamento annullato vengono ignorati.
        guard connection == connectionID, case .working = googleState else { return }
        googleState = .working(step)
    }

    /// La selezione non è più raggiungibile (sessione scaduta o accesso revocato) ed è già stata tolta
    /// dall'archivio: si torna alle foto demo e si spiega cosa fare.
    private func handleSelectionGone(sessionID: String, reason: GooglePhotosStream.GoneReason) {
        // Nel frattempo è arrivata una selezione nuova: quella persa non è più mostrata.
        guard google.selections.current() == nil else { return }
        if defaults.string(forKey: Self.sourceKey) == "google" { defaults.set("demo", forKey: Self.sourceKey) }
        if showingGooglePhotos { show(Self.demoPhotos, label: L("source.demo"), isDemo: true) }
        showMessage(reason == .accessLost ? L("error.google_session_expired") : L("error.google_selection_gone"))
    }

    private func reconcileLostSelection() {
        guard google.selections.current() == nil, showingGooglePhotos else { return }
        handleSelectionGone(sessionID: "", reason: .selectionExpired)
    }

    private var showingGooglePhotos: Bool {
        basePhotos.contains { if case .google = $0.source { true } else { false } }
    }

    func cancelGoogleConnect() {
        cancelGoogle()
        googleState = .idle
    }

    func disconnectGoogle() {
        let pendingImport = googleTask
        cancelGoogle()
        let wasShowingGoogle = showingGooglePhotos
        if wasShowingGoogle || defaults.string(forKey: Self.sourceKey) == "google" {
            defaults.set("demo", forKey: Self.sourceKey)
        }
        if wasShowingGoogle { show(Self.demoPhotos, label: L("source.demo"), isDemo: true) }
        googleState = .idle
        showMessage(L("message.google_removed"))
        // Sul dispositivo restano solo l'elenco delle foto e le immagini in memoria: spariscono subito.
        let google = self.google
        let selection = google.selections.current()
        google.selections.clear()
        let previousCleanup = cleanupTask
        cleanupTask = Task.detached {
            await ImageLoader.shared.removeAll()
            await google.stream.reset()
            await previousCleanup?.value
            // La sessione si chiude finché il token è valido; subito dopo token cancellati e revocati.
            if let selection {
                await google.picker.deleteSession(token: { try await AppModel.requireToken(google.auth) }, sessionID: selection.sessionID)
            }
            await google.auth.revokeAndDisconnect()
            // Un collegamento annullato può aver rinnovato il token mentre si chiudeva: va cancellato.
            await pendingImport?.value
            await google.auth.disconnect()
        }
    }

    /// Il riferimento resta: "Disconnetti e cancella" aspetta la fine di un'importazione annullata
    /// (attendere un Task già concluso termina subito).
    private func cancelGoogle() {
        googleTask?.cancel()
    }

    // MARK: - Libreria Foto (Foto di iCloud)

    /// Album della libreria in uso, per il segno "In uso".
    var libraryAlbumInUse: String? {
        collectionSource == .library ? defaults.string(forKey: Self.libraryAlbumKey) : nil
    }

    func openLibrary() {
        if path.last != .library { path.append(.library) }
        refreshLibrary()
    }

    /// Rilegge permesso e album, ad esempio tornando dalle Impostazioni.
    func refreshLibrary() {
        libraryAccess = PhotoLibrary.access
        guard libraryAccess == .authorized else {
            libraryAlbums = []
            return
        }
        libraryLoading = true
        libraryTask?.cancel()
        libraryTask = Task { [weak self] in
            let albums = await Task.detached(priority: .userInitiated) { PhotoLibrary.albums() }.value
            guard let self, !Task.isCancelled else { return }
            self.libraryAlbums = albums
            self.libraryLoading = false
        }
    }

    /// La prima volta tvOS chiede all'utente se l'app può vedere le foto.
    func requestLibraryAccess() {
        Task { [weak self] in
            let access = await PhotoLibrary.requestAccess()
            guard let self else { return }
            self.libraryAccess = access
            if access == .authorized { self.refreshLibrary() }
        }
    }

    /// "Usa questo album": diventa la raccolta e si aggiorna da solo quando l'album cambia.
    func useLibraryAlbum(_ album: LibraryAlbum) {
        libraryTask?.cancel()
        // Un aggiornamento dell'album precedente ancora in attesa non deve sostituire quello nuovo.
        libraryReload?.cancel()
        libraryLoading = true
        libraryTask = Task { [weak self] in
            let photos = await Task.detached(priority: .userInitiated) { PhotoLibrary.photos(albumID: album.id) }.value
            guard let self, !Task.isCancelled else { return }
            self.libraryLoading = false
            guard let photos, !photos.isEmpty else {
                self.showMessage(L("library.empty_album"))
                return
            }
            self.cancelGoogle()
            self.cancelNetworkLoad()
            self.defaults.set("library", forKey: Self.sourceKey)
            self.defaults.set(album.id, forKey: Self.libraryAlbumKey)
            self.defaults.set(album.title, forKey: Self.libraryTitleKey)
            self.showLibrary(photos, title: album.title)
            self.discardGoogleSelection()
            self.showMessage(L("message.library_ready"))
            if self.path.last == .library { self.path.removeLast() }
        }
    }

    /// Un album in lettura non serve più: è stata scelta un'altra sorgente.
    private func cancelLibraryLoad() {
        libraryTask?.cancel()
        libraryLoading = false
    }

    /// All'avvio: l'album salvato, se il permesso c'è ancora e l'album esiste.
    private func restoreLibraryAlbum() {
        guard let albumID = defaults.string(forKey: Self.libraryAlbumKey) else { return }
        let title = defaults.string(forKey: Self.libraryTitleKey) ?? L("home.library_title")
        libraryTask = Task { [weak self] in
            var photos: [Photo]?
            if PhotoLibrary.access == .authorized {
                photos = await Task.detached(priority: .userInitiated) { PhotoLibrary.photos(albumID: albumID) }.value
            }
            guard let self, !Task.isCancelled else { return }
            guard let photos, !photos.isEmpty else {
                self.defaults.set("demo", forKey: Self.sourceKey)
                self.showMessage(L("library.unavailable"))
                return
            }
            // Nel frattempo è stata scelta un'altra sorgente: l'album salvato non serve più.
            guard self.defaults.string(forKey: Self.sourceKey) == "library", self.baseIsDemo else { return }
            self.showLibrary(photos, title: title)
        }
    }

    private func showLibrary(_ photos: [Photo], title: String) {
        show(photos, label: L("source.library", photos.count), isDemo: false, source: .library, title: title)
        if libraryWatcher == nil {
            libraryWatcher = PhotoLibraryWatcher { [weak self] in
                Task { @MainActor [weak self] in self?.libraryChanged() }
            }
        }
    }

    /// Foto aggiunte o tolte dall'album (anche dagli altri, negli album condivisi): la raccolta si
    /// aggiorna senza ricominciare. Più cambi ravvicinati si leggono una volta sola.
    private func libraryChanged() {
        guard baseSource == .library, let albumID = defaults.string(forKey: Self.libraryAlbumKey) else { return }
        libraryReload?.cancel()
        libraryReload = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            let photos = await Task.detached(priority: .utility) { PhotoLibrary.photos(albumID: albumID) }.value
            // Nel frattempo l'utente può aver scelto un altro album o un'altra sorgente.
            guard let self, !Task.isCancelled, self.baseSource == .library,
                  self.defaults.string(forKey: Self.libraryAlbumKey) == albumID else { return }
            guard let photos, !photos.isEmpty else {
                // Album svuotato o eliminato: non si continua a mostrare foto che non ci sono più.
                self.defaults.set("demo", forKey: Self.sourceKey)
                self.show(Self.demoPhotos, label: L("source.demo"), isDemo: true)
                self.showMessage(photos == nil ? L("library.album_gone") : L("library.empty_album"))
                return
            }
            guard photos != self.basePhotos else { return }
            self.basePhotos = photos
            self.baseLabel = L("source.library", photos.count)
            self.applyCollection(restart: false)
        }
    }

    // MARK: - Cartelle di rete (DLNA)

    func openNetwork() {
        if path.last != .network { path.append(.network) }
        networkBrowse = nil
        if networkServers.isEmpty, !networkSearching { searchNetwork() }
    }

    /// Cerca i server in multicast: senza l'entitlement di Apple non risponde nessuno e resta
    /// l'indirizzo da scrivere.
    func searchNetwork() {
        networkSearchTask?.cancel()
        networkSearching = true
        networkSearchTask = Task { [weak self, networkMedia] in
            let found = await networkMedia.discover()
            guard let self, !Task.isCancelled else { return }
            self.mergeNetworkServers(found)
            self.networkSearching = false
        }
    }

    /// Server all'indirizzo scritto con il telecomando: se ce n'è uno solo si apre subito.
    func addNetworkAddress(_ text: String) {
        let host = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard LANAddress.isLocal(host) else {
            showMessage(L("network.error_address"))
            return
        }
        networkTask?.cancel()
        networkLoading = true
        networkTask = Task { [weak self, networkMedia] in
            let found = await networkMedia.servers(at: host)
            guard let self, !Task.isCancelled else { return }
            self.networkLoading = false
            guard !found.isEmpty else {
                self.showMessage(L("network.error_not_found", host))
                return
            }
            self.mergeNetworkServers(found)
            if found.count == 1 { self.openNetworkServer(found[0]) }
        }
    }

    private func mergeNetworkServers(_ found: [MediaServer]) {
        var byUDN = Dictionary(networkServers.map { ($0.udn, $0) }, uniquingKeysWith: { first, _ in first })
        for server in found { byUDN[server.udn] = server }
        networkServers = byUDN.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func openNetworkServer(_ server: MediaServer) {
        loadNetworkPage(NetworkBrowse(server: server, trail: [.init(id: NetworkMedia.root, title: server.name)]))
    }

    func openNetworkFolder(_ folder: MediaContainer) {
        guard var browse = networkBrowse else { return }
        browse.trail.append(.init(id: folder.id, title: folder.title))
        loadNetworkPage(browse)
    }

    /// Cartella superiore; dalla cartella principale si torna all'elenco dei server.
    func networkUp() {
        guard var browse = networkBrowse else { return }
        networkTask?.cancel()
        networkLoading = false
        browse.trail.removeLast()
        if browse.trail.isEmpty {
            networkBrowse = nil
        } else {
            loadNetworkPage(browse)
        }
    }

    /// Riapre la cartella in uso, per cambiarla o sceglierne una vicina.
    func openSavedNetworkFolder() {
        guard let folder = networkSaved else { return }
        networkTask?.cancel()
        networkLoading = true
        networkTask = Task { [weak self, networkMedia] in
            let server = await Self.findSavedServer(folder, networkMedia)
            guard let self, !Task.isCancelled else { return }
            self.networkLoading = false
            guard let server else {
                self.showMessage(L("network.unreachable"))
                return
            }
            self.mergeNetworkServers([server])
            var trail = [NetworkBrowse.Crumb(id: NetworkMedia.root, title: server.name)]
            if folder.containerID != NetworkMedia.root { trail.append(.init(id: folder.containerID, title: folder.title)) }
            self.loadNetworkPage(NetworkBrowse(server: server, trail: trail))
        }
    }

    private func loadNetworkPage(_ target: NetworkBrowse) {
        guard let current = target.trail.last else { return }
        networkTask?.cancel()
        networkLoading = true
        networkTask = Task { [weak self, networkMedia] in
            do {
                let page = try await networkMedia.list(target.server, containerID: current.id)
                guard let self, !Task.isCancelled else { return }
                var browse = target
                browse.folders = page.containers
                browse.photosHere = page.files.filter { !$0.mimeType.hasPrefix("video/") }.count
                self.networkBrowse = browse
                self.networkLoading = false
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.networkLoading = false
                self.showMessage(L("network.unreachable"))
            }
        }
    }

    /// "Usa questa cartella": foto e video della cartella e delle sottocartelle diventano la raccolta.
    func useNetworkFolder() {
        guard let browse = networkBrowse, let current = browse.trail.last else { return }
        // La cartella principale prende il nome del server, le altre il proprio.
        let folder = NetworkFolder(udn: browse.server.udn, location: browse.server.location, containerID: current.id, title: current.title)
        networkTask?.cancel()
        networkLoading = true
        showMessage(L("network.indexing"))
        networkTask = Task { [weak self, networkMedia] in
            let photos = try? await networkMedia.scanPhotos(browse.server, containerID: current.id)
            guard let self, !Task.isCancelled else { return }
            self.networkLoading = false
            guard let photos else {
                self.showMessage(L("network.unreachable"))
                return
            }
            guard !photos.isEmpty else {
                self.showMessage(L("network.empty"))
                return
            }
            self.cancelGoogle()
            self.cancelLibraryLoad()
            self.applyNetworkFolder(folder, photos: photos)
            self.discardGoogleSelection()
            self.showMessage(L("message.network_ready"))
            if self.path.last == .network { self.path.removeLast() }
        }
    }

    private func applyNetworkFolder(_ folder: NetworkFolder, photos: [Photo]) {
        defaults.set("network", forKey: Self.sourceKey)
        if let data = try? JSONEncoder().encode(folder) { defaults.set(data, forKey: Self.networkFolderKey) }
        networkSaved = folder
        show(photos, label: L("source.network", photos.count), isDemo: false, source: .network, title: folder.title)
    }

    /// Server della cartella salvata. Quello ricordato in questa sessione può aver cambiato
    /// indirizzo dopo lo standby: se non risponde più si dimentica e si ricerca una volta.
    private nonisolated static func findSavedServer(_ folder: NetworkFolder, _ networkMedia: NetworkMedia) async -> MediaServer? {
        let remembered = await networkMedia.known(folder.udn) != nil
        guard let server = await networkMedia.find(udn: folder.udn, location: folder.location) else { return nil }
        if remembered, (try? await networkMedia.list(server, containerID: NetworkMedia.root)) == nil {
            await networkMedia.forget(folder.udn)
            return await networkMedia.find(udn: folder.udn, location: folder.location)
        }
        return server
    }

    /// All'avvio: la cartella salvata, se il server è acceso (anche con un nuovo indirizzo).
    private func restoreNetworkFolder(_ folder: NetworkFolder) {
        networkTask = Task { [weak self, networkMedia] in
            var photos: [Photo]?
            if let server = await Self.findSavedServer(folder, networkMedia) {
                photos = try? await networkMedia.scanPhotos(server, containerID: folder.containerID)
            }
            guard let self, !Task.isCancelled else { return }
            guard let photos, !photos.isEmpty else {
                self.showMessage(L("network.unavailable"))
                return
            }
            guard self.defaults.string(forKey: Self.sourceKey) == "network", self.baseIsDemo else { return }
            self.show(photos, label: L("source.network", photos.count), isDemo: false, source: .network, title: folder.title)
        }
    }

    private func cancelNetworkLoad() {
        networkTask?.cancel()
        networkLoading = false
    }

    // MARK: - Foto degli invitati

    /// Foto in attesa di approvazione, dalla più vecchia.
    var pendingGuestPhotos: [Photo] {
        guests.photos.filter { !$0.approved }.map(Self.photo(for:))
    }

    var approvedGuestCount: Int { guestPhotos.count }

    func openGuests() {
        if path.last != .guests { path.append(.guests) }
    }

    func startGuestParty() {
        guests.start()
    }

    /// "Avvia la festa" della home: accende la ricezione delle foto e fa partire lo slideshow con il QR
    /// nell'angolo. Con le foto demo lo slideshow mostra il QR grande in attesa della prima foto.
    func startPartyAndPlay() {
        guests.start()
        if !guests.qrInSlideshow { guests.setQRInSlideshow(true) }
        play()
    }

    /// Stato dello schermo per la pagina di regia sul telefono.
    private func hostStatus() -> HostRemote.Status {
        HostRemote.Status(
            slideshow: path.last == .slideshow,
            playing: isPlaying,
            title: currentPhoto?.title,
            photos: photos.count,
            pendingPhotos: guests.photos.filter { !$0.approved }.map { HostRemote.PendingPhoto(id: $0.id, sender: $0.sender) }
        )
    }

    /// Comando della regia dal telefono o del regista di turno.
    private func execute(_ command: PartyCommand) {
        let inSlideshow = path.last == .slideshow
        switch command {
        case .next:
            if inSlideshow { next() } else { play() }
        case .previous: if inSlideshow { previous() }
        case .play: if !inSlideshow || !isPlaying { play() }
        case .pause: if inSlideshow { pause() }
        case let .approvePhoto(id): guests.approve(id)
        case let .rejectPhoto(id): guests.reject(id)
        case let .approveMessage(id): guests.partyHub.approveMessage(id)
        case let .rejectMessage(id): guests.partyHub.removeMessage(id)
        case .approveAll:
            guests.approveAll()
            guests.partyHub.approveAllMessages()
        case let .announce(text): guests.announce(text)
        case .startDirector: startDirector()
        case .startQuiet: startQuiet()
        case .develop: develop()
        case let .songDone(id): guests.songDone(id)
        case let .setBrandName(name): guests.partySetup.setName(name)
        case let .setAccent(color): guests.partySetup.setAccent(color)
        case let .setSchedule(text): guests.partySetup.setSchedule(text)
        case let .setGuestList(text): guests.partySetup.setGuestList(text)
        case let .startTeams(names):
            startTeams(names)
            if guests.teams != nil { showMessage(L("play.title_teams")) }
        case .removeLogo: guests.partySetup.setLogo(nil)
        case let .removeSponsor(id): guests.partySetup.removeSponsor(id)
        case let .setQuiz(text): guests.partySetup.setQuiz(text)
        case let .setTombolaNames(text): guests.partySetup.setTombolaNames(text)
        case let .removeKid(id): guests.partySetup.removeKid(id)
        case let .chapter(title):
            guests.partyHub.chapter(title)
            showMessage(L("message.chapter", title))
        }
        guests.refreshWallAndSetup()
    }

    /// Foto sullo schermo: le reazioni dei telefoni contano per lei, con "Foto che invecchiano" si
    /// contano i passaggi e con "Festa senza tracce" la foto degli invitati appena lasciata si cancella.
    func photoShown(_ photo: Photo?) {
        guests.partyHub.showing(photo?.id)
        let previous = lastShownPhoto
        lastShownPhoto = photo
        if let photo { showCounts[photo.id, default: 0] += 1 }
        // Le luci della festa prendono il colore della foto sullo schermo.
        if settings.partyLights, !devices.config.lights.isEmpty, let photo, !photo.isVideo {
            Task { [devices] in
                if let result = await pixels(of: photo, width: 8, height: 8) { devices.showPhotoColor(PartyShows.average(rgba: result.rgba)) }
            }
        }
        if guests.noTraces, let previous, previous.id != photo?.id {
            if case let .guest(id) = previous.source { guests.reject(id) }
            if case let .guestVideo(id) = previous.source { guests.removeVideo(id) }
        }
    }

    /// Quanto è "invecchiata" la foto: 0 nuova, 1 del tutto ingiallita.
    func photoAge(_ photo: Photo) -> Double {
        guard guests.agingPhotos else { return 0 }
        let shows = (showCounts[photo.id] ?? 1) - 1
        let reactions = guests.partyHub.reactionCount(photo.id)
        return Double(min(max(shows - 2 * reactions, 0), Self.agingSteps)) / Double(Self.agingSteps)
    }

    /// Sviluppo del rullino usa e getta: le foto scattate finora compaiono.
    func develop() {
        guests.develop()
        showMessage(L("message.developed"))
    }

    /// Tre minuti senza telefoni: lo slideshow si ferma su una foto e i telefoni aspettano.
    func startQuiet() {
        guard guests.active else { return }
        guests.startQuiet()
        quietTask?.cancel()
        play()
        pause()
        quietTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(PartyHub.quietTime))
            guard let self, !Task.isCancelled else { return }
            self.guests.stopQuiet()
            if self.path.last == .slideshow, !self.isPlaying { self.play() }
        }
    }

    /// Prova generale: per due minuti otto telefoni finti mandano foto demo, reazioni, dediche e
    /// risposte, così si provano schermo e audio prima della festa. Alla fine si cancella tutto.
    func startRehearsal() {
        guard !guests.active else {
            showMessage(L("message.rehearsal_party"))
            return
        }
        guests.start(rehearsal: true)
        rehearsalTask?.cancel()
        rehearsal = true
        play()
        showMessage(L("message.rehearsal_started"))
        rehearsalTask = Task { [weak self] in
            let names = ["Giulia", "Marco", "Sara", "Luca", "Anna", "Paolo", "Elena", "Davide"]
            let players = names.map { "prova-\($0.lowercased())-telefono" }
            let texts = [L("rehearsal.message_1"), L("rehearsal.message_2"), L("rehearsal.message_3")]
            let pictures = ["demo_coast", "demo_picnic", "demo_mountains", "demo_birthday"]
            let end = Date().addingTimeInterval(Self.rehearsalTime)
            var step = 0
            while Date() < end, !Task.isCancelled {
                guard let self, self.guests.active else { break }
                let guest = step % names.count
                let hub = self.guests.partyHub
                switch step % 4 {
                case 0:
                    if let url = Bundle.main.url(forResource: pictures[(step / 4) % pictures.count], withExtension: "jpg"),
                       let data = try? Data(contentsOf: url) {
                        self.guests.addRehearsalPhoto(data, sender: names[guest])
                    }
                case 1:
                    for offset in 0..<3 {
                        let index = (guest + offset) % names.count
                        _ = hub.react(player: players[index], index: Int.random(in: 0..<PartyHub.Reaction.allCases.count), name: names[index])
                    }
                case 2:
                    _ = hub.message(player: players[guest], text: texts[step % texts.count], name: names[guest])
                default:
                    if let question = self.guests.phoneGame.current(), question.open, !question.choices.isEmpty {
                        _ = self.guests.phoneGame.answer(round: question.round, choice: Int.random(in: 0..<question.choices.count), player: players[guest], name: names[guest])
                    }
                }
                step += 1
                try? await Task.sleep(for: .milliseconds(Int.random(in: 2_000...4_500)))
            }
            guard let self, !Task.isCancelled else { return }
            if self.guests.active { self.endGuestParty() }
            self.rehearsal = false
            self.showMessage(L("message.rehearsal_done"))
        }
    }

    // MARK: - Spettacoli sullo schermo

    /// Titolo della festa (dal modello scelto) per sigla, TG, titoli di coda e Televideo.
    var partyTitle: String { Self.partyTitle(for: settings.template) }

    nonisolated static func partyTitle(for template: PartyTemplate) -> String {
        switch template {
        case .none: L("template.title_none")
        case .birthday: L("template.title_birthday")
        case .wedding: L("template.title_wedding")
        case .newYear: L("template.title_new_year")
        case .graduation: L("template.title_graduation")
        case .kids: L("template.title_kids")
        case .reunion: L("template.title_reunion")
        case .christmas: L("template.title_christmas")
        case .halloween: L("template.title_halloween")
        }
    }

    /// Battute a tema per i fumetti; vuoto senza un tema.
    nonisolated static func balloons(for template: PartyTemplate) -> String {
        switch template {
        case .none: ""
        case .birthday: L("souvenir.balloons_birthday")
        case .wedding: L("souvenir.balloons_wedding")
        case .newYear: L("souvenir.balloons_new_year")
        case .graduation: L("souvenir.balloons_graduation")
        case .kids: L("souvenir.balloons_kids")
        case .reunion: L("souvenir.balloons_reunion")
        case .christmas: L("souvenir.balloons_christmas")
        case .halloween: L("souvenir.balloons_halloween")
        }
    }

    /// Titoli di copertina e fotolibro, a tema se c'è un tema.
    nonisolated static func headlines(for template: PartyTemplate) -> String {
        switch template {
        case .none: L("souvenir.headlines")
        case .birthday: L("souvenir.headlines_birthday")
        case .wedding: L("souvenir.headlines_wedding")
        case .newYear: L("souvenir.headlines_new_year")
        case .graduation: L("souvenir.headlines_graduation")
        case .kids: L("souvenir.headlines_kids")
        case .reunion: L("souvenir.headlines_reunion")
        case .christmas: L("souvenir.headlines_christmas")
        case .halloween: L("souvenir.headlines_halloween")
        }
    }

    /// Modello di festa: applica titolo, transizione, disposizione, filtro ed effetti.
    func applyTemplate(_ template: PartyTemplate) {
        updateSettings { $0 = template.apply(to: $0) }
    }

    /// La festa in numeri.
    func partyStats() -> PartyShows.Stats {
        PartyShows.stats(
            photos: photos,
            messages: guests.messages.count,
            reactionsByPhoto: guests.partyHub.allReactionCounts(),
            reactionsByKind: guests.partyHub.reactionTotals(),
            coins: guests.partyPlay.leaderboard(limit: Int.max).reduce(0) { $0 + $1.coins }
        )
    }

    /// Titoli di coda: fotografi, dediche, campioni dei giochi e gli altri invitati.
    func credits() -> [PartyShows.CreditSection] {
        PartyShows.credits(
            photoSenders: guestPhotos.map(\.sender),
            messageNames: guests.messages.map(\.name),
            champions: guests.phoneGame.leaderboard(limit: 3).map(\.name) + guests.partyPlay.leaderboard(limit: 3).map(\.name),
            participants: lotteryCandidates()
        )
    }

    // MARK: - Giochi con i telefoni

    /// Foto del gioco in corso: da rifare in "Ricrea la foto", da commentare in "Didascalia vincente".
    private(set) var playPhoto: Photo?
    /// Monete per chi vince una scommessa.
    static let betCoins = 3

    /// Nuovo gioco `kind` con i testi tradotti; false (con un messaggio) se mancano invitati con il nome.
    @discardableResult
    func startPlay(_ kind: PartyPlay.Kind) -> Bool {
        guard kind == .timeline else { return startPlay(kind, askGuest: false) }
        // Le date si leggono dai file: con tante foto ci vuole un momento.
        Task { _ = startPlay(kind, askGuest: false, dated: await datedPhotos()) }
        return true
    }

    /// I giochi fatti stasera, dal più lontano: il gioco a sorpresa ne propone uno nuovo.
    @ObservationIgnored private var playedKinds: [PartyPlay.Kind] = []

    /// Gioco a sorpresa: il primo che si può fare con gli invitati e le foto che ci sono.
    func startSurprise() {
        Task {
            let dated = await datedPhotos()
            let kinds = PartyPlay.surprises(played: playedKinds)
            if !kinds.contains(where: { startPlay($0, askGuest: false, dated: dated, quiet: true) }) { showMessage(L("play.need_names")) }
        }
    }

    /// Foto della raccolta con la data, come le vuole "Prima o dopo?": una parte a caso, se sono tante.
    private func datedPhotos() async -> [String] {
        let stills = Array(stillPhotos.shuffled().prefix(150))
        return await Task.detached(priority: .userInitiated) { PhotoDates.read(stills) }.value
    }

    /// Foto della raccolta con quegli identificativi, per i giochi che le mostrano.
    func collectionPhotos(_ ids: [String]) -> [Photo?] {
        let wanted = Set(ids)
        let found = Dictionary(photos.lazy.filter { wanted.contains($0.id) }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.map { found[$0] }
    }

    /// - Parameters:
    ///   - dated: le foto con la data, per "Prima o dopo?".
    ///   - quiet: se il gioco non può partire si prova con un altro, senza messaggi.
    func startPlay(_ kind: PartyPlay.Kind, askGuest: Bool, dated: [String] = [], quiet: Bool = false) -> Bool {
        func refuse(_ message: String) -> Bool {
            if !quiet { showMessage(message) }
            return false
        }
        let stills = stillPhotos
        let neededPhotos = switch kind {
        case .merchant: PartyPlay.minMerchantPhotos
        case .talk, .comic: 3
        case .clue: PartyPlay.minCluePhotos
        case .recreate, .caption: 1
        case .dub: photos.isEmpty ? 1 : 0
        case .closest: askGuest ? 1 : 0
        default: 0
        }
        guard stills.count >= neededPhotos else { return refuse(L("games.need_photos", neededPhotos)) }
        if kind == .timeline, !PartyPlay.canOrder(dated) { return refuse(L("timeline.no_dates")) }
        func texts(_ list: String) -> [String] {
            list.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.shuffled()
        }
        let prompt: String
        var pool: [String] = []
        var more: [String] = []
        switch kind {
        case .drawGuess: prompt = L("play.prompt_draw_guess"); pool = texts(L("play.words"))
        case .drawingWall: prompt = guests.partyPlay.fresh(kind, from: texts(L("play.wall_themes"))) ?? ""
        case .story: prompt = L("play.prompt_story"); pool = texts(L("play.story_starts"))
        case .whisper: prompt = L("play.prompt_whisper"); pool = texts(L("play.whisper_phrases"))
        case .compliments: prompt = L("play.prompt_compliments")
        case .missions: prompt = L("play.prompt_missions"); pool = texts(L("play.missions"))
        case .paparazzi: prompt = L("play.prompt_paparazzi")
        case .sameMoment: prompt = L("play.prompt_moment")
        case .recreate:
            guard let original = stills.randomElement() else { return false }
            playPhoto = original
            prompt = L("play.prompt_recreate")
            pool = [original.id]
        case .mole: prompt = L("play.prompt_mole"); pool = texts(L("play.mole_missions"))
        case .capsule: prompt = L("play.prompt_capsule")
        case .caption:
            guard let photo = captionCandidate() else { return false }
            playPhoto = photo
            prompt = L("play.prompt_caption")
            pool = [photo.id]
        case .truths: prompt = L("play.prompt_truths")
        case .potato: prompt = L("play.prompt_potato"); pool = texts(L("play.forfeits"))
        case .likely: prompt = L("play.prompt_likely"); pool = texts(L("play.likely_questions"))
        case .cities:
            prompt = L("play.prompt_cities")
            // Le categorie restano nel loro ordine: è quello della tabella.
            pool = L("play.cities_categories").components(separatedBy: "|")
            more = texts(L("play.cities_letters"))
        case .mime: prompt = L("play.prompt_mime"); pool = texts(L("play.mime_words"))
        case .dare:
            let adult = adultDares && adultDaresAllowed
            prompt = L("play.prompt_dare")
            pool = texts(adult ? L("play.truths_adult") : L("play.truths_all"))
            more = texts(adult ? L("play.dares_adult") : L("play.dares_all"))
        case .rather: prompt = L("play.prompt_rather"); pool = texts(L("play.rather_pairs"))
        case .closest:
            playPhoto = nil
            if askGuest {
                playPhoto = stills.randomElement()
                prompt = L("play.prompt_closest_ask")
            } else {
                prompt = L("play.prompt_closest")
                pool = (partyFacts() + texts(L("play.closest_facts"))).shuffled()
            }
        case .know: prompt = L("play.prompt_know"); pool = texts(L("play.know_questions"))
        case .dictionary: prompt = L("play.prompt_dictionary"); pool = texts(L("play.dictionary_words"))
        case .taboo: prompt = L("play.prompt_taboo"); pool = texts(L("play.taboo_cards"))
        case .wolves: prompt = L("play.prompt_wolves")
        case .sequence: prompt = L("play.prompt_sequence")
        case .merchant:
            prompt = L("play.prompt_merchant")
            more = stills.shuffled().map(\.id)
        case .talk:
            prompt = L("play.prompt_talk")
            pool = texts(L("play.talk_titles"))
            more = stills.shuffled().map(\.id)
        case .timeline:
            prompt = L("play.prompt_timeline")
            more = dated
        case .clue:
            prompt = L("play.prompt_clue")
            more = stills.shuffled().map(\.id)
        case .comic:
            prompt = L("play.prompt_comic")
            pool = texts(L("play.comic_lines"))
            // La battuta resta sotto all'ultima foto: meglio una che non ne ha ancora una.
            let three = stills.shuffled().prefix(3).map(\.id)
            more = three.filter { guests.partyPlay.caption($0) != nil } + three.filter { guests.partyPlay.caption($0) == nil }
        case .dub:
            let chosen = dubCandidate()
            prompt = L(chosen?.isVideo == false ? "play.prompt_dub_photo" : "play.prompt_dub")
            pool = texts(L("play.dub_scenes"))
            more = chosen.map { [$0.id] } ?? []
        }
        guard guests.partyPlay.start(kind, prompt: prompt, pool: pool, more: more) != nil else {
            let people = guests.partyHub.participants()
            let needed = PartyPlay.needed(kind)
            if needed > 1 { return refuse(L("play.need_many", needed)) }
            if kind == .potato || kind == .mime { return refuse(L("play.need_open")) }
            return refuse([.compliments, .likely, .dare, .know].contains(kind) && !people.isEmpty ? L("play.need_two") : L("play.need_names"))
        }
        playedKinds.removeAll { $0 == kind }
        playedKinds.append(kind)
        guests.refreshPlay()
        if path.last != .play { path.append(.play) }
        return true
    }

    /// Domande sulla festa stessa per "Chi ci va più vicino?": solo quando il numero non si conta a occhio.
    private func partyFacts() -> [String] {
        [("closest.party_photos", guestPhotos.count), ("closest.party_guests", guests.partyHub.participants().count)]
            .filter { $0.1 >= 5 }.map { "\(L($0.0))=\($0.1)" }
    }

    /// "Chi ci va più vicino?": la domanda la scrive un invitato, guardando la foto sulla TV.
    func askGuest() { _ = startPlay(.closest, askGuest: true) }

    /// "Quanto mi conosci?": si fa indovinare qualcun altro.
    func changePerson() {
        guests.partyPlay.changePerson()
        startPlay(.know)
    }

    @ObservationIgnored private var toldPhase = ""

    /// Giochi che vanno avanti da soli: la fanfara quando finiscono e, in "Lupi e villaggio", la voce che racconta.
    private func followTable(_ game: PartyPlay.State) {
        let village: WolvesState?
        var merchant: MerchantState?
        let over: Bool
        switch game.table {
        case let .wolves(state):
            village = state
            over = state.phase == .over
        case let .sequence(state):
            village = nil
            over = !state.winners.isEmpty
        case .taboo:
            village = nil
            over = game.revealed
        case let .merchant(state):
            village = nil
            merchant = state
            over = state.phase == .over
        case let .stage(state):
            village = nil
            over = state.average != nil
        case let .timeline(state):
            village = nil
            over = state.phase == .over && !state.scores.isEmpty
        default: return
        }
        let auction = merchant.map { "\($0.lot ?? -1) \($0.sold) \($0.lastOut ?? -1)" } ?? ""
        let phase = "\(game.round) \(over) \(village.map { "\($0.phase) \($0.night)" } ?? "") \(auction)"
        guard phase != toldPhase else { return }
        toldPhase = phase
        let story = village?.story ?? merchant.flatMap { merchantCall($0) }
        guard over || story != nil else { return }
        // Dopo che la schermata è cambiata: un gioco lasciato indietro non parla sopra allo slideshow.
        Task { [weak self] in
            guard let self, self.path.last == .play else { return }
            if over { PartySynth.playFanfare() }
            guard let story, self.gameVoice else { return }
            if over { try? await Task.sleep(for: .seconds(1.2)) }
            guard self.gameVoice, self.path.last == .play else { return }
            self.speaker.speak(story)
        }
    }

    /// Il mercante grida la carta all'asta, chi se la prende e le ultime che escono; le prime escono troppo in fretta.
    private func merchantCall(_ state: MerchantState) -> String? {
        if state.phase == .sale, let lot = state.lot {
            guard state.sold else { return L("merchant.lot", lot + 1) }
            return state.bidder.map { L("merchant.sold", $0, state.bid) } ?? L("merchant.unsold")
        }
        guard let out = state.lastOut else { return L("merchant.draw") }
        let card = state.cards[out]
        if card.prize == nil, state.cards.filter({ !$0.out && $0.prize == nil }).count > 7 { return nil }
        let owner = card.owners.isEmpty ? L("merchant.bank") : card.owners.joined(separator: ", ")
        return L(card.prize != nil ? "merchant.finalist" : "merchant.out", out + 1, owner)
    }

    /// Qualcuno ha indovinato: si festeggia.
    private func someoneRight(_ table: TableState?) -> Bool {
        switch table {
        case let .choice(state): state.options.contains { $0.right && !$0.voters.isEmpty }
        case let .number(state): !state.ranking.isEmpty
        case let .clue(state): state.right.map { !state.voters[$0].isEmpty } ?? false
        case let .comic(state): state.best != nil
        default: false
        }
    }

    @ObservationIgnored private var dubbed: String?

    /// Da doppiare: meglio un video degli invitati, poi uno qualunque; senza video si dà voce a una foto.
    private func dubCandidate() -> Photo? {
        let others = photos.filter { $0.id != dubbed }
        let all = others.isEmpty ? photos : others
        let sent = all.filter { if case .guestVideo = $0.source { return true } else { return false } }
        let chosen = sent.randomElement() ?? all.filter(\.isVideo).randomElement() ?? all.randomElement()
        dubbed = chosen?.id
        return chosen
    }

    /// Una foto degli invitati ancora senza didascalia, se c'è; altrimenti una qualunque.
    private func captionCandidate() -> Photo? {
        let fresh = stillPhotos.filter { guests.partyPlay.caption($0.id) == nil && $0.id != playPhoto?.id }
        let sent = fresh.filter { if case .guest = $0.source { return true } else { return false } }
        return sent.randomElement() ?? fresh.randomElement() ?? stillPhotos.randomElement()
    }

    func playReveal() {
        guests.partyPlay.reveal()
        guests.refreshPlay()
        guard let game = guests.play else { return }
        if game.best != nil || game.passed == true || (game.kind == .likely && !game.votes.isEmpty) || game.sheets.contains(where: { $0.points > 0 }) || someoneRight(game.table) {
            PartySynth.playFanfare()
        }
    }

    /// "Obbligo o verità": livello per adulti, spento a ogni avvio e mai nelle feste dei bambini.
    private(set) var adultDares = false
    var adultDaresAllowed: Bool { settings.template != .kids }

    func toggleAdultDares() {
        adultDares.toggle()
        startPlay(.dare)
    }

    /// "Obbligo o verità" scelto dalla TV, per chi non ha il telefono in mano.
    func chooseDare(_ dare: Bool) {
        guests.partyPlay.chooseDare(dare)
        guests.refreshPlay()
    }

    /// Giochi a tempo: la TV controlla più volte al secondo se la patata scoppia o se il tempo è finito.
    func playTick() {
        guests.partyPlay.tick()
        guests.refreshPlay()
    }

    /// Didascalia vincente della foto, da mostrare sotto la foto finché dura la festa.
    func photoCaption(_ photo: Photo) -> PartyPlay.Caption? {
        guests.active ? guests.partyPlay.caption(photo.id) : nil
    }

    // MARK: - Bingo e sfida a squadre

    func startBingo() {
        guard guests.active else { return }
        _ = guests.partyPlay.bingo.start(L("bingo.things").components(separatedBy: "|"))
        guests.refreshPlay()
    }

    func finishBingo() {
        guests.partyPlay.bingo.finish()
        guests.refreshPlay()
    }

    /// Voce che chiama i numeri della tombola e racconta "Lupi e villaggio".
    private(set) var gameVoice = true
    @ObservationIgnored private var lastTombolaDraw = Date.distantPast
    /// Vincita già letta insieme al numero: l'annuncio non la ripete.
    @ObservationIgnored private(set) var tombolaNews: String?

    func startTombola() {
        guard guests.active else { return }
        guests.partyPlay.tombola.start()
        guests.refreshPlay()
    }

    func toggleGameVoice() {
        gameVoice.toggle()
        if !gameVoice { speaker.stop() }
    }

    /// Estrae un numero, lo chiama ad alta voce e festeggia chi vince.
    func drawTombola() {
        // Il tasto tenuto premuto non svuota il sacchetto.
        guard Date().timeIntervalSince(lastTombolaDraw) >= 1.2 else { return }
        guard let draw = guests.partyPlay.drawTombola() else {
            if guests.partyPlay.tombola.state()?.players == 0 { showMessage(L("tombola.empty")) }
            return
        }
        lastTombolaDraw = Date()
        guests.refreshPlay()
        let call = tombolaCall(draw.number)
        guard let win = draw.win else {
            if gameVoice { hearTombola(call) }
            return
        }
        let news = L("tombola.news", win.prize.title, win.names.joined(separator: ", "))
        if gameVoice {
            tombolaNews = news
            // La voce aspetta che la fanfara finisca.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(1.2))
                guard let self, self.gameVoice else { return }
                self.speaker.speak(call.spoken, language: call.voice, then: news)
            }
        }
        celebrate(news)
    }

    /// Come si chiama un numero adesso: con la descrizione scritta per la festa, o nel modo scelto.
    func tombolaCall(_ number: Int) -> TombolaCalls.Call {
        TombolaCalls.call(number, settings: guests.setup.tombola, tradition: L("tombola.calls"), meanings: L("tombola.meanings"))
    }

    /// Modo di chiamare i numeri: se la voce è accesa se ne sente subito uno.
    func setTombolaStyle(_ style: TombolaCalls.Style) {
        guests.partySetup.setTombolaStyle(style)
        guests.refreshWallAndSetup()
        // Il 22 ha un nome in tutti i modi.
        if gameVoice { hearTombola(TombolaCalls.call(22, settings: TombolaCalls.Settings(style: style), tradition: L("tombola.calls"))) }
    }

    func setTombolaCustom(_ on: Bool) {
        guests.partySetup.setTombolaCustom(on)
        guests.refreshWallAndSetup()
    }

    func setTombolaName(_ number: Int, _ name: String?) {
        guests.partySetup.setTombolaName(number, name)
        guests.refreshWallAndSetup()
    }

    func clearTombolaNames() {
        guests.partySetup.setTombolaNames(nil)
        guests.refreshWallAndSetup()
    }

    /// Legge un numero come lo chiamerà la tombola.
    func hearTombola(_ call: TombolaCalls.Call) { speaker.speak(call.spoken, language: call.voice) }

    /// Nuova sfida tra le squadre `names`, scelte sulla TV o scritte nella regia.
    func startTeams(_ names: [String]) {
        guard guests.active, guests.partyPlay.teams.start(names) else { return }
        guests.refreshPlay()
    }

    func addTeamPoint(_ index: Int) {
        guests.partyPlay.teams.addToTeam(index, 1)
        guests.refreshPlay()
    }

    func finishTeams() {
        guests.partyPlay.teams.finish()
        guests.refreshPlay()
        guard let leaders = guests.teams?.leaders, leaders.count == 1 else { return }
        celebrate(L("teams.winner", leaders[0].name))
    }

    func stopTeams() {
        guests.partyPlay.teams.stop()
        guests.refreshPlay()
    }

    /// Fanfara e annuncio, sullo slideshow e sui telefoni; nelle altre schermate un messaggio in basso.
    private func celebrate(_ text: String) {
        PartySynth.playFanfare()
        if settings.partyLights { devices.flash() }
        guests.announce(text)
        if path.last != .slideshow { showMessage(text) }
    }

    func playVoting() {
        guests.partyPlay.startVoting()
        guests.refreshPlay()
    }

    /// Stesso gioco, nuovo turno (nuova parola, nuova talpa, nuova star).
    func playAgain() {
        guard let kind = guests.play?.kind else { return }
        startPlay(kind)
    }

    func stopPlay() {
        // Il narratore non continua a raccontare sopra allo slideshow.
        if [.wolves, .merchant].contains(guests.play?.kind) { speaker.stop() }
        guests.partyPlay.stop()
        guests.refreshPlay()
    }

    /// Foto degli invitati arrivate nel gioco in corso (missioni, paparazzi, stesso istante, ricrea).
    func playPhotos(round: String) -> [Photo] {
        let byID = Dictionary(guestPhotos.compactMap { photo -> (String, Photo)? in
            if case let .guest(id) = photo.source { return (id, photo) }
            return nil
        }, uniquingKeysWith: { first, _ in first })
        return guests.partyPlay.taggedPhotos(round: round).compactMap { byID[$0] }
    }

    /// Didascalia della foto nello slideshow se è nata da un gioco ("Missione: un brindisi").
    func photoTag(_ photo: Photo) -> String? {
        guard case let .guest(id) = photo.source, let tag = guests.partyPlay.tag(id) else { return nil }
        switch tag.kind {
        case .missions: return tag.text.map { L("tag.mission", $0) }
        case .paparazzi: return tag.text.map { L("tag.paparazzi", $0) }
        case .sameMoment: return L("tag.moment")
        case .recreate: return L("tag.recreate")
        default: return nil
        }
    }

    /// Caccia al QR: il codice compare per trenta secondi sullo schermo.
    func startTreasure() {
        guard guests.active else { return }
        guests.partyPlay.startTreasure()
        guests.refreshPlay()
    }

    /// Indirizzo del QR della caccia in corso.
    var treasureURL: String? {
        guard let token = guests.treasure, let url = guests.url else { return nil }
        return url + "&t=" + token
    }

    func setLights(_ lights: PartyPlay.Lights?) {
        guests.partyPlay.setLights(lights)
        guests.refreshPlay()
    }

    /// Scommessa decisa: chi ha scelto `choice` vince tre monete. Restituisce quanti hanno vinto.
    func settleBet(_ choice: Int) -> Int {
        let winners = guests.phoneGame.voters(choice)
        for player in winners { guests.partyPlay.award(player, amount: Self.betCoins) }
        guests.phoneGame.stop()
        guests.refreshPlay()
        return winners.count
    }

    /// Roulette dei brindisi: il nome estratto compare anche sui telefoni come annuncio.
    func announceToast(_ name: String) {
        guests.announce(L("toast.winner", name))
    }

    /// Regista per due minuti: un invitato con il nome dirige lo slideshow dal suo telefono.
    func startDirector() {
        guard let director = guests.startDirector() else {
            showMessage(L("message.director_none"))
            return
        }
        play()
        showMessage(L("message.director_started", director.name))
    }

    /// Perché il video ricordo adesso non si può fare; nil se si può.
    var recapObstacle: String? {
        if !guests.active { return L("recap.need_party") }
        if guests.noTraces { return L("recap.no_traces") }
        if !guests.developed { return L("recap.undeveloped") }
        if guests.photos.filter(\.approved).count < RecapPlan.minPhotos { return L("recap.need_photos", RecapPlan.minPhotos) }
        return nil
    }

    /// Monta il video ricordo con le foto approvate, le dediche e i nomi di questo momento.
    func createRecap(length: RecapPlan.Length, music: Bool, still: Bool) {
        guard recapObstacle == nil else { return }
        let shots = guests.photos.filter(\.approved)
        let reactions = guests.partyHub.allReactionCounts()
        let names = lotteryCandidates()
        let scenes = RecapPlan.scenes(
            photos: shots.map { RecapPlan.Photo(id: $0.id, sender: $0.sender, receivedAt: $0.receivedAt, reactions: reactions[Self.photo(for: $0).id] ?? 0) },
            quotes: guests.partyHub.approvedMessages().map { RecapPlan.Quote(id: $0.id, text: $0.text, name: $0.name) },
            names: names,
            length: length,
            skipped: guests.skippedPhotos
        )
        let name = guests.setup.brand.name
        let store = guests.store
        guests.recap.start(RecapRequest(
            scenes: scenes,
            title: name.isEmpty ? Self.partyTitle(for: settings.template) : name,
            subtitle: Date().formatted(date: .long, time: .omitted),
            thanks: L("recap.thanks"),
            numbers: ([LP("recap.photos", shots.count)] + (names.isEmpty ? [] : [LP("recap.guests", names.count)])).joined(separator: " · "),
            music: music,
            still: still,
            read: { store.read($0) }
        ))
    }

    /// Perché adesso non si può fare né il fumetto né la copertina; nil se si può.
    var souvenirObstacle: String? {
        if !guests.active { return L("souvenir.need_party") }
        if guests.noTraces { return L("souvenir.no_traces") }
        if !guests.developed { return L("recap.undeveloped") }
        if !guests.photos.contains(where: \.approved) { return L("souvenir.need_photo") }
        return nil
    }

    /// Una versione nuova del fumetto o della copertina, con altre foto e altre battute.
    func createSouvenir(_ kind: SouvenirPlan.Kind) {
        guard souvenirObstacle == nil else { return }
        let shots = guests.photos.filter(\.approved)
        guard shots.count >= SouvenirPlan.minimum(kind) else {
            showMessage(L("recap.need_photos", SouvenirPlan.minimum(kind)))
            return
        }
        let reactions = guests.partyHub.allReactionCounts()
        let photos = shots.map { shot -> SouvenirPlan.Photo in
            let id = Self.photo(for: shot).id
            return SouvenirPlan.Photo(id: shot.id, sender: shot.sender, receivedAt: shot.receivedAt, reactions: reactions[id] ?? 0,
                                      caption: guests.partyPlay.caption(id)?.text)
        }
        func pool(_ key: String) -> [String] { L(key).components(separatedBy: "|") }
        let template = settings.template
        let themed = template != .none
        let colors = template.theme.colors
        var random = SystemRandomNumberGenerator()
        let name = guests.setup.brand.name
        let title = name.isEmpty ? Self.partyTitle(for: settings.template) : name
        let date = Date().formatted(date: .long, time: .omitted)
        let page: SouvenirPage
        switch kind {
        case .comic:
            // Con un tema le sue battute sono la maggioranza, non le uniche.
            let general = pool("souvenir.balloons")
            let lines = themed ? Self.balloons(for: template).components(separatedBy: "|") + general.shuffled().prefix(3) : general
            let panels = SouvenirPlan.comic(photos: photos, lines: lines, narrations: pool("souvenir.narrations"),
                                            skipped: guests.skippedPhotos, using: &random)
            page = .comic(SouvenirPage.Comic(title: title, issue: L("souvenir.issue", date), panels: panels,
                                             paint: themed ? colors[0] : 0xFFD83D, dots: themed ? colors[1] : 0xFF8A3D))
        case .cover:
            guard let photo = SouvenirPlan.cover(photos: photos, previous: guests.souvenir.coverPhoto, skipped: guests.skippedPhotos, using: &random) else { return }
            let sender = (photo.sender ?? "").trimmingCharacters(in: .whitespaces)
            // La didascalia votata da tutti è il titolo migliore.
            let headline = photo.caption ?? Self.headlines(for: template).components(separatedBy: "|").randomElement() ?? title
            page = .cover(SouvenirPage.Cover(
                title: title,
                issue: L("souvenir.issue", date),
                masthead: L("souvenir.masthead"),
                headline: headline,
                lines: SouvenirPlan.coverLines(named: pool("souvenir.named"), plain: pool("souvenir.plain"), names: lotteryCandidates(), using: &random),
                price: L("souvenir.price"),
                credit: sender.isEmpty ? nil : L("souvenir.credit", sender),
                photoID: photo.id,
                ink: (themed ? colors : SouvenirPage.inks).randomElement() ?? 0xFFFFFF
            ))
        }
        let store = guests.store
        guests.souvenir.start(page) { store.read($0) }
    }

    /// Perché adesso non si può fare il fotolibro; nil se si può.
    var bookObstacle: String? {
        if let obstacle = souvenirObstacle { return obstacle }
        return bookPhotos().count < BookPlan.minPhotos ? L("recap.need_photos", BookPlan.minPhotos) : nil
    }

    /// Senza le mosse e le doppie, se ne restano abbastanza.
    private func bookPhotos() -> [GuestPhoto] {
        let shots = guests.photos.filter(\.approved)
        let good = shots.filter { !guests.skippedPhotos.contains($0.id) }
        return good.count >= BookPlan.minPhotos ? good : shots
    }

    /// Impagina il fotolibro con le foto approvate, le dediche e i nomi di questo momento.
    func createBook() {
        guard bookObstacle == nil else { return }
        let shots = bookPhotos()
        let reactions = guests.partyHub.allReactionCounts()
        let names = lotteryCandidates()
        let template = settings.template
        let brand = guests.setup.brand
        let title = brand.name.isEmpty ? Self.partyTitle(for: template) : brand.name
        let accent = brand.accent.flatMap { PartySetup.validColor($0) ? UInt32($0.dropFirst(), radix: 16) : nil }
        let photos = shots.map { shot -> BookPlan.Photo in
            let id = Self.photo(for: shot).id
            return BookPlan.Photo(id: shot.id, sender: shot.sender, receivedAt: shot.receivedAt, reactions: reactions[id] ?? 0,
                                  caption: guests.partyPlay.caption(id)?.text)
        }
        let store = guests.store
        guests.book.start(BookRequest(
            photos: photos,
            quotes: guests.partyHub.approvedMessages().suffix(BookPlan.maxQuotes).map { BookPlan.Quote(id: $0.id, text: $0.text, name: $0.name) },
            words: BookArtist.Words(
                title: title,
                headline: Self.headlines(for: template).components(separatedBy: "|").randomElement() ?? title,
                date: Date().formatted(date: .long, time: .omitted),
                kicker: L("book.kicker"),
                quotes: L("book.quotes"),
                signatures: L("book.signatures"),
                thanks: L("recap.thanks"),
                names: names,
                numbers: ([LP("recap.photos", shots.count)] + (names.isEmpty ? [] : [LP("recap.guests", names.count)])).joined(separator: " · "),
                colors: [accent ?? template.theme.colors[0]] + template.theme.colors.dropFirst(),
                symbols: template.theme.symbols
            ),
            read: { store.read($0) }
        ))
    }

    /// Chi può vincere all'estrazione: nomi scritti con foto, giochi, reazioni e dediche.
    func lotteryCandidates() -> [String] {
        PrizeDraw.candidates(
            guests.partyHub.participants().map(\.name),
            guests.phoneGame.names(),
            guests.photos.filter(\.approved).sorted { $0.receivedAt < $1.receivedAt }.map(\.sender)
        )
    }

    func endGuestParty() {
        quietTask?.cancel()
        // Chiusa a mano durante la prova: i telefoni finti non devono finire nella festa vera di dopo.
        rehearsalTask?.cancel()
        rehearsal = false
        showCounts = [:]
        // Le stampe in attesa sono di foto che stanno per sparire.
        photoPrints.clear()
        receiptPrints.clear()
        // Con lo storico l'avviso arriva quando la festa è davvero al sicuro.
        let keeping = guests.keepsHistory
        guests.end()
        freshPhotos.clear()
        knownGuestIDs = nil
        if !keeping { showMessage(L("message.guests_ended")) }
    }

    // MARK: - Calendario a sorpresa

    /// Da dove si pescano le sorprese: la raccolta scelta, senza le foto degli invitati.
    var calendarCollection: [Photo] { settings.videos ? basePhotos : basePhotos.filter { !$0.isVideo } }

    /// La raccolta scelta sono ancora le foto demo.
    var collectionIsDemo: Bool { baseIsDemo }

    /// Crea il calendario e passa a prepararne le caselle, o salva nome e data di quello che c'è.
    func planCalendar(occasion: CalendarOccasion, title: String, lastDay: CalendarDay, boxes: Int, theme: CalendarTheme?) {
        let isNew = calendar.calendar == nil
        calendar.plan(occasion: occasion, title: title, lastDay: lastDay, boxes: boxes, theme: theme)
        if isNew { path.append(.calendarEdit) } else { goBack() }
    }

    func deleteCalendar() {
        calendar.delete()
        guard let index = path.firstIndex(of: .calendar) else { return }
        #if os(macOS)
        // Nella barra laterale il calendario resta: si può crearne un altro.
        path = Array(path.prefix(through: index))
        #else
        path = Array(path.prefix(upTo: index))
        #endif
    }

    /// Slideshow delle foto di una festa passata, come una qualsiasi altra raccolta.
    func playPastParty(_ party: PastParty) {
        guard !party.shots.isEmpty else { return }
        cancelGoogle()
        cancelLibraryLoad()
        cancelNetworkLoad()
        show(party.photos, label: party.displayName, isDemo: false, source: .past, title: party.displayName)
        play()
    }

    func deletePastParty(_ id: String) {
        // Lo slideshow non deve cercare foto che non ci sono più.
        if basePhotos.contains(where: { $0.id.hasPrefix("past:\(id):") }) {
            show(Self.demoPhotos, label: L("source.demo"), isDemo: true)
        }
        if path.last == .pastParty(id) { path.removeLast() }
        guests.deletePastParty(id)
    }

    /// Salva la rete per il QR della Wi‑Fi; false (con un messaggio) se i dati non vanno bene.
    @discardableResult
    func saveGuestWifi(ssid: String, password: String) -> Bool {
        if let problem = WifiNetwork.validate(ssid: ssid, password: password) {
            switch problem {
            case .missingName: showMessage(L("wifi.error_name"))
            case .nameTooLong: showMessage(L("wifi.error_name_long"))
            case .badPassword: showMessage(L("wifi.error_password"))
            }
            return false
        }
        guests.saveWifi(WifiNetwork(ssid: ssid.trimmingCharacters(in: .whitespaces), password: password))
        if path.last == .guestWifi { path.removeLast() }
        return true
    }

    func approveGuestPhoto(_ photo: Photo) {
        if case let .guest(id) = photo.source { guests.approve(id) }
    }

    func discardGuestPhoto(_ photo: Photo) {
        if case let .guest(id) = photo.source { guests.reject(id) }
    }

    /// Aggiorna la raccolta mostrata. Le foto approvate da poco (arrivate o approvate dopo la ripresa
    /// della festa) passano davanti nello slideshow; quelle riprese da una festa interrotta no. Non si
    /// usa l'orologio del dispositivo, che può cambiare all'improvviso.
    private func guestsChanged() {
        guests.curate()
        let all = guests.photos
        let approved = all.filter(\.approved)
        let clips = guests.videos
        // Stampe quando una foto si può vedere: approvata e, con il rullino, dopo lo sviluppo. Quelle già in
        // mostra all'apertura dell'app sono state stampate prima dell'interruzione.
        if guests.ready {
            let visible = guests.developed ? approved : []
            if let printed = printedGuestIDs {
                let fresh = visible.filter { !printed.contains($0.id) }
                printedGuestIDs = printed.union(fresh.map(\.id))
                if !rehearsal { autoPrint(fresh) }
            } else {
                printedGuestIDs = Set(visible.map(\.id))
            }
        }
        if guests.ready, let known = knownGuestIDs {
            let fresh = approved.filter { !known.contains($0.id) }
            freshPhotos.add(fresh.map { "guest:\($0.id)" } +
                            clips.filter { !known.contains($0.id) }.map { "guestvideo:\($0.id)" })
            #if os(macOS)
            // Le copie non aspettano lo sviluppo del rullino: una festa chiusa prima le perderebbe.
            if !rehearsal { guests.backUp(fresh) }
            #endif
        }
        knownGuestIDs = guests.ready ? Set(approved.map(\.id) + clips.map(\.id)) : nil
        // Foto e video degli invitati insieme, nell'ordine di arrivo.
        let items = (approved.map(Self.photo(for:)) + clips.map(Self.video(for:)))
            .sorted { ($0.receivedAt ?? .distantPast) < ($1.receivedAt ?? .distantPast) }
        if items != guestPhotos || guests.active != guestPartyActive || guests.developed != guestsDeveloped {
            guestPhotos = items
            guestsDeveloped = guests.developed
            guestPartyActive = guests.active
            applyCollection(restart: false)
        }
        // Approvate o scartate tutte: si torna alla schermata della festa.
        if path.last == .guestReview, all.allSatisfy(\.approved) { path.removeLast() }
        syncDevices()
    }

    /// Stampa e scontrino automatici per le foto nuove degli invitati (fino al limite della festa).
    /// Con "Festa senza tracce" non si stampa niente: la foto deve sparire dopo un passaggio.
    private func autoPrint(_ fresh: [GuestPhoto]) {
        guard settings.autoPrint || settings.autoReceipt, !fresh.isEmpty, !guests.noTraces else { return }
        let title = guests.setup.brand.name.isEmpty ? partyTitle : guests.setup.brand.name
        for photo in fresh.map(Self.photo(for:)) {
            if settings.autoPrint {
                photoPrints.add { [weak self, devices] in
                    let left = devices.autoPrintsLeft
                    _ = await devices.print(photo, automatic: true)
                    if left > 0, devices.autoPrintsLeft == 0 { self?.showMessage(L("message.print_limit", PartyDevices.maxAutoPrints)) }
                }
            }
            if settings.autoReceipt {
                receiptPrints.add { [devices] in _ = await devices.receipt(photo, title: title, automatic: true) }
            }
        }
    }

    /// App in primo piano o no: con l'app sospesa le connessioni in ascolto muoiono, quindi si
    /// spengono qui e si riaccendono al ritorno.
    func setForeground(_ isForeground: Bool) {
        guard isForeground != foreground else { return }
        foreground = isForeground
        guests.setForeground(isForeground)
        syncDevices()
        if isForeground { calendar.tick() }
        // In background il sistema ferma la pagina per il telefono: al ritorno ne serve una nuova.
        if path.last == .calendarPhone {
            if isForeground { calendar.startPage() } else { calendar.stopPage() }
        }
    }

    /// Server FTP per le fotocamere Wi‑Fi: acceso durante la festa, se scelto.
    func syncDevices() {
        let wanted = guests.active && settings.ftpServer && foreground
        if wanted, !devices.ftpActive {
            let party = guests
            devices.startFTP { _, data in
                guard GuestImageFormat.sniff(data) == .jpeg else { return }
                party.addCameraPhoto(data, sender: L("devices.camera_sender"))
            } onFailure: { [weak self] in
                self?.showMessage(L("message.ftp_failed"))
            }
        } else if !wanted, devices.ftpActive || devices.ftpFailed {
            devices.stopFTP()
        }
        if !guests.active { devices.resetPrintCount() }
        #if os(macOS)
        let party = guests
        let add: (Data) -> Void = { data in party.addCameraPhoto(data, sender: L("devices.camera_sender")) }
        usbCameras.onPhoto = add
        hotFolder.onPhoto = add
        if guests.active, usbCameraEnabled { usbCameras.start() } else if usbCameras.running { usbCameras.stop() }
        if guests.active { hotFolder.start() } else { hotFolder.stop() }
        #endif
    }

    #if os(macOS)
    func setUSBCamera(_ enabled: Bool) {
        usbCameraEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "usbCamera")
        syncDevices()
    }
    #endif

    private static func video(for video: GuestVideoStore.Video) -> Photo {
        Photo(
            id: "guestvideo:\(video.id)",
            title: video.sender.map { L("guest.video_from", $0) } ?? L("guest.video"),
            source: .guestVideo(id: video.id),
            receivedAt: video.receivedAt,
            sender: video.sender,
            isVideo: true
        )
    }

    private static func photo(for guest: GuestPhoto) -> Photo {
        Photo(
            id: "guest:\(guest.id)",
            title: guest.sender.map { L("guest.photo_from", $0) } ?? L("guest.photo"),
            source: .guest(id: guest.id),
            receivedAt: guest.receivedAt,
            sender: guest.sender
        )
    }

    // MARK: - Interni

    /// Sostituisce la raccolta scelta ripartendo dalla prima foto dell'ordine di riproduzione.
    private func show(_ newPhotos: [Photo], label: String, isDemo: Bool, source: CollectionSource? = nil, title: String? = nil) {
        basePhotos = newPhotos
        baseLabel = label
        baseIsDemo = isDemo
        baseSource = source ?? (isDemo ? .demo : .google)
        baseTitle = title ?? (isDemo ? L("collection.demo") : L("home.google_title"))
        // Foto scelte dal primo passo della guida: si passa al secondo.
        if guide == .photos, !isDemo, !path.isEmpty { guide = .party }
        // Fuori dalla libreria Foto non serve sapere quando cambia.
        if baseSource != .library {
            libraryReload?.cancel()
            libraryWatcher = nil
        }
        applyCollection(restart: true)
    }

    /// Ricalcola la raccolta mostrata. Con `restart` riparte dall'inizio; altrimenti resta sulla foto
    /// corrente (arrivano o spariscono foto degli invitati mentre lo slideshow va avanti).
    private func applyCollection(restart: Bool) {
        let base = settings.videos ? basePhotos : basePhotos.filter { !$0.isVideo }
        // Il rullino usa e getta non ancora sviluppato tiene nascoste le foto degli invitati.
        let visibleGuests = guests.developed ? guestPhotos : []
        let newPhotos = combineWithGuests(base: base, baseIsDemo: baseIsDemo, guests: visibleGuests, partyActive: guestPartyActive)
        let oldPhotos = photos
        let currentID = currentPhoto?.id
        let index: Int
        if restart {
            index = settings.shuffle && !newPhotos.isEmpty ? Int.random(in: 0..<newPhotos.count) : 0
            order.reset(count: newPhotos.count, shuffle: settings.shuffle, current: index)
            slideTick += 1
        } else {
            if let currentID, let same = newPhotos.firstIndex(where: { $0.id == currentID }) {
                index = same
            } else {
                index = max(min(currentIndex, newPhotos.count - 1), 0)
            }
            // L'ordine del giro corrente resta: le foto nuove si inseriscono tra quelle non ancora viste.
            var newIndexByID: [String: Int] = [:]
            for (position, photo) in newPhotos.enumerated() { newIndexByID[photo.id] = position }
            order.remap(count: newPhotos.count, current: index) { old in
                oldPhotos.indices.contains(old) ? newIndexByID[oldPhotos[old].id] : nil
            }
            // La foto mostrata è sparita (ad esempio scartata): quella al suo posto conta come un cambio.
            let shownID = newPhotos.indices.contains(index) ? newPhotos[index].id : nil
            if shownID != currentID { slideTick += 1 }
        }
        photos = newPhotos
        currentIndex = index
        sourceLabel = collectionLabel()
        updateCollectionInfo()
    }

    private func updateCollectionInfo() {
        // Con le foto demo e la festa in corso si mostrano solo le foto degli invitati.
        if baseIsDemo, guestPartyActive || !guestPhotos.isEmpty {
            collectionSource = .guests
            collectionTitle = L("home.guests_title")
            collectionCount = guestPhotos.count
        } else {
            collectionSource = baseSource
            collectionTitle = baseTitle
            collectionCount = basePhotos.count
        }
    }

    private func collectionLabel() -> String {
        if guestPhotos.isEmpty, !(baseIsDemo && guestPartyActive) { return baseLabel }
        if baseIsDemo { return L("source.guests", guestPhotos.count) }
        return L("source.with_guests", baseLabel, guestPhotos.count)
    }

    /// Pausa automatica: si avvia con la riproduzione e si azzera alla pausa o al cambio di durata.
    private func syncSleepTimer(restart: Bool) {
        let minutes = settings.sleepTimerMinutes
        let shouldRun = isPlaying && minutes > 0
        if shouldRun, !restart, sleepTask != nil, sleepTaskMinutes == minutes { return }
        sleepTask?.cancel()
        sleepTask = nil
        guard shouldRun else {
            sleepAt = nil
            return
        }
        sleepTaskMinutes = minutes
        sleepAt = Date().addingTimeInterval(TimeInterval(minutes * 60))
        sleepTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(minutes) * 60 * 1_000_000_000)
            guard let self, !Task.isCancelled else { return }
            self.sleepTask = nil
            self.pause()
            self.showMessage(L("message.sleep_timer"))
        }
    }

    static func describe(_ error: Error) -> String {
        switch error {
        case let error as FotoFestaError:
            switch error {
            case .notConfigured: return L("error.google_not_configured")
            case .accessDenied: return L("error.google_access_denied")
            case .codeExpired: return L("error.google_code_expired")
            case .noNetwork: return L("error.google_no_network")
            case .consentFailed: return L("error.google_consent_failed")
            case .selectionExpired: return L("error.google_selection_expired")
            case .sessionExpired: return L("error.google_session_expired")
            case .nothingSelected: return L("error.google_nothing_selected")
            case .selectionGone: return L("error.google_selection_gone")
            case .photoUnavailable: return L("photo.unavailable")
            }
        case let error as HTTPStatusError:
            return error.serverMessage ?? L("error.google_http", error.code)
        case is URLError:
            return L("error.network")
        default:
            return L("error.generic")
        }
    }
}
