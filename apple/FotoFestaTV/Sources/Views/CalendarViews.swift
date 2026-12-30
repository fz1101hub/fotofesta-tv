import FotoFestaCore
import SwiftUI

// MARK: - Calendario a sorpresa: una casella al giorno, con dentro una foto o un video

extension CalendarTheme {
    /// Colore di una casella: i tre del tema, a turno. Chiari, da scriverci sopra in scuro.
    func color(_ number: Int) -> Color { Color(hex: party.colors[(number - 1) % party.colors.count]) }
}

/// Testo sopra il colore di una casella.
private let boxInk = Color(hex: 0x14171F)

/// Caselle in righe piene, grandi quanto serve perché il calendario stia intero nello spazio che c'è.
private struct BoxGrid<Cell: View>: View {
    let calendar: SurpriseCalendar
    @ViewBuilder let cell: (SurpriseCalendar.Box, CGSize) -> Cell

    private let spacing = tv(28, mac: 10)

    var body: some View {
        GeometryReader { space in
            let count = calendar.boxes.count
            let columns = SurpriseCalendar.columns(count)
            let rows = (count + columns - 1) / columns
            let width = max((space.size.width - spacing * CGFloat(columns - 1)) / CGFloat(columns), 1)
            let height = max((space.size.height - spacing * CGFloat(rows - 1)) / CGFloat(rows), 1)
            let size = CGSize(width: min(width, height * 1.5), height: min(height, width * 1.05))
            VStack(alignment: .leading, spacing: spacing) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: spacing) {
                        ForEach(calendar.boxes.dropFirst(row * columns).prefix(columns)) { cell($0, size) }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }
}

/// Una casella: chiusa, da aprire (accesa del suo colore) o aperta, con la sua foto.
private struct BoxLabel: View {
    enum Look { case closed, ready, opened }

    let box: SurpriseCalendar.Box
    let day: CalendarDay
    let color: Color
    let look: Look
    let size: CGSize
    var picture: Photo?
    var mark: String?
    /// Il simbolo del tema, sulle caselle ancora chiuse.
    var symbol: String?
    var busy = false

