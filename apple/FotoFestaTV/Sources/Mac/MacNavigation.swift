#if os(macOS)
import AppKit
import Observation
import SwiftUI

/// Voci della barra laterale. Ognuna è la radice di una pila di schermate: la voce scelta si ricava dal
/// primo elemento del percorso, così menu, Comandi rapidi e pulsanti la spostano da soli.
enum MacSection: Hashable {
    case home, library, google, network, guests, shows, calendar, history, games, partyGames

    init(path: [Route]) {
        switch path.first {
        case .library: self = .library
        case .googleConnect: self = .google
        case .network: self = .network
        case .guests: self = .guests
        case .shows: self = .shows
        case .calendar: self = .calendar
        case .history: self = .history
        case .games: self = .games
        case .partyGames: self = .partyGames
        default: self = .home
        }
    }

    /// Schermata di partenza della voce; nil per la home, che è la radice con il percorso vuoto.
    var route: Route? {
        switch self {
        case .home: nil
        case .library: .library
        case .google: .googleConnect
        case .network: .network
        case .guests: .guests
        case .shows: .shows
        case .calendar: .calendar
        case .history: .history
        case .games: .games
        case .partyGames: .partyGames
        }
    }

    var title: String {
        switch self {
        case .home: L("mac.home")
        case .library: L("home.library_title")
        case .google: L("home.google_title")
        case .network: L("home.network_title")
        case .guests: L("home.tile_guests_title")
        case .shows: L("mac.shows")
        case .calendar: L("calendar.name")
        case .history: L("history.title")
        case .games: L("mac.minigames")
        case .partyGames: L("games.party_title")
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .library: "photo.on.rectangle.angled"
        case .google: "photo.stack"
        case .network: "server.rack"
        case .guests: "person.2"
        case .shows: "theatermasks"
        case .calendar: "calendar"
        case .history: "clock.arrow.circlepath"
        case .games: "puzzlepiece"
        case .partyGames: "iphone"
        }
    }

    static let party: [MacSection] = [.guests, .shows, .calendar, .history]
    static let play: [MacSection] = [.games, .partyGames]

    /// Senza client OAuth nella build Google Foto non compare.
    static func sources(google: Bool) -> [MacSection] { google ? [.library, .google, .network] : [.library, .network] }
}

extension Route {
    /// Schermate da guardare: la finestra diventa scura, senza barra laterale, e l'immagine arriva ai bordi.
    var isImmersive: Bool {
        switch self {
        case .slideshow, .rewind, .credits, .teletext, .sky, .dream, .museum, .chapters, .calendarOpen: true
        default: false
        }
    }

    /// Schermate che guardano tutti, disegnate in proporzione alla finestra (vedi Stage).
    var isOnStage: Bool {
        switch self {
        case .memory, .mystery, .puzzle, .whoTookIt, .poll, .lottery, .awards, .play, .tournament, .bets, .toast, .coins, .bingo, .teams, .tombola: true
        case .barcode, .photoMosaic, .stats, .door, .phoneWall, .absent, .artwork, .soundShow, .livingQR, .onThisDay, .differences, .quizHosts, .quizKids, .photoBooth: true
        default: isImmersive
        }
    }
}

extension AppModel {
    var section: MacSection { MacSection(path: path) }

    func open(_ section: MacSection) {
        path = []
        switch section {
        case .library: openLibrary()
        case .google: startGoogleConnect()
        case .network: openNetwork()
        default: if let route = section.route { path = [route] }
        }
    }

    /// C'è una schermata sopra la radice della voce scelta?
    var canGoBack: Bool { path.count > (section == .home ? 0 : 1) }

    /// Il pulsante della festa: la accende con lo slideshow, o ne apre la schermata.
    func openParty() {
        if guests.active { open(.guests) } else { startPartyAndPlay() }
    }
}

