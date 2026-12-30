import FotoFestaCore
import SwiftUI

// MARK: - Giochi con i telefoni: menu, gioco in corso, torneo, scommesse, brindisi e monete

/// Colori dei disegni, nello stesso ordine della tavolozza della pagina dei telefoni.
private let drawingColors: [Color] = [
    Color(red: 0.07, green: 0.07, blue: 0.07), Color(red: 0.9, green: 0.22, blue: 0.21), Color(red: 0.98, green: 0.55, blue: 0),
    Color(red: 0.99, green: 0.85, blue: 0.21), Color(red: 0.26, green: 0.63, blue: 0.28), Color(red: 0.12, green: 0.53, blue: 0.9),
    Color(red: 0.56, green: 0.14, blue: 0.67), .white,
]

extension PartyPlay.Kind {
    var title: String {
        switch self {
        case .drawGuess: L("play.title_draw_guess")
        case .drawingWall: L("play.title_wall")
        case .story: L("play.title_story")
        case .whisper: L("play.title_whisper")
        case .compliments: L("play.title_compliments")
        case .missions: L("play.title_missions")
        case .paparazzi: L("play.title_paparazzi")
        case .sameMoment: L("play.title_moment")
        case .recreate: L("play.title_recreate")
        case .mole: L("play.title_mole")
        case .capsule: L("play.title_capsule")
        case .caption: L("play.title_caption")
        case .truths: L("play.title_truths")
        case .potato: L("play.title_potato")
        case .likely: L("play.title_likely")
        case .cities: L("play.title_cities")
        case .mime: L("play.title_mime")
        case .dare: L("play.title_dare")
        case .rather: L("play.title_rather")
        case .closest: L("play.title_closest")
        case .know: L("play.title_know")
        case .dictionary: L("play.title_dictionary")
        case .taboo: L("play.title_taboo")
        case .wolves: L("play.title_wolves")
        case .sequence: L("play.title_sequence")
        case .merchant: L("play.title_merchant")
        case .talk: L("play.title_talk")
        case .timeline: L("play.title_timeline")
        case .clue: L("play.title_clue")
        case .comic: L("play.title_comic")
        case .dub: L("play.title_dub")
        }
    }

    var summary: String {
        switch self {
        case .drawGuess: L("play.body_draw_guess")
        case .drawingWall: L("play.body_wall")
        case .story: L("play.body_story")
        case .whisper: L("play.body_whisper")
        case .compliments: L("play.body_compliments")
        case .missions: L("play.body_missions")
        case .paparazzi: L("play.body_paparazzi")
        case .sameMoment: L("play.body_moment")
        case .recreate: L("play.body_recreate")
        case .mole: L("play.body_mole")
        case .capsule: L("play.body_capsule")
        case .caption: L("play.body_caption")
        case .truths: L("play.body_truths")
        case .potato: L("play.body_potato")
        case .likely: L("play.body_likely")
        case .cities: L("play.body_cities")
        case .mime: L("play.body_mime")
        case .dare: L("play.body_dare")
        case .rather: L("play.body_rather")
        case .closest: L("play.body_closest")
        case .know: L("play.body_know")
        case .dictionary: L("play.body_dictionary")
        case .taboo: L("play.body_taboo")
        case .wolves: L("play.body_wolves")
        case .sequence: L("play.body_sequence")
        case .merchant: L("play.body_merchant")
        case .talk: L("play.body_talk")
        case .timeline: L("play.body_timeline")
        case .clue: L("play.body_clue")
        case .comic: L("play.body_comic")
        case .dub: L("play.body_dub")
        }
    }

    var systemImage: String {
        switch self {
        case .drawGuess: "paintbrush.pointed.fill"
        case .drawingWall: "paintpalette.fill"
        case .story: "book.fill"
        case .whisper: "bubble.left.and.bubble.right.fill"
        case .compliments: "heart.fill"
        case .missions: "flag.fill"
        case .paparazzi: "camera.fill"
        case .sameMoment: "timer"
        case .recreate: "arrow.counterclockwise"
        case .mole: "magnifyingglass"
        case .capsule: "hourglass"
        case .caption: "text.bubble.fill"
        case .truths: "theatermasks.fill"
        case .potato: "flame.fill"
        case .likely: "hand.thumbsup.fill"
        case .cities: "textformat.abc"
        case .mime: "figure.wave"
        case .dare: "dice.fill"
        case .rather: "arrow.left.arrow.right"
        case .closest: "scope"
        case .know: "person.fill.questionmark"
        case .dictionary: "character.book.closed.fill"
        case .taboo: "nosign"
        case .wolves: "moon.stars.fill"
        case .sequence: "square.grid.2x2.fill"
        case .merchant: "tag.fill"
        case .talk: "music.mic"
        case .timeline: "clock.arrow.circlepath"
        case .clue: "eye.slash.fill"
        case .comic: "quote.bubble.fill"
        case .dub: "waveform"
        }
    }
}

private struct PlayTile: Identifiable {
    let id: String
    let title: String
    let body: String
    let systemImage: String
    let action: () -> Void
}

/// Tutti i giochi con i telefoni, in una griglia; in fondo i telefoni come luci.
struct PartyGamesView: View {
    @Environment(AppModel.self) private var model

    private var partyOn: Bool { model.guests.active && model.guests.url != nil }

    /// Un gruppo di giochi con il suo titolo; nella modalità Essenziale ce n'è uno solo, senza titolo.
    private struct TileGroup: Identifiable {
        let id: String
        let tiles: [PlayTile]
    }

    private func tile(_ kind: PartyPlay.Kind) -> PlayTile {
        PlayTile(id: kind.rawValue, title: kind.title, body: kind.summary, systemImage: kind.systemImage) { _ = model.startPlay(kind) }
    }

    private func tile(_ name: String, _ systemImage: String, action: @escaping () -> Void) -> PlayTile {
        let title = "play.title_" + name, body = "play.body_" + name
        return PlayTile(id: name, title: L(title), body: L(body), systemImage: systemImage, action: action)
    }

    private func tiles(_ kinds: PartyPlay.Kind...) -> [PlayTile] { kinds.map { tile($0) } }