    var body: some View {
        ZStack {
            switch look {
            case .closed:
                #if os(tvOS)
                Theme.panel(0.14)
                #else
                // Il colore dell'occasione, appena accennato: i numeri si leggono in chiaro e in scuro.
                LinearGradient(colors: [color.opacity(0.26), color.opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing)
                #endif
            case .ready: LinearGradient(colors: [color, color.opacity(0.78)], startPoint: .topLeading, endPoint: .bottomTrailing).background(.black)
            case .opened:
                Theme.panel(0.26)
                if let picture { PhotoImage(photo: picture, fitMode: .crop, maxPixelSize: 600, placeholder: false) }
                LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
            }
            VStack(spacing: size.height * 0.02) {
                if look == .opened { Spacer(minLength: 0) }
                Text(String(box.number))
                    .font(.system(size: size.height * (look == .opened ? 0.2 : 0.38), weight: .bold, design: .rounded))
                    .foregroundStyle(ink)
                Text(day.short)
                    .font(.system(size: max(size.height * 0.12, tv(20, mac: 10)), weight: .medium))
                    .foregroundStyle(look == .ready ? boxInk.opacity(0.75) : look == .opened ? .white.opacity(0.85) : Theme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(size.height * 0.08)
            if busy { ProgressView().tint(look == .ready ? boxInk : nil) }
        }
        .frame(width: size.width, height: size.height)
        .overlay(alignment: .topTrailing) {
            if let mark {
                Image(systemName: mark)
                    .font(.system(size: size.height * 0.13, weight: .semibold))
                    .foregroundStyle(look == .opened ? .white : ink)
                    .padding(size.height * 0.09)
            }
        }
        .overlay(alignment: .topLeading) {
            if let symbol, look != .opened {
                Image(systemName: symbol)
                    .font(.system(size: size.height * 0.11, weight: .semibold))
                    .foregroundStyle(symbolInk)
                    .padding(size.height * 0.08)
            }
        }
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(L("calendar.box", box.number)), \(day.short), \(state)")
    }

    private var ink: Color {
        switch look {
        case .ready: return boxInk
        case .opened: return .white
        case .closed:
            #if os(tvOS)
            return color
            #else
            // Sul fondo chiaro di una finestra i colori chiari non si leggono.
            return Theme.text
            #endif
        }
    }

    private var symbolInk: Color {
        if look == .ready { return boxInk.opacity(0.75) }
        #if os(tvOS)
        return color.opacity(0.75)
        #else
        return Theme.secondaryText
        #endif
    }

    private var state: String {
        switch look {
        case .closed: L("calendar.box_closed")
        case .ready: L("calendar.box_ready")
        case .opened: L("calendar.box_opened")
        }
    }
}

/// Il calendario: si apre la casella di oggi, o si rivedono quelle già aperte. Finché non ce n'è uno, la
/// schermata per crearlo.
struct CalendarView: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Int?

    var body: some View {
        let session = model.calendar
        ZStack {
            Theme.background.ignoresSafeArea()
            if let calendar = session.calendar {
                content(calendar, session)
            } else {
                KioskGate(purpose: .calendar) { CalendarSetupView(calendar: nil) }
            }
        }
        .onAppear {
            session.tick()
            session.fill()
        }
        .onDisappear {
            if model.path.last != .calendarOpen { session.close() }
        }
    }

    private func content(_ calendar: SurpriseCalendar, _ session: CalendarSession) -> some View {
        VStack(alignment: .leading, spacing: tv(36, mac: 16)) {
            HStack(alignment: .bottom, spacing: tv(24, mac: 8)) {
                ScreenTitle(title: calendar.displayTitle, subtitle: status(calendar, session))
                Spacer(minLength: 0)
                if !calendar.opened.isEmpty {
                    Button { session.replay() } label: { Label(L("calendar.replay"), systemImage: "play.fill") }
                }
                NavigationLink(value: Route.calendarEdit) { Label(L("calendar.prepare"), systemImage: "slider.horizontal.3") }
            }
            .focusSection()
            BoxGrid(calendar: calendar) { box, size in
                Button { session.open(box.number) } label: {
                    BoxLabel(
                        box: box,
                        day: calendar.day(of: box.number),
                        color: calendar.look.color(box.number),
                        look: box.opened ? .opened : calendar.canOpen(box.number, on: session.today) ? .ready : .closed,
                        size: size,
                        picture: box.opened ? session.picture(of: box) : nil,
                        mark: !box.opened ? nil : box.media?.video == true ? "play.fill" : box.note != nil ? "heart.fill" : nil,
                        symbol: calendar.look.symbol,
                        busy: session.opening == box.number
                    )
                }
                .cardButtonStyle()
                .focused($focused, equals: box.number)
            }
            .focusSection()
        }
        .defaultFocus($focused, session.last ?? calendar.focus(on: session.today))
    }

    private func status(_ calendar: SurpriseCalendar, _ session: CalendarSession) -> String {
        let waiting = session.waiting
        if waiting.count == 1 { return L("calendar.status_one", waiting[0]) }
        if waiting.count > 1 { return L("calendar.status_many", waiting.count) }
        guard let next = calendar.upcoming(after: session.today) else { return L("calendar.status_finished") }
        return L("calendar.status_next", next, calendar.day(of: next).long)
    }
}

// MARK: - Casella aperta

/// Una casella a tutto schermo: la prima volta si apre lo sportello, poi si passa dall'una all'altra di quelle
/// già aperte con sinistra e destra.
struct CalendarOpenView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    private static let replaySeconds = 7

    private var reduceMotion: Bool {
        #if DEBUG
        // I Mac su cui si fanno le schermate hanno le animazioni ridotte (vedi ScreenshotScenario).
        if ProcessInfo.processInfo.environment["FOTOFESTA_SCREENSHOT"] == "calendar_door" { return false }
        #endif
        return systemReduceMotion
    }

    var body: some View {
        let session = model.calendar
        ZStack {
            Color.black.ignoresSafeArea()
            if let shown = session.shown, let calendar = session.calendar {
                OpenedBox(shown: shown, calendar: calendar, settings: settings, animated: shown.fresh && !reduceMotion, onEnded: advance)
                    .id(shown.number)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: reduceMotion ? 0 : 0.5), value: session.shown?.number)
        .windowTitle(session.calendar?.displayTitle ?? "")
        .passiveScreen()
        .keyboardFocusOnMac()
        .onMoveCommand { direction in
            guard direction == .left || direction == .right else { return }
            session.stopReplay()
            session.step(direction == .left ? -1 : 1)
        }
        // "Rivedi tutto": una casella dopo l'altra; i video si guardano fino alla fine.
        .task(id: session.replaying ? session.shown?.number : nil) {
            guard session.replaying, let shown = session.shown, !shown.photo.isVideo else { return }
            try? await Task.sleep(for: .seconds(Self.replaySeconds))
            if !Task.isCancelled { advance() }
        }
        .onDisappear { session.close() }
    }

    private var settings: SlideshowSettings {
        var settings = model.settings
        settings.fitMode = .contain
        return settings
    }

    private func advance() {
        guard model.calendar.replaying, !model.calendar.step(1), model.path.last == .calendarOpen else { return }
        model.goBack()
    }
}

private struct OpenedBox: View {
    private enum Phase { case closed, ajar, full }

