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
    @State private var game: MemoryGame?
    @State private var level = MemoryLevel.easy
    @State private var teams = false
    /// Cambia a ogni partita: il controllo in sospeso di quella di prima non vale più.
    @State private var gameID = UUID()
    @Namespace private var namespace
    @Environment(\.resetFocus) private var resetFocus

    var body: some View {
        VStack(alignment: .leading, spacing: stage(32)) {
            HStack(spacing: stage(24)) {
                VStack(alignment: .leading, spacing: stage(8)) {
                    Text(kicker).font(stageFont(.headline)).foregroundStyle(Theme.secondaryText)
                    Text(headline).font(stageFont(.title).bold()).lineLimit(2).minimumScaleFactor(0.6)
                }
                Spacer(minLength: 0)
                if game == nil {
                    // Senza carte non c'è niente da premere: così il telecomando parte dalla prima.
                    EmptyView()
                } else if game?.fresh == true {
                    let levels = MemoryGame.levels(photos: model.stillPhotos.count)
                    if levels.count > 1 {
                        Button(L("memory.level", levelName)) {
                            level = levels[((levels.firstIndex(of: level) ?? 0) + 1) % levels.count]
                            newGame()
                        }
                    }
                    Button(L(teams ? "memory.solo" : "memory.teams")) {
                        teams.toggle()
                        newGame()
                    }
                } else {
                    Button(L("memory.new_game")) {
                        newGame()
                        resetFocus(in: namespace)
                    }
                }
            }
            if let game {
                // Tre righe stanno sullo schermo con il titolo intero solo un po' più basse e più vicine.
                let many = game.cards.count > 8
                VStack(spacing: stage(many ? 24 : 32)) {
                    ForEach(Array(stride(from: 0, to: game.cards.count, by: game.columns)), id: \.self) { start in
                        HStack(spacing: stage(32)) {
                            ForEach(start..<(start + game.columns), id: \.self) { index in
                                if index < game.cards.count {
                                    Button { reveal(index) } label: { cardFace(game.cards[index], height: many ? 196 : 300) }
                                        .cardButtonStyle()
                                        .prefersDefaultFocus(index == 0, in: namespace)
                                } else {
                                    Color.clear.frame(height: 0)
                                }
                            }
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(tv(64, mac: 0))
        .background(Theme.background.ignoresSafeArea())
        .focusScope(namespace)
        .onAppear(perform: begin)
        // Le foto arrivate intanto bastano per cominciare.
        .onChange(of: model.stillPhotos.count) {
            guard game == nil else { return }
            begin()
            // Le carte sono comparse a schermata già aperta: il telecomando riparte dalla prima.
            Task { @MainActor in resetFocus(in: namespace) }
        }
        .windowTitle(L("games.memory_title"))
    }

    private var levelName: String {
        switch level {
        case .easy: L("puzzle.level_easy")
        case .medium: L("puzzle.level_medium")
        case .hard: L("puzzle.level_hard")
        }
    }

    private var names: [String] { ["A", "B"].map { L("taboo.side", $0) } }

    private var kicker: String {
        guard let game, game.teams else { return L("memory.kicker", game?.moves ?? 0) }
        return zip(names, game.scores).map { "\($0): \($1)" }.joined(separator: " · ")
    }

    private var headline: String {
        guard let game, game.teams else { return game?.complete == true ? L("memory.complete", game?.moves ?? 0) : L("memory.find_pairs") }
        guard game.complete else { return L("memory.turn", names[game.turn]) }
        return game.leader.map { L("teams.winner", names[$0]) } ?? L("teams.tie", names.joined(separator: " · "))
    }

    @ViewBuilder
    private func cardFace(_ card: MemoryGame.Card, height: CGFloat) -> some View {
        ZStack {
            if card.revealed || card.matched {
                PhotoImage(photo: card.photo, fitMode: .crop, maxPixelSize: 800, accessibilityLabel: card.matched ? L("memory.card_matched", card.photo.title) : card.photo.title)
            } else {
                LinearGradient(colors: [Theme.panel(0.34), Theme.panel(0.16)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Text("?").font(.system(size: stage(80), weight: .bold)).foregroundStyle(Theme.text)
                    .accessibilityLabel(Text(L("memory.card_covered", card.id + 1)))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: stage(height))
    }

    private func begin() {
        guard game == nil else { return }
        #if DEBUG
        let sample = ProcessInfo.processInfo.environment["FOTOFESTA_SCREENSHOT"] == "memory_teams"
        if sample {
            level = .hard
            teams = true
        }
        #endif
        newGame()
        #if DEBUG
        if sample, game != nil { reveal(3) }
        #endif
    }

    private func newGame() {
        guard !model.stillPhotos.isEmpty else { return }
        game = MemoryGame(photos: model.stillPhotos, level: level, teams: teams)
        gameID = UUID()
    }

    private func reveal(_ index: Int) {
        guard game?.reveal(index) == true else { return }
        let current = gameID
        let pause = game?.pair == true ? 450 : 900
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(pause))
            // Una nuova partita nel frattempo invalida il controllo.
            guard gameID == current else { return }
            game?.settle()
            if game?.complete == true { PartySynth.playFanfare() }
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
