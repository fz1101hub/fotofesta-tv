import FotoFestaCore
import SwiftUI

/// Numero minimo di foto perché i giochi abbiano senso.
let minimumGamePhotos = 2

struct GamesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        // I giochi usano solo le foto: i video si guardano nello slideshow.
        let playable = model.stillPhotos.count >= minimumGamePhotos
        let whoTookItPlayable = WhoTookIt.canPlay(model.photos)
        // I sondaggi si votano dai telefoni: servono la festa e la pagina raggiungibile.
        let partyOn = model.guests.active && model.guests.url != nil
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: pageSpacing) {
                ScreenTitle(title: L("games.title"), subtitle: L("games.subtitle"), systemImage: "puzzlepiece.fill")
                // Fila di schede come le altre di tvOS: con più giochi scorre di lato. Sul Mac una griglia.
                CardShelf(spacing: 44, minimum: 260, scrolls: true) {
                    gameCard(L("games.memory_title"), L("games.memory_body"), "square.grid.2x2.fill", .memory, enabled: playable)
                    gameCard(L("games.mystery_title"), L("games.mystery_body"), "eye.fill", .mystery, enabled: playable)
                    gameCard(L("games.puzzle_title"), L("games.puzzle_body"), "puzzlepiece.fill", .puzzle, enabled: playable)
                    // Si gioca solo con le foto della festa: senza, la scheda spiega cosa serve.
                    gameCard(
                        L("games.who_title"),
                        whoTookItPlayable ? L("games.who_body") : L("games.who_unavailable"),
                        "camera.fill",
                        .whoTookIt,
                        enabled: whoTookItPlayable
                    )
                    // Sul Mac queste due hanno una voce nella barra laterale.
                    #if os(tvOS)
                    gameCard(L("games.shows_title"), L("games.shows_body"), "theatermasks.fill", .shows, enabled: true)
                    gameCard(
                        L("games.party_title"),
                        partyOn ? L("games.party_body") : L("games.poll_unavailable"),
                        "party.popper.fill",
                        .partyGames,
                        enabled: partyOn
                    )
                    #endif
                    gameCard(
                        L("games.poll_title"),
                        partyOn ? L("games.poll_body") : L("games.poll_unavailable"),
                        "chart.bar.fill",
                        .poll,
                        enabled: partyOn
                    )
                    gameCard(L("games.lottery_title"), L("games.lottery_body"), "dice.fill", .lottery, enabled: true)
                    if model.showsEverything {
                        gameCard(L("booth.title"), L("booth.subtitle"), "camera.on.rectangle.fill", .photoBooth, enabled: true)
                        gameCard(L("games.differences_title"), L("games.differences_body"), "magnifyingglass", .differences, enabled: playable)
                        gameCard(L("games.quiz_hosts_title"), L("games.quiz_hosts_body"), "questionmark.bubble.fill", .quizHosts, enabled: true)
                        gameCard(L("games.quiz_kids_title"), L("games.quiz_kids_body"), "figure.and.child.holdinghands", .quizKids, enabled: true)
                        Button { model.startDirector() } label: {
                            GameCardLabel(
                                title: L("games.director_title"),
                                subtitle: partyOn ? L("games.director_body") : L("games.poll_unavailable"),
                                systemImage: "video.fill",
                                artwork: "demo_birthday.jpg"
                            )
                        }
                        .cardButtonStyle()
                        .disabled(!partyOn)
                        Button { model.startQuiet() } label: {
                            GameCardLabel(
                                title: L("games.quiet_title"),
                                subtitle: partyOn ? L("games.quiet_body") : L("games.poll_unavailable"),
                                systemImage: "iphone.slash",
                                artwork: "demo_mountains.jpg"
                            )
                        }
                        .cardButtonStyle()
                        .disabled(!partyOn)
                    } else {
                        Button { model.showAllHubs = true } label: {
                            GameCardLabel(
                                title: L("hub.show_all"),
                                subtitle: L("hub.show_all_games"),
                                systemImage: "square.grid.2x2",
                                artwork: "demo_mountains.jpg"
                            )
                        }
                        .cardButtonStyle()
                    }
                }
                Text(playable ? L("games.active_collection", model.stillPhotos.count) : L("games.need_photos", minimumGamePhotos))
                    .foregroundStyle(Theme.secondaryText)
                Spacer(minLength: 0)
            }
        }
    }

    private func gameCard(_ title: String, _ subtitle: String, _ image: String, _ route: Route, enabled: Bool) -> some View {
        NavigationLink(value: route) {
            GameCardLabel(title: title, subtitle: subtitle, systemImage: image, artwork: artwork(for: route))
        }
        .cardButtonStyle()
        .disabled(!enabled)
    }

    private func artwork(for route: Route) -> String {
        switch route {
        case .memory: return "demo_coast.jpg"
        case .puzzle: return "demo_picnic.jpg"
        case .whoTookIt: return "demo_birthday.jpg"
        case .poll: return "demo_picnic.jpg"
        case .lottery: return "demo_coast.jpg"
        default: return "demo_mountains.jpg"
        }
    }
}