    private var groups: [TileGroup] {
        var main = [tile("surprise", "shuffle") { model.startSurprise() }]
        main += tiles(.drawGuess, .drawingWall, .missions, .story)
        main.append(tile("tombola", "ticket.fill") { model.path.append(.tombola) })
        main.append(tile("tournament", "trophy.fill") { model.path.append(.tournament) })
        guard model.showsEverything else {
            main.append(PlayTile(id: Self.showAllID, title: L("hub.show_all"), body: L("hub.show_all_games"), systemImage: "square.grid.2x2") { model.showAllHubs = true })
            return [TileGroup(id: "", tiles: main)]
        }
        var prizes = [tile("teams", "person.3.fill") { model.path.append(.teams) }]
        prizes += tiles(.taboo, .wolves)
        prizes.append(tile("bingo", "square.grid.3x3.fill") { model.path.append(.bingo) })
        prizes.append(tile("toast", "wineglass.fill") { model.path.append(.toast) })
        prizes.append(tile("treasure", "qrcode") { model.startTreasure() })
        prizes.append(tile("bets", "banknote.fill") { model.path.append(.bets) })
        prizes.append(tile("coins", "dollarsign.circle.fill") { model.path.append(.coins) })
        return [
            TileGroup(id: "play.group_start", tiles: main + tiles(.merchant)),
            TileGroup(id: "play.group_photos", tiles: tiles(.talk, .clue, .comic, .timeline, .dub, .caption, .recreate, .paparazzi)),
            TileGroup(id: "play.group_people", tiles: tiles(.know, .rather, .likely, .truths, .dare, .compliments, .mole, .capsule)),
            TileGroup(id: "play.group_words", tiles: tiles(.cities, .dictionary, .whisper, .closest)),
            TileGroup(id: "play.group_action", tiles: tiles(.mime, .potato, .sequence, .sameMoment)),
            TileGroup(id: "play.group_prizes", tiles: prizes),
        ]
    }

    private static let showAllID = "show_all"

    #if os(macOS)
    private static let groupFont = Font.title3.bold()
    #else
    private static let groupFont = Font.headline
    #endif

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: tv(32, mac: 16)) {
                ScreenTitle(title: L("games.party_title"), subtitle: partyOn ? L("games.party_body") : L("games.poll_unavailable"), systemImage: "iphone")
                ScrollView {
                    LazyVGrid(columns: hubColumns, alignment: .leading, spacing: hubSpacing) {
                        ForEach(groups) { group in
                            Section {
                                ForEach(group.tiles) { tile in
                                    Button(action: tile.action) {
                                        HubTileLabel(title: tile.title, text: tile.body, systemImage: tile.systemImage)
                                    }
                                    .cardButtonStyle()
                                    .disabled(!partyOn && tile.id != Self.showAllID)
                                }
                            } header: {
                                if !group.id.isEmpty {
                                    Text(L(group.id)).font(Self.groupFont).foregroundStyle(Theme.secondaryText)
                                        .padding(.top, group.id == "play.group_start" ? 0 : tv(16, mac: 8))
                                        .accessibilityAddTraits(.isHeader)
                                }
                            }
                        }
                    }
                    .padding(.vertical, tv(30, mac: 0))
                }
                .cardScroll()
                HStack(spacing: tv(24, mac: 8)) {
                    Label(L("play.title_lights"), systemImage: "lightbulb.fill").font(.headline)
                    ForEach(PartyPlay.Lights.allCases, id: \.self) { lights in
                        SwitchButton(title: lightsName(lights), on: model.guests.lights == lights) { model.setLights(lights) }
                            .disabled(!partyOn)
                    }
                    Button(L("lights.off")) { model.setLights(nil) }
                        .disabled(!partyOn || model.guests.lights == nil)
                }
                .padding(.top, tv(12, mac: 0))
                .frame(maxWidth: .infinity, alignment: .leading)
                // Le schede che scorrono (senza ritaglio, per il fuoco) passano sotto questa riga.
                .background { Theme.background.ignoresSafeArea() }
            }
            if let url = model.treasureURL {
                TreasureOverlay(url: url, finders: model.guests.treasureFinders).padding(tv(40, mac: 0))
            }
        }
    }
}

private func lightsName(_ lights: PartyPlay.Lights) -> String {
    switch lights {
    case .rainbow: L("lights.rainbow")
    case .wave: L("lights.wave")
    case .pulse: L("lights.pulse")
    case .candle: L("lights.candle")
    }
}

/// Gioco in corso: cosa succede sui telefoni, con il QR della festa e le monete a lato.
struct PlayView: View {
    @Environment(AppModel.self) private var model
    @FocusState private var againFocused: Bool

    var body: some View {
        let game = model.guests.play
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: stage(32)) {
                ScreenTitle(title: game?.kind.title ?? L("games.party_title"), subtitle: game?.prompt)
                if let game {
                    HStack(alignment: .top, spacing: stage(48)) {
                        PlayContent(game: game)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        if hasSidePanel(game) {
                            PlaySidePanel(url: model.guests.url, game: game, coins: model.guests.coins, teams: model.guests.teams)
                                .frame(width: stage(460))
                        }
                    }
                    actions(game)
                }
                Spacer(minLength: 0)
            }
        }
        // È la TV a far scoppiare la patata e a fermare il tempo, anche se nessun telefono risponde.
        .task(id: game?.round) {
            while !Task.isCancelled, let current = model.guests.play, PartyPlay.timed.contains(current.kind), current.open {
                model.playTick()
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        // Finito il gioco il pulsante premuto sparisce, e tvOS sceglierebbe una riga dei risultati, che non si illumina.
        .onChange(of: game?.revealed, initial: true) { _, revealed in
            if revealed == true { againFocused = true }
        }
        .onDisappear { model.stopPlay() }
    }

    /// La tabella di "Nomi, cose, città", un villaggio numeroso e i giochi con le foto hanno bisogno di tutta la larghezza.
    private func hasSidePanel(_ game: PartyPlay.State) -> Bool {
        switch game.table {
        case let .wolves(village): return village.seats.count <= 12
        // Le foto vanno viste dal divano.
        case .merchant, .timeline, .clue, .comic: return false
        case let .stage(state): return state.phase != .show
        default: break
        }
        return game.kind != .cities || (!game.voting && !game.revealed)
    }

    /// Il pulsante che porta avanti il gioco.
    private enum Step { case vote, stop, reveal, choose, next(String), none }

    private func step(_ game: PartyPlay.State) -> Step {
        if game.revealed { return .none }
        switch game.table {
        case let .choice(state):
            if game.kind == .know { return state.personReady ? .reveal : .none }
            if game.kind == .dictionary, !game.voting { return state.answered > 0 ? .vote : .none }
            return .reveal
        case let .number(state): return state.question == nil ? .none : .reveal
        case let .wolves(state):
            switch state.phase {
            case .roles, .verdict: return .next("wolves.start_night")
            case .night: return .next("wolves.end_night")
            case .day: return .next("wolves.start_vote")
            default: return .next("wolves.end_vote")
            }
        // Qui a mandare avanti il gioco è il tempo.
        case .taboo, .sequence: return .none
        case let .merchant(state):
            // Mentre si annuncia com'è andata il pulsante resta, così il fuoco non finisce su "Nuovo turno".
            return .next(state.phase == .draw || state.sold ? "merchant.next_card" : "merchant.close_lot")
        case let .stage(state):
            switch state.phase {
            case .ready: return .next("stage.start")
            case .show: return .next(state.index < state.media.count - 1 ? "stage.next" : "stage.end")
            default: return .reveal
            }
        case let .timeline(state): return .next(state.phase == .guess ? "play.reveal" : "stage.next")
        case let .clue(state): return state.clue == nil ? .none : .reveal
        case let .comic(state): return game.voting ? .reveal : state.answered > 0 ? .vote : .none
        case nil: break
        }
        switch game.kind {
        case .compliments, .drawingWall, .potato, .mime: return .none
        case .cities: return game.voting ? .reveal : .stop
        // Chi non ha il telefono in mano sceglie a voce, e il pulsante lo preme chi ha il telecomando.
        case .dare: return game.dare == nil ? .choose : .reveal
        case .mole: return game.voting ? .reveal : .vote
        // Senza battute o senza le tre frasi non c'è niente da votare.
        case .caption: return game.entries.isEmpty ? .none : (game.voting ? .reveal : .vote)
        case .truths: return game.statements.isEmpty ? .none : .reveal
        default: return .reveal
        }
    }

    private func actions(_ game: PartyPlay.State) -> some View {
        HStack(spacing: stage(24)) {
            switch step(game) {
            case .vote: Button(L("play.vote")) { model.playVoting() }
            case .stop: Button(L("play.cities_stop")) { model.playVoting() }
            case .reveal: Button(L("play.reveal")) { model.playReveal() }
            case .choose:
                Button(L("play.dare_truth")) { model.chooseDare(false) }
                Button(L("play.dare_dare")) { model.chooseDare(true) }
            case let .next(label): Button(L(label)) { model.playVoting() }
            case .none: EmptyView()
            }
            Button(L("play.new_round")) { model.playAgain() }
                .focused($againFocused)
            if game.kind == .dare, model.adultDaresAllowed {
                Button(L(model.adultDares ? "play.dare_level_adult" : "play.dare_level_all")) { model.toggleAdultDares() }
            }
            if game.kind == .know, game.special != nil { Button(L("know.change")) { model.changePerson() } }
            if game.kind == .closest { Button(L("closest.ask")) { model.askGuest() } }
            if game.kind == .wolves || game.kind == .merchant {
                SwitchButton(title: L("tombola.voice"), systemImage: model.gameVoice ? "speaker.wave.2.fill" : "speaker.slash.fill", on: model.gameVoice) {
                    model.toggleGameVoice()
                }
            }
        }
    }
}

