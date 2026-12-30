#if DEBUG
import FotoFestaCore
import Foundation
import Network

/// Solo nelle build di debug: apre una schermata scelta con la variabile d'ambiente
/// FOTOFESTA_SCREENSHOT, per le schermate fatte dal simulatore in CI (vedi .github/workflows/apple.yml).
extension AppModel {
    func applyScreenshotScenario() {
        guard let scenario = ProcessInfo.processInfo.environment["FOTOFESTA_SCREENSHOT"] else { return }
        // La prima apertura mostrerebbe la guida in Essenziale: qui servono tutte le voci, salvo in "guide_*" ed "essential_*".
        if guide != nil { finishGuide() }
        updateSettings { $0.essential = scenario.hasPrefix("guide_") || scenario.hasPrefix("essential_") }
        switch scenario {
        case "slideshow": startDemo()
        case "guide_photos": startGuide()
        case "guide_party":
            startGuide()
            guideTo(.party)
        case "guide_qr":
            startGuide()
            guideStartParty()
        case "essential_games": path = [.games]
        case "essential_party_games": path = [.partyGames]
        case "essential_settings": showSettings()
        case "history", "history_party": openPastParties(first: scenario == "history_party")
        case "settings": showSettings()
        case let screen where screen.hasPrefix("calendar"): Task { await openCalendar(String(screen.dropFirst("calendar_".count))) }
        #if os(macOS)
        case let pane where pane.hasPrefix("settings_"): showSettings()
        // Uscendo da una schermata scura la finestra deve tornare all'aspetto del sistema.
        case "after_show":
            Task {
                try? await Task.sleep(for: .seconds(1))
                path = [.sky]
                try? await Task.sleep(for: .seconds(3))
                path = []
            }
        #endif
        case "games": path = [.games]
        // "memory_teams" apre il livello difficile in due squadre (vedi MemoryGameView).
        case "memory", "memory_teams": path = [.games, .memory]
        case "mystery": path = [.games, .mystery]
        // "puzzle_game" apre anche il livello medio (vedi PuzzleGameView).
        case "puzzle", "puzzle_game": path = [.games, .puzzle]
        case "guests": path = [.guests]
        case "party":
            startGuestParty()
            path = [.guests]
        case "party_slideshow": startPartyAndPlay()
        case "party_upload":
            // Lo script manda due foto come il telefono di un invitato; poco dopo si passa alla
            // schermata della festa, con le miniature.
            startPartyAndPlay()
            shareGuestURL()
            Task {
                await waitUntil { self.approvedGuestCount >= 2 }
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                self.path = [.guests]
            }
        // "who_phone" gioca anche con i telefoni (vedi WhoTookItView).
        case "who_game", "who_phone":
            // Lo script manda due foto firmate; quando ci sono, si apre "Chi l'ha scattata?".
            startGuestParty()
            shareGuestURL()
            Task {
                await waitUntil { self.approvedGuestCount >= 2 }
                self.path = [.games, .whoTookIt]
            }
        case "awards":
            // Lo script manda tre foto firmate; poi si aprono i premi della festa.
            startGuestParty()
            shareGuestURL()
            Task {
                await waitUntil { self.approvedGuestCount >= 3 }
                self.path = [.guests, .awards]
            }
        case "mosaic":
            // Ultimo scenario: chiude la festa (le foto demo tornano nella raccolta) e lascia il mosaico.
            if guests.active { endGuestParty() }
            // Conto alla rovescia della torta tra 15-30 minuti, sull'orario del quarto d'ora.
            let now = Calendar.current.dateComponents([.hour, .minute], from: Date())
            let minutes = ((now.hour ?? 0) * 60 + (now.minute ?? 0)) / 15 * 15 + 30
            updateSettings {
                $0.layout = .mosaic
                $0.countdown = true
                $0.countdownMinutes = minutes % (24 * 60)
                $0.countdownEvent = .cake
            }
            startDemo()
        case "review":
            guests.setApproval(true)
            startGuestParty()
            path = [.guests]
            shareGuestURL()
            Task {
                await waitUntil { !self.pendingGuestPhotos.isEmpty }
                self.path = [.guests, .guestReview]
            }
        case "network": openNetwork()
        case "network_folder", "network_slideshow":
            // Server DLNA finto avviato dallo script sull'indirizzo del Mac (FOTOFESTA_NETWORK_HOST):
            // si aggiunge con l'indirizzo, si apre la prima cartella e, per lo slideshow, la si usa.
            guard let host = ProcessInfo.processInfo.environment["FOTOFESTA_NETWORK_HOST"] else {
                openNetwork()
                return
            }
            // Il server finto gira sul Mac in loopback (vedi scripts/screenshots.sh).
            LANAddress.allowsLoopback = host.hasPrefix("127.")
            openNetwork()
            addNetworkAddress(host)
            Task {
                // Diagnosi per il log della CI: richiesta diretta al server e stato dell'app.
                var report = "host=\(host) local=\(LANAddress.isLocal(host))\n"
                if let url = URL(string: "http://\(host):8200/rootDesc.xml") {
                    do {
                        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 5))
                        report += "direct status=\((response as? HTTPURLResponse)?.statusCode ?? 0) bytes=\(data.count)\n"
                    } catch {
                        report += "direct error=\(error)\n"
                    }
                }
                let tcp = await AppModel.probeTCP(host: host, port: 8200)
                report += "tcp=\(tcp)\n"
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                report += "servers=\(self.networkServers.map(\.name)) browse=\(self.networkBrowse?.trail.map(\.title) ?? []) message=\(self.message ?? "")\n"
                let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
                    .appendingPathComponent("screenshot-network.txt")
                try? report.write(to: file, atomically: true, encoding: .utf8)
            }
            Task {
                await waitUntil { self.networkBrowse != nil && !self.networkLoading }
                if let first = self.networkBrowse?.folders.first { self.openNetworkFolder(first) }
                await waitUntil { (self.networkBrowse?.trail.count ?? 0) >= 2 && !self.networkLoading }
                guard scenario == "network_slideshow" else { return }
                self.useNetworkFolder()
                await waitUntil { self.collectionSource == .network }
                self.play()
            }
        case "library", "library_slideshow":
            // Lo script concede il permesso e aggiunge le foto demo alla libreria del simulatore.
            openLibrary()
            guard scenario == "library_slideshow" else { return }
            Task {
                await waitUntil { !self.libraryAlbums.isEmpty }
                guard let album = self.libraryAlbums.first else { return }
                self.useLibraryAlbum(album)
                await waitUntil { self.collectionSource == .library }
                self.play()
            }
        default:
            guard scenario.hasPrefix("wave_") else { return }
            openWave(String(scenario.dropFirst("wave_".count)))
        }
    }

    /// Le impostazioni: una schermata su Apple TV, una finestra sul Mac.
    /// Calendario a sorpresa con le foto demo: oggi tocca alla casella 8 di 24, e la 5 è rimasta indietro.
    private func openCalendar(_ screen: String) async {
        let keeper = CalendarKeeper(store: GuestStorage.calendar)
        let (store, photos, today) = (keeper.store, calendarCollection.filter { !$0.isVideo }, CalendarDay.today)
        store.delete()
        guard screen != "setup" else {
            path = [.calendar]
            return
        }
        // Il calendario di un'occasione, con i suoi colori: "look_wedding".
        if screen.hasPrefix("look_"), let occasion = CalendarOccasion(rawValue: String(screen.dropFirst("look_".count))) {
            store.plan(occasion: occasion, title: "", lastDay: today + (occasion.boxes - 4), boxes: occasion.boxes)
            for number in 1...3 { _ = await keeper.open(number, from: photos) }
            path = [.calendar]
            return
        }
        switch screen {
        case "short": store.plan(occasion: .birthday, title: "", lastDay: today + 3, boxes: 7)
        case "finished": store.plan(occasion: .wedding, title: "", lastDay: today, boxes: 7)
        default: store.plan(occasion: .advent, title: "", lastDay: today + 16, boxes: 24)
        }
        store.setNote(8, "La prima neve insieme: vi ricordate che freddo?")
        store.setNote(12, "Ancora dodici giorni!")
        if let photo = photos.first { _ = await keeper.choose(10, photo) }
        let opened = switch screen {
        case "short": [1, 2, 3]
        case "finished": Array(1...7)
        default: [1, 2, 3, 4, 6, 7]
        }
        for number in opened { _ = await keeper.open(number, from: photos) }
        switch screen {
        case "home": path = []
        case "change": path = [.calendar, .calendarEdit, .calendarSetup]
        case "edit": path = [.calendar, .calendarEdit]
        case "box": path = [.calendar, .calendarEdit, .calendarBox(12)]
        case "box_chosen": path = [.calendar, .calendarEdit, .calendarBox(10)]
        case "pick": path = [.calendar, .calendarEdit, .calendarBox(12), .calendarPick(12)]
        case "phone": path = [.calendar, .calendarEdit, .calendarPhone]
        default: path = [.calendar]
        }
        if screen == "note" || screen == "door" {
            try? await Task.sleep(for: .seconds(1))
            calendar.open(8)
        }
    }

    private func showSettings() {
        #if os(macOS)
        wantsSettings = true
        #else
        path = [.settings]
        #endif
    }

    /// Feste passate vere, salvate e rilette come a fine festa; l'ultima ha dediche e classifiche.
    private func openPastParties(first: Bool) {
        let pictures = ["demo_birthday", "demo_mountains", "demo_picnic", "demo_coast"].compactMap { file in
            (Bundle.main.url(forResource: file, withExtension: "jpg")
                ?? Bundle.main.url(forResource: file, withExtension: "jpg", subdirectory: "Demo")).flatMap { try? Data(contentsOf: $0) }
        }
        let people = ["Giulia", "Marco", "Alessandra Bartolomei", "Giulia"]
        let history = GuestStorage.history
        history.parties.forEach { history.delete($0.id) }
        for (index, name) in ["Capodanno in terrazza", "", "Laurea di Sara", "I 40 anni di Marco"].enumerated() {
            var draft = PartyHistory.Draft()
            draft.name = name
            draft.endedAt = Date().addingTimeInterval(-Double(4 - index) * 20 * 86_400)
            draft.startedAt = draft.endedAt.addingTimeInterval(-5 * 3_600)
            for (shot, data) in pictures.enumerated() {
                draft.shots.append(PartyHistory.Shot(sender: people[shot], receivedAt: draft.endedAt.addingTimeInterval(Double(shot - 5) * 60),
                                                     reactions: shot == index ? 6 : 0, size: data.count) { data })
            }
            if index == 3 {
                draft.messages = [
                    PastParty.Message(text: "Auguri Marco, altri cento di questi giorni!", name: "Giulia"),
                    PastParty.Message(text: "La torta era buonissima. Grazie per la serata, ci voleva proprio: alla prossima!", name: "Alessandra Bartolomei"),
                    PastParty.Message(text: "Evviva!", name: nil),
                ]
                draft.quiz = [PastParty.Rank(name: "Sara", points: 420), PastParty.Rank(name: "Giulia", points: 310)]
                draft.coins = [PastParty.Rank(name: "Marco", points: 85), PastParty.Rank(name: "Sara", points: 60)]
            }
            history.save(draft)
        }
        guests.refreshHistory()
        #if os(macOS)
        path = [.history]
        #else
        path = [.settings, .history]
        #endif
        if first { path += guests.pastParties.prefix(1).map { .pastParty($0.id) } }
    }

    /// Una schermata delle funzioni per la festa, con una festa piena: foto, arrivi, dediche, reazioni,
    /// scaletta, invitati attesi e quiz. Un nome è lungo apposta.
    private func openWave(_ name: String) {
        let screens: [String: Route] = [
            "guestbook": .guestbook, "announce": .announce, "guest_wifi": .guestWifi, "poll": .poll, "lottery": .lottery,
            "party_games": .partyGames, "tournament": .tournament, "bets": .bets, "toast": .toast, "coins": .coins,
            "bingo": .bingo, "teams": .teams, "tombola": .tombola, "tombola_calls": .tombolaCalls,
            "shows": .shows, "recap": .recap, "souvenir": .souvenir, "book": .book, "rewind": .rewind, "barcode": .barcode, "photo_mosaic": .photoMosaic, "credits": .credits,
            "teletext": .teletext, "sky": .sky, "stats": .stats, "door": .door, "phone_wall": .phoneWall,
            "absent": .absent, "artwork": .artwork, "sound_show": .soundShow, "living_qr": .livingQR, "dream": .dream,
            "museum": .museum, "chapters": .chapters, "on_this_day": .onThisDay, "differences": .differences,
            "quiz_hosts": .quizHosts, "quiz_kids": .quizKids, "devices": .devices, "photo_booth": .photoBooth,
            "awards": .awards, "guests": .guests, "settings": .settings, "games": .games,
        ]
        let people = ["Giulia", "Marco", "Alessandra e Francesca", "Sara"]
        let pictures = ["demo_birthday", "demo_mountains", "demo_picnic", "demo_coast"].compactMap { file in
            (Bundle.main.url(forResource: file, withExtension: "jpg")
                ?? Bundle.main.url(forResource: file, withExtension: "jpg", subdirectory: "Demo")).flatMap { try? Data(contentsOf: $0) }
        }
        let setup = guests.partySetup
        setup.setName("Festa di Giulia e Marco")
        setup.setSchedule("19:30 Aperitivo in giardino\n21:00 Cena\n23:30 Torta e brindisi")
        setup.setGuestList((people + ["Nonna Pina", "Zio Carlo"]).joined(separator: "\n"))
        setup.setQuiz("""
        Dove si sono conosciuti Giulia e Marco? | A un concerto | Al mare | A scuola | In treno
        Chi dei due cucina meglio? | Marco | Giulia | Nessuno dei due
        """)
        // Dopo il mosaico la festa ricomincia da zero: senza approvazione le foto si vedono subito.
        if name == "event_frame" || name == "photo_booth" { guests.setApproval(false) }
        startGuestParty()
        Task {
            await waitUntil { self.guests.url != nil }
            if setup.state.kids.isEmpty {
                for (person, picture) in zip(people.prefix(3), pictures) { _ = setup.addKid(name: person, data: picture) }
            }
            for (person, picture) in zip(people, pictures) { guests.addCameraPhoto(picture, sender: person) }
            await waitUntil { self.approvedGuestCount >= pictures.count }
            let hub = guests.partyHub
            let messages = ["Auguri a tutti, che serata!", "Vi vogliamo un mondo di bene, ci vediamo in pista fra dieci minuti con le scarpe comode"]
            hub.showing(photos.first { $0.sender != nil }?.id)
            for (index, person) in people.enumerated() {
                let player = "telefono-prova-\(index)"
                _ = hub.arrive(player: player, name: person)
                if index < messages.count { _ = hub.message(player: player, text: messages[index], name: person) }
                _ = hub.react(player: player, index: index, name: person)
            }
            if let route = screens[name] {
                if route == .phoneWall { guests.startPhoneWall() }
                if route == .bingo { await fillBingo(people.count) }
                if route == .tombola || route == .tombolaCalls {
                    guests.partySetup.setTombolaStyle(.smorfia)
                    guests.partySetup.setTombolaNames("22 Zio Carlo dopo il brindisi\n47 La nonna che bara\n77 Le gambe di zia Pina\n90 La paura del conto")
                }
                if route == .tombola {
                    startTombola()
                    for index in people.indices { phone(index, ["command": "tombola", "target": "\(1 + index % 3)"]) }
                    // Fino al terno: si vedono premi vinti, premio in palio e tabellone a metà.
                    while let state = guests.partyPlay.tombola.state(), state.wins.count < 2 { guests.partyPlay.drawTombola() }
                    guests.refreshPlay()
                }
                if route == .teams {
                    startTeams(L("teams.set_couple").components(separatedBy: "|"))
                    for (index, coins) in [7, 9, 5, 2].enumerated() {
                        phone(index, ["command": "team", "target": "\(index % 2)"])
                        guests.partyPlay.award("telefono-prova-\(index)", amount: coins)
                    }
                }
                path = [route]
            } else if name == "recap_ready" {
                // Fa davvero un video: prova il montaggio sul simulatore.
                path = [.recap]
                createRecap(length: .short, music: true, still: false)
            } else if name == "souvenir_comic" || name == "souvenir_cover" {
                // Fumetto e copertina disegnati davvero, con le foto della festa di prova.
                path = [.souvenir]
                createSouvenir(name == "souvenir_comic" ? .comic : .cover)
            } else if name == "book_ready" {
                // Impagina davvero un fotolibro: prova il PDF sul simulatore. Ci vanno solo le dediche approvate.
                hub.approveAllMessages()
                path = [.book]
                createBook()
            } else if name == "event_frame" {
                // Slideshow con nome e logo dell'evento in alto.
                if let logo = pictures.first { _ = setup.setLogo(logo) }
                updateSettings {
                    $0.layout = .single
                    $0.frameStyle = .band
                }
                play()
            } else if let template = PartyTemplate(rawValue: name.replacingOccurrences(of: "theme_", with: "")), name.hasPrefix("theme_") {
                // Slideshow di una festa a tema: cornice, simboli e colori.
                applyTemplate(template)
                play()
            } else if name == "caption_slideshow" {
                path = [.partyGames]
                _ = startPlay(.caption)
                await fillGame(.caption, people: people)
                let captioned = playPhoto?.id
                play()
                for _ in photos.indices where currentPhoto?.id != captioned { next() }
            } else if name.hasPrefix("photo_"), let kind = PartyPlay.Kind(rawValue: name.components(separatedBy: "_")[1]) {
                // Un gioco con le foto in un momento preciso: "photo_merchant_draw".
                await playPhotoGame(kind, moment: name.components(separatedBy: "_")[2], people: people)
            } else if let kind = PartyPlay.Kind(rawValue: name.replacingOccurrences(of: "play_", with: "")), [.merchant, .talk, .timeline, .clue, .comic, .dub].contains(kind) {
                await playPhotoGame(kind, moment: "", people: people)
            } else if let kind = PartyPlay.Kind(rawValue: name.replacingOccurrences(of: "play_", with: "")) {
                path = [.partyGames]
                // Un villaggio più grande della festa di prova.
                let village = people + (kind == .wolves ? ["Nonna Pina", "Zio Carlo", "Davide", "Elena", "Tommaso"] : [])
                for (index, name) in village.enumerated() where index >= people.count { hub.join(player: "telefono-prova-\(index)", name: name) }
                // La patata, il mimo e altri giochi vogliono i telefoni con la pagina aperta.
                for index in village.indices { _ = guests.partyPlay.phoneJSON(player: "telefono-prova-\(index)") }
                _ = startPlay(kind)
                await fillGame(kind, people: village)
            }
        }
    }

    /// Un comando dei giochi, come dalla pagina del telefono di prova numero `index`.
    private func phone(_ index: Int, _ fields: [String: String]) {
        var form = ["player": "telefono-prova-\(index)", "round": guests.partyPlay.current()?.round ?? ""]
        form.merge(fields) { _, new in new }
        _ = guests.partyPlay.handle(form)
    }

    /// Battute e voti, o le tre frasi, perché la schermata non sia vuota.
    private func fillGame(_ kind: PartyPlay.Kind, people: [String]) async {
        if kind == .caption {
            for (index, line) in ["Chi ha preso l'ultima fetta?", "Il momento esatto in cui è finito il vino", "Io dopo il terzo bis"].enumerated() {
                phone(index, ["text": line])
            }
            playVoting()
            // Lo stesso telefono aspetta un attimo tra un invio e l'altro.
            try? await Task.sleep(for: .seconds(PartyPlay.entryGap + 0.2))
            guard let best = guests.partyPlay.current()?.entries.first(where: { $0.name == people[1] })?.id else { return }
            for index in [0, 2, 3] { phone(index, ["command": "vote", "target": best]) }
            playReveal()
        } else if kind == .truths, let name = guests.partyPlay.current()?.special?.name, let teller = people.firstIndex(of: name) {
            phone(teller, [
                "command": "truths", "s1": "Ho nuotato con i delfini in Messico", "s2": "Parlo sei lingue, più il dialetto della nonna",
                "s3": "Sono nata in treno tra Bologna e Firenze", "lie": "2",
            ])
            for (turn, index) in people.indices.filter({ $0 != teller }).enumerated() { phone(index, ["command": "vote", "target": "\(turn % 2)"]) }
            playReveal()
        } else if kind == .likely {
            for index in people.indices { phone(index, ["command": "vote", "target": people[index == 0 ? 2 : 1]]) }
            playReveal()
        } else if kind == .cities {
            let letter = guests.partyPlay.current()?.secret ?? "S"
            // Parole inventate che cominciano con la lettera uscita: contano la tabella e i punti.
            let words = [["ara", "edia", "iena", "cimmia", "almone"], ["ilvia", "copa", "iena", "erpente", "ushi"], ["ara", "tufa", "avona", "", "alame"], ["imone", "", "assari", "quizzo", "almone"]]
            for index in people.indices {
                var form = ["command": "cities"]
                for (category, end) in words[index % words.count].enumerated() where !end.isEmpty { form["c\(category)"] = letter + end }
                phone(index, form)
            }
            playVoting()
            try? await Task.sleep(for: .seconds(PartyPlay.citiesGrace + 0.3))
            playTick()
            for index in [0, 1] { phone(index, ["command": "contest", "target": "3-3"]) }
            playReveal()
        } else if kind == .dare, let name = guests.partyPlay.current()?.special?.name {
            chooseDare(true)
            for (turn, index) in people.indices.filter({ people[$0] != name }).enumerated() { phone(index, ["command": "vote", "target": turn == 0 ? PartyPlay.nay : PartyPlay.aye]) }
            guests.refreshPlay()
        } else if kind == .rather {
            for (index, side) in [1, 0, 1, 1].enumerated() { phone(index, ["command": "vote", "target": "\(side)"]) }
            playReveal()
        } else if kind == .closest {
            for (index, number) in ["150", "2.000", "320", "75"].enumerated() { phone(index, ["command": "number", "target": number]) }
            playReveal()
        } else if kind == .know {
            phone(0, ["command": "me"])
            for (index, answer) in [2, 2, 1, 2].enumerated() { phone(index, ["command": "vote", "target": "\(answer)"]) }
            playReveal()
        } else if kind == .dictionary {
            for (index, text) in ["Un ballo di gruppo che finisce sempre male", "Il rumore del frigo di notte", "Chi arriva tardi e mangia per primo"].enumerated() {
                phone(index, ["text": text])
            }
            playVoting()
            guard case let .choice(state)? = guests.partyPlay.current()?.table, let invented = state.options.first(where: { $0.text.hasPrefix("Il rumore") })?.id else { return }
            for index in [0, 2, 3] { phone(index, ["command": "vote", "target": invented]) }
            playReveal()
        } else if kind == .taboo, let name = guests.partyPlay.current()?.special?.name, let describer = people.firstIndex(of: name) {
            for _ in 0..<2 {
                try? await Task.sleep(for: .seconds(PartyPlay.mimeGap + 0.1))
                phone(describer, ["command": "guessed"])
            }
        } else if kind == .wolves {
            for index in people.indices { phone(index, ["command": "seen"]) }
            playTick()
        }
    }

    /// Uno dei giochi con le foto fino al momento voluto; senza `moment` fino al risultato o alla scena principale.
    private func playPhotoGame(_ kind: PartyPlay.Kind, moment: String, people: [String]) async {
        path = [.partyGames]
        for index in people.indices { _ = guests.partyPlay.phoneJSON(player: "telefono-prova-\(index)") }
        // Le foto demo non hanno la data: per "Prima o dopo?" se ne inventa una a testa.
        let dated = stillPhotos.enumerated().map { "\($1.id)=\(1_325_000_000_000 + Int64($0) * 17_000_000_000)" }
        guard startPlay(kind, askGuest: false, dated: dated) else { return }
        func table() -> TableState? { guests.partyPlay.current()?.table }
        let pause = Duration.seconds(PartyPlay.entryGap + 0.2)
        switch kind {
        case .merchant:
            phone(0, ["command": "bid", "target": "2"])
            phone(1, ["command": "bid", "target": "3"])
            guard moment == "draw" else { break }
            // Un'offerta per ogni carta, chiusa subito dalla TV, poi l'estrazione fino alla terza carta.
            while case let .merchant(state)? = table(), state.phase != .over, state.cards.filter(\.out).count < 3 {
                if state.phase == .sale, let lot = state.lot, state.bidder == nil, !state.sold { phone(lot % people.count, ["command": "bid", "target": "1"]) }
                playVoting()
                try? await Task.sleep(for: .milliseconds(200))
            }
        case .talk, .dub:
            guard moment != "ready", case let .stage(state)? = table(), let speaker = people.firstIndex(of: state.performers.first ?? "") else { break }
            let steps = moment == "vote" ? state.media.count + 1 : min(state.media.count, 2)
            for step in 0..<steps {
                try? await Task.sleep(for: pause)
                phone(speaker, ["command": "go", "target": "\(step)"])
            }
            guard moment == "vote" else { break }
            for index in people.indices.filter({ !state.performers.contains(people[$0]) }).prefix(1) { phone(index, ["command": "vote", "target": "3"]) }
        case .timeline:
            for level in 1...(moment == "result" ? 1 : 2) {
                while case let .timeline(state)? = table(), state.phase == .result || state.round < level { try? await Task.sleep(for: .milliseconds(300)) }
                for index in people.indices {
                    guard let data = guests.partyPlay.phoneJSON(player: "telefono-prova-\(index)").data(using: .utf8),
                          let game = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["game"] as? [String: Any],
                          let gaps = game["gaps"] as? [[String: Any]], !gaps.isEmpty, let gap = gaps[index % gaps.count]["id"] as? String else { continue }
                    phone(index, ["command": "vote", "target": gap])
                }
            }
        case .clue:
            guard let teller = people.firstIndex(of: guests.partyPlay.current()?.special?.name ?? "") else { break }
            phone(teller, ["command": "clue", "target": "2", "text": "Il silenzio prima della torta"])
            let others = people.indices.filter { $0 != teller }
            for index in moment == "vote" ? Array(others.prefix(1)) : others { phone(index, ["command": "vote", "target": index % 2 == 0 ? "2" : "5"]) }
            if moment != "vote" { playReveal() }
        case .comic:
            guard moment != "write" else { break }
            for (index, line) in ["E infatti era finita la pizza.", "Chiamate la nonna, lei sa cosa fare!", "Nessuno saprà mai che siamo stati noi, a parte tutti quelli che guardano la TV"].enumerated() {
                phone(index, ["text": line])
            }
            playVoting()
            try? await Task.sleep(for: pause)
            guard case let .comic(state)? = table(), let best = state.options.first(where: { $0.text.hasPrefix("Chiamate") })?.id else { break }
            for index in [0, 2, 3] { phone(index, ["command": "vote", "target": best]) }
            if moment != "vote" { playReveal() }
        default: break
        }
        guests.refreshPlay()
    }

    /// Tre giri di caselle: chi ne segna tre in fila, chi meno; tra una e l'altra serve una pausa.
    private func fillBingo(_ people: Int) async {
        startBingo()
        for (round, cells) in [[0, 3, 1, 8], [4, 5, 2, 1], [8, 7, 6, 3]].enumerated() {
            for index in 0..<people where round <= 3 - index { phone(index, ["command": "bingo", "target": "\(cells[index])"]) }
            try? await Task.sleep(for: .seconds(PartyBingo.markGap + 0.2))
        }
        guests.refreshPlay()
    }

    /// Scrive l'indirizzo per gli invitati in Caches, dove lo script lo legge per mandare le foto.
    private func shareGuestURL() {
        Task {
            await waitUntil { self.guests.url != nil }
            guard let url = self.guests.url else { return }
            let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("screenshot-guest-url.txt")
            try? url.write(to: file, atomically: true, encoding: .utf8)
        }
    }

    /// Connessione TCP diretta con Network.framework: riporta gli stati, compreso il motivo di un'attesa.
    private static func probeTCP(host: String, port: UInt16) async -> String {
        final class Probe: @unchecked Sendable {
            let lock = NSLock()
            var states: [String] = []
            var continuation: CheckedContinuation<String, Never>?

            func add(_ state: String) {
                lock.lock()
                states.append(state)
                lock.unlock()
            }

            func finish() {
                lock.lock()
                let pending = continuation
                continuation = nil
                let text = states.joined(separator: " > ")
                lock.unlock()
                pending?.resume(returning: text)
            }
        }
        let probe = Probe()
        let connection = NWConnection(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port) ?? .http, using: .tcp)
        let text = await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            probe.continuation = continuation
            connection.stateUpdateHandler = { state in
                probe.add("\(state)")
                switch state {
                case .ready, .failed: probe.finish()
                default: break
                }
            }
            connection.start(queue: .global())
            DispatchQueue.global().asyncAfter(deadline: .now() + 4) { probe.finish() }
        }
        connection.cancel()
        return text
    }

    /// Attende al massimo un minuto che la condizione sia vera.
    private func waitUntil(_ condition: () -> Bool) async {
        var attempts = 0
        while !condition(), attempts < 120 {
            attempts += 1
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
    }
}
#endif
