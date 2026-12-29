import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        screens
        .modifier(MessageToast())
        #if os(macOS)
        .onChange(of: model.musicWanted, initial: true) { _, wanted in model.music.setPlaying(wanted) }
        #endif
        #if os(tvOS)
        .modifier(PinSheet { _ in true })
        #else
        // La scelta del PIN e lo spegnimento del chiosco si chiedono nella finestra Impostazioni.
        .modifier(PinSheet { $0 == .endParty })
        #endif
        // Il server per le foto degli invitati resta acceso solo con l'app in primo piano. "Inattiva"
        // (Centro di Controllo aperto sopra l'app) non conta come uscita.
        .onChange(of: scenePhase, initial: true) { _, phase in
            model.setForeground(phase != .background)
        }
        #if os(tvOS)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            model.guests.lowMemory()
        }
        #endif
        // Schermo sempre acceso durante lo slideshow in riproduzione, mentre il QR della festa è
        // visibile e durante l'approvazione. Deciso in un solo punto: con più schermate gli eventi di
        // comparsa e scomparsa arrivano in ordine diverso e si annullerebbero a vicenda.
        .onChange(of: keepAwake, initial: true) { _, keep in
            KeepAwake.set(keep)
        }
        #if DEBUG
        .task { model.applyScreenshotScenario() }
        #endif
    }

    /// Su Apple TV una pila di schermate sopra la home; sul Mac la finestra con la barra laterale, che
    /// durante la guida iniziale non c'è.
    @ViewBuilder
    private var screens: some View {
        @Bindable var model = model
        #if os(tvOS)
        NavigationStack(path: $model.path) {
            Group {
                if let step = model.guide { GuideView(step: step) } else { HomeView() }
            }
            .navigationDestination(for: Route.self) { RouteView(route: $0) }
        }
        #else
        if let step = model.guide {
            NavigationStack(path: $model.path) {
                GuideView(step: step)
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
                    .navigationDestination(for: Route.self) { MacScreen(route: $0) }
            }
        } else {
            MacMainView()
        }
        #endif
    }

    private var keepAwake: Bool {
        switch model.path.last {
        case .slideshow: return model.isPlaying
        case .guests: return model.guests.active
        case .guestReview, .memory, .mystery, .puzzle, .whoTookIt, .awards, .poll, .lottery, .guestbook, .announce: return true
        case .partyGames, .play, .tournament, .bets, .toast, .coins, .bingo, .teams, .tombola, .tombolaCalls: return true
        case .shows, .recap, .souvenir, .book, .rewind, .barcode, .photoMosaic, .credits, .teletext, .sky, .stats: return true
        case .door, .phoneWall: return true
        case .absent, .artwork, .soundShow, .livingQR, .dream, .museum, .chapters, .onThisDay, .differences, .quizHosts, .quizKids: return true
        case .photoBooth: return true
        case .calendarOpen, .calendarPhone: return true
        case .googleConnect:
            if case .working = model.googleState { return true }
            return false
        // L'ultimo passo della guida mostra il QR da inquadrare.
        case nil: return model.guide == .qr
        default: return false
        }
    }
}

/// Una schermata del percorso, uguale su Apple TV e Mac.
struct RouteView: View {
    @Environment(AppModel.self) private var model
    let route: Route