private struct PlayContent: View {
    @Environment(AppModel.self) private var model
    let game: PartyPlay.State

    var body: some View {
        switch game.kind {
        case .drawGuess:
            HStack(alignment: .top, spacing: stage(40)) {
                DrawingView(drawing: game.entries.last { $0.drawing != nil }?.drawing)
                    .frame(width: stage(560), height: stage(560))
                VStack(alignment: .leading, spacing: stage(14)) {
                    if let special = game.special { Text(L("play.drawer", special.name)).font(stageFont(.title2).bold()) }
                    if let winner = game.winner {
                        BigText(L("play.guessed", winner.name, game.secret ?? ""))
                    } else if game.revealed {
                        BigText(L("play.word", game.secret ?? ""))
                    } else {
                        // Se nessuno indovina: prima quante lettere, poi la prima.
                        if let word = game.secret {
                            TimelineView(.periodic(from: .now, by: 1)) { context in
                                if let hint = PartyPlay.hint(word, elapsed: context.date.timeIntervalSince(game.startedAt)) {
                                    Text(L("play.hint", hint)).font(stageFont(.title2).bold()).foregroundStyle(Theme.highlight).lineLimit(2).minimumScaleFactor(0.6)
                                }
                            }
                        }
                        ForEach(Array(game.entries.filter { $0.text != nil }.suffix(6).reversed())) { guess in
                            Text("\(guess.name ?? "?"): \(guess.text ?? "")").font(stageFont(.title3)).foregroundStyle(Theme.secondaryText).lineLimit(1)
                        }
                    }
                }
            }
        case .drawingWall:
            let drawings = game.entries.filter { $0.drawing != nil }.suffix(20)
            if drawings.isEmpty {
                Waiting(text: L("play.waiting"))
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: stage(24)), count: 5), spacing: stage(24)) {
                    ForEach(Array(drawings)) { entry in
                        VStack(alignment: .leading, spacing: stage(8)) {
                            DrawingView(drawing: entry.drawing).aspectRatio(1, contentMode: .fit)
                            Text(entry.name ?? "?").font(stageFont(.caption)).foregroundStyle(Theme.secondaryText).lineLimit(1)
                        }
                    }
                }
            }
        case .story, .capsule:
            if !game.revealed {
                Waiting(text: game.kind == .story ? LP("play.sentences", game.entries.count) : LP("play.capsule_entries", game.entries.count))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: stage(16)) {
                        if game.kind == .story, let start = game.secret { StoryLine(text: start, name: nil) }
                        ForEach(game.entries) { entry in StoryLine(text: entry.text ?? "", name: entry.name) }
                    }
                }
            }
        case .whisper:
            if !game.revealed {
                Waiting(text: L("play.whisper_steps", game.entries.count, PartyPlay.maxWhisperSteps))
            } else {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: stage(24)) {
                        if let start = game.secret { WhisperCard(text: start, drawing: nil, name: nil) }
                        ForEach(game.entries) { entry in WhisperCard(text: entry.text, drawing: entry.drawing, name: entry.name) }
                    }
                    .padding(.vertical, stage(20))
                }
                .scrollClipDisabled()
            }
        case .compliments:
            Waiting(text: L("play.compliments_hint"))
        case .missions, .paparazzi:
            VStack(alignment: .leading, spacing: stage(20)) {
                if game.kind == .paparazzi, let star = game.special { BigText(L("play.paparazzi_star", star.name)) }
                PhotoGrid(photos: model.playPhotos(round: game.round), empty: L("play.waiting_photos"))
            }
        case .sameMoment:
            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                let momentAt = game.momentAt ?? context.date
                let left = Int(momentAt.timeIntervalSince(context.date).rounded(.up))
                if left > 0 {
                    Waiting(text: L("play.moment_in", left), large: true)
                } else if context.date < momentAt.addingTimeInterval(PartyPlay.momentWindow) {
                    VStack(alignment: .leading, spacing: stage(20)) {
                        BigText(L("play.moment_now"))
                        PhotoGrid(photos: model.playPhotos(round: game.round), empty: nil)
                    }
                } else {
                    PhotoGrid(photos: model.playPhotos(round: game.round), empty: L("play.waiting_photos"))
                }
            }
        case .recreate:
            HStack(alignment: .top, spacing: stage(32)) {
                if let original = model.playPhoto {
                    VStack(alignment: .leading, spacing: stage(10)) {
                        Text(L("play.original").uppercased()).font(stageFont(.headline)).foregroundStyle(Theme.secondaryText)
                        PhotoImage(photo: original, fitMode: .contain, maxPixelSize: 1600)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Theme.panel(0.1), in: RoundedRectangle(cornerRadius: stage(24), style: .continuous))
                    }
                }
                PhotoGrid(photos: model.playPhotos(round: game.round), empty: L("play.waiting_photos"), columns: 2)
            }
        case .mole:
            VStack(alignment: .leading, spacing: stage(18)) {
                if game.revealed, let mole = game.special {
                    let caught = game.votes.first?.name == mole.name
                    BigText(caught ? L("play.mole_caught", mole.name) : L("play.mole_free", mole.name))
                    if let mission = game.secret { Text(L("play.mole_mission", mission)).font(stageFont(.title3)).foregroundStyle(Theme.secondaryText) }
                } else if game.voting {
                    Text(L("play.mole_voting")).font(stageFont(.title2).bold())
                    let total = max(game.votes.map(\.votes).reduce(0, +), 1)
                    ForEach(game.votes, id: \.name) { vote in
                        VoteBar(label: vote.name, votes: vote.votes, fraction: CGFloat(vote.votes) / CGFloat(total))
                    }
                } else {
                    Waiting(text: L("play.mole_playing"))
                }
            }
        case .caption:
            CaptionContent(game: game, photo: model.playPhoto)
        case .truths:
            TruthsContent(game: game)
        case .potato:
            PotatoContent(game: game)
        case .likely:
            LikelyContent(game: game)
        case .cities:
            CitiesContent(game: game)
        case .mime:
            MimeContent(game: game)
        case .dare:
            DareContent(game: game)
        case .rather, .closest, .know, .dictionary, .taboo, .wolves, .sequence:
            TableContent(game: game)
        case .merchant, .talk, .timeline, .clue, .comic, .dub:
            PhotoGameContent(game: game)
        }
    }
}

