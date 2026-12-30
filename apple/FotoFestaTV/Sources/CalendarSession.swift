import FotoFestaCore
import Foundation
import Observation

/// Calendario a sorpresa come lo vedono le schermate, e quello che ci si può fare: prepararlo, riempirlo,
/// aprirne le caselle. Quello che resta fra un avvio e l'altro sta in `CalendarStore`. Come `CalendarSession.kt`.
@MainActor
@Observable
final class CalendarSession {
    struct Shown: Equatable {
        let number: Int
        let photo: Photo
        /// Aperta adesso per la prima volta: si vede lo sportello.
        let fresh: Bool
    }

    private(set) var calendar: SurpriseCalendar?
    private(set) var today = CalendarDay.today
    /// L'app sta pescando le sorprese.
    private(set) var filling = false
    /// Casella premuta, mentre si prepara la sua foto.
    private(set) var opening: Int?
    private(set) var shown: Shown?
    /// "Rivedi tutto": le caselle aperte vanno avanti da sole.
    private(set) var replaying = false
    /// Ultima casella guardata: tornando alla griglia il fuoco sta lì.
    private(set) var last: Int?
    private(set) var copying = false
    /// Indirizzo della pagina per il telefono; vuoto se il dispositivo non è in rete, nil mentre parte.
    private(set) var pageURL: String?

    /// Raccolta da cui pescare.
    @ObservationIgnored var collection: () -> [Photo] = { [] }
    /// Con le foto demo non si pesca in anticipo: si aspetta che si scelga la raccolta vera.
    @ObservationIgnored var isDemo: () -> Bool = { true }
    @ObservationIgnored var message: (String) -> Void = { _ in }
    /// Una casella è pronta da guardare; false se intanto si è andati altrove.
    @ObservationIgnored var onShow: () -> Bool = { true }

    @ObservationIgnored private let keeper: CalendarKeeper
    @ObservationIgnored private var fillTask: Task<Void, Never>?
    @ObservationIgnored private var showTask: Task<Void, Never>?
    @ObservationIgnored private var pages: CalendarPages?

    private var store: CalendarStore { keeper.store }

    init(store: CalendarStore = GuestStorage.calendar) {
        keeper = CalendarKeeper(store: store)
        calendar = store.calendar
        // Le caselle cambiano anche dal telefono, sulla coda del suo server.
        store.onChange { [weak self] in
            Task { @MainActor [weak self] in self?.refresh() }
        }
    }

    private func refresh() {
        if calendar != store.calendar { calendar = store.calendar }
    }

    /// Caselle che oggi si possono aprire.
    var waiting: [Int] { calendar?.waiting(on: today) ?? [] }

    /// "Apri la casella 5", per le schermate iniziali; nil se non c'è niente da aprire.
    var waitingLabel: String? {
        let boxes = waiting
        guard let first = boxes.first else { return nil }
        return boxes.count == 1 ? L("calendar.home_one", first) : L("calendar.home_many", boxes.count)
    }

    /// Ogni tanto: a mezzanotte si può aprire la casella nuova.
    func tick() {
        let now = CalendarDay.today
        if today != now { today = now }
    }

    func plan(occasion: CalendarOccasion, title: String, lastDay: CalendarDay, boxes: Int, theme: CalendarTheme?) {
        store.plan(occasion: occasion, title: title, lastDay: lastDay, boxes: boxes, theme: theme)
        last = nil
        refresh()
        fill()
    }

    func delete() {
        fillTask?.cancel()
        close()
        store.delete()
        last = nil
        refresh()
        message(L("calendar.deleted"))
    }

    /// Pesca le sorprese per le caselle vuote, se si può; quelle che mancano si pescano quando si aprono.
    func fill() {
        guard fillTask == nil, !isDemo(), hasEmptyBoxes else { return }
        filling = true
        fillTask = Task {
            // Mentre si pesca, altre caselle possono tornare vuote.
            while hasEmptyBoxes, await keeper.fill(from: collection()), !Task.isCancelled {}
            filling = false
            fillTask = nil
            // Fermata perché il calendario è stato eliminato: se intanto ne è nato un altro tocca a lui.
            if Task.isCancelled { fill() }
        }
    }

    private var hasEmptyBoxes: Bool { store.calendar?.boxes.contains { $0.media == nil } == true }

    /// Altre sorprese nelle caselle chiuse che non ha scelto nessuno.
    func drawAgain() {
        guard !isDemo() else { return message(L("calendar.demo_hint")) }
        store.emptySurprises()
        refresh()
        message(L("calendar.drawn_again"))
        fill()
    }