    var body: some View {
        switch route {
        case .slideshow: SlideshowView().portrait(model.settings.portrait)
        #if os(tvOS)
        case .settings: KioskGate(purpose: .settings) { SettingsView() }
        #else
        // Sul Mac le impostazioni sono una finestra (MacSettings).
        case .settings: EmptyView()
        #endif
        case .games: GamesView()
        case .memory: MemoryGameView()
        case .mystery: MysteryGameView()
        case .puzzle: PuzzleGameView()
        case .whoTookIt: WhoTookItView()
        case .poll: PollView()
        case .lottery: LotteryView()
        case .googleConnect: GoogleConnectView()
        #if os(tvOS)
        case .guests: GuestsView()
        #else
        case .guests: MacGuestsView()
        #endif
        case .guestReview: GuestReviewView()
        case .guestWifi: GuestWifiView()
        case .awards: AwardsView()
        case .guestbook: GuestbookView()
        case .announce: AnnounceView()
        case .library: LibraryView()
        #if os(tvOS)
        case .network: NetworkView()
        #else
        case .network: MacNetworkView()
        #endif
        case .partyGames: PartyGamesView()
        case .play: PlayView()
        case .tournament: TournamentView()
        case .bets: BetsView()
        case .toast: ToastView()
        case .coins: CoinsView()
        case .bingo: BingoView()
        case .tombola: TombolaView()
        case .tombolaCalls: TombolaCallsView()
        case .teams: TeamsView()
        case .shows: ShowsView()
        case .recap: RecapView()
        case .souvenir: SouvenirView()
        case .book: BookView()
        case .rewind: RewindView()
        case .barcode: BarcodeView()
        case .photoMosaic: PhotoMosaicView()
        case .credits: CreditsView()
        case .teletext: TeletextView()
        case .sky: SkyView()
        case .stats: StatsView()
        case .door: DoorView()
        case .phoneWall: PhoneWallView()
        case .absent: AbsentView()
        case .artwork: ArtworkView()
        case .soundShow: SoundShowView()
        case .livingQR: LivingQRView()
        case .dream: DreamView()
        case .museum: MuseumView()
        case .chapters: ChaptersView()
        case .onThisDay: OnThisDayView()
        case .differences: DifferencesView()
        case .quizHosts: QuizView(kind: .hosts)
        case .quizKids: QuizView(kind: .kids)
        case .devices: DevicesView()
        case .photoBooth: PhotoBoothView()
        case .history: HistoryView()
        case let .pastParty(id): PastPartyView(id: id)
        // Le caselle le apre chiunque; con il chiosco acceso, prepararle no.
        case .calendar: CalendarView()
        case .calendarOpen: CalendarOpenView()
        case .calendarSetup: KioskGate(purpose: .calendar) { CalendarSetupView(calendar: model.calendar.calendar) }
        case .calendarEdit: KioskGate(purpose: .calendar) { CalendarEditView() }
        case let .calendarBox(number): CalendarBoxView(number: number)
        case let .calendarPick(number): CalendarPickView(number: number)
        case .calendarPhone: CalendarPhoneView()
        }
    }
}

/// Messaggio di pochi secondi in alto, sopra qualunque schermata.
struct MessageToast: ViewModifier {
    @Environment(AppModel.self) private var model

    #if os(tvOS)
    private static let padding = CGSize(width: 44, height: 26)
    private static let corner: CGFloat = 28
    private static let top: CGFloat = 40
    private static let maxWidth: CGFloat = 1200
    #else
    private static let padding = CGSize(width: 18, height: 12)
    private static let corner: CGFloat = 12
    private static let top: CGFloat = 12
    private static let maxWidth: CGFloat = 560
    #endif

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let message = model.message {
                    Text(message)
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, Self.padding.width)
                        .padding(.vertical, Self.padding.height)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
                        .shadow(color: .black.opacity(0.5), radius: Self.corner, y: 12)
                        .padding(.top, Self.top)
                        .frame(maxWidth: Self.maxWidth)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .accessibilityAddTraits(.updatesFrequently)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: model.message)
    }
}

/// Tastierino del chiosco: scelta del PIN, spegnimento e fine della festa.
struct PinSheet: ViewModifier {
    @Environment(AppModel.self) private var model
    /// Le richieste di questa finestra.
    let handles: (PinPurpose) -> Bool

    func body(content: Content) -> some View {
        content.sheet(item: request) { purpose in
            PinPadView(purpose: purpose) { pin in
                model.submitPin(pin, for: purpose)
            } onCancel: {
                model.cancelPin()
            }
        }
    }

    private var request: Binding<PinPurpose?> {
        Binding { model.pinRequest.flatMap { handles($0) ? $0 : nil } } set: { model.pinRequest = $0 }
    }
}