    let shown: CalendarSession.Shown
    let calendar: SurpriseCalendar
    let settings: SlideshowSettings
    let onEnded: () -> Void
    @State private var phase: Phase
    @State private var confetti = 0

    /// Lo sportello e la foto dietro, prima di arrivare ai bordi dello schermo.
    private static let doorScale = 0.56

    init(shown: CalendarSession.Shown, calendar: SurpriseCalendar, settings: SlideshowSettings, animated: Bool, onEnded: @escaping () -> Void) {
        self.shown = shown
        self.calendar = calendar
        self.settings = settings
        self.onEnded = onEnded
        _phase = State(initialValue: animated ? .closed : .full)
    }

    var body: some View {
        let full = phase == .full
        ZStack {
            // Intorno allo sportello, la luce della sua casella.
            if shown.fresh {
                RadialGradient(colors: [calendar.look.color(shown.number).opacity(0.4), .clear], center: .center, startRadius: 0, endRadius: stage(1200))
            }
            Group {
                if shown.photo.isVideo {
                    VideoSlideView(photo: shown.photo, settings: settings, playing: full, loop: false, onEnded: onEnded)
                } else {
                    BlurredBackdrop(photo: shown.photo)
                    PhotoImage(photo: shown.photo, maxPixelSize: CalendarKeeper.viewSide)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: full ? 0 : stage(28), style: .continuous))
            .scaleEffect(full ? 1 : Self.doorScale)
            if shown.fresh {
                Door(number: shown.number, color: calendar.look.color(shown.number), symbol: calendar.look.symbol, swing: phase == .closed ? 0 : 1)
                    .scaleEffect(full ? 1 : Self.doorScale)
                    .opacity(full ? 0 : 1)
                    .accessibilityHidden(true)
            }
            if full { caption.transition(.opacity) }
            ConfettiOverlay(trigger: confetti, theme: calendar.look.party)
        }
        .ignoresSafeArea()
        .task {
            guard phase == .closed else { return }
            try? await Task.sleep(for: .milliseconds(500))
            confetti = shown.number
            withAnimation(.easeInOut(duration: 1.15)) { phase = .ajar }
            try? await Task.sleep(for: .milliseconds(1_200))
            #if DEBUG
            // Per la schermata dello sportello aperto (vedi ScreenshotScenario).
            if ProcessInfo.processInfo.environment["FOTOFESTA_SCREENSHOT"] == "calendar_door" { return }
            #endif
            withAnimation(.easeInOut(duration: 0.75)) { phase = .full }
        }
    }