/// Scheda di un gioco, nello stile delle schede di tvOS: foto demo, icona, nome e descrizione. Sul Mac
/// come nelle altre griglie, senza foto.
private struct GameCardLabel: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let artwork: String

    #if os(macOS)
    var body: some View { HubTileLabel(title: title, text: subtitle, systemImage: systemImage) }
    #else
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            PhotoImage(photo: Photo(id: "artwork:\(artwork)", title: title, source: .bundled(fileName: artwork)), fitMode: .crop, maxPixelSize: 1200, placeholder: false)
                .accessibilityHidden(true)
            LinearGradient(colors: [.clear, .black.opacity(0.9)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: systemImage).font(.system(size: 48, weight: .semibold))
                Text(title).font(.title2.bold())
                Text(subtitle).font(.callout).foregroundStyle(Theme.secondaryText).lineLimit(2)
            }
            .foregroundStyle(.white)
            .padding(36)
        }
        .frame(width: 540, height: 304)
        .accessibilityElement(children: .combine)
    }
    #endif
}

struct MemoryGameView: View {
    @Environment(AppModel.self) private var model
    @State private var cards: [Card] = []
    @State private var moves = 0
    @State private var checking = false
    @State private var gameID = UUID()

    struct Card: Identifiable {
        let id: Int
        let photo: Photo
        var revealed = false
        var matched = false
    }

    var body: some View {
        let complete = !cards.isEmpty && cards.allSatisfy(\.matched)
        VStack(alignment: .leading, spacing: stage(32)) {
            HStack {
                VStack(alignment: .leading, spacing: stage(8)) {
                    Text(L("memory.kicker", moves)).font(stageFont(.headline)).foregroundStyle(Theme.secondaryText)
                    Text(complete ? L("memory.complete", moves) : L("memory.find_pairs")).font(stageFont(.title).bold())
                }
                Spacer()
                Button(L("memory.new_game")) { newGame() }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: stage(32)), count: 4), spacing: stage(32)) {
                ForEach(cards.indices, id: \.self) { index in
                    Button {
                        reveal(index)
                    } label: {
                        cardFace(cards[index], position: index)
                    }
                    .cardButtonStyle()
                }
            }
            Spacer(minLength: 0)
        }
        .padding(tv(64, mac: 0))
        .background(Theme.background.ignoresSafeArea())
        .onAppear { if cards.isEmpty { newGame() } }
        // Le foto arrivate intanto bastano per cominciare.
        .onChange(of: model.stillPhotos.count) { if cards.isEmpty { newGame() } }
        .windowTitle(L("games.memory_title"))
    }

    @ViewBuilder
    private func cardFace(_ card: Card, position: Int) -> some View {
        ZStack {
            if card.revealed || card.matched {
                PhotoImage(photo: card.photo, fitMode: .crop, maxPixelSize: 800, accessibilityLabel: card.matched ? L("memory.card_matched", card.photo.title) : card.photo.title)
            } else {
                LinearGradient(colors: [Theme.panel(0.34), Theme.panel(0.16)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Text("?").font(.system(size: stage(80), weight: .bold)).foregroundStyle(Theme.text)
                    .accessibilityLabel(Text(L("memory.card_covered", position + 1)))
            }
        }
        .frame(height: stage(220))
    }

    private func newGame() {
        let chosen = Array(model.stillPhotos.shuffled().prefix(4))
        cards = (chosen + chosen).shuffled().enumerated().map { Card(id: $0.offset, photo: $0.element) }
        moves = 0
        checking = false
        gameID = UUID()
    }

    private func reveal(_ index: Int) {
        guard !checking, cards.indices.contains(index), !cards[index].revealed, !cards[index].matched else { return }
        cards[index].revealed = true
        let open = cards.indices.filter { cards[$0].revealed && !cards[$0].matched }
        guard open.count == 2 else { return }
        moves += 1
        checking = true
        let same = cards[open[0]].photo.id == cards[open[1]].photo.id
        let game = gameID
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: same ? 450_000_000 : 900_000_000)
            // Una nuova partita nel frattempo invalida il controllo (gli id delle carte sono solo posizioni).
            guard gameID == game else { return }
            for position in open {
                if same { cards[position].matched = true } else { cards[position].revealed = false }
            }
            checking = false
        }
    }
}

struct MysteryGameView: View {
    @Environment(AppModel.self) private var model
    @State private var round: MysteryRound?
    @State private var revealed = false
    @State private var hintLevel = 0
    @State private var feedback = L("mystery.prompt")
    /// Con i telefoni rispondono gli invitati: la foto si fa più nitida da sola ogni tanto e il
    /// telecomando mostra la risposta.
    @State private var phoneMode = false
    @FocusState private var newPhotoFocused: Bool

    private static let phoneHintDelay: Duration = .seconds(8)

