# FotoFesta TV per Apple TV e Mac

Versione tvOS dell'app, scritta in Swift e SwiftUI, pensata per l'App Store, con una versione per macOS 14+ fatta con gli stessi sorgenti (vedi [App per Mac](#app-per-mac)). Condivide con l'app Android il comportamento e il flusso Google Foto.

## Funzioni

| Funzione | Apple TV | Note rispetto ad Android TV |
| --- | --- | --- |
| Foto demo | Sì | |
| Google Foto (consenso dal telefono + Picker API) | Sì | Stesso client OAuth "Applicazione web" e stessa pagina di ritorno del sito (`PHOTOS_REDIRECT_URI`) |
| Foto degli invitati (QR, pagina web servita dalla TV) | Sì | Stessa pagina per i telefoni (`shared/assets/guest/index.html`), server su Network.framework |
| Cartelle USB | No | tvOS non dà alle app accesso a dischi esterni |
| Foto di iCloud (libreria Foto della Apple TV) | Sì | Solo Apple TV: tutte le foto, preferiti, album e album condivisi, con PhotoKit. Su Android c'è l'album condiviso con il link pubblico |
| Cartelle della rete di casa (DLNA) | Sì | Server trovati da soli solo con l'entitlement multicast di Apple; senza, si aggiungono con l'indirizzo IP |
| Cartelle condivise (SMB) | No | Solo Android TV: tvOS non ha un client SMB per le app |
| Video nello slideshow | Sì | Da Google Foto, libreria Foto e cartelle di rete, nei formati di tvOS (MP4 e MOV con H.264 o HEVC); escludibili o senza audio dalle impostazioni |
| Slideshow: durata, transizioni, adattamento, ordine casuale, orologio | Sì | |
| Mosaico e conto alla rovescia | Sì | |
| Movimento lento (Ken Burns) e pausa automatica | Sì | |
| Musica di sottofondo | Solo Mac | Una cartella o dei brani scelti dall'utente (`MacMusic.swift`), in ordine o mescolati; si ferma durante i video con l'audio e si abbassa durante gli annunci. tvOS non permette di scegliere file audio locali |
| Guida al primo avvio, modalità Essenziale, foto migliori, video ricordo | Sì | Come su Android |
| Didascalia vincente, due verità e una bugia, patata bollente, bingo, sfida a squadre, chi è più probabile, nomi cose città, mimo, obbligo o verità | Sì | Stesse regole di Android, con i test in `FotoFestaCore` |
| Tombola, preferiresti, chi ci va più vicino, quanto mi conosci, dizionario pazzo, parole vietate, lupi e villaggio, ripeti la sequenza | Sì | Stesse regole di Android (`PartyTombola.swift`, `TombolaCalls.swift`, `PartyTable.swift` e vicini), con i test gemelli in `FotoFestaCore` |
| Fumetto e copertina di rivista, adesivi e cornici sulle foto | Sì | L'immagine sta in memoria (`PartySouvenir.swift`); sul Mac si salva anche con il pannello di sistema |
| Fotolibro in PDF | Sì | Impaginazione e PDF in `FotoFestaCore` (`BookPlan.swift`, `PdfBook.swift`), disegno in `BookArtist.swift`; il file sta nella cartella temporanea fino alla fine della festa. Sul Mac si salva anche con il pannello di sistema |
| Feste a tema (Natale e Halloween compresi) | Sì | Colori, cornice, coriandoli e battute come su Android (`PartyTheme.swift`) |
| Storico delle feste (facoltativo) | Sì | Su Apple TV sta nella cache, che il sistema può svuotare; sul Mac in Application Support |
| Calendario a sorpresa | Sì | Regole, archivio e pagina per il telefono in `FotoFestaCore` (`SurpriseCalendar.swift`, `CalendarStore.swift`, `CalendarPages.swift`), con i test gemelli di Android; schermate in `CalendarViews.swift`. Gli otto aspetti (`CalendarTheme`) cambiano colori delle caselle, simboli di sistema e coriandoli; i disegni sono solo su Android TV e Fire TV. Le date e le caselle stanno in UserDefaults, le foto copiate nella cache su Apple TV (se il sistema la svuota se ne pescano altre) e in Application Support sul Mac |
| Salvaschermo di sistema | No | tvOS non accetta salvaschermi di terze parti |
| Trova la coppia, Foto misteriosa, Puzzle (3 livelli) e Chi l'ha scattata? | Sì | |
| Risposte dai telefoni degli invitati e premi di fine festa | Sì | Stessi indirizzi `/game` e `/game/answer` del server della festa |
| Italiano, inglese, francese, spagnolo e tedesco | Sì | `apple/scripts/strings.py` (inglese e italiano) e `apple/scripts/translations/<lingua>.json` generano `Localizable.strings` e `InfoPlist.strings` |

Le foto di Google Foto non vengono copiate sulla Apple TV: si caricano da Google alla risoluzione richiesta, con una sessione di rete senza cache su disco, e restano solo in memoria. In UserDefaults resta un piccolo elenco con la sessione Picker e gli identificativi delle foto; quando Google chiude la sessione (la data è mostrata a fine collegamento) l'app torna alle foto demo e chiede di sceglierle di nuovo. Una selezione è limitata a 1000 foto, perché su tvOS le preferenze hanno spazio ridotto. I token restano nel Portachiavi, che sopravvive alla disinstallazione: al primo avvio dopo una nuova installazione l'app cancella i token rimasti.

Le foto degli invitati arrivano dai telefoni sulla rete di casa, come su Android ([CONFIGURATION.md](../docs/CONFIGURATION.md#3-foto-degli-invitati)). Restano in RAM fino a 64 MB, poi le più vecchie passano in `Caches/guest_photos`, che non supera 300 MB né il 10% dello spazio libero. “Termina la festa” cancella tutto. Il server è acceso solo con l'app in primo piano e accetta solo indirizzi della rete locale. La password della Wi‑Fi per il QR resta nel Portachiavi.

Le **Foto di iCloud** sono quelle della libreria Foto della Apple TV: per averle si attivano Foto di iCloud o Album condivisi in Impostazioni › Utenti e account › iCloud. La prima volta tvOS chiede il permesso di vedere le foto (testo `NSPhotoLibraryUsageDescription`, nelle cinque lingue). L'app legge gli album con PhotoKit e chiede ogni foto nella dimensione dello schermo, scaricandola da iCloud se serve; i video passano ad AVPlayer. Non fa copie e non manda nulla fuori dal dispositivo. In UserDefaults restano l'identificativo e il nome dell'album scelto; le foto aggiunte all'album, anche da altri negli album condivisi, entrano da sole nello slideshow.

Le **cartelle di rete** funzionano come su Android ([CONFIGURATION.md](../docs/CONFIGURATION.md#4-cartelle-di-rete-e-video)): server multimediali DLNA, descrizione UPnP, `ContentDirectory:Browse`, solo indirizzi della rete di casa, XML con DOCTYPE rifiutato. Su tvOS mandare la domanda SSDP in multicast richiede l'entitlement `com.apple.developer.networking.multicast`, che Apple concede su richiesta ([modulo](https://developer.apple.com/contact/request/networking-multicast)). Finché non c'è, la ricerca automatica non trova nulla e il server si aggiunge con l'indirizzo IP: l'app gli fa la domanda SSDP direttamente e prova le porte di MiniDLNA (8200), Synology (50001), Plex (32469), Twonky (9000) e FRITZ!Box (49000). Dopo l'approvazione, in `Config/App.xcconfig` si imposta `FOTOFESTA_ENTITLEMENTS = FotoFestaTV/Multicast.entitlements` e si rigenera il progetto. L'http in chiaro dei server è ammesso da `NSAllowsLocalNetworking`.

AirPlay non è un modo per mandare foto alla festa: lo gestisce tvOS sopra l'app, e le app non possono riceverlo. Le foto trasmesse coprono lo slideshow e non entrano nella raccolta. La schermata della festa suggerisce di limitare l'accesso ad AirPlay alle persone di casa (Impostazioni › AirPlay e HomeKit).

## Funzioni della festa allineate ad Android (ondate 8–12)

Le funzioni nate su Android TV e Fire TV ci sono anche su Apple TV e Mac, con lo stesso server della festa (Network.framework) e la stessa pagina per i telefoni (`shared/assets/guest/`):

| Ondata | Funzioni su Apple TV e Mac | Differenze |
| --- | --- | --- |
| 8–9 (invitati) | Arrivi con il QR dell'ingresso e la parete delle foto (`/door`, `/wall`), muro di telefoni, richieste di canzoni, ricevuta per cancellare la propria foto, album della festa in ZIP, video brevi degli invitati | Niente silent disco né musica: tvOS non riproduce file audio scelti dall'utente |
| 10 (organizzazione) | Preparazione dalla regia (nome, colore, logo, sponsor, scaletta, invitati attesi, quiz, foto da piccoli), cornice, sponsor tra le foto, prossimo momento della scaletta annunciato all'ora giusta, margini dello schermo, annunci letti ad alta voce (AVSpeechSynthesizer), chiosco con PIN, festa sempre attiva, azzeramento notturno | Esporta e importa `fotofesta-config.json` solo sul Mac (tvOS non ha file); niente correzione trapezoidale né pulsante Bluetooth |
| 11 (giochi ed effetti) | Chi non c'è, opera d'arte, la festa suona (carillon generato con AVAudioEngine), QR vivente, sogno, museo, capitoli, accadde oggi (libreria Foto), trova le differenze, quiz dei festeggiati, chi è da piccolo, panoramiche che scorrono, festa rivale, TV che si annoia | Niente "indovina la canzone": serve la musica |
| 12 (hardware) | Luci Hue, WLED e Nanoleaf trovate con Bonjour, stampa AirPrint (IPP), scontrini ESC/POS, server FTP per le fotocamere Wi‑Fi, Live Photo che si animano, foto HDR (tvOS 18 / macOS 15) | Sul Mac anche fotocamera USB (Image Capture) e cartella a caldo; niente chiavetta né canale TV |

In più, per Mac e Apple TV insieme:

- **Comandi rapidi e Siri** (App Intents): avvia la festa, mostra le foto, foto successiva, annuncio e chiudi la festa (con il PIN del chiosco). Le frasi sono in cinque lingue (`AppShortcuts.strings`). Funzionano sul Mac; tvOS non ha l'app Comandi e lì vanno considerati non disponibili finché non si provano su una Apple TV.
- **Cabina fotografica**: quattro scatti con il conto alla rovescia e, se si vuole, una smorfia diversa per scatto; la striscia, con il colore dell'evento, entra nella festa. Sul Mac usa la fotocamera integrata o un iPhone vicino; sulla Apple TV un iPhone o un iPad collegato con Continuity Camera (tvOS 17).

I protocolli (luci, IPP, ESC/POS, FTP, ZIP, ricevute, scaletta, chiosco, configurazione, giochi) stanno nel pacchetto `FotoFestaCore` con i loro test; le schermate in `FotoFestaTV/Sources`. Le chiavi delle luci restano nel Portachiavi, il PIN del chiosco solo come impronta SHA-256 con il sale.

## App per Mac

Il target `FotoFestaMac` compila per macOS 14 o successivo gli stessi sorgenti SwiftUI dell'app Apple TV e lo stesso pacchetto `FotoFestaCore`: slideshow, giochi, festa con i telefoni, Google Foto, libreria Foto e cartelle di rete fanno le stesse cose. L'aspetto invece è quello di ciascuna piattaforma: su Apple TV i componenti di tvOS (schede `.card`, menu e moduli di sistema), sul Mac quelli di macOS. Il Mac collegato a un televisore o a un proiettore (cavo HDMI o AirPlay verso una Apple TV) fa da schermo della festa.

| Su Apple TV | Su Mac |
| --- | --- |
| Home a schede, una schermata alla volta | Home «Cinema» con una foto a tutta finestra, barra laterale con le sezioni (foto, festa, giochi) che si può nascondere e barra degli strumenti con "Avvia la festa" e "Avvia slideshow" |
| Impostazioni in una schermata | Finestra Impostazioni (⌘,) divisa in schede |
| Telecomando: frecce, Play/Pausa, Menu | Menu con scorciatoie (⌘1…⌘9 per le sezioni, ⌘[ per tornare indietro, ⌥⌘P per lo slideshow, ⌘← e ⌘→ per le foto); nello slideshow anche frecce, barra spaziatrice ed Esc |
| Sempre scura | Aspetto chiaro o scuro e colore in risalto scelti in Impostazioni di Sistema; slideshow e spettacoli sempre scuri |
| Misure fisse per lo schermo della TV | Schermate di gestione con i caratteri standard di macOS; giochi, tombola e spettacoli in proporzione alla finestra, così a schermo intero si leggono da lontano |
| Schermo sempre acceso con `isIdleTimerDisabled` | `ProcessInfo.beginActivity(.idleDisplaySleepDisabled)` durante slideshow e festa |
| Una scena a tutto schermo | Una sola finestra principale (niente due server della festa), a tutto schermo con ⌃⌘F; chiusa quella l'app termina |

Il codice solo per Mac sta in `FotoFestaTV/Sources/Mac` (barra laterale, menu, Impostazioni, home, invitati, cartelle di rete); le altre differenze in `Platform.swift` e in `Stage.swift`, dove `stage()` dà le misure delle schermate da guardare e `tv(_:mac:)` quelle di gestione. `scripts/mac_screenshots.sh` fotografa le finestre vere, in chiaro e in scuro: nella CI con "Run workflow" → `mac`.

I testi che citano Apple TV, telecomando o Impostazioni di tvOS hanno una versione per Mac in `scripts/translations/mac.json`, che `strings.py` trasforma in `FotoFestaMac/Resources/<lingua>.lproj/Mac.strings`; `L()` guarda prima lì. Icona e logo sono in `FotoFestaMac/Resources/Assets.xcassets`. L'app gira nella sandbox (`FotoFestaMac.entitlements`: rete in uscita, server della festa in entrata, libreria Foto, file scelti dall'utente, fotocamera e USB per la cabina e la fotocamera collegata) con hardened runtime. Sul Mac la ricerca dei server DLNA in multicast non richiede entitlement speciali.

Il bundle ID è `it.fotofesta.tv` come su Apple TV, così in App Store Connect la versione Mac si aggiunge alla stessa app ("acquisto universale"). Le cartelle locali del Mac non sono ancora una sorgente dello slideshow, ma una cartella scelta dall'utente (segnalibro con ambito di sicurezza) può fare da cartella a caldo: le foto nuove entrano nella festa.

## Struttura

```
apple/
├── project.yml                 progetto XcodeGen (target tvOS 17 e macOS 14)
├── Config/                     App.xcconfig + Secrets.example.xcconfig
├── FotoFestaCore/              pacchetto Swift senza UI, con test XCTest
│   ├── Sources/FotoFestaCore/  modelli, ordine di riproduzione, Ken Burns, OAuth, Picker, importazione,
│   │                           archivio e server delle foto degli invitati, SSDP e UPnP (cartelle di rete)
│   └── Tests/                  test con un server Google finto e con il server degli invitati su loopback
├── FotoFestaTV/
│   ├── Sources/                app SwiftUI (AppModel, GuestParty, schermate, Portachiavi, caricamento immagini,
│   │                           libreria Foto con PhotoKit)
│   └── Resources/              asset catalog, foto demo, testi it/en, PrivacyInfo.xcprivacy
├── FotoFestaMac/               solo per il Mac: entitlements, icona, testi Mac.strings (i sorgenti sono quelli sopra)
├── fastlane/                   TestFlight, scheda e invio ad App Store Connect
└── scripts/                    strings.py (testi localizzati e controllo delle chiavi) e screenshots.sh
                                (schermate dal simulatore, con il server DLNA finto di ../scripts/fake_dlna.py)
```

## Compilare ed eseguire

Serve un Mac con **Xcode 26 o successivo**, l'unica versione accettata da App Store Connect da aprile 2026.

```bash
brew install xcodegen
cd apple
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig   # Team ID ed eventuale client Google (vuoto = niente Google Foto)
xcodegen generate
(cd FotoFestaCore && swift test)
open FotoFestaTV.xcodeproj                                    # schema FotoFestaTV, destinazione Apple TV
```

Per il Mac si sceglie lo schema `FotoFestaMac` con destinazione "My Mac". Da terminale, senza account sviluppatore (firma ad hoc, solo per provarla sul proprio Mac):

```bash
xcodebuild build -project FotoFestaTV.xcodeproj -scheme FotoFestaMac -configuration Release \
  -destination "generic/platform=macOS" -derivedDataPath build/mac \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=
open "build/mac/Build/Products/Release/FotoFesta TV.app"
```

Per modificare i testi: aggiorna `scripts/strings.py`, esegui `python3 scripts/strings.py` (che verifica anche le chiavi usate nel codice) e committa i `.strings` generati. Per la grafica: `python3 ../scripts/make_store_assets.py`.

La pubblicazione è descritta in [docs/PUBLISHING.md](../docs/PUBLISHING.md).

## Stato di verifica

Il workflow `.github/workflows/apple.yml` gira su un runner macOS 15 con Xcode 26.3 (SDK tvOS 26): esegue i test XCTest del nucleo e compila l'app per tvOS senza firma e per macOS con firma ad hoc. L'app Mac compilata si scarica dall'artifact `FotoFesta-TV-mac` (zip con `FotoFesta TV.app`): non essendo firmata con un Developer ID, la prima volta si apre con clic destro › Apri, oppure dopo `xattr -dr com.apple.quarantine "FotoFesta TV.app"`. Con `[screenshots]` nel messaggio del commit, o avviandolo a mano, il workflow fa anche le schermate nel simulatore (`scripts/screenshots.sh`), comprese festa, premi e gioco con i telefoni: lo script manda foto e risposte come i telefoni degli invitati. Avviandolo a mano si può scegliere `mac` (solo le finestre del Mac) o `calendario` (solo le schermate del calendario a sorpresa, su Apple TV e Mac), per provare una modifica senza rifare tutto. Con un repository privato i minuti macOS sono a pagamento. La logica è la stessa dell'app Android, coperta dai test JVM.

Con `[screenshots]` nel messaggio dell'ultimo commit (o avviando il workflow a mano) la CI apre anche l'app nel simulatore Apple TV in italiano e fotografa le schermate principali: home, slideshow, impostazioni, giochi, festa. Avviando a mano si può scegliere solo il calendario o solo i giochi con i telefoni. Durante la festa lo script `scripts/screenshots.sh` manda alcune foto come farebbe il telefono di un invitato, per mostrare slideshow, miniature e approvazione. Le PNG a piena risoluzione si scaricano dall'artifact `FotoFestaTV-screenshots` e vanno bene anche per App Store Connect. Il passo fallisce se l'app si chiude da sola in una schermata. Gli scenari sono in `ScreenshotScenario.swift` e sono attivi solo nelle build di debug.

Prima del primo invio servono ancora tre cose:
- archiviare e firmare l'app in Xcode 26 con il proprio Team ID;
- provarla nel simulatore e su una Apple TV reale;
- controllare in Xcode l'asset catalog dell'icona a livelli.