/// Finestra principale: barra laterale e, a destra, la voce scelta con le sue schermate.
struct MacMainView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    @State private var columns = NavigationSplitViewVisibility.all
    /// Com'era la barra laterale prima di una schermata da guardare.
    @State private var before = NavigationSplitViewVisibility.all
    /// Una finestra che nasce già sullo slideshow (Comandi rapidi, avvio automatico) ignora la richiesta di
    /// nascondere la barra laterale: gliela si fa appena è comparsa.
    @State private var settled = false

    var body: some View {
        let immersive = model.path.last?.isImmersive == true
        let onHome = model.section == .home && model.path.isEmpty
        // Nelle schermate da guardare la barra laterale non c'è; uscendo torna com'era. Mentre si chiude,
        // SwiftUI scrive ".detailOnly" anche da un aggiornamento di prima: vale il percorso di adesso.
        let visibility = Binding { immersive && settled ? .detailOnly : columns } set: { if model.path.last?.isImmersive != true { columns = $0 } }
        NavigationSplitView(columnVisibility: visibility) {
            MacSidebar()
                .toolbar(removing: immersive ? .sidebarToggle : nil)
                .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 300)
        } detail: {
            SectionStack(section: model.section)
                .id(model.section)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { Stage.shared.fit($0) }
                .toolbar {
                    if immersive {
                        ToolbarItem(placement: .primaryAction) {
                            Button { NSApp.keyWindow?.toggleFullScreen(nil) } label: {
                                Label(L("mac.full_screen"), systemImage: "arrow.up.left.and.arrow.down.right")
                            }
                            .help(L("mac.full_screen"))
                        }
                    } else if !onHome {
                        // Nella Home gli stessi pulsanti sono sulla foto.
                        // A destra anche senza il titolo nella barra: con .primaryAction finirebbero a sinistra.
                        if #available(macOS 26.0, *) {
                            ToolbarSpacer(.flexible)
                        } else {
                            ToolbarItem { Spacer() }
                        }
                        ToolbarItemGroup {
                            Button { model.openParty() } label: { PartyLabel(active: model.guests.active) }
                                .help(model.guests.active ? L("home.party_running") : L("home.start_party"))
                            Button { model.play() } label: { Label(L("action.start_slideshow"), systemImage: "play.fill") }
                                .help(L("action.start_slideshow"))
                        }
                    }
                }
        }
        .modifier(ImmersiveChrome(on: immersive, clear: onHome))
        .onChange(of: immersive) { _, watching in
            if watching { before = columns } else { columns = before }
        }
        // Scura mentre si guarda. Con nil la finestra non tornerebbe all'aspetto del sistema: glielo si dice.
        .preferredColorScheme(immersive ? .dark : SystemAppearance.shared.scheme)
        .modifier(EndPartyDialog())
        .task {
            try? await Task.sleep(for: .milliseconds(300))
            settled = true
        }
        .onChange(of: model.wantsSettings, initial: true) { _, wanted in
            guard wanted else { return }
            model.wantsSettings = false
            openSettings()
        }
    }
}

/// Le schermate di una voce, una sopra l'altra. Il percorso vero è quello del modello; qui se ne tiene una
/// copia perché, quando cambia la voce scelta, NavigationSplitView svuota la pila: con il percorso del
/// modello collegato direttamente, una schermata aperta insieme alla sua voce si perderebbe.
private struct SectionStack: View {
    @Environment(AppModel.self) private var model
    let section: MacSection
    @State private var shown: [Route] = []
    @State private var ready = false

    var body: some View {
        NavigationStack(path: $shown) {
            root.navigationDestination(for: Route.self) { MacScreen(route: $0) }
        }
        .onChange(of: wanted) { _, screens in
            if ready, shown != screens { shown = screens }
        }
        .onChange(of: shown) { _, screens in
            guard ready, model.section == section, screens != wanted else { return }
            model.path = Array(model.path.prefix(kept)) + screens
        }
        .task {
            for _ in 0..<3 {
                if shown != wanted {
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) { shown = wanted }
                }
                try? await Task.sleep(for: .milliseconds(50))
                guard !Task.isCancelled else { return }
            }
            ready = true
            if shown != wanted { shown = wanted }
        }
    }

    @ViewBuilder
    private var root: some View {
        if let route = section.route { MacScreen(route: route) } else { MacHomeView() }
    }

    /// Elementi del percorso che sono la radice stessa.
    private var kept: Int { section == .home ? 0 : 1 }

    /// Le schermate sopra la radice; mentre la voce cambia restano quelle di prima.
    private var wanted: [Route] {
        model.section == section ? Array(model.path.dropFirst(kept)) : shown
    }
}