/// La foto e, accanto, quante battute sono arrivate, poi le battute da votare e alla fine la vincente.
private struct CaptionContent: View {
    let game: PartyPlay.State
    let photo: Photo?

    private var shown: [PartyPlay.Entry] {
        guard game.revealed else { return game.entries }
        return game.entries.sorted { game.entryVotes[$0.id, default: 0] > game.entryVotes[$1.id, default: 0] }
    }

    var body: some View {
        HStack(alignment: .top, spacing: stage(36)) {
            if let photo {
                PhotoImage(photo: photo, fitMode: .contain, maxPixelSize: 1600)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.panel(0.1), in: RoundedRectangle(cornerRadius: stage(24), style: .continuous))
                    .overlay(alignment: .bottom) {
                        if let best = game.best { WinningCaption(text: best.text ?? "", name: best.name, small: true).padding(stage(20)) }
                    }
            }
            VStack(alignment: .leading, spacing: stage(20)) {
                if !game.voting, !game.revealed {
                    Waiting(text: game.entries.isEmpty ? L("play.waiting_lines") : "\(LP("play.captions", game.entries.count))\n\n\(answersText(Set(game.entries.map(\.player)).count, game.waiting))")
                } else {
                    if let best = game.best {
                        Text(L("play.caption_winner", best.name ?? "?")).font(stageFont(.title3).bold()).foregroundStyle(Theme.highlight).lineLimit(2).minimumScaleFactor(0.7)
                    } else if game.revealed {
                        BigText(L("play.caption_none"))
                    } else {
                        Text(L("play.caption_vote")).font(stageFont(.title3).bold())
                        Text(answersText(game.entryVotes.values.reduce(0, +), game.waiting)).font(stageFont(.headline)).foregroundStyle(Theme.highlight)
                    }
                    ScrollView {
                        VStack(spacing: stage(14)) {
                            ForEach(shown) { entry in
                                CaptionLine(entry: entry, votes: game.revealed ? game.entryVotes[entry.id, default: 0] : nil, won: entry.id == game.best?.id)
                            }
                        }
                        .padding(.vertical, stage(12))
                    }
                    .scrollClipDisabled()
                    // Alla fine l'ordine cambia: la lista riparte dall'alto, dalla vincente.
                    .id(game.revealed)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

private struct CaptionLine: View {
    let entry: PartyPlay.Entry
    /// I voti e chi l'ha scritta si scoprono solo alla fine: si vota la battuta, non la persona.
    let votes: Int?
    let won: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: stage(4)) {
            Text(entry.text ?? "").font(stageFont(.headline)).lineLimit(3).minimumScaleFactor(0.8)
            if let votes {
                HStack(spacing: stage(16)) {
                    Text(entry.name ?? "?").font(stageFont(.callout)).lineLimit(1).opacity(0.8)
                    Spacer(minLength: 0)
                    Text(LP("poll.votes", votes)).font(stageFont(.callout).bold()).fixedSize()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(won ? Theme.onHighlight : Color.primary)
        .padding(.horizontal, stage(24))
        .padding(.vertical, stage(16))
        .background(won ? Theme.highlight : Theme.panel(0.12), in: RoundedRectangle(cornerRadius: stage(18), style: .continuous))
        .focusable()
    }
}

/// Didascalia vincente sopra la foto, come una vignetta: anche nello slideshow.
struct WinningCaption: View {
    let text: String
    let name: String?
    /// Accanto alle altre battute la foto è piccola: caratteri più piccoli e qualche riga in più.
    var small = false

    var body: some View {
        VStack(spacing: stage(6)) {
            Text("«\(text)»").font(small ? stageFont(.headline) : stageFont(.title2).bold()).foregroundStyle(.white).lineLimit(small ? 5 : 3).minimumScaleFactor(0.7)
            if let name { Text("💬 \(name)").font(stageFont(.callout)).foregroundStyle(Theme.onPhoto).lineLimit(1) }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, stage(small ? 24 : 36))
        .padding(.vertical, stage(small ? 14 : 18))
        .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: stage(24), style: .continuous))
    }
}

/// Le tre frasi; alla fine i voti e la bugia che si accende.
private struct TruthsContent: View {
    let game: PartyPlay.State

    var body: some View {
        let teller = game.special?.name ?? "?"
        if game.statements.isEmpty {
            Waiting(text: L("play.truths_writing", teller))
        } else {
            VStack(alignment: .leading, spacing: stage(20)) {
                HStack(spacing: stage(28)) {
                    Text(L("play.truths_question", teller)).font(stageFont(.title2).bold()).foregroundStyle(Theme.highlight).lineLimit(2).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    // Quanti hanno votato, senza dire che cosa: prima farebbe cambiare idea.
                    if !game.revealed { Text(answersText(game.statementVotes.reduce(0, +), game.waiting)).font(stageFont(.headline)).foregroundStyle(Theme.secondaryText).fixedSize() }
                }
                ForEach(Array(game.statements.enumerated()), id: \.offset) { index, statement in
                    row(index, statement)
                }
            }
        }
    }

    private func row(_ index: Int, _ statement: String) -> some View {
        let lie = game.lie == index
        let votes = game.statementVotes.indices.contains(index) ? game.statementVotes[index] : 0
        return HStack(spacing: stage(28)) {
            Text("\(index + 1)").font(stageFont(.title).bold()).foregroundStyle(lie ? Theme.onHighlight : Theme.highlight)
            Text(statement).font(statement.count > 50 ? stageFont(.headline) : stageFont(.title3)).lineLimit(3).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if game.revealed {
                VStack(alignment: .trailing, spacing: stage(4)) {
                    Text(L(lie ? "play.truths_false" : "play.truths_true")).font(stageFont(.headline))
                    Text(LP("poll.votes", votes)).font(stageFont(.callout))
                }
            }
        }
        .foregroundStyle(lie ? Theme.onHighlight : Color.primary)
        .padding(.horizontal, stage(36))
        .padding(.vertical, stage(8))
        // Tre righe alte uguali: con frasi lunghe l'ultima non deve restare schiacciata.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(lie ? Theme.highlight : Theme.panel(0.12), in: RoundedRectangle(cornerRadius: stage(24), style: .continuous))
    }
}

/// Chi ha in mano la patata, che trema; quando scoppia, la penitenza.
private struct PotatoContent: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let game: PartyPlay.State

    var body: some View {
        let name = game.special?.name ?? "?"
        VStack(spacing: stage(24)) {
            if game.revealed {
                Text(verbatim: "💥").font(.system(size: stage(170)))
                Text(L("play.potato_burst", name)).font(.system(size: stage(76), weight: .bold)).lineLimit(2).minimumScaleFactor(0.5)
                if let forfeit = game.secret { Text(L("play.potato_forfeit", forfeit)).font(stageFont(.title2).bold()) }
            } else {
                TimelineView(.animation(paused: reduceMotion)) { context in
                    Text(verbatim: "🥔").font(.system(size: stage(170)))
                        .rotationEffect(.degrees(reduceMotion ? 0 : sin(context.date.timeIntervalSinceReferenceDate * 22) * 7))
                }
                Text(L("play.potato_holder")).font(stageFont(.title2)).foregroundStyle(Theme.secondaryText)
                Text(name).font(.system(size: stage(96), weight: .bold)).lineLimit(2).minimumScaleFactor(0.5)
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(game.revealed ? Theme.onHighlight : Color.primary)
        .padding(stage(40))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(game.revealed ? Theme.highlight : Theme.panel(0.1), in: RoundedRectangle(cornerRadius: stage(32), style: .continuous))
    }
}

struct BigText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text).font(.system(size: stage(52), weight: .bold)).foregroundStyle(Theme.highlight).lineLimit(3).minimumScaleFactor(0.6)
    }
}

struct Waiting: View {
    let text: String
    var large = false