    /// Apre la casella, o la fa rivedere se è già aperta.
    func open(_ number: Int) {
        guard showTask == nil, let calendar, let box = calendar.box(number) else { return }
        guard box.opened || calendar.canOpen(number, on: today) else {
            return message(L("calendar.not_yet", number, calendar.day(of: number).long))
        }
        opening = number
        showTask = Task {
            let photo = await keeper.open(number, from: collection())
            guard !Task.isCancelled else { return }
            showTask = nil
            opening = nil
            refresh()
            guard let photo else {
                replaying = false
                return message(L("calendar.open_failed"))
            }
            shown = Shown(number: number, photo: photo, fresh: !box.opened)
            last = number
            if !onShow() { close() }
        }
    }

    /// Tutte le caselle aperte, una dopo l'altra.
    func replay() {
        guard let first = calendar?.opened.first else { return }
        replaying = true
        open(first.number)
    }

    /// Casella aperta prima o dopo quella che si guarda. False se non ce ne sono altre.
    @discardableResult
    func step(_ delta: Int) -> Bool {
        let opened = calendar?.opened.map(\.number) ?? []
        guard let index = opened.firstIndex(where: { $0 == shown?.number }), opened.indices.contains(index + delta) else { return false }
        open(opened[index + delta])
        return true
    }

    /// Chi prende il telecomando decide da sé quanto guardare.
    func stopReplay() {
        replaying = false
    }

    func close() {
        showTask?.cancel()
        showTask = nil
        opening = nil
        shown = nil
        replaying = false
    }

    func setNote(_ number: Int, _ note: String) {
        store.setNote(number, note)
        refresh()
    }

    /// La casella torna una sorpresa.
    func surprise(_ number: Int) {
        store.empty(number)
        refresh()
        fill()
    }

    /// Mette `photo` nella casella; `then` solo se ci è riuscito.
    func choose(_ number: Int, _ photo: Photo, then: @escaping () -> Void) {
        guard !copying else { return }
        copying = true
        Task {
            let outcome = await keeper.choose(number, photo)
            copying = false
            refresh()
            switch outcome {
            case .done: then()
            case .tooBig: message(L("calendar.too_big"))
            case .failed: message(L("calendar.choose_failed"))
            }
        }
    }

    func picture(of box: SurpriseCalendar.Box) -> Photo? { keeper.picture(of: box) }

    // MARK: - Pagina per il telefono

    /// Apre la pagina per il telefono e ne mette l'indirizzo in `pageURL`.
    func startPage() {
        stopPage()
        guard let host = LocalNetwork.currentIPv4() else {
            pageURL = ""
            return
        }
        let store = self.store
        let pages = CalendarPages(
            key: UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased(),
            store: store,
            maxSide: CalendarKeeper.maxSide,
            page: {
                Bundle.main.url(forResource: "calendar", withExtension: "html").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
            },
            title: { store.calendar?.displayTitle ?? "" },
            poster: { CalendarKeeper.poster(of: $0, in: store) }
        )
        self.pages = pages
        Task {
            let url = try? await pages.start(host: host)
            // Chiusa prima di partire.
            guard self.pages === pages else { return pages.stop() }
            pageURL = url ?? ""
        }
    }

    func stopPage() {
        pageURL = nil
        guard let pages else { return }
        self.pages = nil
        // Può dover aspettare la fine di una richiesta: non sul thread dello schermo.
        Task.detached { pages.stop() }
    }
}

extension CalendarOccasion {
    /// Nome del calendario se chi lo prepara non ne scrive uno.
    var defaultTitle: String {
        switch self {
        case .advent: L("calendar.title_advent")
        case .birthday: L("calendar.title_birthday")
        case .wedding: L("calendar.title_wedding")
        case .trip: L("calendar.title_trip")
        case .birth: L("calendar.title_birth")
        case .holiday: L("calendar.title_holiday")
        case .halloween: L("calendar.title_halloween")
        case .graduation: L("calendar.title_graduation")
        case .other: L("calendar.title_other")
        }
    }

    var name: String {
        switch self {
        case .advent: L("calendar.occasion_advent")
        case .birthday: L("calendar.occasion_birthday")
        case .wedding: L("calendar.occasion_wedding")
        case .trip: L("calendar.occasion_trip")
        case .birth: L("calendar.occasion_birth")
        case .holiday: L("calendar.occasion_holiday")
        case .halloween: L("calendar.occasion_halloween")
        case .graduation: L("calendar.occasion_graduation")
        case .other: L("calendar.occasion_other")
        }
    }
}

extension CalendarTheme {
    /// Si chiama come la sua occasione; quello senza occasione, come l'app.
    var name: String { CalendarOccasion(rawValue: rawValue)?.name ?? L("calendar.theme_classic") }
}

extension SurpriseCalendar {
    var displayTitle: String { title.isEmpty ? occasion.defaultTitle : title }
}

extension CalendarDay {
    /// "giovedì 24 dicembre 2026", nella lingua del dispositivo.
    var long: String { date.formatted(date: .complete, time: .omitted) }

    /// "24 dic".
    var short: String { date.formatted(.dateTime.day().month(.abbreviated)) }
}