/// "Avvia la festa" o "Festa in corso".
struct PartyLabel: View {
    let active: Bool

    var body: some View {
        Label(active ? L("home.party_running") : L("home.start_party"), systemImage: active ? "person.2.wave.2.fill" : "party.popper")
    }
}

/// Una schermata con i margini di una finestra del Mac. Quelle da guardare hanno testi in proporzione alla
/// finestra; slideshow e spettacoli arrivano ai bordi.
struct MacScreen: View {
    let route: Route

    var body: some View {
        screen
            // Senza un minimo esplicito la finestra chiede quanto spazio serve nel caso peggiore, con i testi
            // in una colonna strettissima, e dà alla schermata un'altezza più grande della sua.
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private var screen: some View {
        if route == .slideshow {
            RouteView(route: route)
                .font(stageFont(.body))
                .background(Color.black.ignoresSafeArea())
        } else if route.isOnStage {
            RouteView(route: route)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .environment(\.onStage, true)
                .font(stageFont(.body))
                .controlSize(.extraLarge)
                .buttonBorderShape(.capsule)
                .safeAreaPadding(.horizontal, stage(60))
                .safeAreaPadding(.vertical, stage(40))
        } else {
            RouteView(route: route)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .controlSize(.large)
                .buttonBorderShape(.capsule)
                .safeAreaPadding(.horizontal, 28)
                .safeAreaPadding(.vertical, 20)
        }
    }
}

private struct MacSidebar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List(selection: selection) {
            row(.home)
            Section(L("mac.photos")) {
                ForEach(MacSection.sources(google: model.isGoogleConfigured), id: \.self) { row($0) }
            }
            Section(L("settings.cat_party")) {
                ForEach(MacSection.party, id: \.self) { row($0) }
            }
            Section(L("home.tile_games")) {
                ForEach(MacSection.play, id: \.self) { row($0) }
            }
        }
        .listStyle(.sidebar)
    }

    private func row(_ section: MacSection) -> some View {
        Label { Text(section.title) } icon: { MacIcon(systemImage: section.systemImage, size: 22) }
            .badge(waiting(section))
            .tag(section)
    }

    /// Foto e dediche che aspettano un sì, caselle del calendario da aprire.
    private func waiting(_ section: MacSection) -> Int {
        switch section {
        case .guests: model.pendingGuestPhotos.count + model.guests.pendingMessages.count
        case .calendar: model.calendar.waiting.count
        default: 0
        }
    }

    private var selection: Binding<MacSection?> {
        Binding { model.section } set: { section in
            if let section { model.open(section) }
        }
    }
}

/// Barra del titolo delle schermate da guardare: trasparente e, a schermo intero, visibile solo con il
/// puntatore in alto. Trasparente anche sulla foto della Home, dove i pulsanti di vetro si leggono comunque.
private struct ImmersiveChrome: ViewModifier {
    let on: Bool
    let clear: Bool

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content
                .toolbarBackgroundVisibility(on || clear ? .hidden : .automatic, for: .windowToolbar)
                .windowToolbarFullScreenVisibility(on ? .onHover : .automatic)
        } else if #available(macOS 15.0, *) {
            content
                .toolbarBackgroundVisibility(on ? .hidden : .automatic, for: .windowToolbar)
                .windowToolbarFullScreenVisibility(on ? .onHover : .automatic)
        } else {
            content.toolbarBackground(on ? .hidden : .automatic, for: .windowToolbar)
        }
    }
}