    var body: some View {
        Text(text)
            .font(large ? .system(size: stage(120), weight: .bold) : stageFont(.title2))
            .multilineTextAlignment(.center)
            .padding(stage(40))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.panel(0.1), in: RoundedRectangle(cornerRadius: stage(32), style: .continuous))
    }
}

private struct StoryLine: View {
    let text: String
    let name: String?

    var body: some View {
        VStack(alignment: .leading, spacing: stage(6)) {
            Text(text).font(stageFont(.title3))
            if let name { Text(name).font(stageFont(.callout)).foregroundStyle(Theme.secondaryText) }
        }
        .padding(.horizontal, stage(28))
        .padding(.vertical, stage(16))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel(0.1), in: RoundedRectangle(cornerRadius: stage(20), style: .continuous))
    }
}

private struct WhisperCard: View {
    let text: String?
    let drawing: String?
    let name: String?

    var body: some View {
        VStack(alignment: .leading, spacing: stage(10)) {
            if let drawing {
                DrawingView(drawing: drawing)
            } else {
                Text(text ?? "")
                    .font(stageFont(.title3).bold())
                    .multilineTextAlignment(.center)
                    .padding(stage(24))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.panel(0.18), in: RoundedRectangle(cornerRadius: stage(24), style: .continuous))
            }
            Text(name ?? L("play.whisper_start")).font(stageFont(.caption)).foregroundStyle(Theme.secondaryText).lineLimit(1)
        }
        .frame(width: stage(380), height: stage(430))
    }
}

private struct PhotoGrid: View {
    let photos: [Photo]
    let empty: String?
    var columns = 4

    var body: some View {
        if photos.isEmpty {
            if let empty { Waiting(text: empty) }
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: stage(20)), count: columns), spacing: stage(20)) {
                ForEach(photos.suffix(24)) { photo in
                    VStack(alignment: .leading, spacing: stage(6)) {
                        PhotoImage(photo: photo, fitMode: .crop, maxPixelSize: 600, placeholder: false)
                            .aspectRatio(16 / 10, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: stage(16), style: .continuous))
                        if let sender = photo.sender { Text(sender).font(stageFont(.caption)).foregroundStyle(Theme.secondaryText).lineLimit(1) }
                    }
                }
            }
        }
    }
}

struct VoteBar: View {
    let label: String
    let votes: Int
    let fraction: CGFloat

    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: stage(18), style: .continuous).fill(Theme.panel(0.14))
            GeometryReader { geometry in
                RoundedRectangle(cornerRadius: stage(18), style: .continuous)
                    .fill(Theme.panel(0.3))
                    .frame(width: geometry.size.width * min(max(fraction, 0), 1))
            }
            HStack {
                Text(label).font(stageFont(.headline)).lineLimit(1)
                Spacer(minLength: 16)
                Text(LP("poll.votes", votes)).font(stageFont(.headline))
            }
            .padding(.horizontal, stage(28))
        }
        .frame(height: stage(76))
        .animation(.easeOut(duration: 0.6), value: fraction)
    }
}

/// QR della festa e le monete dei primi tre, a lato del gioco.
private struct PlaySidePanel: View {
    let url: String?
    let game: PartyPlay.State
    let coins: [PartyPlay.Coins]
    let teams: PartyTeams.State?

    var body: some View {
        VStack(alignment: .leading, spacing: stage(18)) {
            if let url {
                HStack(alignment: .top, spacing: stage(20)) {
                    QRCodeView(text: url, accessibilityLabel: L("phone.scan"), size: stage(170))
                        .clipShape(RoundedRectangle(cornerRadius: stage(12), style: .continuous))
                    Text(L("phone.scan")).font(stageFont(.caption)).foregroundStyle(Theme.secondaryText).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let teams {
                Text(L("play.title_teams")).font(stageFont(.subheadline)).foregroundStyle(Theme.secondaryText)
                ForEach(Array(teams.teams.enumerated()), id: \.offset) { index, team in
                    HStack(spacing: stage(14)) {
                        Circle().fill(teamColor(index)).frame(width: stage(20), height: stage(20))
                        Text(team.name).lineLimit(1)
                        Spacer(minLength: 12)
                        Text("\(team.points)").font(stageFont(.callout).bold())
                    }
                    .font(stageFont(.callout))
                }
            }
            // Nel mimo le parole indovinate si leggono già a fianco.
            if !game.entries.isEmpty, game.kind != .mime { Text(LP("play.contributions", game.entries.count)).font(stageFont(.headline)) }
            if !coins.isEmpty {
                Text(L("play.title_coins")).font(stageFont(.subheadline)).foregroundStyle(Theme.secondaryText)
                ForEach(Array(coins.prefix(3).enumerated()), id: \.offset) { index, entry in
                    HStack {
                        Text("\(index + 1). \(entry.name)").lineLimit(1)
                        Spacer(minLength: 16)
                        Text(LP("coins.count", entry.coins)).foregroundStyle(Theme.secondaryText)
                    }
                    .font(stageFont(.callout))
                }
            }
        }
        .padding(stage(24))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: stage(24), style: .continuous))
    }
}

