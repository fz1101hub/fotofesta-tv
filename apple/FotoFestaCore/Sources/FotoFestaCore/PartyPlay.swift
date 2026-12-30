import Foundation

/// Giochi della festa con i telefoni, oltre ai quiz di `PhoneGame`: disegna e indovina, muro dei
/// disegni, romanzo a più mani, telefono senza fili, complimenti segreti, missioni fotografiche,
/// paparazzi, lo stesso istante, ricrea la foto, chi è la talpa, capsula del tempo, didascalia vincente,
/// due verità e una bugia, patata bollente, chi è più probabile, nomi cose città, mimo e obbligo o verità;
/// con uno stato tutto loro (vedi `TableGame`) preferiresti, chi ci va più vicino, quanto mi conosci,
/// dizionario pazzo, parole vietate, lupi e villaggio, ripeti la sequenza e i giochi con le foto (mercante in
/// fiera, la conferenza, prima o dopo, foto e indizio, finisci il fumetto, doppiaggio dal vivo). In più la caccia al QR, i telefoni come luci e le monete
/// della festa, che ogni gioco assegna; `teams`, `bingo` e `tombola` restano invece aperti sotto agli altri
/// giochi.
///
/// La TV sceglie il gioco e i testi (già tradotti: parole da disegnare, missioni, frasi); la pagina dei
/// telefoni legge da `phoneJSON` cosa mostrare e manda i contributi con `handle`. I nomi degli
/// invitati sono quelli di `hub`. È la stessa logica dell'app Android (`PartyPlay.kt`).
///
/// Thread-safe: il server lo usa dalla sua coda, l'interfaccia dal thread principale.
public final class PartyPlay: @unchecked Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case drawGuess = "draw_guess"
        case drawingWall = "wall"
        case story
        case whisper
        case compliments
        case missions
        case paparazzi
        case sameMoment = "moment"
        case recreate
        case mole
        case capsule
        case caption
        case truths
        case potato
        case likely
        case cities
        case mime
        case dare
        case rather
        case closest
        case know
        case dictionary
        case taboo
        case wolves
        case sequence
        case merchant
        case talk
        case timeline
        case clue
        case comic
        case dub
    }

    /// Nomi, cose, città: una risposta, quanti la contestano e i punti che vale.
    public struct Answer: Equatable, Sendable {
        public let text: String?
        public let contested: Int
        public let valid: Bool
        public let points: Int
    }

    /// Nomi, cose, città: il foglio di un invitato, una risposta per categoria.
    public struct Sheet: Equatable, Sendable {
        public let name: String
        public let answers: [Answer]
        public var points: Int { answers.reduce(0) { $0 + $1.points } }
    }

    /// Contributo di un telefono: una frase, un disegno o un tentativo.
    public struct Entry: Equatable, Sendable, Identifiable {
        public let id: String
        public let player: String
        public let name: String?
        public let text: String?
        public let drawing: String?
        public let date: Date
    }

    /// Gioco in corso come lo vede la TV.
    public struct State: Equatable, Sendable {
        public let kind: Kind
        public let round: String
        /// Testo per tutti, già tradotto dalla TV.
        public let prompt: String
        /// Chi disegna, la talpa, la star dei paparazzi, chi racconta, chi ha in mano la patata, chi mima o chi è di turno.
        public let special: PartyHub.Participant?
        /// Parola da disegnare o da mimare, missione della talpa, frase iniziale, foto da rifare, penitenza, domanda o lettera.
        public let secret: String?
        public let entries: [Entry]
        public let open: Bool
        /// Chi è la talpa: si vota.
        public let voting: Bool
        public let revealed: Bool
        /// Disegna e indovina: chi ha indovinato.
        public let winner: PartyHub.Participant?
        /// Lo stesso istante: quando scattare.
        public let momentAt: Date?
        public let startedAt: Date
        /// Chi è la talpa e chi è più probabile: voti per ogni invitato, per nome, dal più votato.
        public let votes: [Vote]
        /// Didascalia vincente: i voti di ogni frase, per identificativo.
        public let entryVotes: [String: Int]
        /// Didascalia vincente: la più votata, dopo `reveal`.
        public let best: Entry?
        /// Due verità e una bugia: le tre frasi, i loro voti e, dopo `reveal`, quale era la bugia.
        public let statements: [String]
        public let statementVotes: [Int]
        public let lie: Int?
        /// Giochi a tempo (nomi cose città, mimo): quando finisce.
        public let deadline: Date?
        /// Nomi, cose, città: le categorie e i fogli consegnati, alla fine dal migliore.
        public let categories: [String]
        public let sheets: [Sheet]
        /// Obbligo o verità: true obbligo, false verità, nil finché non ha scelto.
        public let dare: Bool?
        /// Obbligo o verità: chi dice che è superata e chi no; dopo `reveal`, com'è finita.
        public let ayes: Int
        public let noes: Int
        public let passed: Bool?
        /// Giochi con uno stato loro: cosa mostrare.
        public let table: TableState?
        /// Quanti telefoni con la pagina aperta devono ancora rispondere o votare; nil dove non si aspetta nessuno.
        public let waiting: Int?
    }

    /// Didascalia vincente di una foto: resta sotto la foto nello slideshow fino alla fine della festa.
    public struct Caption: Equatable, Sendable {
        public let text: String
        public let name: String?
    }

    public struct Vote: Equatable, Sendable {
        public let name: String
        public let votes: Int
    }

    /// Foto arrivata durante un gioco fotografico: la TV la mostra con il suo perché.
    public struct Tag: Equatable, Sendable {
        public let kind: Kind
        public let round: String
        public let text: String?
    }

    public struct Coins: Equatable, Sendable {
        public let name: String
        public let coins: Int
    }

    /// Telefoni come luci: effetto e momento d'inizio, uguale per tutti.
    public enum Lights: String, CaseIterable, Sendable {
        case rainbow, wave, pulse, candle
    }

    public enum Result: Equatable, Sendable {
        case ok, correct, wrong, closed, invalid, rateLimited, tooLate, already
    }

    public static let maxPromptLength = 160
    public static let maxTextLength = 200
    public static let maxEntries = 400
    public static let maxTags = 2_000
    public static let maxPlayers = 1_000
    public static let maxWhisperSteps = 12
    /// Un disegno: al massimo 20.000 caratteri ("c,x,y,x,y;c,x,y...").
    public static let maxDrawingLength = 20_000
    public static let maxStrokes = 400
    public static let colors = 8
    public static let entryGap: TimeInterval = 2
    /// Chi disegna manda il disegno che cresce ogni secondo circa.
    public static let drawLiveGap: TimeInterval = 0.7
    public static let whisperTurn: TimeInterval = 90
    public static let momentDelay: TimeInterval = 15
    public static let momentWindow: TimeInterval = 60
    public static let treasureTime: TimeInterval = 30
    public static let maxCaptionLength = 80
    /// Quante frasi si leggono al massimo su un telefono prima di votare.
    public static let maxBallot = 12
    /// Da quante lettere si perdona un errore di battitura: "gatto" e "ghetto" restano diversi.
    private static let forgivingLength = 6
    /// Disegna e indovina: quando arrivano gli aiuti.
    public static let hintLengthTime: TimeInterval = 40
    public static let hintLetterTime: TimeInterval = 75
    public static let maxStatementLength = 100
    /// Un telefono che ha chiesto lo stato da poco ha la pagina aperta (la chiede ogni secondo e mezzo).
    public static let presentTime: TimeInterval = 10
    /// La patata scoppia a caso tra 25 secondi e un minuto.
    public static let potatoMinimum: TimeInterval = 25
    public static let potatoSpread: TimeInterval = 35
    public static let potatoAway: TimeInterval = 5
    public static let potatoChoices = 8
    /// Nomi, cose, città: un minuto e mezzo; quando il primo finisce, agli altri restano 15 secondi.
    public static let citiesTime: TimeInterval = 90
    public static let citiesLast: TimeInterval = 15
    public static let citiesGrace: TimeInterval = 2.5
    public static let maxCategories = 6
    public static let maxAnswerLength = 30
    public static let maxSheets = 60
    public static let mimeTime: TimeInterval = 90
    public static let mimeSkips = 3
    public static let mimeGap: TimeInterval = 0.8
    /// Obbligo o verità: superata o no.
    public static let aye = "yes"
    public static let nay = "no"
    /// Giochi in cui la TV chiama `tick` mentre si gioca.
    public static let timed: Set<Kind> = [.potato, .cities, .mime, .taboo, .wolves, .sequence, .merchant, .talk, .timeline, .dub]
    /// Giochi con regole e stato loro (`TableGame`).
    private static let tableGames: Set<Kind> = [
        .rather, .closest, .know, .dictionary, .taboo, .wolves, .sequence, .merchant, .talk, .timeline, .clue, .comic, .dub,
    ]
    /// Quelli che per cominciare pescano una riga dai loro testi.
    private static let oneLine: Set<Kind> = [.rather, .closest, .know, .dictionary, .talk, .comic, .dub]
    /// Comandi che valgono anche durante quei giochi.
    private static let partyCommands: Set<String> = ["hello", "treasure", "team", "bingo", "tombola"]

    /// Foto che servono ai giochi che le usano.
    public static let minMerchantPhotos = MerchantGame.minCards
    public static let minCluePhotos = ClueGame.minPhotos

    /// "Prima o dopo?": le foto ("foto=millisecondi") sono abbastanza e di momenti diversi.
    public static func canOrder(_ dated: [String]) -> Bool { TimelineGame.pick(TimelineGame.read(dated)) != nil }

    /// Telefoni con la pagina aperta che servono per cominciare; 0 se si può sempre.
    public static func needed(_ kind: Kind) -> Int {
        switch kind {
        case .taboo: TabooGame.needed
        case .wolves: WolvesGame.needed
        case .merchant: MerchantGame.needed
        case .clue: ClueGame.needed
        case .dub: StageGame.dubNeeded
        case .sequence, .timeline: 1
        default: 0
        }
    }

    private static let needsSpecial: Set<Kind> = [.drawGuess, .mole, .paparazzi, .truths, .potato, .mime, .dare]
    private static let needsTwo: Set<Kind> = [.compliments, .potato, .likely, .mime, .dare]

    private final class Running {
        let kind: Kind
        let round: String
        let prompt: String
        var special: PartyHub.Participant?
        var secret: String?
        let pool: [String]
        let more: [String]
        let momentAt: Date?
        let startedAt: Date
        /// Patata bollente: quando scoppia.
        let burstAt: Date
        var entries: [Entry] = []
        var open = true
        var voting = false
        var revealed = false
        var winner: PartyHub.Participant?
        /// Voto di ogni telefono, nell'ordine di arrivo: un sospettato, una didascalia o una frase.
        var votes: [(voter: String, suspect: String)] = []
        var missions: [String: String] = [:]
        var rewarded: Set<String> = []
        var rewardOrder = 0
        /// Telefono senza fili: chi ha il turno e fino a quando.
        var holder: String?
        var holderUntil = Date.distantPast
        var best: Entry?
        /// Due verità e una bugia: le tre frasi mescolate e la posizione della bugia.
        var statements: [String] = []
        var lie = -1
        /// Patata bollente: da quando è in mano a chi la tiene e quante volte l'ha avuta ognuno.
        var heldSince = Date.distantPast
        var received: [String: Int] = [:]
        /// Nomi, cose, città e mimo: fine del tempo.
        var deadline: Date?
        /// Nomi, cose, città: le risposte di ogni telefono, nell'ordine di consegna, e le caselle che ognuno contesta.
        var sheets: [(player: String, answers: [String?])] = []
        var contests: [String: Set<String>] = [:]
        /// Mimo: parole che si possono ancora saltare.
        var skips = PartyPlay.mimeSkips
        /// Mimo: i nomi sul telefono di chi mima, sempre nello stesso ordine.
        var guessers: [String] = []
        /// Obbligo o verità: la scelta e com'è finita.
        var dare: Bool?
        var passed: Bool?
        /// Giochi con regole loro: aperto, votazione e risultato li decide lui.
        var game: TableGame? { didSet { sync() } }

        func sync() {
            guard let game else { return }
            open = game.open
            voting = game.voting
            revealed = game.revealed
            special = game.special
        }

        init(kind: Kind, round: String, prompt: String, special: PartyHub.Participant?, secret: String?, pool: [String], more: [String], momentAt: Date?, startedAt: Date, burstAt: Date) {
            self.kind = kind
            self.round = round
            self.prompt = prompt
            self.special = special
            self.secret = secret
            self.pool = pool
            self.more = more
            self.momentAt = momentAt
            self.startedAt = startedAt
            self.burstAt = burstAt
        }
    }

    /// Sfida a squadre: i punti di ogni gioco si sommano per squadra.
    public let teams = PartyTeams()
    /// Bingo della festa: una cartella diversa per telefono.
    public let bingo: PartyBingo
    /// Tombola: le cartelle sono sui telefoni, i numeri li estrae la TV con `drawTombola`.
    public let tombola: PartyTombola

    private let hub: PartyHub
    private let now: @Sendable () -> Date
    private let lock = NSLock()
    /// Indice a caso in 0..<n: i test ne passano uno prevedibile.
    private let random: @Sendable (Int) -> Int
    private var running: Running?
    private var tags: [String: Tag] = [:]
    private var tagOrder: [String] = []
    private var captions: [String: Caption] = [:]
    private var captionOrder: [String] = []
    /// Ultima volta che ogni telefono ha chiesto lo stato: chi ha la pagina aperta adesso.
    private var lastSeen: [String: Date] = [:]
    /// Quante volte è toccato a ognuno stasera, in tutti i giochi, e chi è stato l'ultimo: il turno gira.
    private var turns: [String: Int] = [:]
    private var lastTurn: String?
    /// Domande, parole e sfide già uscite stasera: si ripetono solo quando sono finite.
    private var used: [Kind: Set<String>] = [:]
    private var coins: [String: Int] = [:]
    private var coinOrder: [String] = []
    private var lastEntry: [String: Date] = [:]
    private var treasure: String?
    private var treasureUntil = Date.distantPast
    private var treasureFound: [String] = []
    private var lights: Lights?
    private var lightsStarted = Date.distantPast
    private var revision = 0
    /// "Quanto mi conosci?" e "Parole vietate": persona, squadre e punti restano da un turno all'altro.
    private let know = KnowMemory()
    private let taboo = TabooMemory()

    public init(hub: PartyHub, now: @escaping @Sendable () -> Date = { Date() }, random: @escaping @Sendable (Int) -> Int = { Int.random(in: 0..<$0) }) {
        self.hub = hub
        self.now = now
        self.random = random
        bingo = PartyBingo(now: now, random: random)
        tombola = PartyTombola(random: random)
    }

    /// Nuovo gioco. `pool` sono i testi tra cui scegliere (parole da disegnare, missioni, frasi
    /// iniziali, penitenze); per "Ricrea la foto" e "Didascalia vincente" il primo è l'identificativo
    /// della foto. "Nomi, cose, città" riceve le categorie e, in `more`, le lettere; "Obbligo o verità" le
    /// verità e, in `more`, gli obblighi; "Chi ci va più vicino?" senza `pool` fa scrivere la domanda a un
    /// invitato; i giochi con le foto ne ricevono gli identificativi in `more` (per "Prima o dopo?" con la data,
    /// "foto=millisecondi"). Restituisce nil se servono invitati con il nome e non ce ne sono abbastanza; la patata
    /// bollente, il mimo e gli altri giochi in `needed` vogliono la pagina aperta su più telefoni.
    @discardableResult
    public func start(_ kind: Kind, prompt: String, pool: [String] = [], more: [String] = []) -> State? {
        lock.withLock {
            let current = now()
            if Self.tableGames.contains(kind) {
                guard let game = tableGameLocked(kind, pool: pool, photos: more, now: current) else { return nil }
                let next = Running(
                    kind: kind, round: String(UUID().uuidString.prefix(12)), prompt: GuestSender.clean(prompt, maxLength: Self.maxPromptLength) ?? "",
                    special: nil, secret: nil, pool: [], more: [], momentAt: nil, startedAt: current, burstAt: .distantFuture
                )
                next.game = game
                running = next
                revision += 1
                return stateLocked()
            }
            let everyone = hub.participants()
            let present = presentLocked(current)
            let people: [PartyHub.Participant]
            switch kind {
            case .potato, .mime: people = present
            // Chi ha chiuso la pagina non sa che tocca a lui: si sceglie tra chi ce l'ha aperta, se c'è qualcuno.
            case _ where Self.needsSpecial.contains(kind): people = present.isEmpty ? everyone : present
            default: people = everyone
            }
            if Self.needsSpecial.contains(kind), people.isEmpty { return nil }
            if Self.needsTwo.contains(kind), (kind == .dare ? everyone : people).count < 2 { return nil }
            var special: PartyHub.Participant?
            if Self.needsSpecial.contains(kind) {
                // La patata parte da chiunque, e se la talpa girasse a turno si capirebbe chi è.
                special = kind == .potato || kind == .mole ? people[pick(people.count)] : turnLocked(people)
            }
            let secret: String?
            switch kind {
            case .drawGuess, .mole, .whisper, .potato, .story: secret = freshLocked(kind, from: pool)
            case .recreate, .caption: secret = pool.first
            case .likely, .mime:
                secret = freshLocked(kind, from: pool)
                if secret == nil { return nil }
            case .cities:
                secret = pool.isEmpty ? nil : freshLocked(kind, from: more)
                if secret == nil { return nil }
            default: secret = nil
            }
            let spread = Self.potatoSpread * Double(pick(1_000)) / 1_000
            let game = Running(
                kind: kind,
                round: String(UUID().uuidString.prefix(12)),
                prompt: GuestSender.clean(prompt, maxLength: Self.maxPromptLength) ?? "",
                special: special,
                secret: secret,
                pool: kind == .cities ? Array(pool.prefix(Self.maxCategories)) : pool,
                more: more,
                momentAt: kind == .sameMoment ? current.addingTimeInterval(Self.momentDelay) : nil,
                startedAt: current,
                burstAt: kind == .potato ? current.addingTimeInterval(Self.potatoMinimum + spread) : .distantFuture
            )
            if kind == .potato, let special { givePotatoLocked(game, to: special, now: current) }
            game.voting = kind == .likely
            switch kind {
            case .cities: game.deadline = current.addingTimeInterval(Self.citiesTime)
            case .mime: game.deadline = current.addingTimeInterval(Self.mimeTime)
            default: break
            }
            running = game
            revision += 1
            return stateLocked()
        }
    }

    private func tableGameLocked(_ kind: Kind, pool: [String], photos: [String], now current: Date) -> TableGame? {
        let table = GameTable(
            pick: { [unowned self] in pick($0) },
            everyone: { [hub] in hub.participants() },
            present: { [unowned self] in presentLocked(now()) },
            nameOf: { [hub] in hub.nameOf($0) ?? PhoneGame.defaultName },
            reward: { [unowned self] in addCoins($0, $1) },
            fresh: { [unowned self] in freshLocked(kind, from: $0) },
            caption: { [unowned self] in captionLocked($0, $1) }
        )
        let present = presentLocked(current)
        if Self.oneLine.contains(kind), kind != .closest, pool.isEmpty { return nil }
        switch kind {
        case .rather: return table.fresh(pool).map { RatherGame(table: table, line: $0) }
        case .know:
            guard hub.participants().count > 1 else { return nil }
            return table.fresh(pool).map { KnowGame(table: table, memory: know, line: $0) }
        case .dictionary: return table.fresh(pool).map { DictionaryGame(table: table, line: $0) }
        case .closest:
            if let line = table.fresh(pool) { return ClosestGame(table: table, line: line, asker: nil) }
            return present.isEmpty ? nil : ClosestGame(table: table, line: nil, asker: turnLocked(present))
        case .taboo: return TabooGame.start(table: table, memory: taboo, teams: teams, pool: pool, now: current)
        case .wolves:
            return present.count >= WolvesGame.needed ? WolvesGame(table: table, people: present, now: current) : nil
        case .sequence: return present.isEmpty ? nil : SequenceGame(table: table, now: current)
        case .merchant:
            guard present.count >= MerchantGame.needed, photos.count >= MerchantGame.minCards else { return nil }
            return MerchantGame(table: table, people: present, photos: photos, now: current)
        case .talk:
            let people = present.isEmpty ? hub.participants() : present
            guard !people.isEmpty, photos.count >= StageGame.minPhotos, let line = table.fresh(pool) else { return nil }
            return StageGame(table: table, performers: [turnLocked(people)], title: line, media: Array(photos.prefix(StageGame.photos)), showTime: StageGame.photoTime)
        case .dub:
            guard present.count >= StageGame.dubNeeded, let media = photos.first, let line = table.fresh(pool) else { return nil }
            var voices = [turnLocked(present)]
            // In due soli uno doppia e l'altro giudica.
            if present.count > 2 { voices.append(turnLocked(present.filter { $0 != voices[0] })) }
            return StageGame(table: table, performers: voices, title: line, media: [media], showTime: StageGame.dubTime)
        case .timeline:
            guard !present.isEmpty, let picked = TimelineGame.pick(table.shuffled(TimelineGame.read(photos))) else { return nil }
            return TimelineGame(table: table, picked: picked, now: current)
        case .clue:
            guard present.count >= ClueGame.needed, photos.count >= ClueGame.minPhotos else { return nil }
            return ClueGame(table: table, narrator: turnLocked(present), photos: photos)
        case .comic:
            guard photos.count >= ComicGame.photos, let line = table.fresh(pool) else { return nil }
            return ComicGame(table: table, photos: Array(photos.prefix(ComicGame.photos)), line: line)
        default: return nil
        }
    }

    /// A chi tocca: chi stasera ha avuto meno turni, mai due volte di fila la stessa persona se ce n'è un'altra.
    private func turnLocked(_ people: [PartyHub.Participant]) -> PartyHub.Participant {
        let others = people.filter { $0.player != lastTurn }
        let candidates = others.isEmpty ? people : others
        let fewest = candidates.map { turns[$0.player] ?? 0 }.min() ?? 0
        let next = candidates.filter { (turns[$0.player] ?? 0) == fewest }
        let chosen = next[pick(next.count)]
        turns[chosen.player] = fewest + 1
        lastTurn = chosen.player
        return chosen
    }

    private func captionLocked(_ photo: String, _ caption: Caption) {
        if captions[photo] == nil { captionOrder.append(photo) }
        captions[photo] = caption
        while captionOrder.count > Self.maxTags { captions[captionOrder.removeFirst()] = nil }
    }

    /// "Quanto mi conosci?": dalla prossima domanda si fa indovinare qualcun altro.
    public func changePerson() { lock.withLock { know.reset() } }

    /// Indice a caso tra `count`, sempre valido anche se il generatore di un test esagera.
    private func pick(_ count: Int) -> Int { min(max(random(count), 0), count - 1) }

    /// Chi è la talpa e didascalia vincente: si smette di giocare e si vota. In "Nomi, cose, città" è lo
    /// stop: i telefoni consegnano quello che hanno scritto e un attimo dopo si contesta. I giochi con regole
    /// loro passano alla fase dopo.
    public func startVoting() {
        lock.withLock {
            guard let current = running, !current.revealed else { return }
            if let game = current.game {
                guard game.advance(now()) else { return }
                current.sync()
                revision += 1
                return
            }
            guard !current.voting else { return }
            switch current.kind {
            case .mole: break
            case .caption:
                guard !current.entries.isEmpty else { return }
                // Mescolate: l'ordine di arrivo farebbe capire chi le ha scritte.
                current.entries = shuffledLocked(current.entries)
            case .cities:
                current.deadline = min(current.deadline ?? .distantFuture, now())
                revision += 1
                return
            default: return
            }
            current.voting = true
            revision += 1
        }
    }

    /// Fine del gioco: si chiudono i contributi e si mostra il risultato. Le monete si assegnano qui
    /// per i giochi che si decidono alla fine.
    public func reveal() {
        lock.withLock {
            guard let current = running, !current.revealed else { return }
            if let game = current.game {
                guard game.finish(now()) else { return }
                current.sync()
                revision += 1
                return
            }
            current.open = false
            current.voting = false
            current.revealed = true
            if current.kind == .mole, let mole = current.special {
                if mostVoted(current) == mole.player {
                    for vote in current.votes where vote.suspect == mole.player { addCoins(vote.voter, 2) }
                } else {
                    addCoins(mole.player, 5)
                }
            }
            if current.kind == .caption {
                var best: (entry: Entry, votes: Int)?
                for entry in current.entries {
                    let votes = current.votes.filter { $0.suspect == entry.id }.count
                    if votes > (best?.votes ?? 0) { best = (entry, votes) }
                }
                if let best = best?.entry {
                    current.best = best
                    addCoins(best.player, 5)
                    if let photo = current.secret { captionLocked(photo, Caption(text: best.text ?? "", name: best.name)) }
                }
            }
            if current.kind == .truths, !current.statements.isEmpty {
                let right = current.votes.filter { $0.suspect == String(current.lie) }
                for vote in right { addCoins(vote.voter, 2) }
                let fooled = min(current.votes.count - right.count, 5)
                if fooled > 0, let special = current.special { addCoins(special.player, fooled) }
            }
            if current.kind == .likely {
                let chosen = tiedForFirst(current)
                // In parità non vince uno solo: sulla TV e sui telefoni ci sono tutti i primi.
                current.special = chosen.count == 1 ? hub.participants().first { $0.player == chosen[0] } : nil
                // Indovina chi ha votato come la maggioranza.
                for vote in current.votes where chosen.contains(vote.suspect) { addCoins(vote.voter, 2) }
            }
            if current.kind == .cities { rewardSheetsLocked(current) }
            if current.kind == .dare, current.dare != nil {
                let ayes = current.votes.filter { $0.suspect == Self.aye }.count
                // Senza voti ci si fida.
                let passed = current.votes.isEmpty || ayes * 2 > current.votes.count
                current.passed = passed
                if passed, let special = current.special { addCoins(special.player, 3) }
            }
            revision += 1
        }
    }

    /// Obbligo o verità: la scelta di chi è di turno, dal suo telefono o dalla TV se il telefono non c'è.
    @discardableResult
    public func chooseDare(_ dare: Bool) -> Bool {
        lock.withLock {
            guard let current = running else { return false }
            return chooseDareLocked(current, dare: dare)
        }
    }

    /// Nessun gioco in corso; le monete e le foto già etichettate restano.
    public func stop() {
        lock.withLock {
            running = nil
            revision += 1
        }
    }

    public func current() -> State? { lock.withLock { stateLocked() } }

    /// Cresce a ogni cambio: l'interfaccia lo confronta per aggiornarsi.
    public func currentRevision() -> Int { lock.withLock { revision } }

    /// Chi è la talpa: è stata scoperta? (dopo `reveal`)
    public func moleCaught() -> Bool {
        lock.withLock {
            guard let current = running, current.kind == .mole, current.revealed, let mole = current.special else { return false }
            return mostVoted(current) == mole.player
        }
    }

    /// Foto arrivata dal telefono `player` durante un gioco fotografico: missione, paparazzi, lo
    /// stesso istante o ricrea la foto. Restituisce l'etichetta da mostrare con la foto, se c'è.
    @discardableResult
    public func photoArrived(player: String?, photoID: String) -> Tag? {
        lock.withLock {
            guard let current = running, let player, current.open else { return nil }
            let tag: Tag
            switch current.kind {
            case .missions:
                guard let mission = missionLocked(current, player: player) else { return nil }
                if current.rewarded.insert(player).inserted { addCoins(player, 2) }
                tag = Tag(kind: .missions, round: current.round, text: mission)
            case .paparazzi:
                guard let star = current.special, player != star.player else { return nil }
                if current.rewarded.count < 3, current.rewarded.insert(player).inserted { addCoins(player, 4 - current.rewarded.count) }
                tag = Tag(kind: .paparazzi, round: current.round, text: star.name)
            case .sameMoment:
                // Valgono le foto scattate (e arrivate) nel minuto dopo il via.
                guard let momentAt = current.momentAt else { return nil }
                let time = now()
                guard time >= momentAt, time <= momentAt.addingTimeInterval(Self.momentWindow) else { return nil }
                if current.rewarded.insert(player).inserted { addCoins(player, 1) }
                tag = Tag(kind: .sameMoment, round: current.round, text: nil)
            case .recreate:
                if current.rewarded.insert(player).inserted { addCoins(player, 2) }
                tag = Tag(kind: .recreate, round: current.round, text: current.secret)
            default:
                return nil
            }
            if tags[photoID] == nil { tagOrder.append(photoID) }
            tags[photoID] = tag
            while tagOrder.count > Self.maxTags { tags[tagOrder.removeFirst()] = nil }
            revision += 1
            return tag
        }
    }

    public func tag(_ photoID: String) -> Tag? { lock.withLock { tags[photoID] } }

    /// Didascalia vincente della foto `photoID`, se ha già giocato.
    public func caption(_ photoID: String) -> Caption? { lock.withLock { captions[photoID] } }

    /// Giochi a tempo: la patata scoppia quando è ora, e salta a un altro se chi la tiene ha chiuso la
    /// pagina; "Nomi, cose, città" passa alle contestazioni e il mimo finisce. La TV lo chiama più volte
    /// al secondo mentre si gioca; negli altri giochi non fa nulla.
    public func tick() {
        lock.withLock {
            if let current = running { tickLocked(current, now: now()) }
        }
    }

    /// Foto etichettate nel gioco `round`, dalla prima arrivata.
    public func taggedPhotos(round: String) -> [String] {
        lock.withLock { tagOrder.filter { tags[$0]?.round == round } }
    }

    /// Monete della festa per `player` (scommesse vinte, quiz...).
    public func award(_ player: String, amount: Int) {
        guard amount > 0, PhoneGame.isValidPlayer(player) else { return }
        lock.withLock {
            addCoins(player, amount)
            revision += 1
        }
    }

    /// Tombola: estrae un numero e dà le monete a chi vince; nil se non si può (vedi `PartyTombola.draw`).
    @discardableResult
    public func drawTombola() -> PartyTombola.Draw? {
        guard let draw = tombola.draw() else { return nil }
        lock.withLock {
            if let win = draw.win { for winner in draw.winners { addCoins(winner, win.prize.coins) } }
            revision += 1
        }
        return draw
    }

    /// Classifica delle monete: più monete prima; a parità, chi ha cominciato prima.
    public func leaderboard(limit: Int = 10) -> [Coins] {
        lock.withLock {
            let names = Dictionary(hub.participants().map { ($0.player, $0.name) }, uniquingKeysWith: { first, _ in first })
            return coinOrder.enumerated()
                .sorted { (coins[$0.element] ?? 0, -$0.offset) > (coins[$1.element] ?? 0, -$1.offset) }
                .prefix(limit)
                .map { Coins(name: names[$0.element] ?? PhoneGame.defaultName, coins: coins[$0.element] ?? 0) }
        }
    }

    public func coins(of player: String) -> Int { lock.withLock { coins[player] ?? 0 } }

    /// Caccia al QR: un codice valido per `treasureTime`; i primi tre telefoni che lo inquadrano vincono.
    @discardableResult
    public func startTreasure() -> String {
        lock.withLock {
            let token = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(16))
            treasure = token
            treasureUntil = now().addingTimeInterval(Self.treasureTime)
            treasureFound = []
            revision += 1
            return token
        }
    }

    /// Codice della caccia in corso, se non è scaduto e non l'hanno già trovato in tre.
    public func currentTreasure() -> String? {
        lock.withLock {
            guard let treasure, now() < treasureUntil, treasureFound.count < 3 else { return nil }
            return treasure
        }
    }

    public func treasureFinders() -> [String] {
        lock.withLock { treasureFound.map { hub.nameOf($0) ?? PhoneGame.defaultName } }
    }

    public func setLights(_ value: Lights?) {
        lock.withLock {
            lights = value
            lightsStarted = now()
            revision += 1
        }
    }

    public func currentLights() -> Lights? { lock.withLock { lights } }

    /// Fine della festa: si cancella tutto, monete comprese.
    public func clear() {
        lock.withLock {
            running = nil
            tags = [:]
            tagOrder = []
            captions = [:]
            captionOrder = []
            lastSeen = [:]
            turns = [:]
            lastTurn = nil
            used = [:]
            coins = [:]
            coinOrder = []
            lastEntry = [:]
            treasure = nil
            treasureFound = []
            lights = nil
            know.reset()
            taboo.reset()
            revision += 1
        }
        teams.stop()
        bingo.stop()
        tombola.stop()
    }

    /// Cosa mostra la pagina del telefono `player`, in JSON.
    public func phoneJSON(player: String?) -> String {
        let object: [String: Any] = lock.withLock {
            let time = now()
            var json: [String: Any] = ["now": Int64(time.timeIntervalSince1970 * 1000), "coins": player.flatMap { coins[$0] } ?? 0]
            if let lights {
                json["lights"] = ["pattern": lights.rawValue, "started": Int64(lightsStarted.timeIntervalSince1970 * 1000)] as [String: Any]
            }
            guard let player, PhoneGame.isValidPlayer(player) else {
                json["game"] = NSNull()
                return json
            }
            if lastSeen[player] != nil || lastSeen.count < Self.maxPlayers * 2 { lastSeen[player] = time }
            if let teams = teams.phoneJSON(player) { json["teams"] = teams }
            if let bingo = bingo.phoneJSON(player) { json["bingo"] = bingo }
            if let tombola = tombola.phoneJSON(player, name: hub.nameOf(player) ?? PhoneGame.defaultName) { json["tombola"] = tombola }
            guard let current = running else {
                json["game"] = NSNull()
                return json
            }
            tickLocked(current, now: time)
            if current.kind == .whisper { claimWhisperLocked(current, player: player, now: time) }
            json["game"] = gameJSONLocked(current, player: player, now: time)
            return json
        }
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return #"{"game":null}"# }
        return String(decoding: data, as: UTF8.self)
    }

    /// Contributo di un telefono (modulo "type=play&command=...&round=..."): stato HTTP e JSON.
    public func handle(_ form: [String: String]) -> (status: Int, json: String) {
        let player = form["player"] ?? ""
        guard PhoneGame.isValidPlayer(player) else { return (400, #"{"error":"invalid"}"#) }
        hub.join(player: player, name: form["name"])
        let result: Result
        let special = tableCommand(player: player, form: form)
        switch form["command"] {
        case _ where special != nil: result = special ?? .closed
        // Chi ha scritto il nome ma non ha ancora fatto niente: basta averlo aggiunto qui sopra.
        case "hello": result = .ok
        case "treasure": result = claimTreasure(player: player, token: form["token"])
        case "vote": result = vote(player: player, round: form["round"], target: form["target"])
        case "truths": result = tellTruths(player: player, form: form)
        case "pass": result = passPotato(player: player, round: form["round"], target: form["target"])
        case "cities": result = handInSheet(player: player, form: form)
        case "contest": result = contest(player: player, round: form["round"], target: form["target"])
        case "guessed": result = mimeGuessed(player: player, round: form["round"], target: form["target"])
        case "skip": result = mimeSkip(player: player, round: form["round"])
        case "dare": result = pickDare(player: player, round: form["round"], target: form["target"])
        case "team":
            result = teams.join(player, form["target"].flatMap { Int($0) } ?? -1) ? .ok : .invalid
            lock.withLock { revision += 1 }
        case "bingo": result = markBingo(player: player, cell: form["target"].flatMap { Int($0) } ?? -1)
        case "tombola": result = tombola.choose(player, name: hub.nameOf(player) ?? PhoneGame.defaultName, count: form["target"].flatMap { Int($0) } ?? 0)
        default: result = contribute(player: player, round: form["round"], text: form["text"], drawing: form["drawing"], target: form["target"])
        }
        switch result {
        case .ok: return (200, #"{"status":"ok"}"#)
        case .correct: return (200, #"{"status":"correct"}"#)
        case .wrong: return (200, #"{"status":"wrong"}"#)
        case .closed: return (409, #"{"error":"closed"}"#)
        case .invalid: return (400, #"{"error":"invalid"}"#)
        case .rateLimited: return (429, #"{"error":"rate"}"#)
        case .tooLate: return (410, #"{"error":"late"}"#)
        case .already: return (409, #"{"error":"already"}"#)
        }
    }

    /// Comando per un gioco con regole sue; nil se in corso non ce n'è uno o se il comando vale per tutta la festa.
    private func tableCommand(player: String, form: [String: String]) -> Result? {
        lock.withLock {
            guard let current = running, let game = current.game else { return nil }
            if let command = form["command"], Self.partyCommands.contains(command) { return nil }
            guard form["round"] == current.round else { return .closed }
            let time = now()
            tickLocked(current, now: time)
            let result = game.handle(player, form, time)
            current.sync()
            if [.ok, .correct, .wrong].contains(result) { revision += 1 }
            return result
        }
    }

    private func claimTreasure(player: String, token: String?) -> Result {
        lock.withLock {
            guard let current = treasure else { return .tooLate }
            guard let token, HostRemote.constantTimeEquals(token, current) else { return .invalid }
            guard now() < treasureUntil, treasureFound.count < 3 else { return .tooLate }
            guard !treasureFound.contains(player) else { return .already }
            treasureFound.append(player)
            addCoins(player, 4 - treasureFound.count)
            revision += 1
            return .ok
        }
    }

    private func vote(player: String, round: String?, target: String?) -> Result {
        lock.withLock {
            guard let current = running, current.round == round, current.voting else { return .closed }
            let choice: String?
            switch current.kind {
            case .mole: choice = hub.participants().first { $0.name == target && $0.player != player }?.player
            // Nessuno vota la propria didascalia, né indovina la propria bugia.
            case .caption: choice = current.entries.first { $0.id == target && $0.player != player }?.id
            case .truths:
                let index = target.flatMap { Int($0) } ?? -1
                choice = player != current.special?.player && current.statements.indices.contains(index) ? String(index) : nil
            // Qui ci si può anche votare da soli.
            case .likely: choice = hub.participants().first { $0.name == target }?.player
            case .dare: choice = player != current.special?.player && (target == Self.aye || target == Self.nay) ? target : nil
            default: return .closed
            }
            guard let choice else { return .invalid }
            current.votes.removeAll { $0.voter == player }
            current.votes.append((player, choice))
            revision += 1
            return .ok
        }
    }

    /// Due verità e una bugia: le tre frasi di chi racconta ("s1", "s2", "s3") e quale è la bugia ("lie", da 1 a 3).
    private func tellTruths(player: String, form: [String: String]) -> Result {
        lock.withLock {
            guard let current = running, current.round == form["round"], current.kind == .truths, current.open,
                  current.special?.player == player else { return .closed }
            guard current.statements.isEmpty else { return .already }
            let lines = ["s1", "s2", "s3"].compactMap { GuestSender.clean(form[$0], maxLength: Self.maxStatementLength) }
            guard lines.count == 3, Set(lines).count == 3, let lie = form["lie"].flatMap({ Int($0) }), (1...3).contains(lie) else { return .invalid }
            let order = shuffledLocked(Array(lines.indices))
            current.statements = order.map { lines[$0] }
            current.lie = order.firstIndex(of: lie - 1) ?? 0
            current.voting = true
            revision += 1
            return .ok
        }
    }

    /// Patata bollente: chi la tiene la passa a `target`, uno dei nomi che vede sul telefono.
    private func passPotato(player: String, round: String?, target: String?) -> Result {
        lock.withLock {
            guard let current = running, current.round == round, current.kind == .potato else { return .closed }
            let time = now()
            potatoTickLocked(current, now: time)
            guard current.open, current.special?.player == player else { return .closed }
            guard let next = namedLocked(target, except: player), presentLocked(time).contains(next) else { return .invalid }
            if current.rewarded.insert(player).inserted { addCoins(player, 1) }
            givePotatoLocked(current, to: next, now: time)
            revision += 1
            return .ok
        }
    }

    /// Nomi, cose, città: le risposte di un telefono ("c0", "c1"...); valgono le ultime mandate prima dello stop.
    private func handInSheet(player: String, form: [String: String]) -> Result {
        lock.withLock {
            guard let current = running, current.round == form["round"], current.kind == .cities, current.open, !current.voting else { return .closed }
            let time = now()
            if let last = lastEntry[player], time.timeIntervalSince(last) < Self.drawLiveGap { return .rateLimited }
            let index = current.sheets.firstIndex { $0.player == player }
            guard index != nil || current.sheets.count < Self.maxSheets else { return .closed }
            let answers = current.pool.indices.map { GuestSender.clean(form["c\($0)"], maxLength: Self.maxAnswerLength) }
            guard answers.contains(where: { $0 != nil }) else { return .invalid }
            lastEntry[player] = time
            if let index { current.sheets[index].answers = answers } else { current.sheets.append((player, answers)) }
            // Il primo che finisce ferma tutti: agli altri restano pochi secondi.
            if answers.allSatisfy({ Self.startsWith($0, letter: current.secret) }) {
                current.deadline = min(current.deadline ?? .distantFuture, time.addingTimeInterval(Self.citiesLast))
            }
            revision += 1
            return .ok
        }
    }

    /// Nomi, cose, città: mette o toglie la contestazione alla casella `target` ("foglio-categoria") di un altro.
    private func contest(player: String, round: String?, target: String?) -> Result {
        lock.withLock {
            guard let current = running, current.round == round, current.kind == .cities, current.voting,
                  current.sheets.contains(where: { $0.player == player }) else { return .closed }
            let parts = (target ?? "").split(separator: "-", omittingEmptySubsequences: false).map { Int($0) ?? -1 }
            guard parts.count == 2, current.sheets.indices.contains(parts[0]) else { return .invalid }
            let sheet = current.sheets[parts[0]]
            guard sheet.player != player, sheet.answers.indices.contains(parts[1]), sheet.answers[parts[1]] != nil else { return .invalid }
            let cell = "\(parts[0])-\(parts[1])"
            if current.contests[player, default: []].remove(cell) == nil { current.contests[player, default: []].insert(cell) }
            revision += 1
            return .ok
        }
    }

    /// Mimo: parola indovinata da `target` (un nome, o nessuno se non si sa chi l'ha detta), e si passa alla prossima.
    private func mimeGuessed(player: String, round: String?, target: String?) -> Result {
        lock.withLock {
            guard let current = running, current.round == round, current.kind == .mime else { return .closed }
            let time = now()
            tickLocked(current, now: time)
            guard current.open, current.special?.player == player else { return .closed }
            // Un doppio tocco non deve bruciare la parola appena arrivata.
            if time.timeIntervalSince(current.heldSince) < Self.mimeGap { return .rateLimited }
            var guesser: PartyHub.Participant?
            if let target, !target.isEmpty {
                guesser = namedLocked(target, except: player)
                if guesser == nil { return .invalid }
            }
            current.entries.append(Entry(id: Self.newID(), player: guesser?.player ?? player, name: guesser?.name, text: current.secret, drawing: nil, date: time))
            if let guesser { addCoins(guesser.player, 2) }
            addCoins(player, 2)
            nextMimeLocked(current, now: time)
            return .ok
        }
    }

    private func mimeSkip(player: String, round: String?) -> Result {
        lock.withLock {
            guard let current = running, current.round == round, current.kind == .mime else { return .closed }
            let time = now()
            tickLocked(current, now: time)
            guard current.open, current.special?.player == player, current.skips > 0 else { return .closed }
            if time.timeIntervalSince(current.heldSince) < Self.mimeGap { return .rateLimited }
            current.skips -= 1
            nextMimeLocked(current, now: time)
            return .ok
        }
    }

    private func pickDare(player: String, round: String?, target: String?) -> Result {
        lock.withLock {
            guard let current = running, current.round == round, current.special?.player == player else { return .closed }
            guard target == "dare" || target == "truth" else { return .invalid }
            return chooseDareLocked(current, dare: target == "dare") ? .ok : .closed
        }
    }

    private func markBingo(player: String, cell: Int) -> Result {
        let outcome = bingo.mark(player, cell: cell, name: hub.nameOf(player) ?? PhoneGame.defaultName)
        lock.withLock {
            if outcome.coins > 0 { addCoins(player, outcome.coins) }
            revision += 1
        }
        return outcome.result
    }

    private func contribute(player: String, round: String?, text rawText: String?, drawing rawDrawing: String?, target: String?) -> Result {
        // I complimenti diventano dediche anonime: approvazione e limiti sono quelli delle dediche.
        enum Compliment { case notCompliment, closed, invalid, send(PartyHub.Participant, String) }
        let compliment: Compliment = lock.withLock {
            guard let current = running, current.round == round, current.open else { return .closed }
            guard current.kind == .compliments else { return .notCompliment }
            guard let to = hub.participants().first(where: { $0.name == target && $0.player != player }) else { return .invalid }
            guard let text = GuestSender.clean(rawText, maxLength: PartyHub.maxMessageLength - to.name.count - 4) else { return .invalid }
            return .send(to, text)
        }
        switch compliment {
        case .closed: return .closed
        case .invalid: return .invalid
        case let .send(to, text):
            let result = hub.message(player: player, text: "💌 \(to.name): \(text)", name: nil, anonymous: true)
            switch result {
            case .ok, .pending:
                lock.withLock {
                    if let current = running, current.rewarded.insert(player).inserted { addCoins(player, 1) }
                    revision += 1
                }
                return .ok
            case .rateLimited: return .rateLimited
            case .disabled: return .closed
            default: return .invalid
            }
        case .notCompliment:
            break
        }
        return lock.withLock {
            guard let current = running, current.round == round, current.open, !current.voting else { return .closed }
            let time = now()
            let text = GuestSender.clean(rawText, maxLength: Self.maxTextLength)
            let drawing = rawDrawing.flatMap { Self.isValidDrawing($0) ? $0 : nil }
            let drawer = current.special?.player == player
            let gap = current.kind == .drawGuess && drawer ? Self.drawLiveGap : Self.entryGap
            if let last = lastEntry[player], time.timeIntervalSince(last) < gap { return .rateLimited }
            guard current.entries.count < Self.maxEntries else { return .closed }
            let name = hub.nameOf(player)
            let result: Result
            switch current.kind {
            case .drawGuess:
                if drawer {
                    guard let drawing else { return .invalid }
                    // Il disegno in corso sostituisce quello di prima: la TV lo vede crescere.
                    current.entries.removeAll { $0.player == player && $0.drawing != nil }
                    current.entries.append(Entry(id: Self.newID(), player: player, name: name, text: nil, drawing: drawing, date: time))
                    result = .ok
                } else {
                    guard let text else { return .invalid }
                    current.entries.append(Entry(id: Self.newID(), player: player, name: name, text: text, drawing: nil, date: time))
                    if let word = current.secret, Self.guessMatches(text, word: word) {
                        current.open = false
                        current.revealed = true
                        current.winner = PartyHub.Participant(player: player, name: name ?? PhoneGame.defaultName)
                        addCoins(player, 3)
                        if let special = current.special { addCoins(special.player, 2) }
                        result = .correct
                    } else {
                        result = .wrong
                    }
                }
            case .drawingWall:
                guard let drawing else { return .invalid }
                current.entries.removeAll { $0.player == player }
                current.entries.append(Entry(id: Self.newID(), player: player, name: name, text: nil, drawing: drawing, date: time))
                if current.rewarded.insert(player).inserted { addCoins(player, 1) }
                result = .ok
            case .story:
                guard let text else { return .invalid }
                // Nessuno scrive due frasi di fila: il bello è continuare quella di un altro.
                if current.entries.last?.player == player { return .already }
                current.entries.append(Entry(id: Self.newID(), player: player, name: name, text: text, drawing: nil, date: time))
                addCoins(player, 1)
                result = .ok
            case .whisper:
                guard current.holder == player, time <= current.holderUntil else { return .closed }
                let wantsDrawing = current.entries.count % 2 == 0
                if wantsDrawing {
                    guard let drawing else { return .invalid }
                    current.entries.append(Entry(id: Self.newID(), player: player, name: name, text: nil, drawing: drawing, date: time))
                } else {
                    guard let text else { return .invalid }
                    current.entries.append(Entry(id: Self.newID(), player: player, name: name, text: text, drawing: nil, date: time))
                }
                current.holder = nil
                addCoins(player, 1)
                if current.entries.count >= Self.maxWhisperSteps { current.open = false }
                result = .ok
            case .capsule, .caption:
                let line = current.kind == .caption ? GuestSender.clean(rawText, maxLength: Self.maxCaptionLength) : text
                guard let line else { return .invalid }
                current.entries.removeAll { $0.player == player }
                current.entries.append(Entry(id: Self.newID(), player: player, name: name, text: line, drawing: nil, date: time))
                if current.rewarded.insert(player).inserted { addCoins(player, 1) }
                result = .ok
            default:
                return .invalid
            }
            lastEntry[player] = time
            revision += 1
            return result
        }
    }

    // MARK: - Da chiamare con il lock preso

    private func stateLocked() -> State? {
        guard let current = running else { return nil }
        var tally: [String: Int] = [:]
        var order: [String] = []
        for vote in current.votes where current.kind == .mole || current.kind == .likely {
            let name = hub.nameOf(vote.suspect) ?? PhoneGame.defaultName
            if tally[name] == nil { order.append(name) }
            tally[name, default: 0] += 1
        }
        // A parità resta davanti chi è stato votato prima.
        let votes = order.enumerated().map { (offset: $0.offset, vote: Vote(name: $0.element, votes: tally[$0.element] ?? 0)) }
            .sorted { ($0.vote.votes, -$0.offset) > ($1.vote.votes, -$1.offset) }.map(\.vote)
        let sheets = sheetsLocked(current)
        let opinions = current.kind == .dare ? current.votes.map(\.suspect) : []
        return State(
            kind: current.kind,
            round: current.round,
            prompt: current.prompt,
            special: current.special,
            secret: current.secret,
            entries: current.entries,
            open: current.open,
            voting: current.voting,
            revealed: current.revealed,
            winner: current.winner,
            momentAt: current.momentAt,
            startedAt: current.startedAt,
            votes: votes,
            entryVotes: current.kind == .caption ? Dictionary(current.votes.map { ($0.suspect, 1) }, uniquingKeysWith: +) : [:],
            best: current.best,
            statements: current.statements,
            statementVotes: current.statements.indices.map { index in current.votes.filter { $0.suspect == String(index) }.count },
            lie: current.revealed && current.lie >= 0 ? current.lie : nil,
            deadline: current.deadline,
            categories: current.kind == .cities ? current.pool : [],
            sheets: current.revealed ? Self.ranked(sheets) : sheets,
            dare: current.dare,
            ayes: opinions.filter { $0 == Self.aye }.count,
            noes: opinions.filter { $0 == Self.nay }.count,
            passed: current.passed,
            table: current.game?.state(),
            waiting: waitsLocked(current).map { waits in presentLocked(now()).filter { waits($0.player) }.count }
        )
    }

    /// Da chi ci si aspetta ancora una risposta; nil nei giochi in cui ognuno fa quando vuole.
    private func waitsLocked(_ current: Running) -> ((String) -> Bool)? {
        guard current.open else { return nil }
        if let game = current.game { return game.waits }
        func silent(_ player: String) -> Bool { !current.votes.contains { $0.voter == player } }
        switch current.kind {
        case .likely: return silent
        case .mole where current.voting: return silent
        // Chi ha scritto l'unica didascalia non può votarla: non lo si aspetta.
        case .caption where current.voting: return { player in silent(player) && current.entries.contains { $0.player != player } }
        case .caption: return { player in !current.entries.contains { $0.player == player } }
        case .truths where !current.statements.isEmpty: return { player in player != current.special?.player && silent(player) }
        default: return nil
        }
    }

    private func gameJSONLocked(_ current: Running, player: String, now time: Date) -> [String: Any] {
        var json: [String: Any] = [
            "round": current.round,
            "kind": current.kind.rawValue,
            "prompt": current.prompt,
            "open": current.open,
            "voting": current.voting,
            "revealed": current.revealed,
        ]
        let special = current.special
        let you = special?.player == player
        json["you"] = you
        if let special { json["special"] = special.name }
        var input = "none"
        switch current.kind {
        case .drawGuess:
            input = you ? "draw" : "text"
            if let secret = current.secret {
                if you { json["secret"] = secret } else if !current.revealed, let hint = Self.hint(secret, elapsed: time.timeIntervalSince(current.startedAt)) { json["hint"] = hint }
            }
            if let winner = current.winner { json["winner"] = winner.name }
            if current.revealed, let secret = current.secret { json["answer"] = secret }
        case .drawingWall:
            input = "draw"
        case .story:
            input = "text"
            // Si vede solo l'ultima frase, come nel gioco su carta.
            if let previous = current.entries.last?.text ?? current.secret { json["previous"] = previous }
            json["count"] = current.entries.count
            json["mine"] = current.entries.last?.player == player
        case .whisper:
            let holding = current.holder == player && time <= current.holderUntil
            json["turn"] = holding
            json["count"] = current.entries.count
            if holding {
                if let previous = current.entries.last {
                    if let drawing = previous.drawing { json["previousDrawing"] = drawing } else if let text = previous.text { json["previous"] = text }
                } else if let secret = current.secret {
                    json["previous"] = secret
                }
                input = current.entries.count % 2 == 0 ? "draw" : "text"
                json["seconds"] = max(Int(current.holderUntil.timeIntervalSince(time)), 0)
            }
            json["done"] = current.entries.contains { $0.player == player }
        case .compliments:
            input = "text"
            json["choices"] = hub.participants().filter { $0.player != player }.map(\.name)
        case .missions:
            if let mission = missionLocked(current, player: player) { json["secret"] = mission }
        case .paparazzi, .recreate:
            break
        case .sameMoment:
            if let momentAt = current.momentAt { json["moment"] = Int64(momentAt.timeIntervalSince1970 * 1000) }
        case .mole:
            if you, let secret = current.secret { json["secret"] = secret }
            if current.voting {
                input = "choice"
                json["choices"] = hub.participants().filter { $0.player != player }.map(\.name)
                if let voted = current.votes.last(where: { $0.voter == player }), let name = hub.nameOf(voted.suspect) { json["voted"] = name }
            }
            if current.revealed { json["caught"] = special != nil && mostVoted(current) == special?.player }
        case .capsule:
            input = "text"
            if current.revealed {
                json["entries"] = current.entries.map { entry in (entry.name.map { name in "\(name): " } ?? "") + (entry.text ?? "") }
            }
        case .caption:
            if let mine = current.entries.first(where: { $0.player == player })?.text { json["previous"] = mine }
            if current.voting {
                input = "choice"
                json["options"] = Self.ballot(for: player, current.entries.filter { $0.player != player }).map { ["id": $0.id, "text": $0.text ?? ""] }
                if let voted = current.votes.last(where: { $0.voter == player }) { json["voted"] = voted.suspect }
            } else {
                input = "text"
            }
            if let best = current.best {
                json["answer"] = best.text ?? ""
                json["winner"] = best.name ?? PhoneGame.defaultName
                json["won"] = best.player == player
            }
        case .truths:
            if current.statements.isEmpty {
                input = you ? "truths" : "none"
            } else {
                json["options"] = current.statements.enumerated().map { ["id": String($0.offset), "text": $0.element] }
                if !you { input = "choice" }
                let voted = current.votes.last { $0.voter == player }?.suspect
                if let voted { json["voted"] = voted }
                if current.revealed, current.statements.indices.contains(current.lie) {
                    json["answer"] = current.statements[current.lie]
                    json["right"] = voted == String(current.lie)
                }
            }
        case .potato:
            if current.revealed {
                if let secret = current.secret { json["secret"] = secret }
            } else if you {
                input = "choice"
                json["choices"] = potatoChoicesLocked(current, player: player, now: time)
            }
        case .likely:
            if let secret = current.secret { json["secret"] = secret }
            if current.voting {
                input = "choice"
                json["choices"] = Self.distinct(hub.participants().map(\.name))
            }
            if let voted = current.votes.last(where: { $0.voter == player }), let name = hub.nameOf(voted.suspect) { json["voted"] = name }
            let winners = current.revealed ? tiedForFirst(current).compactMap { hub.nameOf($0) } : []
            if !winners.isEmpty { json["winner"] = winners.joined(separator: " · ") }
        case .cities:
            if let secret = current.secret { json["letter"] = secret }
            json["categories"] = current.pool
            if !current.voting, !current.revealed {
                input = "cities"
                json["left"] = Self.millisecondsLeft(current.deadline, now: time)
                if let mine = current.sheets.first(where: { $0.player == player }) { json["mine"] = mine.answers.map { $0 ?? "" } }
            } else if current.voting {
                input = "cells"
                json["cells"] = cellsLocked(current, player: player)
            } else {
                let sheets = sheetsLocked(current)
                json["entries"] = Self.ranked(sheets).map { "\($0.name) · \($0.points)" }
                if let index = current.sheets.firstIndex(where: { $0.player == player }) { json["points"] = sheets[index].points }
            }
        case .mime:
            json["left"] = Self.millisecondsLeft(current.deadline, now: time)
            json["count"] = current.entries.count
            if current.revealed {
                if let secret = current.secret { json["answer"] = secret }
                json["entries"] = current.entries.map { ($0.text ?? "") + ($0.name.map { name in " · \(name)" } ?? "") }
            } else if you {
                input = "mime"
                if let secret = current.secret { json["secret"] = secret }
                json["skips"] = current.skips
                // Prima chi ha la pagina aperta: è di sicuro nella stanza. Poi l'ordine non cambia più, e chi
                // arriva va in fondo: un pulsante che si sposta sotto il dito darebbe le monete a un altro.
                let here = Set(presentLocked(time).map(\.player))
                let others = hub.participants().filter { $0.player != player }
                let names = Self.distinct((others.filter { here.contains($0.player) } + others.filter { !here.contains($0.player) }).map(\.name))
                current.guessers += names.filter { !current.guessers.contains($0) }
                json["choices"] = current.guessers.filter(names.contains)
            }
        case .dare:
            if let dare = current.dare {
                json["choice"] = dare ? "dare" : "truth"
                if let secret = current.secret { json["secret"] = secret }
                if !you { input = "choice" }
                if let voted = current.votes.last(where: { $0.voter == player }) { json["voted"] = voted.suspect }
                if let passed = current.passed { json["passed"] = passed }
            } else if you {
                input = "dare"
            }
        case .rather, .closest, .know, .dictionary, .taboo, .wolves, .sequence, .merchant, .talk, .timeline, .clue, .comic, .dub:
            input = current.game?.phone(player, &json, time) ?? "none"
        }
        if !current.open { input = "none" }
        json["input"] = input
        if current.game == nil { json["sent"] = current.entries.contains { $0.player == player } || current.rewarded.contains(player) || current.sheets.contains { $0.player == player } }
        return json
    }

    /// Telefono senza fili: il primo telefono libero che non ha ancora giocato prende il turno.
    private func claimWhisperLocked(_ current: Running, player: String, now time: Date) {
        guard current.open else { return }
        if current.holder != nil, time <= current.holderUntil { return }
        if current.entries.contains(where: { $0.player == player }) { return }
        current.holder = player
        current.holderUntil = time.addingTimeInterval(Self.whisperTurn)
        revision += 1
    }

    /// Prima chi l'ha avuta meno volte: la patata gira tra tutti anche quando si è in tanti.
    private func potatoChoicesLocked(_ current: Running, player: String, now time: Date) -> [String] {
        let others = presentLocked(time).filter { $0.player != player }.enumerated()
            .sorted { (current.received[$0.element.player] ?? 0, $0.offset) < (current.received[$1.element.player] ?? 0, $1.offset) }
            .map(\.element.name)
        return Array(Self.distinct(others).prefix(Self.potatoChoices))
    }

    private static func distinct(_ list: [String]) -> [String] {
        var seen = Set<String>()
        return list.filter { seen.insert($0).inserted }
    }

    private static func millisecondsLeft(_ deadline: Date?, now time: Date) -> Int {
        max(Int(((deadline ?? time).timeIntervalSince(time) * 1000).rounded()), 0)
    }

    /// Invitati con il nome e la pagina aperta in questo momento.
    private func presentLocked(_ time: Date) -> [PartyHub.Participant] {
        hub.participants().filter { time.timeIntervalSince(lastSeen[$0.player] ?? .distantPast) <= Self.presentTime }
    }

    /// Chi si chiama `name`: se due telefoni hanno lo stesso nome (o uno ha due pagine), quello visto per ultimo.
    private func namedLocked(_ name: String?, except: String) -> PartyHub.Participant? {
        let same = hub.participants().filter { $0.name == name && $0.player != except }
        guard let first = same.first else { return nil }
        func seen(_ person: PartyHub.Participant) -> Date { lastSeen[person.player] ?? .distantPast }
        return same.dropFirst().reduce(first) { seen($1) > seen($0) ? $1 : $0 }
    }

    private func givePotatoLocked(_ current: Running, to person: PartyHub.Participant, now time: Date) {
        current.special = person
        current.heldSince = time
        current.received[person.player, default: 0] += 1
    }

    /// Un testo del gioco `kind` che stasera non è ancora uscito, per quelli scelti prima di cominciare.
    public func fresh(_ kind: Kind, from pool: [String]) -> String? { lock.withLock { freshLocked(kind, from: pool) } }

    /// Un testo di `pool` che stasera non è ancora uscito; quando sono finiti si ricomincia.
    private func freshLocked(_ kind: Kind, from pool: [String]) -> String? {
        guard !pool.isEmpty else { return nil }
        // Conta solo la domanda: "quante foto sono arrivate?" è la stessa anche quando la risposta è cambiata.
        func key(_ text: String) -> String {
            guard Self.tableGames.contains(kind), kind != .rather, kind != .comic, let index = text.lastIndex(of: "=") else { return text }
            return String(text[..<index])
        }
        if pool.allSatisfy({ used[kind, default: []].contains(key($0)) }) { used[kind]?.subtract(pool.map(key)) }
        let left = pool.filter { !used[kind, default: []].contains(key($0)) }
        let choice = left[pick(left.count)]
        used[kind, default: []].insert(key(choice))
        return choice
    }

    private func nextMimeLocked(_ current: Running, now time: Date) {
        current.secret = freshLocked(.mime, from: current.pool)
        current.heldSince = time
        revision += 1
    }

    private func chooseDareLocked(_ current: Running, dare: Bool) -> Bool {
        guard current.kind == .dare, current.open, current.dare == nil,
              let text = freshLocked(.dare, from: dare ? current.more : current.pool) else { return false }
        current.secret = text
        current.dare = dare
        current.voting = true
        revision += 1
        return true
    }

    /// I fogli con i punti, nell'ordine in cui sono stati consegnati.
    private func sheetsLocked(_ current: Running) -> [Sheet] {
        guard !current.sheets.isEmpty else { return [] }
        var contested: [String: Int] = [:]
        for mine in current.contests.values { for cell in mine { contested[cell, default: 0] += 1 } }
        let answers = Self.score(letter: current.secret, sheets: current.sheets.map(\.answers)) { contested["\($0)-\($1)"] ?? 0 }
        return current.sheets.enumerated().map { Sheet(name: hub.nameOf($0.element.player) ?? PhoneGame.defaultName, answers: answers[$0.offset]) }
    }

    /// Dal punteggio più alto; a parità, chi ha consegnato prima.
    private static func ranked(_ sheets: [Sheet]) -> [Sheet] {
        sheets.enumerated().sorted { ($0.element.points, -$0.offset) > ($1.element.points, -$1.offset) }.map(\.element)
    }

    /// Le risposte degli altri da contestare, categoria per categoria.
    private func cellsLocked(_ current: Running, player: String) -> [[String: Any]] {
        guard current.sheets.contains(where: { $0.player == player }) else { return [] }
        let mine = current.contests[player] ?? []
        var cells: [[String: Any]] = []
        for category in current.pool.indices {
            for (index, sheet) in current.sheets.enumerated() where sheet.player != player {
                guard let text = sheet.answers[category], Self.startsWith(text, letter: current.secret) else { continue }
                let id = "\(index)-\(category)"
                cells.append(["id": id, "category": category, "text": text, "name": hub.nameOf(sheet.player) ?? PhoneGame.defaultName, "off": mine.contains(id)])
            }
        }
        return cells
    }

    /// Monete ai primi tre punteggi; a chi ha fatto almeno un punto ne resta comunque una.
    private func rewardSheetsLocked(_ current: Running) {
        let points = sheetsLocked(current).map(\.points)
        let ranking = Set(points.filter { $0 > 0 }).sorted(by: >)
        for (sheet, score) in zip(current.sheets, points) where score > 0 {
            let rank = ranking.firstIndex(of: score) ?? ranking.count
            addCoins(sheet.player, rank < 3 ? [5, 3, 2][rank] : 1)
        }
    }

    private func tickLocked(_ current: Running, now time: Date) {
        guard current.open else { return }
        if let game = current.game {
            guard game.tick(time) else { return }
            current.sync()
            revision += 1
            return
        }
        switch current.kind {
        case .potato:
            potatoTickLocked(current, now: time)
        case .cities:
            // Un attimo in più: i telefoni consegnano da soli quando scade il tempo.
            guard !current.voting, let deadline = current.deadline, time >= deadline.addingTimeInterval(Self.citiesGrace) else { return }
            if current.sheets.isEmpty {
                current.open = false
                current.revealed = true
            } else {
                current.voting = true
            }
            revision += 1
        case .mime:
            guard let deadline = current.deadline, time >= deadline else { return }
            current.open = false
            current.revealed = true
            revision += 1
        default:
            break
        }
    }

    private func potatoTickLocked(_ current: Running, now time: Date) {
        guard current.kind == .potato, current.open else { return }
        if time >= current.burstAt {
            current.open = false
            current.revealed = true
            revision += 1
            return
        }
        guard let holder = current.special?.player else { return }
        // Telefono spento o pagina chiusa: la patata salta a un altro, altrimenti si fermerebbe lì.
        guard time.timeIntervalSince(current.heldSince) > Self.potatoAway,
              time.timeIntervalSince(lastSeen[holder] ?? .distantPast) > Self.potatoAway else { return }
        let others = presentLocked(time).filter { $0.player != holder }
        guard !others.isEmpty else { return }
        givePotatoLocked(current, to: others[pick(others.count)], now: time)
        revision += 1
    }

    private func shuffledLocked<Element>(_ list: [Element]) -> [Element] {
        var result = list
        for index in stride(from: result.count - 1, to: 0, by: -1) { result.swapAt(index, pick(index + 1)) }
        return result
    }

    private func missionLocked(_ current: Running, player: String) -> String? {
        guard !current.pool.isEmpty else { return nil }
        if let mission = current.missions[player] { return mission }
        let mission = current.pool[current.missions.count % current.pool.count]
        current.missions[player] = mission
        return mission
    }

    /// Chi ha più voti: più di uno se sono in parità, nessuno se non ha votato nessuno.
    private func tiedForFirst(_ current: Running) -> [String] {
        var counts: [String: Int] = [:]
        for vote in current.votes { counts[vote.suspect, default: 0] += 1 }
        let best = counts.values.max()
        return Self.distinct(current.votes.map(\.suspect)).filter { counts[$0] == best }
    }

    private func mostVoted(_ current: Running) -> String? {
        var counts: [String: Int] = [:]
        var order: [String] = []
        for vote in current.votes {
            if counts[vote.suspect] == nil { order.append(vote.suspect) }
            counts[vote.suspect, default: 0] += 1
        }
        // A parità vince il primo votato, come in Android.
        var best: String?
        var bestCount = 0
        for suspect in order where (counts[suspect] ?? 0) > bestCount {
            best = suspect
            bestCount = counts[suspect] ?? 0
        }
        return best
    }

    private func addCoins(_ player: String, _ amount: Int) {
        if coins[player] == nil {
            guard coins.count < Self.maxPlayers else { return }
            coinOrder.append(player)
        }
        coins[player, default: 0] += amount
        teams.add(player, amount)
    }

    private static func newID() -> String { String(UUID().uuidString.prefix(12)) }

    // MARK: - Disegni e parole

    /// Disegno valido: tratti separati da ";", ognuno "colore,x,y,x,y..." con colore 0–7 e coordinate
    /// intere 0–1000 (la pagina le riduce alla tela quadrata).
    public static func isValidDrawing(_ value: String) -> Bool {
        guard !value.isEmpty, value.utf8.count <= maxDrawingLength else { return false }
        guard value.utf8.allSatisfy({ ($0 >= 48 && $0 <= 57) || $0 == 44 || $0 == 59 }) else { return false }
        let strokes = value.split(separator: ";", omittingEmptySubsequences: false)
        guard strokes.count <= maxStrokes else { return false }
        return strokes.allSatisfy { stroke in
            let numbers = stroke.split(separator: ",", omittingEmptySubsequences: false)
            guard numbers.count >= 3, numbers.count % 2 == 1 else { return false }
            guard numbers.allSatisfy({ !$0.isEmpty && $0.count <= 4 }) else { return false }
            guard let color = Int(numbers[0]), color < colors else { return false }
            return numbers.dropFirst().allSatisfy { (Int($0) ?? 1001) <= 1000 }
        }
    }

    /// Tratti di un disegno valido: colore e punti nelle coordinate 0–1.
    public static func strokes(_ value: String) -> [(color: Int, points: [CGPoint])] {
        guard isValidDrawing(value) else { return [] }
        return value.split(separator: ";").map { stroke in
            let numbers = stroke.split(separator: ",").compactMap { Int($0) }
            var points: [CGPoint] = []
            var index = 1
            while index + 1 < numbers.count {
                points.append(CGPoint(x: Double(numbers[index]) / 1000, y: Double(numbers[index + 1]) / 1000))
                index += 2
            }
            return (numbers[0], points)
        }
    }

    /// Disegna e indovina: dopo un po' si vede quanto è lunga la parola, poi con che lettera comincia.
    public static func hint(_ word: String, elapsed: TimeInterval) -> String? {
        guard elapsed >= hintLengthTime else { return nil }
        return word.enumerated().map { index, char in
            if char == " " { return " " }
            return index == 0 && elapsed >= hintLetterTime || !(char.isLetter || char.isNumber) ? char.uppercased() : "_"
        }.joined(separator: " ")
    }

    /// Gioco a sorpresa: i giochi da provare, in ordine. Prima quelli che stasera non si sono ancora fatti, a
    /// caso, poi quelli fatti (`played`, dal più lontano). Restano fuori quelli che durano tutta la festa.
    public static func surprises(played: [Kind], random: (Int) -> Int = { Int.random(in: 0..<$0) }) -> [Kind] {
        let kinds = Kind.allCases.filter { ![.capsule, .missions, .paparazzi].contains($0) }
        var fresh = kinds.filter { !played.contains($0) }
        for index in stride(from: fresh.count - 1, to: 0, by: -1) { fresh.swapAt(index, min(max(random(index + 1), 0), index)) }
        return fresh + played.filter(kinds.contains)
    }

    /// "Gatto", "il gatto!", "GATTÒ" valgono tutti "gatto"; nelle parole lunghe si perdona una lettera sbagliata.
    public static func guessMatches(_ guess: String, word: String) -> Bool {
        let target = normalize(word)
        guard !target.isEmpty else { return false }
        let size = target.split(separator: " ").count
        let typed = normalize(guess).split(separator: " ")
        guard typed.count >= size else { return false }
        return (0...(typed.count - size)).contains { start in
            let words = typed[start..<(start + size)].joined(separator: " ")
            return words == target || target.count >= forgivingLength && oneSlip(Array(words), Array(target))
        }
    }

    /// Una lettera in più, in meno, diversa o scambiata con la vicina: "chittarra", "bicicleta", "elefnate".
    private static func oneSlip(_ typed: [Character], _ target: [Character]) -> Bool {
        guard abs(typed.count - target.count) <= 1 else { return false }
        let same = zip(typed, target).prefix { $0 == $1 }.count
        let left = typed.dropFirst(same)
        let right = target.dropFirst(same)
        if typed.count > target.count { return left.dropFirst().elementsEqual(right) }
        if typed.count < target.count { return left.elementsEqual(right.dropFirst()) }
        if left.dropFirst().elementsEqual(right.dropFirst()) { return true }
        return left.count > 1 && left.prefix(2).reversed().elementsEqual(right.prefix(2)) && left.dropFirst(2).elementsEqual(right.dropFirst(2))
    }

    /// Le frasi da votare sul telefono di `player`: tutte se sono poche, altrimenti `maxBallot`, diverse da un
    /// telefono all'altro, così nessuno ne scorre quaranta e nessuna frase resta fuori.
    public static func ballot<Line>(for player: String, _ lines: [Line]) -> [Line] {
        guard lines.count > maxBallot else { return lines }
        let start = player.utf16.reduce(0) { ($0 * 31 + Int($1)) % 1_000_003 } % lines.count
        return (0..<maxBallot).map { lines[(start + $0) % lines.count] }
    }

    /// "la Spezia" e "l'Aquila" valgono per la S e per la A: un articolo corto davanti non conta, ma vale anche la L.
    public static func startsWith(_ answer: String?, letter: String?) -> Bool {
        guard let answer, let first = letter.map(normalize)?.first else { return false }
        let words = pieces(answer)
        return words.first?.first == first || hasArticle(words, first)
    }

    private static func pieces(_ answer: String) -> [Substring] {
        normalize(answer.replacingOccurrences(of: "'", with: " ").replacingOccurrences(of: "’", with: " ")).split(separator: " ")
    }

    private static func hasArticle(_ words: [Substring], _ first: Character) -> Bool {
        words.count > 1 && words[0].count <= 3 && words[1].first == first
    }

    /// La risposta da confrontare con le altre: "L'Aquila" e "Aquila" sono la stessa.
    private static func bare(_ answer: String?, letter: String?) -> String {
        let words = pieces(answer ?? "")
        guard let first = letter.map(normalize)?.first, hasArticle(words, first) else { return words.joined(separator: " ") }
        return words.dropFirst().joined(separator: " ")
    }

    /// Punti di "Nomi, cose, città": 20 se è l'unica risposta buona della categoria, 10 se nessun altro
    /// l'ha scritta uguale, 5 se è doppia; 0 se la lettera è sbagliata o se la contesta più della metà
    /// degli altri.
    public static func score(letter: String?, sheets: [[String?]], contested: (_ sheet: Int, _ category: Int) -> Int) -> [[Answer]] {
        let against = (sheets.count - 1) / 2 + 1
        let counts = sheets.enumerated().map { sheet in sheet.element.indices.map { contested(sheet.offset, $0) } }
        let valid = sheets.enumerated().map { sheet in
            sheet.element.enumerated().map { startsWith($0.element, letter: letter) && counts[sheet.offset][$0.offset] < against }
        }
        return sheets.enumerated().map { sheet, answers in
            answers.enumerated().map { category, text in
                let good = sheets.indices.filter { valid[$0][category] }
                let points: Int
                if !valid[sheet][category] {
                    points = 0
                } else if good.count == 1 {
                    points = sheets.count > 1 ? 20 : 10
                } else {
                    let same = bare(text, letter: letter)
                    points = good.filter { bare(sheets[$0][category], letter: letter) == same }.count > 1 ? 5 : 10
                }
                return Answer(text: text, contested: counts[sheet][category], valid: valid[sheet][category], points: points)
            }
        }
    }

    private static func normalize(_ value: String) -> String {
        let folded = value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let kept = String(folded.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == " " }.map(Character.init))
        return kept.split(separator: " ").joined(separator: " ")
    }
}