    private var caption: some View {
        VStack(spacing: stage(14)) {
            if let note = calendar.box(shown.number)?.note {
                Text(note)
                    .font(stageFont(.title2).bold())
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(L("calendar.box_day", shown.number, calendar.day(of: shown.number).long))
                .font(stageFont(.headline))
                .foregroundStyle(.white.opacity(0.8))
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.6), radius: stage(8), y: stage(2))
        .frame(maxWidth: stage(1500))
        .padding(.top, stage(160))
        .padding(.bottom, stage(70))
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom))
        .frame(maxHeight: .infinity, alignment: .bottom)
        .accessibilityElement(children: .combine)
    }
}

/// Lo sportello di una casella, che gira sul lato sinistro.
private struct Door: View, Animatable {
    let number: Int
    let color: Color
    let symbol: String?
    var swing: Double

    var animatableData: Double {
        get { swing }
        set { swing = newValue }
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: stage(28), style: .continuous)
                .fill(LinearGradient(colors: [color, color.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .background(RoundedRectangle(cornerRadius: stage(28), style: .continuous).fill(.black))
            RoundedRectangle(cornerRadius: stage(20), style: .continuous)
                .strokeBorder(boxInk.opacity(0.25), lineWidth: stage(6))
                .padding(stage(50))
            // Oltre i novanta gradi si vede il dietro dello sportello: lì il numero sarebbe scritto al contrario.
            if swing < 0.8 {
                Text(String(number)).font(.system(size: stage(420), weight: .bold, design: .rounded)).foregroundStyle(boxInk)
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: stage(110), weight: .semibold))
                        .foregroundStyle(boxInk.opacity(0.6))
                        .padding(stage(110))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        }
        .rotation3DEffect(.degrees(-112 * swing), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.4)
    }
}

// MARK: - Preparare il calendario

/// Per che cosa si aspetta, fino a quando e con quante caselle.
struct CalendarSetupView: View {
    @Environment(AppModel.self) private var model
    @State private var occasion: CalendarOccasion
    @State private var title: String
    @State private var lastDay: CalendarDay
    @State private var count: Int
    /// Nil: l'aspetto dell'occasione.
    @State private var theme: CalendarTheme?
    private let isNew: Bool
    /// Un calendario già finito può tenere la sua data.
    private let days: ClosedRange<CalendarDay>