/// Disegno di un telefono: tratti colorati su fondo bianco, nelle coordinate 0–1 della tela.
struct DrawingView: View {
    let drawing: String?

    var body: some View {
        let strokes = drawing.map(PartyPlay.strokes) ?? []
        Canvas { context, size in
            let side = min(size.width, size.height)
            let width = side * 0.012
            for stroke in strokes {
                let color = drawingColors.indices.contains(stroke.color) ? drawingColors[stroke.color] : drawingColors[0]
                guard let first = stroke.points.first else { continue }
                if stroke.points.count == 1 {
                    let center = CGPoint(x: first.x * size.width, y: first.y * size.height)
                    context.fill(Path(ellipseIn: CGRect(x: center.x - width, y: center.y - width, width: width * 2, height: width * 2)), with: .color(color))
                    continue
                }
                var path = Path()
                path.move(to: CGPoint(x: first.x * size.width, y: first.y * size.height))
                for point in stroke.points.dropFirst() { path.addLine(to: CGPoint(x: point.x * size.width, y: point.y * size.height)) }
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .background(Color.white, in: RoundedRectangle(cornerRadius: stage(20), style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: stage(20), style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Foto nata in un gioco: la sua etichetta in alto al centro dello slideshow.
struct GameTagBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(stageFont(.headline))
            .foregroundStyle(Theme.onHighlight)
            .lineLimit(1)
            .padding(.horizontal, stage(28))
            .padding(.vertical, stage(12))
            .background(Theme.highlight, in: Capsule())
    }
}

/// Caccia al QR: il codice grande finché qualcuno non lo trova.
struct TreasureOverlay: View {
    let url: String
    var finders: [String] = []

    var body: some View {
        VStack(spacing: stage(14)) {
            Text(L("treasure.title")).font(stageFont(.headline)).foregroundStyle(Theme.highlight).multilineTextAlignment(.center)
            QRCodeView(text: url, accessibilityLabel: L("treasure.title"), size: stage(300))
                .clipShape(RoundedRectangle(cornerRadius: stage(16), style: .continuous))
            if !finders.isEmpty { Text(L("treasure.found", finders.joined(separator: " · "))).font(stageFont(.callout)) }
        }
        .padding(stage(28))
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: stage(32), style: .continuous))
    }
}

// MARK: - Torneo delle foto

/// Torneo a eliminazione: due foto alla volta, i telefoni votano, la più votata passa il turno.
struct TournamentView: View {
    @Environment(AppModel.self) private var model
    @State private var round: [Photo] = []
    @State private var winners: [Photo] = []
    @State private var match = 0
    @State private var started = false

    private var game: PhoneGame { model.guests.phoneGame }
    private var partyOn: Bool { model.guests.active && model.guests.url != nil }
    private var choices: [String] { [L("tournament.a"), L("tournament.b")] }

    var body: some View {
        let champion = round.count == 1 ? round.first : nil
        let pair: (Photo, Photo)? = champion == nil && round.count >= 2 && match * 2 + 1 < round.count ? (round[match * 2], round[match * 2 + 1]) : nil
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: stage(32)) {
                ScreenTitle(title: L("play.title_tournament"), subtitle: subtitle(champion: champion))
                if let champion {
                    PhotoImage(photo: champion, fitMode: .contain)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.panel(0.1), in: RoundedRectangle(cornerRadius: stage(32), style: .continuous))
                        // Il pulsante "Prossima sfida" è sparito: il fuoco passa alla foto vincitrice.
                        .passiveScreen()
                } else if let pair {
                    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                        let tally = game.tally()
                        let votes = [tally.first ?? 0, tally.count > 1 ? tally[1] : 0]
                        HStack(spacing: stage(40)) {
                            ForEach(0..<2, id: \.self) { index in
                                VStack(spacing: stage(16)) {
                                    PhotoImage(photo: index == 0 ? pair.0 : pair.1, fitMode: .contain, maxPixelSize: 1600)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        .background(Theme.panel(0.1), in: RoundedRectangle(cornerRadius: stage(24), style: .continuous))
                                    ChoiceLabel(text: "\(choices[index]) · \(LP("poll.votes", votes[index]))", highlighted: votes[index] > votes[1 - index])
                                }
                            }
                        }
                    }
                    Button(L("tournament.next")) { advance(pair) }
                }
                Spacer(minLength: 0)
            }
        }
        .onAppear {
            guard !started else { return }
            started = true
            let photos = model.stillPhotos.shuffled()
            round = Array(photos.prefix(photos.count >= 8 ? 8 : 4))
            if round.count >= 4, partyOn { ask() } else { round = [] }
        }
        .onDisappear { game.stop() }
    }

    private func subtitle(champion: Photo?) -> String {
        if !partyOn { return L("games.poll_unavailable") }
        if model.stillPhotos.count < 4 { return L("tournament.need") }
        if champion != nil { return L("tournament.champion") }
        switch round.count {
        case 2: return L("tournament.final")
        case 4: return L("tournament.semi")
        default: return L("tournament.quarter")
        }
    }

    private func ask() {
        game.askPoll(question: L("tournament.question"), choices: choices)
    }

    private func advance(_ pair: (Photo, Photo)) {
        let tally = game.tally()
        let first = tally.first ?? 0
        let second = tally.count > 1 ? tally[1] : 0
        let winner = first > second ? pair.0 : second > first ? pair.1 : (Bool.random() ? pair.0 : pair.1)
        let next = winners + [winner]
        if match * 2 + 2 >= round.count {
            round = next
            winners = []
            match = 0
        } else {
            winners = next
            match += 1
        }
        if round.count > 1 { ask() } else { game.stop() }
    }
}

// MARK: - Scommesse

/// Scommesse con i telefoni: si scommette, si chiude, e chi aveva ragione vince monete.
struct BetsView: View {
    @Environment(AppModel.self) private var model
    @State private var question: String?
    @State private var choices: [String] = []
    @State private var closed = false
    @State private var winners: Int?

    private var game: PhoneGame { model.guests.phoneGame }
    private var phoneURL: String? { model.guests.active ? model.guests.url : nil }

    private struct BetPreset: Identifiable {
        let id: Int
        let question: String
        let choices: [String]?
    }

