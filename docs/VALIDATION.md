# Rapporto di validazione

**Data:** 7 settembre 2026  
**Versione app:** 1.0.0 (`versionCode 1`)

> Questo rapporto descrive la build 1.0.0. Le versioni successive e tutti gli audit sono documentati in [AUDIT.md](AUDIT.md) e verificate dalla CI GitHub Actions. Dalla 1.3.0 Google Cast è stato rimosso e sostituito dalle foto degli invitati.

## Risultati

| Controllo | Comando / evidenza | Risultato |
| --- | --- | --- |
| Build debug | `./gradlew assembleDebug` | Superata |
| Build bundle release | `./gradlew bundleRelease` con R8 | Superata |
| Test unitari | `./gradlew testDebugUnitTest` | 5 test, 0 failure, 0 error |
| Android Lint | `./gradlew lintDebug` | Nessun problema rilevato |
| Package | `aapt dump badging` | `it.fotofesta.tv`, `minSdk 26`, `targetSdk 35` |
| Launcher TV | `aapt dump badging` | Activity Leanback, icona e banner presenti |
| Firma APK | `apksigner verify --verbose` | Firma debug valida, APK Signature Scheme v2 |
| ABI native | Elenco `lib/` nell’APK | ARMv7, ARM64, x86 e x86_64 |
| Allineamento | `zipalign -c -P 16 4` | Superato |
| Traffico in chiaro | Manifest e Network Security Config | Disabilitato |
| Segreti repository | `.gitignore` e archivio sorgente | `local.properties`, keystore e build esclusi |