    init(calendar: SurpriseCalendar?) {
        let today = CalendarDay.today
        let occasion = calendar?.occasion ?? .advent
        _occasion = State(initialValue: occasion)
        _title = State(initialValue: calendar?.title ?? "")
        _lastDay = State(initialValue: calendar?.lastDay ?? occasion.suggestedLastDay(from: today))
        _count = State(initialValue: calendar?.boxes.count ?? occasion.boxes)
        _theme = State(initialValue: calendar?.theme)
        isNew = calendar == nil
        days = min(today, calendar?.lastDay ?? today)...(today + SurpriseCalendar.maxDaysAhead)
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: tv(32, mac: 12)) {
                ScreenTitle(title: isNew ? L("calendar.new") : L("calendar.change"), subtitle: isNew ? L("calendar.intro") : nil, systemImage: "calendar")
                fields
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    #if os(tvOS)
    private var fields: some View {
        VStack(alignment: .leading, spacing: 30) {
            VStack(alignment: .leading, spacing: 20) {
                ForEach([CalendarOccasion.allCases.prefix(5), CalendarOccasion.allCases.dropFirst(5)], id: \.first) { row in
                    HStack(spacing: 20) {
                        ForEach(row, id: \.self) { choice in
                            SwitchButton(title: choice.name, on: choice == occasion) { choose(choice) }
                        }
                    }
                }
            }
            .focusSection()
            HStack(alignment: .bottom, spacing: 64) {
                TextField(titlePrompt, text: titleText).frame(maxWidth: 900)
                stepper(L("calendar.boxes"), String(count), width: 100, [-1], [1]) { step in
                    count = min(max(count + step, 1), SurpriseCalendar.maxBoxes)
                }
            }
            stepper(L("calendar.last_day"), lastDay.long, width: 660, [-30, -7, -1], [1, 7, 30]) { step in
                lastDay = min(max(lastDay + step, days.lowerBound), days.upperBound)
            }
            HStack(alignment: .bottom, spacing: 64) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(L("calendar.theme")).font(.headline).foregroundStyle(Theme.secondaryText)
                    HStack(spacing: 32) {
                        Menu {
                            ForEach(themes, id: \.self) { choice in
                                Button { theme = choice } label: {
                                    if choice == theme { Label(themeName(choice), systemImage: "checkmark") } else { Text(themeName(choice)) }
                                }
                            }
                        } label: {
                            Text(themeName(theme)).lineLimit(1).fixedSize()
                        }
                        ThemeSample(theme: theme ?? occasion.theme, lastDay: lastDay)
                    }
                }
                VStack(alignment: .leading, spacing: 20) {
                    Text(summary).foregroundStyle(Theme.secondaryText).fixedSize(horizontal: false, vertical: true)
                    saveButton
                }
            }
            .focusSection()
        }
    }

    /// Un valore fra i pulsanti che lo cambiano: su Apple TV non c'è un selettore di date.
    private func stepper(_ title: String, _ value: String, width: CGFloat, _ less: [Int], _ more: [Int], change: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline).foregroundStyle(Theme.secondaryText)
            HStack(spacing: 20) {
                ForEach(less, id: \.self) { step in
                    Button("−\(-step)") { change(step) }.accessibilityLabel("\(L("calendar.fewer")) \(-step)")
                }
                Text(value).font(.headline).lineLimit(1).minimumScaleFactor(0.7).frame(width: width)
                ForEach(more, id: \.self) { step in
                    Button("+\(step)") { change(step) }.accessibilityLabel("\(L("calendar.more")) \(step)")
                }
            }
        }
        .focusSection()
    }
    #else
    private var fields: some View {
        VStack(alignment: .leading, spacing: 12) {
            Form {
                Section {
                    Picker(L("calendar.new"), selection: Binding { occasion } set: { choose($0) }) {
                        ForEach(CalendarOccasion.allCases, id: \.self) { Text($0.name).tag($0) }
                    }
                    TextField(L("calendar.title_field"), text: titleText, prompt: Text(occasion.defaultTitle))
                    DatePicker(
                        L("calendar.last_day"),
                        selection: Binding { lastDay.date } set: { lastDay = CalendarDay($0) },
                        in: days.lowerBound.date...days.upperBound.date,
                        displayedComponents: .date
                    )
                    Stepper(value: $count, in: 1...SurpriseCalendar.maxBoxes) {
                        LabeledContent(L("calendar.boxes"), value: String(count))
                    }
                    Picker(L("calendar.theme"), selection: $theme) {
                        ForEach(themes, id: \.self) { Text(themeName($0)).tag($0) }
                    }
                    ThemeSample(theme: theme ?? occasion.theme, lastDay: lastDay)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                } footer: {
                    Text(summary).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .settingsForm()
            .controlSize(.regular)
            // Alto quanto le sue voci, con il pulsante subito sotto.
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
            // Il modulo ha un suo bordo: così è allineato al titolo.
            .padding(.horizontal, -20)
            HStack {
                Spacer()
                saveButton.keyboardShortcut(.defaultAction)
            }
        }
        .frame(maxWidth: 640)
    }
    #endif

    private var saveButton: some View {
        Button { model.planCalendar(occasion: occasion, title: title, lastDay: lastDay, boxes: count, theme: theme) } label: {
            Label(isNew ? L("calendar.create") : L("calendar.save"), systemImage: "checkmark")
        }
        .buttonStyle(.borderedProminent)
    }

    private var themes: [CalendarTheme?] { [nil] + CalendarTheme.allCases }

    private func themeName(_ choice: CalendarTheme?) -> String {
        choice?.name ?? L("calendar.theme_auto", occasion.theme.name)
    }

    private var titlePrompt: String { "\(L("calendar.title_field")): \(occasion.defaultTitle)" }

    private var titleText: Binding<String> {
        Binding { title } set: { title = String($0.prefix(SurpriseCalendar.maxTitle)) }
    }

    private var summary: String {
        let first = L("calendar.first_day", (lastDay - (count - 1)).long)
        guard isNew else { return first }
        return first + "\n" + (model.collectionIsDemo ? L("calendar.from_demo") : L("calendar.from_collection", model.collectionTitle))
    }

    private func choose(_ choice: CalendarOccasion) {
        // Data e caselle già scelte per un calendario in corso non si toccano.
        if isNew, choice != occasion {
            lastDay = choice.suggestedLastDay(from: .today)
            count = choice.boxes
        }
        // Cambiando occasione si riparte dal suo aspetto: quello scelto prima era per un'altra.
        if choice != occasion { theme = nil }
        occasion = choice
    }
}

/// Tre caselle di prova, per vedere l'aspetto mentre lo si sceglie: la prima è da aprire.
private struct ThemeSample: View {
    let theme: CalendarTheme
    let lastDay: CalendarDay

    var body: some View {
        HStack(spacing: tv(20, mac: 8)) {
            ForEach(1...3, id: \.self) { number in
                BoxLabel(
                    box: SurpriseCalendar.Box(number: number),
                    day: lastDay - (3 - number),
                    color: theme.color(number),
                    look: number == 1 ? .ready : .closed,
                    size: CGSize(width: tv(150, mac: 66), height: tv(110, mac: 52)),
                    symbol: theme.symbol
                )
                .clipShape(RoundedRectangle(cornerRadius: tv(16, mac: 8), style: .continuous))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Le caselle da preparare: quelle scelte a mano hanno un segno, le altre sono una sorpresa per tutti.
struct CalendarEditView: View {
    @Environment(AppModel.self) private var model
    @State private var confirming = false

    var body: some View {
        let session = model.calendar
        ZStack {
            Theme.background.ignoresSafeArea()
            if let calendar = session.calendar { content(calendar, session) }
        }
        .confirmationDialog(L("calendar.delete_question"), isPresented: $confirming, titleVisibility: .visible) {
            Button(L("calendar.delete"), role: .destructive) { model.deleteCalendar() }
            Button(L("action.cancel"), role: .cancel) {}
        } message: {
            Text(L("calendar.delete_body"))
        }
        .onAppear { session.fill() }
    }

    private func content(_ calendar: SurpriseCalendar, _ session: CalendarSession) -> some View {
        let chosen = calendar.boxes.filter(\.chosen).count
        let ready = calendar.boxes.filter { $0.media != nil }.count
        return VStack(alignment: .leading, spacing: tv(30, mac: 14)) {
            ScreenTitle(
                title: L("calendar.prepare_title"),
                subtitle: session.filling ? L("calendar.filling", ready, calendar.boxes.count) : L("calendar.counts", chosen, calendar.boxes.count - chosen)
            )
            HStack(spacing: tv(24, mac: 8)) {
                NavigationLink(value: Route.calendarPhone) { Label(L("calendar.from_phone"), systemImage: "iphone") }
                NavigationLink(value: Route.calendarSetup) { Label(L("calendar.plan"), systemImage: "calendar") }
                Button { session.drawAgain() } label: { Label(L("calendar.draw_again"), systemImage: "dice") }
                    .disabled(session.filling)
                Button(role: deleteRole) { confirming = true } label: { Label(L("calendar.delete"), systemImage: "trash") }
            }
            .focusSection()
            BoxGrid(calendar: calendar) { box, size in
                let label = BoxLabel(
                    box: box,
                    day: calendar.day(of: box.number),
                    color: calendar.look.color(box.number),
                    look: box.opened ? .opened : .closed,
                    size: size,
                    picture: box.opened ? session.picture(of: box) : nil,
                    // Le sorprese non dicono nemmeno se sono già state pescate.
                    mark: box.opened ? "checkmark" : box.chosen ? (box.media?.video == true ? "film" : "photo") : box.note != nil ? "heart.fill" : nil
                )
                // Aperta, non si cambia più: si guarda soltanto. (Un collegamento disattivato perderebbe gli
                // angoli su tvOS e sbiadirebbe fino a non leggersi sul Mac.)
                if box.opened {
                    label.clipShape(RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
                } else {
                    NavigationLink(value: Route.calendarBox(box.number)) { label }.cardButtonStyle()
                }
            }
            .focusSection()
        }
    }
}

/// Una casella: che cosa c'è dentro e la dedica da leggere quando si apre.
struct CalendarBoxView: View {
    @Environment(AppModel.self) private var model
    @State private var note = ""
    @State private var loaded = false
    let number: Int

    var body: some View {
        let session = model.calendar
        ZStack {
            Theme.background.ignoresSafeArea()
            if let calendar = session.calendar, let box = calendar.box(number) { content(calendar, box, session) }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            note = session.calendar?.box(number)?.note ?? ""
        }
        // Si salva anche tornando indietro, senza cercare un pulsante.
        .onDisappear { save() }
    }

    private func content(_ calendar: SurpriseCalendar, _ box: SurpriseCalendar.Box, _ session: CalendarSession) -> some View {
        HStack(alignment: .top, spacing: tv(64, mac: 24)) {
            inside(calendar, box, session)
                .aspectRatio(4 / 3, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: tv(28, mac: 12), style: .continuous))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            VStack(alignment: .leading, spacing: tv(28, mac: 12)) {
                ScreenTitle(title: L("calendar.box", number), subtitle: calendar.day(of: number).long)
                Text(box.chosen ? L("calendar.box_chosen") : L("calendar.box_surprise"))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                NavigationLink(value: Route.calendarPick(number)) {
                    Label(box.chosen ? L("calendar.choose_other") : L("calendar.choose"), systemImage: "photo.on.rectangle.angled")
                }
                if box.chosen {
                    Button { session.surprise(number) } label: { Label(L("calendar.surprise_again"), systemImage: "dice") }
                }
                TextField(L("calendar.note"), text: Binding { note } set: { note = String($0.prefix(SurpriseCalendar.maxNote)) }, axis: noteAxis)
                    .onSubmit { save() }
                    #if os(macOS)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(3...6)
                    #endif
            }
            .frame(width: tv(720, mac: 300), alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Sul Mac una dedica lunga va a capo nel suo campo; su Apple TV si scrive nella tastiera a tutto schermo.
    private var noteAxis: Axis {
        #if os(tvOS)
        return .horizontal
        #else
        return .vertical
        #endif
    }

    @ViewBuilder
    private func inside(_ calendar: SurpriseCalendar, _ box: SurpriseCalendar.Box, _ session: CalendarSession) -> some View {
        if box.chosen, let picture = session.picture(of: box) {
            // La foto intera, con intorno la sua sfocatura.
            ZStack {
                BlurredBackdrop(photo: picture)
                PhotoImage(photo: picture, maxPixelSize: 1920)
            }
        } else {
            Theme.panel(0.14).overlay {
                Image(systemName: box.chosen ? "film" : calendar.look.symbol ?? "gift.fill")
                    .font(.system(size: tv(200, mac: 80)))
                    .foregroundStyle(calendar.look.color(number))
                    .accessibilityHidden(true)
            }
        }
    }

    private func save() {
        guard loaded, let box = model.calendar.calendar?.box(number), note.trimmingCharacters(in: .whitespacesAndNewlines) != box.note ?? "" else { return }
        model.calendar.setNote(number, note)
    }
}

/// La raccolta in uso, da cui scegliere che cosa mettere nella casella.
struct CalendarPickView: View {
    #if os(tvOS)
    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 40), count: 5)
    #else
    private static let columns = [GridItem(.adaptive(minimum: 130, maximum: 200), spacing: 10)]
    #endif

    @Environment(AppModel.self) private var model
    @State private var photos: [Photo] = []
    let number: Int

    var body: some View {
        let copying = model.calendar.copying
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: tv(32, mac: 14)) {
                ScreenTitle(title: L("calendar.pick_title"), subtitle: copying ? L("calendar.copying") : L("calendar.box", number))
                ScrollView {
                    LazyVGrid(columns: Self.columns, spacing: tv(40, mac: 10)) {
                        ForEach(photos) { photo in
                            Button { choose(photo) } label: { cell(photo) }
                                .cardButtonStyle()
                        }
                    }
                    .padding(.vertical, tv(30, mac: 0))
                }
                .cardScroll()
            }
            if copying {
                ProgressView()
                    .padding(tv(40, mac: 20))
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: tv(24, mac: 12), style: .continuous))
            }
        }
        .onAppear { photos = model.calendarCollection }
    }

    private func cell(_ photo: Photo) -> some View {
        Theme.panel(0.14)
            .aspectRatio(4 / 3, contentMode: .fit)
            .overlay { PhotoImage(photo: photo, fitMode: .crop, maxPixelSize: 480, placeholder: false) }
            .overlay(alignment: .bottomTrailing) {
                if photo.isVideo {
                    Image(systemName: "play.circle.fill").font(.system(size: tv(44, mac: 20))).foregroundStyle(.white).shadow(radius: 4).padding(tv(14, mac: 6))
                }
            }
            .clipped()
            .accessibilityLabel(photo.title)
    }

    private func choose(_ photo: Photo) {
        model.calendar.choose(number, photo) {
            if model.path.last == .calendarPick(number) { model.goBack() }
        }
    }
}

/// QR della pagina con cui si riempiono le caselle dal telefono: resta aperta finché si vede questa schermata.
struct CalendarPhoneView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let session = model.calendar
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: tv(48, mac: 20)) {
                ScreenTitle(title: L("calendar.phone_title"), subtitle: L("calendar.phone_body"), systemImage: "calendar")
                HStack(alignment: .top, spacing: tv(72, mac: 28)) {
                    switch session.pageURL {
                    case nil: ProgressView().frame(width: tv(420, mac: 220), height: tv(420, mac: 220))
                    case ""?: Text(L("error.google_no_network")).font(.title3).foregroundStyle(Theme.secondaryText)
                    case let url?: QRCodeView(text: url, accessibilityLabel: L("calendar.phone_qr"), size: tv(420, mac: 220))
                    }
                    VStack(alignment: .leading, spacing: tv(24, mac: 10)) {
                        Text(L("calendar.phone_network"))
                            .foregroundStyle(Theme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                        if let calendar = session.calendar {
                            let chosen = calendar.boxes.filter(\.chosen).count
                            // Si aggiorna mentre dal telefono arrivano le foto.
                            Text(L("calendar.counts", chosen, calendar.boxes.count - chosen)).font(.title3.bold())
                        }
                    }
                    .frame(maxWidth: tv(860, mac: 420), alignment: .leading)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .passiveScreen()
        .onAppear { session.startPage() }
        .onDisappear { session.stopPage() }
    }
}