    private var presets: [BetPreset] {
        [
            BetPreset(id: 0, question: L("bets.q_cake"), choices: nil),
            BetPreset(id: 1, question: L("bets.q_last"), choices: nil),
            BetPreset(id: 2, question: L("bets.q_song"), choices: L("bets.c_song").components(separatedBy: "|")),
            BetPreset(id: 3, question: L("bets.q_photos"), choices: L("bets.c_photos").components(separatedBy: "|")),
            BetPreset(id: 4, question: L("bets.q_speech"), choices: L("bets.c_speech").components(separatedBy: "|")),
        ]
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: stage(32)) {
                ScreenTitle(title: question ?? L("play.title_bets"), subtitle: subtitle)
                if let phoneURL {
                    if question == nil { presetList } else { running(phoneURL) }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onDisappear { if question != nil { game.stop() } }
    }

    private var subtitle: String {
        if phoneURL == nil { return L("games.poll_unavailable") }
        if question == nil { return L("bets.choose") }
        if let winners { return LP("bets.winners", winners) }
        return closed ? L("bets.outcome") : L("play.body_bets")
    }

    private var presetList: some View {
        let names = model.lotteryCandidates()
        return ScrollView {
            PresetList {
                ForEach(presets) { preset in
                    PresetButton(title: preset.question, systemImage: "banknote.fill") {
                        let options = preset.choices ?? Array(names.shuffled().prefix(4))
                        guard options.count >= 2 else { return }
                        question = preset.question
                        choices = options
                        closed = false
                        winners = nil
                        game.askPoll(question: preset.question, choices: options)
                    }
                    .disabled(preset.choices == nil && names.count < 2)
                }
            }
            .padding(.vertical, tv(20, mac: 0))
        }
        .cardScroll()
    }

    private func running(_ url: String) -> some View {
        HStack(alignment: .top, spacing: stage(56)) {
            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                let tally = game.tally()
                let total = max(tally.reduce(0, +), 1)
                VStack(alignment: .leading, spacing: stage(18)) {
                    ForEach(Array(choices.enumerated()), id: \.offset) { index, choice in
                        let votes = index < tally.count ? tally[index] : 0
                        if closed, winners == nil {
                            // Si sceglie com'è andata: chi l'aveva detto vince le monete.
                            Button("\(choice) · \(LP("poll.votes", votes))") { winners = model.settleBet(index) }
                        } else {
                            VoteBar(label: choice, votes: votes, fraction: closed ? CGFloat(votes) / CGFloat(total) : 0)
                        }
                    }
                    HStack(spacing: stage(24)) {
                        if !closed {
                            Button(L("bets.close")) {
                                closed = true
                                game.reveal()
                            }
                        }
                        if winners != nil || !closed {
                            Button(L("bets.new")) {
                                game.stop()
                                question = nil
                            }
                        }
                    }
                    .padding(.top, stage(12))
                }
            }
            .frame(maxWidth: .infinity)
            PhonePlayPanel(game: game, url: url, revealed: false)
                .frame(width: stage(640))
        }
    }
}

// MARK: - Roulette dei brindisi

/// La roulette sceglie chi fa il prossimo brindisi; il nome arriva anche sui telefoni.
struct ToastView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: String?
    @State private var spinning = false

    var body: some View {
        let names = model.lotteryCandidates()
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: stage(40)) {
                ScreenTitle(title: L("play.title_toast"), subtitle: names.isEmpty ? L("lottery.none") : L("play.body_toast"))
                VStack(spacing: stage(24)) {
                    Image(systemName: "wineglass.fill")
                        .font(.system(size: stage(80), weight: .semibold))
                        .foregroundStyle(Theme.highlight)
                    Text(shown.map { spinning ? $0 : L("toast.winner", $0) } ?? L("toast.ready"))
                        .font(.system(size: stage(88), weight: .bold))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.5)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.panel(0.1), in: RoundedRectangle(cornerRadius: stage(32), style: .continuous))
                Button(L("toast.spin")) { spin(names) }
                    .disabled(spinning || names.isEmpty)
            }
        }
    }

    private func spin(_ names: [String]) {
        guard !spinning, let winner = names.randomElement() else { return }
        spinning = true
        Task {
            if !reduceMotion {
                let start = Date()
                while Date().timeIntervalSince(start) < 3 {
                    shown = names.randomElement()
                    try? await Task.sleep(for: .milliseconds(85))
                }
            }
            shown = winner
            spinning = false
            model.announceToast(winner)
        }
    }
}

// MARK: - Monete della festa

struct CoinsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let coins = model.guests.coins
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: stage(32)) {
                ScreenTitle(title: L("play.title_coins"), subtitle: L("coins.how"))
                if coins.isEmpty {
                    Waiting(text: L("coins.empty"))
                } else {
                    ScrollView {
                        VStack(spacing: stage(16)) {
                            ForEach(Array(coins.enumerated()), id: \.offset) { index, entry in
                                HStack {
                                    Text("\(index + 1).").frame(width: stage(80), alignment: .leading)
                                    Text(entry.name).lineLimit(1)
                                    Spacer(minLength: 24)
                                    Text(LP("coins.count", entry.coins))
                                }
                                .font(stageFont(.title2).bold())
                                .foregroundStyle(index == 0 ? Theme.onHighlight : Color.primary)
                                .padding(.horizontal, stage(32))
                                .padding(.vertical, stage(20))
                                .background(index == 0 ? AnyShapeStyle(Theme.highlight) : AnyShapeStyle(Theme.panel(0.12)), in: RoundedRectangle(cornerRadius: stage(20), style: .continuous))
                                .focusable()
                            }
                        }
                    }
                    .scrollClipDisabled()
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - Bingo della festa

/// Il QR della festa, per chi arriva a gioco iniziato.
struct PartyQRPanel: View {
    let url: String
    var text = L("phone.scan")

    var body: some View {
        VStack(spacing: stage(18)) {
            QRCodeView(text: url, accessibilityLabel: text, size: stage(260))
                .clipShape(RoundedRectangle(cornerRadius: stage(16), style: .continuous))
            Text(text).font(stageFont(.callout)).foregroundStyle(Theme.secondaryText).multilineTextAlignment(.center)
        }
        .padding(stage(28))
        .frame(width: stage(380))
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: stage(28), style: .continuous))
    }
}

/// Bingo che dura tutta la sera: le cartelle degli invitati, dalla più vicina alla tombola.
struct BingoView: View {
    @Environment(AppModel.self) private var model

    private var partyOn: Bool { model.guests.active && model.guests.url != nil }

    private var subtitle: String {
        if !partyOn { return L("games.poll_unavailable") }
        return model.guests.bingo?.finished == true ? L("bingo.over") : L("play.body_bingo")
    }