/// Chiaro o scuro secondo le Impostazioni di Sistema, anche quando cambia con l'app aperta.
@MainActor
@Observable
final class SystemAppearance {
    static let shared = SystemAppearance()
    private(set) var scheme = ColorScheme.light
    @ObservationIgnored private var observation: NSKeyValueObservation?

    private init() {
        update()
        observation = NSApplication.shared.observe(\.effectiveAppearance) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.update() }
        }
    }

    private func update() {
        let dark = NSApplication.shared.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        if scheme != (dark ? .dark : .light) { scheme = dark ? .dark : .light }
    }
}

/// Conferma prima di chiudere la festa, dal menu o dalla sua schermata: le foto si cancellano.
private struct EndPartyDialog: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        @Bindable var model = model
        content.confirmationDialog(L("guests.end_confirm_title"), isPresented: $model.confirmsEnd) {
            Button(L("guests.end"), role: .destructive) { model.requestEndParty() }
            Button(L("action.cancel"), role: .cancel) {}
        } message: {
            Text(model.guests.keepsHistory ? L("guests.history_note") : L("guests.end_confirm_body", model.guests.photos.count))
        }
    }
}

/// Voci della barra dei menu.
struct MacCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            FileMenu().environment(model)
        }
        SidebarCommands()
        CommandGroup(after: .sidebar) {
            SectionMenu().environment(model)
        }
        CommandMenu(L("settings.cat_slideshow")) {
            SlideshowMenu().environment(model)
        }
        CommandMenu(L("settings.cat_party")) {
            PartyMenu().environment(model)
        }
        CommandGroup(replacing: .help) {
            Button(L("settings.guide")) { model.startGuide() }
        }
    }
}

private struct FileMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button(L("settings.music_choose")) { model.music.choose() }
            .keyboardShortcut("o")
    }
}

/// Le voci della barra laterale, con ⌘1, ⌘2…
private struct SectionMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let sections = [.home] + MacSection.sources(google: model.isGoogleConfigured) + MacSection.party + MacSection.play
        ForEach(Array(sections.enumerated()), id: \.element) { index, section in
            Button(section.title) { model.open(section) }
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                .disabled(model.guide != nil)
        }
        Divider()
        Button(L("mac.back")) { model.goBack() }
            .keyboardShortcut("[")
            .disabled(!model.canGoBack)
        Divider()
    }
}

private struct SlideshowMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let showing = model.path.last == .slideshow
        Button(L("action.start_slideshow")) { model.play() }
            .keyboardShortcut("p", modifiers: [.command, .option])
            .disabled(showing)
        Button(L("collection.demo")) { model.startDemo() }
        Divider()
        // La barra spaziatrice funziona già nella finestra: qui il comando si trova e si legge.
        Button(model.isPlaying ? L("mac.pause") : L("mac.resume")) { model.togglePlayback() }
            .disabled(!showing)
        Button(L("intent.next")) { model.next() }
            .keyboardShortcut(.rightArrow)
            .disabled(!showing)
        Button(L("mac.previous")) { model.previous() }
            .keyboardShortcut(.leftArrow)
            .disabled(!showing)
    }
}

private struct PartyMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let guests = model.guests
        if guests.active {
            Button(L("mac.end_party")) { model.confirmsEnd = true }
        } else {
            Button(L("home.start_party")) { model.startPartyAndPlay() }
            Button(L("guests.rehearsal")) { model.startRehearsal() }
        }
        Divider()
        Group {
            Button(L("guests.announce")) { show(.announce) }
            Button(L("guestbook.title")) { show(.guestbook) }
            Button(L("guests.awards")) { show(.awards) }
            Button(L("games.poll_title")) { show(.poll) }
            Button(L("door.button")) { show(.door) }
        }
        .disabled(!guests.active)
        Divider()
        Button(L("wifi.title")) { model.path = [.guests, .guestWifi] }
    }

    private func show(_ route: Route) { model.path = [.guests, route] }
}
#endif