    /// Indirizzo della pagina della festa: il gioco con i telefoni c'è solo durante la festa.
    private var phoneURL: String? { model.guests.active ? model.guests.url : nil }
    private var phoneGame: PhoneGame { model.guests.phoneGame }
    private var answer: Photo? { round?.answer.photo }
    private var choices: [MysteryRound.Choice] { round?.choices ?? [] }

    var body: some View {
        HStack(spacing: stage(56)) {
            VStack(spacing: stage(28)) {
                ZStack {
                    Theme.panel(0.12)
                    if let answer {
                        PhotoImage(photo: answer, fitMode: .crop, maxPixelSize: 1600, accessibilityLabel: revealed ? answer.title : L("mystery.hidden_photo"))
                            .blur(radius: revealed ? 0 : stage(CGFloat(40 - hintLevel * 12)))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: stage(28)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if phoneMode, let phoneURL {
                    PhonePlayPanel(game: phoneGame, url: phoneURL, revealed: revealed)
                }
            }

            VStack(alignment: .leading, spacing: stage(24)) {
                Text(L("games.mystery_title")).font(stageFont(.headline)).foregroundStyle(Theme.secondaryText)
                Text(round.map { revealed ? L("mystery.solved", $0.answer.label) : L("mystery.question") } ?? L("mystery.need_names"))
                    .font(stageFont(.title2).bold())
                    .fixedSize(horizontal: false, vertical: true)
                if phoneMode {
                    VStack(spacing: stage(12)) {
                        ForEach(choices) { choice in
                            ChoiceLabel(text: choice.label, highlighted: revealed && choice.id == answer?.id)
                        }
                    }
                    if !revealed {
                        Button(L("phone.reveal")) {
                            phoneGame.reveal()
                            revealed = true
                            newPhotoFocused = true
                        }
                    }
                } else {
                    if round != nil { Text(feedback).font(stageFont(.title3).bold()).fixedSize(horizontal: false, vertical: true) }
                    ForEach(choices) { choice in
                        Button(choice.label) { choose(choice) }
                            .disabled(revealed)
                    }
                }
                Button(L("mystery.new_photo")) { newRound() }
                    .focused($newPhotoFocused)
                if phoneURL != nil {
                    Button(phoneMode ? L("phone.mode_remote") : L("phone.mode_phones")) { togglePhoneMode() }
                }
            }
            .frame(width: stage(640), alignment: .leading)
        }
        .padding(tv(64, mac: 0))
        .background(Theme.background.ignoresSafeArea())
        .windowTitle(L("games.mystery_title"))
        .onAppear { if answer == nil { newRound() } }
        // Le foto arrivate intanto possono bastare per cominciare.
        .onChange(of: model.stillPhotos.count) { if answer == nil { newRound() } }
        .onDisappear {
            if phoneMode { phoneGame.stop() }
        }
        // Se la festa finisce durante la partita si torna al telecomando.
        .onChange(of: phoneURL) { _, url in
            if url == nil, phoneMode { togglePhoneMode() }
        }
        // Con i telefoni nessuno sbaglia dal telecomando: la foto si fa più nitida col tempo.
        .task(id: "\(answer?.id ?? "")|\(phoneMode)") {
            guard phoneMode else { return }
            for _ in 0..<2 {
                try? await Task.sleep(for: Self.phoneHintDelay)
                guard !Task.isCancelled else { return }
                if !revealed { hintLevel = min(hintLevel + 1, 2) }
            }
        }
    }

    private func choose(_ choice: MysteryRound.Choice) {
        if choice.id == answer?.id {
            revealed = true
            feedback = L("mystery.correct")
            // Le scelte si disattivano: il fuoco passa a "Nuova foto".
            newPhotoFocused = true
        } else {
            hintLevel = min(hintLevel + 1, 2)
            feedback = L("mystery.wrong")
        }
    }

    private func newRound() {
        let photos = model.stillPhotos
        guard photos.count >= minimumGamePhotos else { return }
        let time: (Date) -> String = { $0.formatted(date: .omitted, time: .shortened) }
        // Tutte con lo stesso titolo e la stessa ora: non c'è niente da indovinare.
        guard let next = MysteryRound(photos: photos, lastAnswer: answer?.id, time: time) else { return }
        round = next
        revealed = false
        hintLevel = 0
        feedback = L("mystery.prompt")
        if phoneMode { ask() }
    }

    /// Cambiando modalità a foto già indovinata si passa alla prossima.
    private func togglePhoneMode() {
        let resolved = revealed
        phoneMode.toggle()
        if phoneMode {
            phoneGame.resetScores()
        } else {
            phoneGame.stop()
        }
        if resolved {
            newRound()
        } else if phoneMode {
            ask()
        }
    }

    /// La domanda va alla pagina della festa: i telefoni mostrano i titoli tra cui scegliere.
    private func ask() {
        guard let answer, let correct = choices.firstIndex(where: { $0.id == answer.id }) else { return }
        phoneGame.ask(question: L("mystery.question"), choices: choices.map(\.label), correct: correct)
    }
}