Nella 1.0.0 i test unitari verificavano il protocollo Cast, poi rimosso. I test attuali sono descritti nel [README](../README.md#verifica-effettuata).

## Emulatore Android TV (1.4.0)

Con `[screenshots]` nel messaggio del commit, o con l'avvio a mano di `android.yml`, la CI accende l'emulatore Android TV 14 a 1080p e apre l'APK di debug in 32 schermate in italiano, più 55 di festa, giochi e spettacoli e quelle dei giochi con i telefoni (`giochi`) in italiano e tedesco (`scripts/android_screenshots.sh`, scenari in `app/src/debug/.../ScreenshotScenario.kt`). Sul runner girano un Samba 4 e un server DLNA di prova con tre foto, una sottocartella e un video H.264 con audio (`scripts/android_test_servers.sh`), raggiunti dall'emulatore come un NAS della rete di casa. Il passo fallisce se l'app si chiude da sola o se una schermata non si apre.

| Flusso | Risultato nell'emulatore |
| --- | --- |
| Home, slideshow, impostazioni, giochi, puzzle, mosaico, conto alla rovescia | Schermate corrette in italiano, inglese, francese, spagnolo e tedesco |
| Festa | Foto mandate alla pagina della TV come dai telefoni, slideshow con QR, approvazione, premi |
| Gioco con i telefoni | Due telefoni rispondono dalla pagina della festa; risposta giusta e classifica |
| Cartelle condivise (SMB) | Accesso con password, password sbagliata con il suo messaggio, condivisioni, sottocartelle, slideshow, video riprodotto, cartella in uso nel browser; tastiera chiusa all'apertura e aperta premendo OK sul campo |
| Cartelle di rete (DLNA) | Server aggiunto, cartelle, slideshow, video riprodotto |
| Album iCloud | Schermata con il QR (il servizio di Apple non è raggiungibile dalla CI) |

Problemi trovati così e corretti sono in [AUDIT.md](AUDIT.md#emulatore-android-tv-140). Restano da provare su TV reali la navigazione completa con il telecomando (la CI apre le schermate da sola e preme solo OK su un campo), le tastiere dei produttori e la ricerca automatica in rete (l'emulatore non riceve il multicast).

## Artefatti e checksum

```text
bc337d7715dcbec3810aef4266b2d971ce359e9f17ca1e7e655259b535f4539a  FotoFesta-TV-debug.apk
645d678d48abeafda59f685e34ef5bae7927d3fe2c0e8212841825e521e107e4  FotoFesta-TV-release-unsigned.aab
```

Il checksum dell’archivio sorgente è riportato nel file `dist/SHA256SUMS.txt`, perché cambia quando questo rapporto viene incluso nell’archivio.

## Test ancora necessari prima della pubblicazione

La sandbox non dispone di un account OAuth Photos API del titolare né di un televisore fisico. Pertanto, prima di pubblicare, occorre completare una prova end-to-end su almeno due dispositivi Google TV/Android TV reali: login QR, selezione Picker, rete intermittente, hard disk USB reale scelto con il browser delle cartelle (permesso concesso e negato, TV con e senza selettore di Android), rimozione USB durante lo slideshow, scelta del brano, audio, standby/ripresa, foto degli invitati da telefoni Android e iPhone sulla stessa Wi‑Fi (approvazione, QR della Wi‑Fi, uscita e ritorno nell’app, fine festa), TalkBack e focus D-pad. Dalla 1.4.0 vanno provati anche: cartelle di rete con almeno due server reali (un NAS e Plex o Jellyfin; server spento, cambio di indirizzo IP), video da USB, rete e Google Foto in vari formati (MP4 H.264 e HEVC, MKV, MOV, un formato che la TV non decodifica), audio dei video con la musica di sottofondo, gioco con i telefoni con più invitati e premi di fine festa. Su Apple TV i video di Google Foto (lunghi, con avanzamento e pausa) e il gioco con i telefoni. Per le nuove sorgenti: cartelle condivise SMB con un PC Windows 11 (account locale e account Microsoft), un Mac e un NAS (Synology o QNAP, anche come ospite e dopo lo standby), con molte foto e un video lungo; album condiviso di iCloud con il link pubblico, dal QR e dal codice, con foto aggiunte dall’iPhone durante lo slideshow e con il link poi disattivato (il servizio di Apple non era raggiungibile dall’ambiente di sviluppo: è stato scritto sul comportamento documentato da progetti open source e va provato con un album reale); su Apple TV Foto di iCloud (permesso concesso e negato, album condiviso con foto aggiunte da un iPhone, video) e cartelle di rete aggiunte con l’indirizzo IP. Occorre inoltre caricare l’AAB su una traccia di test Play Console ed eseguire il Pre-launch Report.

Per le funzioni aggiunte per ultime servono in più queste prove:

| Funzione | Prova |
| --- | --- |
| Guida al primo avvio ed Essenziale | Prima apertura su un’installazione pulita, con il telecomando; passaggio tra Essenziale e tutte le voci |
| Foto migliori | Una raccolta vera con raffiche e foto mosse: controllare che non salti foto buone |
| Video ricordo | Montaggio sulla TV vera (il codificatore cambia da modello a modello, e serve qualche minuto), visione sulla TV, download da un iPhone e da un Android |
| Giochi di gruppo | Didascalia, due verità, patata bollente, bingo e squadre con almeno quattro telefoni veri (iPhone e Android): tempi della patata, vibrazione (assente su iPhone), punti alle squadre |
| Fumetto e copertina | Con foto vere, verticali e orizzontali: visi non coperti dai fumetti, salvataggio da un iPhone e da un Android; sul Mac anche con il pannello di sistema |
| Giochi di gruppo nuovi | Chi è più probabile, nomi cose città (con parole contestate), mimo (la parola si vede solo sul telefono di chi mima) e obbligo o verità con almeno quattro telefoni veri |
| Tombola | Una partita intera con almeno quattro telefoni: cartelle, numeri segnati da soli, voce che chiama i numeri, premi divisi in parità, telefono che si riapre a metà |
| Nomi dei numeri della tombola | Smorfia napoletana letta con la voce italiana e bingo con quella inglese su ogni TV (serve la voce installata); descrizione scritta con il telecomando, con la tastiera dell'app Google TV o Fire TV e dalla regia; lista riletta da chi parla napoletano |
| Lupi e villaggio | Almeno sei telefoni veri: ruoli segreti, vibrazione a ogni fase, voce che racconta, durata della notte e del giorno, vittoria di entrambe le parti |
| Parole vietate | Due squadre da almeno due persone, anche con la sfida a squadre attiva: gli avversari vedono la parola, chi indovina no; «Fallo!» premuto da due telefoni insieme |
| Ripeti la sequenza | Tasti e note della TV in tempo, risposta dai telefoni fino al sesto livello almeno; chi sbaglia o non risponde esce |
| Mercante in fiera | Aste con almeno due telefoni, offerta all'ultimo secondo che allunga il tempo, estrazione fino alle tre carte vincenti, voce della TV |
| La conferenza, doppiaggio dal vivo | Foto e video avanti dal telefono di chi è sul palco e dal telecomando; video davvero senza audio; giudizio dagli altri telefoni |
| Prima o dopo? | Date lette da chiavetta USB, libreria Foto e foto degli invitati; messaggio quando le foto con la data non bastano |
| Foto e indizio, finisci il fumetto | Si vota dal telefono con il numero della foto; la battuta vincente compare sotto la foto nello slideshow |
| Trova la coppia | Tre livelli, due squadre che si passano il telecomando, foto degli invitati che arrivano a metà partita |
| Preferiresti, più vicino, quanto mi conosci, dizionario | Una manche ciascuno con quattro telefoni, compresa la domanda scritta da un invitato su una foto; definizioni e domande fatte rileggere a madrelingua |
| Fotolibro | Con una festa di 50–150 foto vere: tempo e memoria sulla TV, sfogliare le pagine con il telecomando, PDF scaricato e aperto da un iPhone e da un Android, stampa fronte e retro in A4 |
| Feste a tema | Natale e Halloween sulla TV e sui telefoni: colori leggibili, cornice con i simboli, coriandoli, battute giuste nel fumetto |
| Adesivi e cornici | Trascinare, ingrandire e girare gli adesivi con le dita su un iPhone e su un Android |
| Aspetto delle pagine dei telefoni | Su un iPhone e su un Android, anche con il testo grande del telefono: le tre sezioni, il passaggio a Gioca quando parte un gioco (non mentre si scrive o si conduce), la foto appena mandata sullo sfondo (iPhone) o nel carosello (Android), scorrimento fluido con i vetri di iPhone, barra di Safari e barra dei gesti che non coprono niente; un tema e un colore scelto dalla regia; codice della festa e link dell’album |
| Storico delle feste | Fine della festa con lo storico acceso, riavvio della TV, slideshow di una festa passata, eliminazione; su Apple TV anche dopo qualche giorno, perché il sistema può svuotare la cache |
| Calendario a sorpresa | Un calendario di qualche giorno su ogni TV: casella nuova dopo mezzanotte con l’app aperta e dopo un riavvio, sorprese da Google Foto, USB, NAS e libreria Foto, NAS spento il giorno dell’apertura, video lungo, caselle riempite da un iPhone e da un Android; su Apple TV anche dopo qualche giorno, perché il sistema può svuotare la cache. Gli otto aspetti su una TV vera: fluidità quando ci si sposta fra 24–31 caselle e quando se ne apre una (soprattutto su Fire TV Stick), leggibilità dei giorni dal divano |
| Musica sul Mac | Cartella e brani scelti, riavvio dell’app, pausa durante i video con l’audio, volume più basso durante gli annunci |
| Lingue dei telefoni | Portoghese, romeno, polacco, ucraino e cinese riletti da madrelingua |

Il file AAB consegnato è intenzionalmente **non firmato con una chiave di produzione**. Deve essere firmato/configurato con la upload key del proprietario oppure gestito con Play App Signing.