    var body: some View {
        let bingo = model.guests.bingo
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: stage(32)) {
                ScreenTitle(title: L("play.title_bingo"), subtitle: subtitle)
                if partyOn {
                    HStack(alignment: .top, spacing: stage(48)) {
                        cards(bingo).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        if let url = model.guests.url { PartyQRPanel(url: url) }
                    }
                    if let bingo, !bingo.finished {
                        Button(L("bingo.finish")) { model.finishBingo() }
                    } else {
                        Button(bingo == nil ? L("bingo.start") : L("bingo.again")) { model.startBingo() }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private func cards(_ bingo: PartyBingo.State?) -> some View {
        if let bingo {
            if bingo.cards.isEmpty {
                Waiting(text: L("bingo.empty"))
            } else {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: stage(24)), count: 3), spacing: stage(24)) {
                        ForEach(Array(bingo.cards.enumerated()), id: \.offset) { index, card in BingoCard(index: index, card: card) }
                    }
                    .padding(.vertical, stage(16))
                }
                .scrollClipDisabled()
            }
        } else {
            Waiting(text: L("bingo.intro"))
        }
    }
}

private struct BingoCard: View {
    let index: Int
    let card: PartyBingo.Card

    private var status: String {
        if card.full { return L("bingo.full") }
        return card.line ? L("bingo.line") : LP("bingo.spotted", card.marks.filter { $0 }.count)
    }

    var body: some View {
        HStack(spacing: stage(22)) {
            // La cartella in piccolo: quali caselle ha già visto.
            VStack(spacing: stage(6)) {
                ForEach(0..<PartyBingo.side, id: \.self) { row in
                    HStack(spacing: stage(6)) {
                        ForEach(0..<PartyBingo.side, id: \.self) { column in
                            RoundedRectangle(cornerRadius: stage(5), style: .continuous)
                                .fill(color(card.marks[row * PartyBingo.side + column]))
                                .frame(width: stage(24), height: stage(24))
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: stage(4)) {
                Text("\(index + 1). \(card.name)").font(stageFont(.headline)).lineLimit(1)
                Text(status).font(stageFont(.callout)).foregroundStyle(card.full ? Theme.onHighlight : (card.line ? Theme.highlight : Theme.secondaryText)).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(card.full ? Theme.onHighlight : Color.primary)
        .padding(stage(20))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(card.full ? Theme.highlight : Theme.panel(0.12), in: RoundedRectangle(cornerRadius: stage(22), style: .continuous))
        .focusable()
    }

    private func color(_ marked: Bool) -> Color {
        if marked { return card.full ? Theme.onHighlight : Theme.highlight }
        return Theme.panel(0.28)
    }
}

// MARK: - Sfida a squadre

/// Colori delle squadre, nello stesso ordine della pagina dei telefoni.
private func teamColor(_ index: Int) -> Color {
    let colors: [UInt32] = [0xFF5A5F, 0x3DA9FC, 0x4CD787, 0xFFC145]
    return Color(hex: colors[index % colors.count])
}

/// Tabellone della sfida: si scelgono le squadre, poi i punti di ogni gioco si sommano qui.
struct TeamsView: View {
    @Environment(AppModel.self) private var model

    private static let presets = ["teams.set_couple", "teams.set_family", "teams.set_ages", "teams.set_colors", "teams.set_tables"]

    private var partyOn: Bool { model.guests.active && model.guests.url != nil }

    private var subtitle: String? {
        guard partyOn else { return L("games.poll_unavailable") }
        guard let teams = model.guests.teams else { return L("teams.choose") }
        return teams.finished ? nil : L("teams.how")
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: stage(32)) {
                ScreenTitle(title: L("play.title_teams"), subtitle: subtitle)
                if partyOn {
                    if let teams = model.guests.teams { board(teams) } else { choice }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var choice: some View {
        VStack(alignment: .leading, spacing: stage(24)) {
            ForEach(Self.presets, id: \.self) { key in
                let names = Self.names(key)
                Button(names.joined(separator: "  ·  ")) { model.startTeams(names) }
            }
            Text(L("teams.custom")).font(stageFont(.callout)).foregroundStyle(Theme.secondaryText)
        }
    }

    /// Nomi delle squadre già pronte, separati da "|" nei testi.
    private static func names(_ key: String) -> [String] {
        let text: String
        switch key {
        case "teams.set_couple": text = L("teams.set_couple")
        case "teams.set_family": text = L("teams.set_family")
        case "teams.set_ages": text = L("teams.set_ages")
        case "teams.set_colors": text = L("teams.set_colors")
        default: text = L("teams.set_tables")
        }
        return text.components(separatedBy: "|")
    }

    @ViewBuilder
    private func board(_ teams: PartyTeams.State) -> some View {
        if teams.finished { BigText(result(teams)) }
        HStack(alignment: .top, spacing: stage(32)) {
            let most = max(teams.teams.map(\.points).max() ?? 0, 1)
            ForEach(Array(teams.teams.enumerated()), id: \.offset) { index, team in
                let column = TeamColumn(team: team, color: teamColor(index), fraction: CGFloat(team.points) / CGFloat(most), twoLines: teams.teams.count > 2)
                if teams.finished {
                    column.clipShape(RoundedRectangle(cornerRadius: stage(24), style: .continuous))
                } else {
                    Button { model.addTeamPoint(index) } label: { column }.cardButtonStyle()
                }
            }
            if let url = model.guests.url, !teams.finished { PartyQRPanel(url: url) }
        }
        .frame(maxHeight: .infinity)
        HStack(spacing: stage(24)) {
            if teams.finished {
                Button(L("teams.rematch")) { model.startTeams(teams.teams.map(\.name)) }
                Button(L("teams.other")) { model.stopTeams() }
            } else {
                Button(L("teams.finish")) { model.finishTeams() }
            }
        }
    }

    private func result(_ teams: PartyTeams.State) -> String {
        let names = teams.leaders.map(\.name).joined(separator: " · ")
        if teams.leaders.isEmpty { return L("teams.nobody") }
        return teams.leaders.count == 1 ? L("teams.winner", names) : L("teams.tie", names)
    }
}

/// Una squadra: la colonna sale con i punti, come un termometro.
private struct TeamColumn: View {
    let team: PartyTeams.Team
    let color: Color
    let fraction: CGFloat
    /// Con tre o quattro squadre i nomi lunghi vanno a capo: stesso spazio per tutti, così le colonne partono alla stessa altezza.
    let twoLines: Bool

    var body: some View {
        VStack(spacing: stage(8)) {
            Text(team.name).font(stageFont(.title3).bold()).multilineTextAlignment(.center).lineLimit(twoLines ? 2 : 1, reservesSpace: true).minimumScaleFactor(0.6)
                .padding(.horizontal, stage(20))
            Text(LP("teams.members", team.members)).font(stageFont(.callout)).foregroundStyle(Theme.secondaryText)
            Text("\(team.points)").font(.system(size: stage(84), weight: .bold).monospacedDigit())
            // La colonna sale con i punti, come un termometro, sotto ai numeri per non coprirli.
            GeometryReader { geometry in
                color
                    .frame(height: geometry.size.height * min(max(fraction, 0.04), 1))
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .padding(.top, stage(28))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.panel(0.12))
        .animation(.easeOut(duration: 0.5), value: fraction)
        .accessibilityElement(children: .combine)
    }
}
