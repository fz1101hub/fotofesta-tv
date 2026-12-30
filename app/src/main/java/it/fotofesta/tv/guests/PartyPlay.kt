package it.fotofesta.tv.guests

import org.json.JSONArray
import org.json.JSONObject
import java.text.Normalizer
import java.util.UUID
import kotlin.random.Random

/**
 * Giochi della festa con i telefoni, oltre ai quiz di [PhoneGame]: disegna e indovina, muro dei
 * disegni, romanzo a più mani, telefono senza fili, complimenti segreti, missioni fotografiche,
 * paparazzi, lo stesso istante, ricrea la foto, chi è la talpa, capsula del tempo, didascalia
 * vincente, due verità e una bugia, patata bollente, chi è più probabile, nomi cose città, mimo e
 * obbligo o verità; con uno stato tutto loro (vedi [TableGame]) preferiresti, chi ci va più vicino, quanto
 * mi conosci, dizionario pazzo, parole vietate, lupi e villaggio, ripeti la sequenza e i giochi con le foto
 * (mercante in fiera, la conferenza, prima o dopo, foto e indizio, finisci il fumetto, doppiaggio dal vivo).
 * In più la caccia al QR, i telefoni come luci e le monete della festa, che ogni gioco assegna; [teams], [bingo] e [tombola] restano invece aperti sotto agli altri giochi.
 *
 * La TV sceglie il gioco e i testi (già tradotti: parole da disegnare, missioni, frasi); la pagina dei
 * telefoni legge da [phoneJson] cosa mostrare e manda i contributi con [handle]. I nomi degli
 * invitati sono quelli di [hub]. È la stessa logica dell'app Apple (`PartyPlay.swift`).
 *
 * Thread-safe: il server lo usa dai suoi thread, l'interfaccia dal thread principale.
 */
class PartyPlay(
    private val hub: PartyHub,
    private val nowMillis: () -> Long = System::currentTimeMillis,
    private val random: Random = Random.Default,
) {
    enum class Kind(val key: String) {
        DRAW_GUESS("draw_guess"),
        DRAWING_WALL("wall"),
        STORY("story"),
        WHISPER("whisper"),
        COMPLIMENTS("compliments"),
        MISSIONS("missions"),
        PAPARAZZI("paparazzi"),
        SAME_MOMENT("moment"),
        RECREATE("recreate"),
        MOLE("mole"),
        CAPSULE("capsule"),
        CAPTION("caption"),
        TRUTHS("truths"),
        POTATO("potato"),
        LIKELY("likely"),
        CITIES("cities"),
        MIME("mime"),
        DARE("dare"),
        RATHER("rather"),
        CLOSEST("closest"),
        KNOW("know"),
        DICTIONARY("dictionary"),
        TABOO("taboo"),
        WOLVES("wolves"),
        SEQUENCE("sequence"),
        MERCHANT("merchant"),
        TALK("talk"),
        TIMELINE("timeline"),
        CLUE("clue"),
        COMIC("comic"),
        DUB("dub"),
    }

    /** Contributo di un telefono: una frase, un disegno o un tentativo. */
    data class Entry(
        val id: String,
        val player: String,
        val name: String?,
        val text: String? = null,
        val drawing: String? = null,
        val atMillis: Long,
    )

    /** Nomi, cose, città: una risposta, quanti la contestano e i punti che vale. */
    data class Answer(val text: String?, val contested: Int, val valid: Boolean, val points: Int)

    /** Nomi, cose, città: il foglio di un invitato, una risposta per categoria. */
    data class Sheet(val name: String, val answers: List<Answer>) {
        val points: Int get() = answers.sumOf { it.points }
    }

    /** Gioco in corso come lo vede la TV. */
    data class State(
        val kind: Kind,
        val round: String,
        /** Testo per tutti, già tradotto dalla TV ("Disegnate il vostro animale preferito"). */
        val prompt: String,
        /** Chi disegna, la talpa, la star dei paparazzi, chi racconta, chi ha in mano la patata, chi mima o chi è di turno. */
        val special: PartyHub.Participant?,
        /** Parola da disegnare o da mimare, missione della talpa, frase iniziale, foto da rifare, penitenza, domanda o lettera. */
        val secret: String?,
        val entries: List<Entry>,
        val open: Boolean,
        /** Chi è la talpa: si vota. */
        val voting: Boolean,
        val revealed: Boolean,
        /** Disegna e indovina: chi ha indovinato. */
        val winner: PartyHub.Participant?,
        /** Lo stesso istante: quando scattare (epoch ms). */
        val momentAtMillis: Long,
        val startedAtMillis: Long,
        /** Chi è la talpa e chi è più probabile: voti per ogni invitato, per nome. */
        val votes: Map<String, Int>,
        /** Didascalia vincente: i voti di ogni frase, per identificativo. */
        val entryVotes: Map<String, Int> = emptyMap(),
        /** Didascalia vincente: la più votata, dopo [reveal]. */
        val best: Entry? = null,
        /** Due verità e una bugia: le tre frasi, i loro voti e, dopo [reveal], quale era la bugia. */
        val statements: List<String> = emptyList(),
        val statementVotes: List<Int> = emptyList(),
        val lie: Int? = null,
        /** Giochi a tempo (nomi cose città, mimo): quando finisce; 0 negli altri. */
        val deadlineMillis: Long = 0,
        /** Nomi, cose, città: le categorie e i fogli consegnati, alla fine dal migliore. */
        val categories: List<String> = emptyList(),
        val sheets: List<Sheet> = emptyList(),
        /** Obbligo o verità: true obbligo, false verità, null finché non ha scelto. */
        val dare: Boolean? = null,
        /** Obbligo o verità: chi dice che è superata e chi no; dopo [reveal], com'è finita. */
        val ayes: Int = 0,
        val noes: Int = 0,
        val passed: Boolean? = null,
        /** Giochi con uno stato loro: cosa mostrare. */
        val table: TableState? = null,
        /** Quanti telefoni con la pagina aperta devono ancora rispondere o votare; null dove non si aspetta nessuno. */
        val waiting: Int? = null,
    )

    /** Didascalia vincente di una foto: resta sotto la foto nello slideshow fino alla fine della festa. */
    data class Caption(val text: String, val name: String?)

    /** Foto arrivata durante un gioco fotografico: la TV la mostra con il suo perché. */
    data class Tag(val kind: Kind, val round: String, val text: String?)

    data class Coins(val name: String, val coins: Int)

    /** Telefoni come luci: effetto e momento d'inizio, uguale per tutti. */
    enum class Lights(val key: String) { RAINBOW("rainbow"), WAVE("wave"), PULSE("pulse"), CANDLE("candle") }

    enum class Result { OK, CORRECT, WRONG, CLOSED, INVALID, RATE_LIMITED, TOO_LATE, ALREADY }

    private class Running(
        val kind: Kind,
        val round: String,
        val prompt: String,
        var special: PartyHub.Participant?,
        var secret: String?,
        val pool: List<String>,
        val more: List<String>,
        val momentAtMillis: Long,
        val startedAtMillis: Long,
        /** Patata bollente: quando scoppia. */
        val burstAtMillis: Long = 0,
        /** Giochi con regole loro: aperto, votazione e risultato li decide lui. */
        val game: TableGame? = null,
    ) {
        init {
            sync()
        }

        fun sync() {
            val game = game ?: return
            open = game.open
            voting = game.voting
            revealed = game.revealed
            special = game.special
        }

        val entries = ArrayList<Entry>()
        var open = true
        var voting = false
        var revealed = false
        var winner: PartyHub.Participant? = null
        val votes = LinkedHashMap<String, String>()
        val missions = HashMap<String, String>()
        val rewarded = HashSet<String>()
        /** Telefono senza fili: chi ha il turno e fino a quando. */
        var holder: String? = null
        var holderUntil = 0L
        var best: Entry? = null
        /** Due verità e una bugia: le tre frasi mescolate e la posizione della bugia. */
        var statements: List<String> = emptyList()
        var lie = -1
        /** Patata bollente: da quando è in mano a chi la tiene e quante volte l'ha avuta ognuno. */
        var heldSince = 0L
        val received = HashMap<String, Int>()
        /** Nomi, cose, città e mimo: fine del tempo. */
        var deadline = 0L
        /** Nomi, cose, città: le risposte di ogni telefono e le caselle che ognuno contesta. */
        val sheets = LinkedHashMap<String, List<String?>>()
        val contests = HashMap<String, MutableSet<String>>()
        /** Mimo: parole che si possono ancora saltare. */
        var skips = MIME_SKIPS
        /** Mimo: i nomi sul telefono di chi mima, sempre nello stesso ordine. */
        val guessers = LinkedHashSet<String>()
        /** Obbligo o verità: la scelta e com'è finita. */
        var dare: Boolean? = null
        var passed: Boolean? = null
    }

    /** Sfida a squadre: i punti di ogni gioco si sommano per squadra. */
    val teams = PartyTeams()

    /** Bingo della festa: una cartella diversa per telefono. */
    val bingo = PartyBingo(nowMillis, random)

    /** Tombola: le cartelle sono sui telefoni, i numeri li estrae la TV con [drawTombola]. */
    val tombola = PartyTombola(random)

    /** "Quanto mi conosci?" e "Parole vietate": persona, squadre e punti restano da un turno all'altro. */
    private val know = KnowMemory()
    private val taboo = TabooMemory()

    private var running: Running? = null
    private val tags = LinkedHashMap<String, Tag>()
    private val captions = LinkedHashMap<String, Caption>()
    private val coins = LinkedHashMap<String, Int>()
    /** Ultima volta che ogni telefono ha chiesto lo stato: chi ha la pagina aperta adesso. */
    private val lastSeen = HashMap<String, Long>()
    /** Quante volte è toccato a ognuno stasera, in tutti i giochi, e chi è stato l'ultimo: il turno gira. */
    private val turns = HashMap<String, Int>()
    private var lastTurn: String? = null
    /** Domande, parole e sfide già uscite stasera: si ripetono solo quando sono finite. */
    private val used = HashMap<Kind, MutableSet<String>>()
    private val lastEntry = HashMap<String, Long>()
    private var treasure: String? = null
    private var treasureUntil = 0L
    private val treasureFound = ArrayList<String>()
    private var lights: Lights? = null
    private var lightsStarted = 0L
    private var revision = 0L

    /** Chiamato a ogni cambio, da qualunque thread. */
    @Volatile var onChange: (() -> Unit)? = null

    /**
     * Nuovo gioco. [pool] sono i testi tra cui scegliere (parole da disegnare, missioni, frasi
     * iniziali, penitenze); per "Ricrea la foto" e "Didascalia vincente" il primo è l'identificativo
     * della foto. "Nomi, cose, città" riceve le categorie e, in [more], le lettere; "Obbligo o verità"
     * le verità e, in [more], gli obblighi; "Chi ci va più vicino?" senza [pool] fa scrivere la domanda a un
     * invitato; i giochi con le foto ne ricevono gli identificativi in [more] (per "Prima o dopo?" con la data,
     * "foto=millisecondi"). Restituisce null se servono invitati con il nome e non ce ne sono abbastanza; la patata
     * bollente, il mimo e gli altri giochi in [needed] vogliono la pagina aperta su più telefoni.
     */
    fun start(kind: Kind, prompt: String, pool: List<String> = emptyList(), more: List<String> = emptyList()): State? {
        val state = synchronized(this) {
            val now = nowMillis()
            if (kind in TABLE_GAMES) {
                val game = tableGameLocked(kind, pool, more, now) ?: return null
                running = Running(
                    kind, UUID.randomUUID().toString().take(12), GuestSender.clean(prompt, MAX_PROMPT_LENGTH) ?: "",
                    special = null, secret = null, pool = emptyList(), more = emptyList(), momentAtMillis = 0, startedAtMillis = now, game = game,
                )
                revision++
                return@synchronized stateLocked()
            }
            val everyone = hub.participants()
            val people = when (kind) {
                Kind.POTATO, Kind.MIME -> presentLocked(now)
                // Chi ha chiuso la pagina non sa che tocca a lui: si sceglie tra chi ce l'ha aperta, se c'è qualcuno.
                in NEEDS_SPECIAL -> presentLocked(now).ifEmpty { everyone }
                else -> everyone
            }
            if (kind in NEEDS_SPECIAL && people.isEmpty()) return null
            if (kind in NEEDS_TWO && (if (kind == Kind.DARE) everyone else people).size < 2) return null
            val special = when (kind) {
                !in NEEDS_SPECIAL -> null
                // La patata parte da chiunque, e se la talpa girasse a turno si capirebbe chi è.
                Kind.POTATO, Kind.MOLE -> people[random.nextInt(people.size)]
                else -> turnLocked(people)
            }
            val secret = when (kind) {
                Kind.DRAW_GUESS, Kind.MOLE, Kind.WHISPER, Kind.POTATO, Kind.STORY -> freshLocked(kind, pool)
                Kind.RECREATE, Kind.CAPTION -> pool.firstOrNull()
                Kind.LIKELY, Kind.MIME -> freshLocked(kind, pool) ?: return null
                Kind.CITIES -> if (pool.isEmpty()) return null else freshLocked(kind, more) ?: return null
                else -> null
            }
            running = Running(
                kind = kind,
                round = UUID.randomUUID().toString().take(12),
                prompt = GuestSender.clean(prompt, MAX_PROMPT_LENGTH) ?: "",
                special = special,
                secret = secret,
                pool = if (kind == Kind.CITIES) pool.take(MAX_CATEGORIES) else pool,
                more = more,
                momentAtMillis = if (kind == Kind.SAME_MOMENT) now + MOMENT_DELAY_MS else 0,
                startedAtMillis = now,
                burstAtMillis = if (kind == Kind.POTATO) now + POTATO_MIN_MS + random.nextLong(POTATO_SPREAD_MS) else 0,
            ).also {
                if (kind == Kind.POTATO && special != null) givePotatoLocked(it, special, now)
                it.voting = kind == Kind.LIKELY
                it.deadline = when (kind) {
                    Kind.CITIES -> now + CITIES_MS
                    Kind.MIME -> now + MIME_MS
                    else -> 0
                }
            }
            revision++
            stateLocked()
        }
        onChange?.invoke()
        return state
    }

    private fun tableGameLocked(kind: Kind, pool: List<String>, photos: List<String>, now: Long): TableGame? {
        val table = GameTable(
            random, hub::participants, { presentLocked(nowMillis()) }, { hub.nameOf(it) ?: PhoneGame.DEFAULT_NAME }, ::addCoins,
            fresh = { freshLocked(kind, it) }, caption = ::captionLocked,
        )
        val line = if (kind in ONE_LINE) table.fresh(pool) else null
        return when (kind) {
            Kind.RATHER -> line?.let { RatherGame(table, it) }
            Kind.KNOW -> line?.takeIf { hub.participants().size > 1 }?.let { KnowGame(table, know, it) }
            Kind.DICTIONARY -> line?.let { DictionaryGame(table, it) }
            Kind.CLOSEST -> if (line != null) ClosestGame(table, line, null) else {
                presentLocked(now).takeIf { it.isNotEmpty() }?.let { ClosestGame(table, null, turnLocked(it)) }
            }
            Kind.TABOO -> TabooGame.start(table, taboo, teams, pool, now)
            Kind.WOLVES -> presentLocked(now).takeIf { it.size >= WolvesGame.NEEDED }?.let { WolvesGame(table, it, now) }
            Kind.SEQUENCE -> if (presentLocked(now).isEmpty()) null else SequenceGame(table, now)
            Kind.MERCHANT -> presentLocked(now).takeIf { it.size >= MerchantGame.NEEDED && photos.size >= MerchantGame.MIN_CARDS }
                ?.let { MerchantGame(table, it, photos, now) }
            Kind.TALK -> presentLocked(now).ifEmpty { hub.participants() }.takeIf { it.isNotEmpty() && photos.size >= StageGame.MIN_PHOTOS }
                ?.let { StageGame(table, listOf(turnLocked(it)), line ?: return null, photos.take(StageGame.PHOTOS), StageGame.PHOTO_MS) }
            Kind.DUB -> presentLocked(now).takeIf { it.size >= StageGame.DUB_NEEDED && photos.isNotEmpty() }?.let { people ->
                val first = turnLocked(people)
                // In due soli uno doppia e l'altro giudica.
                val voices = if (people.size > 2) listOf(first, turnLocked(people - first)) else listOf(first)
                StageGame(table, voices, line ?: return null, photos.take(1), StageGame.DUB_MS)
            }
            Kind.TIMELINE -> TimelineGame.pick(TimelineGame.read(photos), random)?.takeIf { presentLocked(now).isNotEmpty() }?.let { TimelineGame(table, it, now) }
            Kind.CLUE -> presentLocked(now).takeIf { it.size >= ClueGame.NEEDED && photos.size >= ClueGame.MIN_PHOTOS }
                ?.let { ClueGame(table, turnLocked(it), photos) }
            Kind.COMIC -> line?.takeIf { photos.size >= ComicGame.PHOTOS }?.let { ComicGame(table, photos.take(ComicGame.PHOTOS), it) }
            else -> null
        }
    }

    /** A chi tocca: chi stasera ha avuto meno turni, mai due volte di fila la stessa persona se ce n'è un'altra. */
    private fun turnLocked(people: List<PartyHub.Participant>): PartyHub.Participant {
        val others = people.filter { it.player != lastTurn }.ifEmpty { people }
        val fewest = others.minOf { turns[it.player] ?: 0 }
        val chosen = others.filter { (turns[it.player] ?: 0) == fewest }.let { it[random.nextInt(it.size)] }
        turns[chosen.player] = fewest + 1
        lastTurn = chosen.player
        return chosen
    }

    private fun captionLocked(photo: String, caption: Caption) {
        captions[photo] = caption
        while (captions.size > MAX_TAGS) captions.remove(captions.keys.first())
    }

    /** "Quanto mi conosci?": dalla prossima domanda si fa indovinare qualcun altro. */
    @Synchronized
    fun changePerson() = know.reset()

    /**
     * Chi è la talpa e didascalia vincente: si smette di giocare e si vota. In "Nomi, cose, città" è
     * lo stop: i telefoni consegnano quello che hanno scritto e un attimo dopo si contesta. I giochi con
     * regole loro passano alla fase dopo.
     */
    fun startVoting() {
        synchronized(this) {
            val current = running ?: return
            current.game?.let { game ->
                if (!game.advance(nowMillis())) return
                current.sync()
                revision++
                return@synchronized
            }
            if (current.revealed || current.voting) return
            when (current.kind) {
                Kind.MOLE -> Unit
                // Mescolate: l'ordine di arrivo farebbe capire chi le ha scritte.
                Kind.CAPTION -> if (current.entries.isEmpty()) return else current.entries.shuffle(random)
                Kind.CITIES -> {
                    current.deadline = minOf(current.deadline, nowMillis())
                    revision++
                    return@synchronized
                }
                else -> return
            }
            current.voting = true
            revision++
        }
        onChange?.invoke()
    }

    /**
     * Fine del gioco: si chiudono i contributi e si mostra il risultato (il romanzo intero, la talpa,
     * i propositi della capsula). Le monete si assegnano qui per i giochi che si decidono alla fine.
     */
    fun reveal() {
        synchronized(this) {
            val current = running ?: return
            if (current.revealed) return
            current.game?.let { game ->
                if (!game.finish(nowMillis())) return
                current.sync()
                revision++
                return@synchronized
            }
            current.open = false
            current.voting = false
            current.revealed = true
            if (current.kind == Kind.MOLE) {
                val mole = current.special
                val caught = mole != null && mostVoted(current) == mole.player
                if (mole != null) {
                    if (caught) current.votes.forEach { (voter, suspect) -> if (suspect == mole.player) addCoins(voter, 2) }
                    else addCoins(mole.player, 5)
                }
            }
            if (current.kind == Kind.CAPTION) {
                val votes = current.votes.values.groupingBy { it }.eachCount()
                current.entries.filter { it.id in votes }.maxByOrNull { votes.getValue(it.id) }?.let { best ->
                    current.best = best
                    addCoins(best.player, 5)
                    current.secret?.let { photo -> captionLocked(photo, Caption(best.text.orEmpty(), best.name)) }
                }
            }
            if (current.kind == Kind.TRUTHS && current.statements.isNotEmpty()) {
                val right = current.votes.filterValues { it == current.lie.toString() }.keys
                right.forEach { addCoins(it, 2) }
                val fooled = (current.votes.size - right.size).coerceAtMost(5)
                if (fooled > 0) current.special?.let { addCoins(it.player, fooled) }
            }
            if (current.kind == Kind.LIKELY) {
                val chosen = tiedForFirst(current)
                // In parità non vince uno solo: sulla TV e sui telefoni ci sono tutti i primi.
                current.special = hub.participants().firstOrNull { it.player == chosen.singleOrNull() }
                // Indovina chi ha votato come la maggioranza.
                current.votes.forEach { (voter, target) -> if (target in chosen) addCoins(voter, 2) }
            }
            if (current.kind == Kind.CITIES) rewardSheetsLocked(current)
            if (current.kind == Kind.DARE && current.dare != null) {
                val ayes = current.votes.values.count { it == AYE }
                // Senza voti ci si fida.
                val passed = current.votes.isEmpty() || ayes * 2 > current.votes.size
                current.passed = passed
                if (passed) current.special?.let { addCoins(it.player, 3) }
            }
            revision++
        }
        onChange?.invoke()
    }

    /** Obbligo o verità: la scelta di chi è di turno, dal suo telefono o dalla TV se il telefono non c'è. */
    fun chooseDare(dare: Boolean): Boolean {
        val done = synchronized(this) { running?.let { chooseDareLocked(it, dare) } ?: false }
        if (done) onChange?.invoke()
        return done
    }

    /** Nessun gioco in corso; le monete e le foto già etichettate restano. */
    fun stop() {
        synchronized(this) {
            running = null
            revision++
        }
        onChange?.invoke()
    }

    @Synchronized
    fun current(): State? = stateLocked()

    @Synchronized
    fun revision(): Long = revision

    /** Chi è la talpa: è stata scoperta? (dopo [reveal]) */
    @Synchronized
    fun moleCaught(): Boolean {
        val current = running ?: return false
        val mole = current.special ?: return false
        return current.kind == Kind.MOLE && current.revealed && mostVoted(current) == mole.player
    }

    /**
     * Foto arrivata dal telefono [player] durante un gioco fotografico: missione, paparazzi, lo
     * stesso istante o ricrea la foto. Restituisce l'etichetta da mostrare con la foto, se c'è.
     */
    fun photoArrived(player: String?, photoId: String): Tag? {
        val tag = synchronized(this) {
            val current = running ?: return null
            if (player == null || !current.open) return null
            val now = nowMillis()
            val tag = when (current.kind) {
                Kind.MISSIONS -> {
                    val mission = missionLocked(current, player) ?: return null
                    if (current.rewarded.add(player)) addCoins(player, 2)
                    Tag(Kind.MISSIONS, current.round, mission)
                }
                Kind.PAPARAZZI -> {
                    val star = current.special ?: return null
                    if (player == star.player) return null
                    if (current.rewarded.size < 3 && current.rewarded.add(player)) addCoins(player, 3 - current.rewarded.size + 1)
                    Tag(Kind.PAPARAZZI, current.round, star.name)
                }
                Kind.SAME_MOMENT -> {
                    // Valgono le foto scattate (e arrivate) nel minuto dopo il via.
                    if (now < current.momentAtMillis || now > current.momentAtMillis + MOMENT_WINDOW_MS) return null
                    if (current.rewarded.add(player)) addCoins(player, 1)
                    Tag(Kind.SAME_MOMENT, current.round, null)
                }
                Kind.RECREATE -> {
                    if (current.rewarded.add(player)) addCoins(player, 2)
                    Tag(Kind.RECREATE, current.round, current.secret)
                }
                else -> return null
            }
            tags[photoId] = tag
            while (tags.size > MAX_TAGS) tags.remove(tags.keys.first())
            revision++
            tag
        }
        onChange?.invoke()
        return tag
    }

    @Synchronized
    fun tag(photoId: String): Tag? = tags[photoId]

    /** Didascalia vincente della foto [photoId], se ha già giocato. */
    @Synchronized
    fun caption(photoId: String): Caption? = captions[photoId]

    /**
     * Giochi a tempo: la patata scoppia quando è ora, e salta a un altro se chi la tiene ha chiuso la
     * pagina; "Nomi, cose, città" passa alle contestazioni e il mimo finisce. La TV lo chiama più volte
     * al secondo mentre si gioca; negli altri giochi non fa nulla.
     */
    fun tick() {
        val changed = synchronized(this) { running?.let { tickLocked(it, nowMillis()) } ?: false }
        if (changed) onChange?.invoke()
    }

    /** Foto etichettate nel gioco [round], dalla prima arrivata. */
    @Synchronized
    fun taggedPhotos(round: String): List<String> = tags.filterValues { it.round == round }.keys.toList()

    /** Monete della festa per [player] (scommesse vinte, quiz...). */
    fun award(player: String, amount: Int) {
        if (amount <= 0 || !PhoneGame.validPlayer(player)) return
        synchronized(this) {
            addCoins(player, amount)
            revision++
        }
        onChange?.invoke()
    }

    /** Tombola: estrae un numero e dà le monete a chi vince; null se non si può (vedi [PartyTombola.draw]). */
    fun drawTombola(): PartyTombola.Draw? {
        val draw = tombola.draw() ?: return null
        synchronized(this) {
            draw.win?.let { win -> draw.winners.forEach { addCoins(it, win.prize.coins) } }
            revision++
        }
        onChange?.invoke()
        return draw
    }

    /** Classifica delle monete: più monete prima; a parità, chi ha cominciato prima. */
    @Synchronized
    fun leaderboard(limit: Int = 10): List<Coins> {
        val names = hub.participants().associate { it.player to it.name }
        return coins.entries.withIndex()
            .sortedWith(compareByDescending<IndexedValue<Map.Entry<String, Int>>> { it.value.value }.thenBy { it.index })
            .take(limit)
            .map { Coins(names[it.value.key] ?: PhoneGame.DEFAULT_NAME, it.value.value) }
    }

    @Synchronized
    fun coinsOf(player: String): Int = coins[player] ?: 0

    /** Caccia al QR: un codice valido per [TREASURE_MS]; i primi tre telefoni che lo inquadrano vincono. */
    fun startTreasure(): String {
        val token = synchronized(this) {
            val token = UUID.randomUUID().toString().replace("-", "").take(16)
            treasure = token
            treasureUntil = nowMillis() + TREASURE_MS
            treasureFound.clear()
            revision++
            token
        }
        onChange?.invoke()
        return token
    }

    /** Codice della caccia in corso, se non è scaduto e non l'hanno già trovato in tre. */
    @Synchronized
    fun treasure(): String? = treasure?.takeIf { nowMillis() < treasureUntil && treasureFound.size < 3 }

    @Synchronized
    fun treasureFinders(): List<String> {
        val names = hub.participants().associate { it.player to it.name }
        return treasureFound.map { names[it] ?: PhoneGame.DEFAULT_NAME }
    }

    fun setLights(value: Lights?) {
        synchronized(this) {
            lights = value
            lightsStarted = nowMillis()
            revision++
        }
        onChange?.invoke()
    }

    @Synchronized
    fun lights(): Lights? = lights

    /** Fine della festa: si cancella tutto, monete comprese. */
    fun clear() {
        synchronized(this) {
            running = null
            tags.clear()
            captions.clear()
            coins.clear()
            lastEntry.clear()
            lastSeen.clear()
            turns.clear()
            lastTurn = null
            used.clear()
            know.reset()
            taboo.reset()
            treasure = null
            treasureFound.clear()
            lights = null
            revision++
        }
        teams.stop()
        bingo.stop()
        tombola.stop()
        onChange?.invoke()
    }

    /** Cosa mostra la pagina del telefono [player], in JSON; null se non c'è niente da fare. */
    fun phoneJson(player: String?): String {
        val json = JSONObject()
        val changed = synchronized(this) {
            val now = nowMillis()
            json.put("now", now)
            json.put("coins", player?.let { coins[it] } ?: 0)
            lights?.let { json.put("lights", JSONObject().put("pattern", it.key).put("started", lightsStarted)) }
            val valid = player != null && PhoneGame.validPlayer(player)
            if (player != null && valid) {
                if (player in lastSeen || lastSeen.size < MAX_PLAYERS * 2) lastSeen[player] = now
                teams.phoneJson(player)?.let { json.put("teams", it) }
                bingo.phoneJson(player)?.let { json.put("bingo", it) }
                tombola.phoneJson(player, hub.nameOf(player) ?: PhoneGame.DEFAULT_NAME)?.let { json.put("tombola", it) }
            }
            val current = running
            if (current == null || player == null || !valid) {
                json.put("game", JSONObject.NULL)
                return@synchronized false
            }
            val assigned = current.kind == Kind.WHISPER && claimWhisperLocked(current, player, now) || tickLocked(current, now)
            json.put("game", gameJsonLocked(current, player, now))
            assigned
        }
        if (changed) onChange?.invoke()
        return json.toString()
    }

    /** Contributo di un telefono (modulo "type=play&command=...&round=..."): stato HTTP e JSON. */
    fun handle(form: Map<String, String>): Pair<Int, String> {
        val player = form["player"].orEmpty()
        if (!PhoneGame.validPlayer(player)) return 400 to """{"error":"invalid"}"""
        hub.join(player, form["name"])
        val before = revision()
        val result = tableCommand(player, form) ?: when (form["command"]) {
            // Chi ha scritto il nome ma non ha ancora fatto niente: basta averlo aggiunto qui sopra.
            "hello" -> Result.OK
            "treasure" -> claimTreasure(player, form["token"])
            "vote" -> vote(player, form["round"], form["target"])
            "truths" -> tellTruths(player, form)
            "pass" -> passPotato(player, form["round"], form["target"])
            "cities" -> handInSheet(player, form)
            "contest" -> contest(player, form["round"], form["target"])
            "guessed" -> mimeGuessed(player, form["round"], form["target"])
            "skip" -> mimeSkip(player, form["round"])
            "dare" -> pickDare(player, form["round"], form["target"])
            "team" -> if (teams.join(player, form["target"]?.toIntOrNull() ?: -1)) Result.OK else Result.INVALID
            "bingo" -> markBingo(player, form["target"]?.toIntOrNull() ?: -1)
            "tombola" -> tombola.choose(player, hub.nameOf(player) ?: PhoneGame.DEFAULT_NAME, form["target"]?.toIntOrNull() ?: 0)
            else -> contribute(player, form["round"], form["text"], form["drawing"], form["target"])
        }
        val (status, body) = when (result) {
            Result.OK -> 200 to """{"status":"ok"}"""
            Result.CORRECT -> 200 to """{"status":"correct"}"""
            Result.WRONG -> 200 to """{"status":"wrong"}"""
            Result.CLOSED -> 409 to """{"error":"closed"}"""
            Result.INVALID -> 400 to """{"error":"invalid"}"""
            Result.RATE_LIMITED -> 429 to """{"error":"rate"}"""
            Result.TOO_LATE -> 410 to """{"error":"late"}"""
            Result.ALREADY -> 409 to """{"error":"already"}"""
        }
        // Anche una richiesta rifiutata può aver chiuso il gioco: a tempo scaduto è la prima ad accorgersene.
        if (status == 200 || revision() != before) onChange?.invoke()
        return status to body
    }

    /** Comando per un gioco con regole sue; null se in corso non ce n'è uno o se il comando vale per tutta la festa. */
    private fun tableCommand(player: String, form: Map<String, String>): Result? = synchronized(this) {
        val current = running ?: return null
        val game = current.game ?: return null
        if (form["command"] in PARTY_COMMANDS) return null
        if (form["round"] != current.round) return Result.CLOSED
        val now = nowMillis()
        tickLocked(current, now)
        game.handle(player, form, now).also {
            current.sync()
            if (it == Result.OK || it == Result.CORRECT || it == Result.WRONG) revision++
        }
    }

    private fun claimTreasure(player: String, token: String?): Result = synchronized(this) {
        val current = treasure ?: return Result.TOO_LATE
        if (token == null || !java.security.MessageDigest.isEqual(token.toByteArray(), current.toByteArray())) return Result.INVALID
        if (nowMillis() >= treasureUntil || treasureFound.size >= 3) return Result.TOO_LATE
        if (player in treasureFound) return Result.ALREADY
        treasureFound += player
        addCoins(player, 4 - treasureFound.size)
        revision++
        Result.OK
    }

    private fun vote(player: String, round: String?, target: String?): Result = synchronized(this) {
        val current = running ?: return Result.CLOSED
        if (current.round != round || !current.voting) return Result.CLOSED
        current.votes[player] = when (current.kind) {
            Kind.MOLE -> hub.participants().firstOrNull { it.name == target && it.player != player }?.player
            // Nessuno vota la propria didascalia, né indovina la propria bugia.
            Kind.CAPTION -> current.entries.firstOrNull { it.id == target && it.player != player }?.id
            Kind.TRUTHS -> target?.takeIf { player != current.special?.player && it.toIntOrNull() in current.statements.indices }
            // Qui ci si può anche votare da soli.
            Kind.LIKELY -> hub.participants().firstOrNull { it.name == target }?.player
            Kind.DARE -> target?.takeIf { player != current.special?.player && (it == AYE || it == NAY) }
            else -> return Result.CLOSED
        } ?: return Result.INVALID
        revision++
        Result.OK
    }

    /** Due verità e una bugia: le tre frasi di chi racconta ("s1", "s2", "s3") e quale è la bugia ("lie", da 1 a 3). */
    private fun tellTruths(player: String, form: Map<String, String>): Result = synchronized(this) {
        val current = running ?: return Result.CLOSED
        if (current.round != form["round"] || current.kind != Kind.TRUTHS || !current.open || current.special?.player != player) return Result.CLOSED
        if (current.statements.isNotEmpty()) return Result.ALREADY
        val lines = listOf("s1", "s2", "s3").map { GuestSender.clean(form[it], MAX_STATEMENT_LENGTH) ?: return Result.INVALID }
        val lie = form["lie"]?.toIntOrNull()?.minus(1)?.takeIf { it in lines.indices } ?: return Result.INVALID
        if (lines.toSet().size < lines.size) return Result.INVALID
        val order = lines.indices.shuffled(random)
        current.statements = order.map(lines::get)
        current.lie = order.indexOf(lie)
        current.voting = true
        revision++
        Result.OK
    }

    /** Patata bollente: chi la tiene la passa a [target], uno dei nomi che vede sul telefono. */
    private fun passPotato(player: String, round: String?, target: String?): Result = synchronized(this) {
        val current = running ?: return Result.CLOSED
        val now = nowMillis()
        if (current.round != round || current.kind != Kind.POTATO) return Result.CLOSED
        potatoTickLocked(current, now)
        if (!current.open || current.special?.player != player) return Result.CLOSED
        val next = namedLocked(target, except = player)?.takeIf { it in presentLocked(now) } ?: return Result.INVALID
        if (current.rewarded.add(player)) addCoins(player, 1)
        givePotatoLocked(current, next, now)
        revision++
        Result.OK
    }

    /** Nomi, cose, città: le risposte di un telefono ("c0", "c1"...); valgono le ultime mandate prima dello stop. */
    private fun handInSheet(player: String, form: Map<String, String>): Result = synchronized(this) {
        val current = running ?: return Result.CLOSED
        val now = nowMillis()
        if (current.round != form["round"] || current.kind != Kind.CITIES || !current.open || current.voting) return Result.CLOSED
        if (now - (lastEntry[player] ?: 0L) < DRAW_LIVE_GAP_MS) return Result.RATE_LIMITED
        if (player !in current.sheets && current.sheets.size >= MAX_SHEETS) return Result.CLOSED
        val answers = current.pool.indices.map { GuestSender.clean(form["c$it"], MAX_ANSWER_LENGTH) }
        if (answers.all { it == null }) return Result.INVALID
        lastEntry[player] = now
        current.sheets[player] = answers
        // Il primo che finisce ferma tutti: agli altri restano pochi secondi.
        if (answers.all { startsWith(it, current.secret) }) current.deadline = minOf(current.deadline, now + CITIES_LAST_MS)
        revision++
        Result.OK
    }

    /**
     * Nomi, cose, città: mette o toglie la contestazione alla casella [target] ("foglio-categoria") di un
     * altro. Contesta solo chi ha giocato: la maggioranza si conta su chi ha consegnato.
     */
    private fun contest(player: String, round: String?, target: String?): Result = synchronized(this) {
        val current = running ?: return Result.CLOSED
        if (current.round != round || current.kind != Kind.CITIES || !current.voting || player !in current.sheets) return Result.CLOSED
        val (sheet, category) = target?.split('-')?.map { it.toIntOrNull() ?: -1 }?.takeIf { it.size == 2 } ?: return Result.INVALID
        val (writer, answers) = current.sheets.entries.elementAtOrNull(sheet)?.toPair() ?: return Result.INVALID
        if (writer == player || answers.getOrNull(category) == null) return Result.INVALID
        val mine = current.contests.getOrPut(player) { HashSet() }
        if (!mine.add("$sheet-$category")) mine.remove("$sheet-$category")
        revision++
        Result.OK
    }

    /** Mimo: parola indovinata da [target] (un nome, o nessuno se non si sa chi l'ha detta), e si passa alla prossima. */
    private fun mimeGuessed(player: String, round: String?, target: String?): Result = synchronized(this) {
        val current = running ?: return Result.CLOSED
        val now = nowMillis()
        if (current.round != round || current.kind != Kind.MIME) return Result.CLOSED
        tickLocked(current, now)
        if (!current.open || current.special?.player != player) return Result.CLOSED
        // Un doppio tocco non deve bruciare la parola appena arrivata.
        if (now - current.heldSince < MIME_GAP_MS) return Result.RATE_LIMITED
        val guesser = if (target.isNullOrEmpty()) null else namedLocked(target, except = player) ?: return Result.INVALID
        current.entries += Entry(newId(), guesser?.player ?: player, guesser?.name, text = current.secret, atMillis = now)
        guesser?.let { addCoins(it.player, 2) }
        addCoins(player, 2)
        nextMimeLocked(current, now)
        Result.OK
    }

    private fun mimeSkip(player: String, round: String?): Result = synchronized(this) {
        val current = running ?: return Result.CLOSED
        val now = nowMillis()
        if (current.round != round || current.kind != Kind.MIME) return Result.CLOSED
        tickLocked(current, now)
        if (!current.open || current.special?.player != player || current.skips <= 0) return Result.CLOSED
        if (now - current.heldSince < MIME_GAP_MS) return Result.RATE_LIMITED
        current.skips--
        nextMimeLocked(current, now)
        Result.OK
    }

    private fun nextMimeLocked(current: Running, now: Long) {
        current.secret = freshLocked(Kind.MIME, current.pool)
        current.heldSince = now
        revision++
    }

    private fun pickDare(player: String, round: String?, target: String?): Result = synchronized(this) {
        val current = running ?: return Result.CLOSED
        if (current.round != round || current.special?.player != player) return Result.CLOSED
        val dare = when (target) {
            "dare" -> true
            "truth" -> false
            else -> return Result.INVALID
        }
        if (chooseDareLocked(current, dare)) Result.OK else Result.CLOSED
    }

    private fun markBingo(player: String, cell: Int): Result {
        val name = hub.nameOf(player) ?: PhoneGame.DEFAULT_NAME
        val outcome = bingo.mark(player, cell, name)
        if (outcome.coins > 0) synchronized(this) { addCoins(player, outcome.coins) }
        synchronized(this) { revision++ }
        return outcome.result
    }

    private fun contribute(player: String, round: String?, rawText: String?, rawDrawing: String?, target: String?): Result {
        // I complimenti diventano dediche anonime: approvazione e limiti sono quelli delle dediche.
        synchronized(this) {
            val current = running ?: return Result.CLOSED
            if (current.round != round || !current.open) return Result.CLOSED
            if (current.kind == Kind.COMPLIMENTS) {
                val to = hub.participants().firstOrNull { it.name == target && it.player != player } ?: return Result.INVALID
                val text = GuestSender.clean(rawText, PartyHub.MAX_MESSAGE_LENGTH - to.name.length - 4) ?: return Result.INVALID
                return@synchronized Triple(to, text, current)
            }
            null
        }?.let { (to, text, current) ->
            val result = hub.message(player, "💌 ${to.name}: $text", null, anonymous = true)
            if (result == PartyHub.Result.OK || result == PartyHub.Result.PENDING) {
                synchronized(this) {
                    if (current.rewarded.add(player)) addCoins(player, 1)
                    revision++
                }
            }
            return when (result) {
                PartyHub.Result.OK, PartyHub.Result.PENDING -> Result.OK
                PartyHub.Result.RATE_LIMITED -> Result.RATE_LIMITED
                PartyHub.Result.DISABLED -> Result.CLOSED
                else -> Result.INVALID
            }
        }
        return synchronized(this) {
            val current = running ?: return@synchronized Result.CLOSED
            if (current.round != round || !current.open || current.voting) return@synchronized Result.CLOSED
            val now = nowMillis()
            val text = GuestSender.clean(rawText, MAX_TEXT_LENGTH)
            val drawing = rawDrawing?.takeIf(::validDrawing)
            val drawer = current.special?.player == player
            val minimumGap = if (current.kind == Kind.DRAW_GUESS && drawer) DRAW_LIVE_GAP_MS else ENTRY_GAP_MS
            if (now - (lastEntry[player] ?: 0L) < minimumGap) return@synchronized Result.RATE_LIMITED
            if (current.entries.size >= MAX_ENTRIES) return@synchronized Result.CLOSED
            val name = hub.nameOf(player)
            val result = when (current.kind) {
                Kind.DRAW_GUESS ->
                    if (drawer) {
                        drawing ?: return@synchronized Result.INVALID
                        // Il disegno in corso sostituisce quello di prima: la TV lo vede crescere.
                        current.entries.removeAll { it.player == player && it.drawing != null }
                        current.entries += Entry(newId(), player, name, drawing = drawing, atMillis = now)
                        Result.OK
                    } else {
                        text ?: return@synchronized Result.INVALID
                        val word = current.secret
                        current.entries += Entry(newId(), player, name, text = text, atMillis = now)
                        if (word != null && guessMatches(text, word)) {
                            current.open = false
                            current.revealed = true
                            current.winner = PartyHub.Participant(player, name ?: PhoneGame.DEFAULT_NAME)
                            addCoins(player, 3)
                            current.special?.let { addCoins(it.player, 2) }
                            Result.CORRECT
                        } else {
                            Result.WRONG
                        }
                    }
                Kind.DRAWING_WALL -> {
                    drawing ?: return@synchronized Result.INVALID
                    current.entries.removeAll { it.player == player }
                    current.entries += Entry(newId(), player, name, drawing = drawing, atMillis = now)
                    if (current.rewarded.add(player)) addCoins(player, 1)
                    Result.OK
                }
                Kind.STORY -> {
                    text ?: return@synchronized Result.INVALID
                    // Nessuno scrive due frasi di fila: il bello è continuare quella di un altro.
                    if (current.entries.lastOrNull()?.player == player) return@synchronized Result.ALREADY
                    current.entries += Entry(newId(), player, name, text = text, atMillis = now)
                    addCoins(player, 1)
                    Result.OK
                }
                Kind.WHISPER -> {
                    if (current.holder != player || now > current.holderUntil) return@synchronized Result.CLOSED
                    val wantsDrawing = current.entries.size % 2 == 0
                    if (wantsDrawing && drawing == null || !wantsDrawing && text == null) return@synchronized Result.INVALID
                    current.entries += if (wantsDrawing) Entry(newId(), player, name, drawing = drawing, atMillis = now)
                    else Entry(newId(), player, name, text = text, atMillis = now)
                    current.holder = null
                    addCoins(player, 1)
                    if (current.entries.size >= MAX_WHISPER_STEPS) current.open = false
                    Result.OK
                }
                Kind.CAPSULE, Kind.CAPTION -> {
                    val line = (if (current.kind == Kind.CAPTION) GuestSender.clean(rawText, MAX_CAPTION_LENGTH) else text)
                        ?: return@synchronized Result.INVALID
                    current.entries.removeAll { it.player == player }
                    current.entries += Entry(newId(), player, name, text = line, atMillis = now)
                    if (current.rewarded.add(player)) addCoins(player, 1)
                    Result.OK
                }
                else -> Result.INVALID
            }
            if (result == Result.OK || result == Result.CORRECT || result == Result.WRONG) {
                lastEntry[player] = now
                revision++
            }
            result
        }
    }

    private fun stateLocked(): State? {
        val current = running ?: return null
        val tally = LinkedHashMap<String, Int>()
        if (current.kind == Kind.MOLE || current.kind == Kind.LIKELY) current.votes.values.forEach { suspect ->
            val name = hub.nameOf(suspect) ?: PhoneGame.DEFAULT_NAME
            tally[name] = (tally[name] ?: 0) + 1
        }
        return State(
            kind = current.kind,
            round = current.round,
            prompt = current.prompt,
            special = current.special,
            secret = current.secret,
            entries = current.entries.toList(),
            open = current.open,
            voting = current.voting,
            revealed = current.revealed,
            winner = current.winner,
            momentAtMillis = current.momentAtMillis,
            startedAtMillis = current.startedAtMillis,
            votes = tally,
            entryVotes = if (current.kind == Kind.CAPTION) current.votes.values.groupingBy { it }.eachCount() else emptyMap(),
            best = current.best,
            statements = current.statements,
            statementVotes = current.statements.indices.map { index -> current.votes.values.count { it == index.toString() } },
            lie = current.lie.takeIf { current.revealed && it >= 0 },
            deadlineMillis = current.deadline,
            categories = if (current.kind == Kind.CITIES) current.pool else emptyList(),
            sheets = sheetsLocked(current).let { all -> if (current.revealed) all.sortedByDescending { it.points } else all },
            dare = current.dare,
            ayes = if (current.kind == Kind.DARE) current.votes.values.count { it == AYE } else 0,
            noes = if (current.kind == Kind.DARE) current.votes.values.count { it == NAY } else 0,
            passed = current.passed,
            table = current.game?.state(),
            waiting = waitsLocked(current)?.let { waits -> presentLocked(nowMillis()).count { waits(it.player) } },
        )
    }

    /** Da chi ci si aspetta ancora una risposta; null nei giochi in cui ognuno fa quando vuole. */
    private fun waitsLocked(current: Running): ((String) -> Boolean)? {
        val game = current.game
        return when {
            !current.open -> null
            game != null -> game::waits
            current.kind == Kind.LIKELY || current.voting && current.kind == Kind.MOLE -> { player -> player !in current.votes }
            // Chi ha scritto l'unica didascalia non può votarla: non lo si aspetta.
            current.voting && current.kind == Kind.CAPTION -> { player -> player !in current.votes && current.entries.any { it.player != player } }
            current.kind == Kind.CAPTION -> { player -> current.entries.none { it.player == player } }
            current.kind == Kind.TRUTHS && current.statements.isNotEmpty() -> { player -> player != current.special?.player && player !in current.votes }
            else -> null
        }
    }

    private fun gameJsonLocked(current: Running, player: String, now: Long): JSONObject {
        val json = JSONObject()
            .put("round", current.round)
            .put("kind", current.kind.key)
            .put("prompt", current.prompt)
            .put("open", current.open)
            .put("voting", current.voting)
            .put("revealed", current.revealed)
        val special = current.special
        val you = special?.player == player
        json.put("you", you)
        special?.let { json.put("special", it.name) }
        var input = "none"
        when (current.kind) {
            Kind.DRAW_GUESS -> {
                input = if (you) "draw" else "text"
                if (you) json.put("secret", current.secret)
                else if (!current.revealed) current.secret?.let { hint(it, now - current.startedAtMillis) }?.let { json.put("hint", it) }
                current.winner?.let { json.put("winner", it.name) }
                if (current.revealed) json.put("answer", current.secret)
            }
            Kind.DRAWING_WALL -> input = "draw"
            Kind.STORY -> {
                input = "text"
                // Si vede solo l'ultima frase, come nel gioco su carta.
                json.put("previous", current.entries.lastOrNull()?.text ?: current.secret)
                json.put("count", current.entries.size)
                json.put("mine", current.entries.lastOrNull()?.player == player)
            }
            Kind.WHISPER -> {
                val holding = current.holder == player && now <= current.holderUntil
                json.put("turn", holding)
                json.put("count", current.entries.size)
                if (holding) {
                    val previous = current.entries.lastOrNull()
                    if (previous == null) json.put("previous", current.secret)
                    else if (previous.drawing != null) json.put("previousDrawing", previous.drawing)
                    else json.put("previous", previous.text)
                    input = if (current.entries.size % 2 == 0) "draw" else "text"
                    json.put("seconds", ((current.holderUntil - now) / 1000).coerceAtLeast(0))
                }
                json.put("done", current.entries.any { it.player == player })
            }
            Kind.COMPLIMENTS -> {
                input = "text"
                json.put("choices", JSONArray(hub.participants().filter { it.player != player }.map { it.name }))
            }
            Kind.MISSIONS -> missionLocked(current, player)?.let { json.put("secret", it) }
            Kind.PAPARAZZI -> Unit
            Kind.SAME_MOMENT -> json.put("moment", current.momentAtMillis)
            Kind.RECREATE -> Unit
            Kind.MOLE -> {
                if (you) json.put("secret", current.secret)
                if (current.voting) {
                    input = "choice"
                    json.put("choices", JSONArray(hub.participants().filter { it.player != player }.map { it.name }))
                    current.votes[player]?.let { voted -> hub.nameOf(voted)?.let { json.put("voted", it) } }
                }
                if (current.revealed) json.put("caught", special != null && mostVoted(current) == special.player)
            }
            Kind.CAPSULE -> {
                input = "text"
                if (current.revealed) json.put("entries", JSONArray(current.entries.map { (it.name?.let { name -> "$name: " } ?: "") + it.text }))
            }
            Kind.CAPTION -> {
                current.entries.firstOrNull { it.player == player }?.let { json.put("previous", it.text) }
                if (current.voting) {
                    input = "choice"
                    json.put("options", options(ballotFor(player, current.entries.filter { it.player != player }).map { it.id to it.text.orEmpty() }))
                    current.votes[player]?.let { json.put("voted", it) }
                } else {
                    input = "text"
                }
                current.best?.let {
                    json.put("answer", it.text)
                    json.put("winner", it.name ?: PhoneGame.DEFAULT_NAME)
                    json.put("won", it.player == player)
                }
            }
            Kind.TRUTHS -> {
                if (current.statements.isEmpty()) {
                    input = if (you) "truths" else "none"
                } else {
                    json.put("options", options(current.statements.mapIndexed { index, line -> index.toString() to line }))
                    if (!you) input = "choice"
                    current.votes[player]?.let { json.put("voted", it) }
                    if (current.revealed) {
                        json.put("answer", current.statements[current.lie])
                        json.put("right", current.votes[player] == current.lie.toString())
                    }
                }
            }
            Kind.POTATO -> {
                if (current.revealed) json.put("secret", current.secret)
                else if (you) {
                    input = "choice"
                    // Prima chi l'ha avuta meno volte: gira tra tutti anche quando si è in tanti.
                    json.put("choices", JSONArray(presentLocked(now).filter { it.player != player }
                        .sortedBy { current.received[it.player] ?: 0 }.map { it.name }.distinct().take(POTATO_CHOICES)))
                }
            }
            Kind.LIKELY -> {
                json.put("secret", current.secret)
                if (current.voting) {
                    input = "choice"
                    json.put("choices", JSONArray(hub.participants().map { it.name }.distinct()))
                }
                current.votes[player]?.let { voted -> hub.nameOf(voted)?.let { json.put("voted", it) } }
                if (current.revealed) tiedForFirst(current).mapNotNull(hub::nameOf).takeIf { it.isNotEmpty() }?.let { json.put("winner", it.joinToString(" · ")) }
            }
            Kind.CITIES -> {
                json.put("letter", current.secret)
                json.put("categories", JSONArray(current.pool))
                if (!current.voting && !current.revealed) {
                    input = "cities"
                    json.put("left", (current.deadline - now).coerceAtLeast(0))
                    current.sheets[player]?.let { mine -> json.put("mine", JSONArray(mine.map { it.orEmpty() })) }
                } else {
                    val sheets = sheetsLocked(current)
                    if (current.voting) {
                        input = "cells"
                        json.put("cells", cellsLocked(current, player))
                    } else {
                        json.put("entries", JSONArray(sheets.sortedByDescending { it.points }.map { "${it.name} · ${it.points}" }))
                        current.sheets.keys.indexOf(player).takeIf { it >= 0 }?.let { json.put("points", sheets[it].points) }
                    }
                }
            }
            Kind.MIME -> {
                json.put("left", (current.deadline - now).coerceAtLeast(0))
                json.put("count", current.entries.size)
                if (current.revealed) {
                    json.put("answer", current.secret)
                    json.put("entries", JSONArray(current.entries.map { it.text + (it.name?.let { name -> " · $name" } ?: "") }))
                } else if (you) {
                    input = "mime"
                    json.put("secret", current.secret)
                    json.put("skips", current.skips)
                    // Prima chi ha la pagina aperta: è di sicuro nella stanza. Poi l'ordine non cambia più, e chi
                    // arriva va in fondo: un pulsante che si sposta sotto il dito darebbe le monete a un altro.
                    val here = presentLocked(now).map { it.player }.toSet()
                    val names = hub.participants().filter { it.player != player }.sortedBy { it.player !in here }.mapTo(LinkedHashSet()) { it.name }
                    current.guessers += names
                    json.put("choices", JSONArray(current.guessers.filter { it in names }))
                }
            }
            Kind.DARE -> {
                val dare = current.dare
                if (dare == null) {
                    if (you) input = "dare"
                } else {
                    json.put("choice", if (dare) "dare" else "truth")
                    json.put("secret", current.secret)
                    if (!you) input = "choice"
                    current.votes[player]?.let { json.put("voted", it) }
                    current.passed?.let { json.put("passed", it) }
                }
            }
            Kind.RATHER, Kind.CLOSEST, Kind.KNOW, Kind.DICTIONARY, Kind.TABOO, Kind.WOLVES, Kind.SEQUENCE,
            Kind.MERCHANT, Kind.TALK, Kind.TIMELINE, Kind.CLUE, Kind.COMIC, Kind.DUB ->
                input = current.game?.phone(player, json, now) ?: "none"
        }
        if (!current.open) input = "none"
        json.put("input", input)
        if (current.game == null) json.put("sent", current.entries.any { it.player == player } || current.rewarded.contains(player) || player in current.sheets)
        return json
    }

    /** Telefono senza fili: il primo telefono libero che non ha ancora giocato prende il turno. */
    private fun claimWhisperLocked(current: Running, player: String, now: Long): Boolean {
        if (!current.open) return false
        if (current.holder != null && now <= current.holderUntil) return false
        if (current.entries.any { it.player == player }) return false
        current.holder = player
        current.holderUntil = now + WHISPER_TURN_MS
        revision++
        return true
    }

    private fun options(list: List<Pair<String, String>>) =
        JSONArray(list.map { (id, text) -> JSONObject().put("id", id).put("text", text) })

    /** Invitati con il nome e la pagina aperta in questo momento. */
    private fun presentLocked(now: Long): List<PartyHub.Participant> =
        hub.participants().filter { now - (lastSeen[it.player] ?: Long.MIN_VALUE / 2) <= PRESENT_MS }

    /** Chi si chiama [name]: se due telefoni hanno lo stesso nome (o uno ha due pagine), quello visto per ultimo. */
    private fun namedLocked(name: String?, except: String): PartyHub.Participant? =
        hub.participants().filter { it.name == name && it.player != except }.maxByOrNull { lastSeen[it.player] ?: Long.MIN_VALUE }

    private fun givePotatoLocked(current: Running, to: PartyHub.Participant, now: Long) {
        current.special = to
        current.heldSince = now
        current.received[to.player] = (current.received[to.player] ?: 0) + 1
    }

    /** Un testo del gioco [kind] che stasera non è ancora uscito, per quelli scelti prima di cominciare. */
    fun fresh(kind: Kind, pool: List<String>): String? = synchronized(this) { freshLocked(kind, pool) }

    /** Un testo di [pool] che stasera non è ancora uscito; quando sono finiti si ricomincia. */
    private fun freshLocked(kind: Kind, pool: List<String>): String? {
        if (pool.isEmpty()) return null
        val seen = used.getOrPut(kind) { HashSet() }
        // Conta solo la domanda: "quante foto sono arrivate?" è la stessa anche quando la risposta è cambiata.
        fun key(text: String) = if (kind in TABLE_GAMES && kind != Kind.RATHER && kind != Kind.COMIC) text.substringBeforeLast('=') else text
        if (pool.all { key(it) in seen }) seen.removeAll(pool.map(::key).toSet())
        return pool.filter { key(it) !in seen }.let { it[random.nextInt(it.size)] }.also { seen += key(it) }
    }

    private fun chooseDareLocked(current: Running, dare: Boolean): Boolean {
        if (current.kind != Kind.DARE || !current.open || current.dare != null) return false
        current.secret = freshLocked(Kind.DARE, if (dare) current.more else current.pool) ?: return false
        current.dare = dare
        current.voting = true
        revision++
        return true
    }

    /** I fogli con i punti, nell'ordine in cui sono stati consegnati. */
    private fun sheetsLocked(current: Running): List<Sheet> {
        if (current.sheets.isEmpty()) return emptyList()
        val players = current.sheets.keys.toList()
        val contested = HashMap<String, Int>()
        current.contests.values.forEach { mine -> mine.forEach { contested[it] = (contested[it] ?: 0) + 1 } }
        val answers = score(current.secret, current.sheets.values.toList()) { sheet, category -> contested["$sheet-$category"] ?: 0 }
        return players.mapIndexed { index, player -> Sheet(hub.nameOf(player) ?: PhoneGame.DEFAULT_NAME, answers[index]) }
    }

    /** Le risposte degli altri da contestare, categoria per categoria. */
    private fun cellsLocked(current: Running, player: String): JSONArray {
        if (player !in current.sheets) return JSONArray()
        val mine = current.contests[player].orEmpty()
        val cells = JSONArray()
        current.pool.indices.forEach { category ->
            current.sheets.entries.forEachIndexed { sheet, (writer, answers) ->
                val text = answers[category]
                if (writer != player && text != null && startsWith(text, current.secret)) {
                    cells.put(JSONObject().put("id", "$sheet-$category").put("category", category).put("text", text)
                        .put("name", hub.nameOf(writer) ?: PhoneGame.DEFAULT_NAME).put("off", "$sheet-$category" in mine))
                }
            }
        }
        return cells
    }

    /** Monete ai primi tre punteggi; a chi ha fatto almeno un punto ne resta comunque una. */
    private fun rewardSheetsLocked(current: Running) {
        val points = current.sheets.keys.zip(sheetsLocked(current).map { it.points })
        val ranking = points.map { it.second }.filter { it > 0 }.distinct().sortedDescending()
        points.forEach { (player, score) -> if (score > 0) addCoins(player, listOf(5, 3, 2).getOrElse(ranking.indexOf(score)) { 1 }) }
    }

    private fun tickLocked(current: Running, now: Long): Boolean {
        if (!current.open) return false
        current.game?.let { game ->
            if (!game.tick(now)) return false
            current.sync()
            revision++
            return true
        }
        return when (current.kind) {
            Kind.POTATO -> potatoTickLocked(current, now)
            Kind.CITIES -> {
                // Un attimo in più: i telefoni consegnano da soli quando scade il tempo.
                if (current.voting || now < current.deadline + CITIES_GRACE_MS) return false
                if (current.sheets.isEmpty()) {
                    current.open = false
                    current.revealed = true
                } else {
                    current.voting = true
                }
                revision++
                true
            }
            Kind.MIME -> {
                if (now < current.deadline) return false
                current.open = false
                current.revealed = true
                revision++
                true
            }
            else -> false
        }
    }

    private fun potatoTickLocked(current: Running, now: Long): Boolean {
        if (current.kind != Kind.POTATO || !current.open) return false
        if (now >= current.burstAtMillis) {
            current.open = false
            current.revealed = true
            revision++
            return true
        }
        val holder = current.special?.player ?: return false
        // Telefono spento o pagina chiusa: la patata salta a un altro, altrimenti si fermerebbe lì.
        if (now - current.heldSince <= POTATO_AWAY_MS || now - (lastSeen[holder] ?: 0L) <= POTATO_AWAY_MS) return false
        val next = presentLocked(now).filter { it.player != holder }.randomOrNull(random) ?: return false
        givePotatoLocked(current, next, now)
        revision++
        return true
    }

    private fun missionLocked(current: Running, player: String): String? {
        if (current.pool.isEmpty()) return null
        return current.missions.getOrPut(player) { current.pool[current.missions.size % current.pool.size] }
    }

    private fun mostVoted(current: Running): String? =
        current.votes.values.groupingBy { it }.eachCount().maxByOrNull { it.value }?.key

    /** Chi ha più voti: più di uno se sono in parità, nessuno se non ha votato nessuno. */
    private fun tiedForFirst(current: Running): List<String> {
        val counts = current.votes.values.groupingBy { it }.eachCount()
        return counts.filterValues { it == counts.values.max() }.keys.toList()
    }

    private fun addCoins(player: String, amount: Int) {
        if (player !in coins && coins.size >= MAX_PLAYERS) return
        coins[player] = (coins[player] ?: 0) + amount
        teams.add(player, amount)
    }

    private fun newId() = UUID.randomUUID().toString().take(12)

    companion object {
        const val MAX_PROMPT_LENGTH = 160
        const val MAX_TEXT_LENGTH = 200
        const val MAX_ENTRIES = 400
        const val MAX_TAGS = 2_000
        const val MAX_PLAYERS = 1_000
        const val MAX_WHISPER_STEPS = 12
        /** Un disegno: al massimo 20.000 caratteri ("c,x,y,x,y;c,x,y..."). */
        const val MAX_DRAWING_LENGTH = 20_000
        const val MAX_STROKES = 400
        const val COLORS = 8
        const val ENTRY_GAP_MS = 2_000L
        /** Chi disegna manda il disegno che cresce ogni secondo circa. */
        const val DRAW_LIVE_GAP_MS = 700L
        const val WHISPER_TURN_MS = 90_000L
        const val MOMENT_DELAY_MS = 15_000L
        const val MOMENT_WINDOW_MS = 60_000L
        const val TREASURE_MS = 30_000L
        const val MAX_CAPTION_LENGTH = 80
        /** Quante frasi si leggono al massimo su un telefono prima di votare. */
        const val MAX_BALLOT = 12
        /** Da quante lettere si perdona un errore di battitura: "gatto" e "ghetto" restano diversi. */
        private const val FORGIVING_LENGTH = 6
        const val MAX_STATEMENT_LENGTH = 100
        /** Un telefono che ha chiesto lo stato da poco ha la pagina aperta (la chiede ogni secondo e mezzo). */
        const val PRESENT_MS = 10_000L
        /** Disegna e indovina: quando arrivano gli aiuti. */
        const val HINT_LENGTH_MS = 40_000L
        const val HINT_LETTER_MS = 75_000L
        /** La patata scoppia a caso tra 25 secondi e un minuto. */
        const val POTATO_MIN_MS = 25_000L
        const val POTATO_SPREAD_MS = 35_000L
        const val POTATO_AWAY_MS = 5_000L
        const val POTATO_CHOICES = 8
        /** Nomi, cose, città: un minuto e mezzo; quando il primo finisce, agli altri restano 15 secondi. */
        const val CITIES_MS = 90_000L
        const val CITIES_LAST_MS = 15_000L
        const val CITIES_GRACE_MS = 2_500L
        const val MAX_CATEGORIES = 6
        const val MAX_ANSWER_LENGTH = 30
        const val MAX_SHEETS = 60
        const val MIME_MS = 90_000L
        const val MIME_SKIPS = 3
        const val MIME_GAP_MS = 800L
        /** Obbligo o verità: superata o no. */
        const val AYE = "yes"
        const val NAY = "no"
        /** Giochi in cui la TV chiama [tick] mentre si gioca. */
        val TIMED = setOf(Kind.POTATO, Kind.CITIES, Kind.MIME, Kind.TABOO, Kind.WOLVES, Kind.SEQUENCE, Kind.MERCHANT, Kind.TALK, Kind.TIMELINE, Kind.DUB)
        /** Giochi con regole e stato loro ([TableGame]). */
        private val TABLE_GAMES = setOf(
            Kind.RATHER, Kind.CLOSEST, Kind.KNOW, Kind.DICTIONARY, Kind.TABOO, Kind.WOLVES, Kind.SEQUENCE,
            Kind.MERCHANT, Kind.TALK, Kind.TIMELINE, Kind.CLUE, Kind.COMIC, Kind.DUB,
        )
        /** Quelli che per cominciare pescano una riga dai loro testi. */
        private val ONE_LINE = setOf(Kind.RATHER, Kind.CLOSEST, Kind.KNOW, Kind.DICTIONARY, Kind.TALK, Kind.COMIC, Kind.DUB)
        /** Comandi che valgono anche durante quei giochi. */
        private val PARTY_COMMANDS = setOf("hello", "treasure", "team", "bingo", "tombola")

        /** Foto che servono ai giochi che le usano. */
        const val MIN_MERCHANT_PHOTOS = MerchantGame.MIN_CARDS
        const val MIN_CLUE_PHOTOS = ClueGame.MIN_PHOTOS

        /** "Prima o dopo?": le foto ("foto=millisecondi") sono abbastanza e di momenti diversi. */
        fun canOrder(dated: List<String>): Boolean = TimelineGame.pick(TimelineGame.read(dated), Random(1)) != null

        /** Telefoni con la pagina aperta che servono per cominciare; 0 se si può sempre. */
        fun needed(kind: Kind): Int = when (kind) {
            Kind.TABOO -> TabooGame.NEEDED
            Kind.WOLVES -> WolvesGame.NEEDED
            Kind.MERCHANT -> MerchantGame.NEEDED
            Kind.CLUE -> ClueGame.NEEDED
            Kind.DUB -> StageGame.DUB_NEEDED
            Kind.SEQUENCE, Kind.TIMELINE -> 1
            else -> 0
        }
        private val NEEDS_SPECIAL = setOf(Kind.DRAW_GUESS, Kind.MOLE, Kind.PAPARAZZI, Kind.TRUTHS, Kind.POTATO, Kind.MIME, Kind.DARE)
        private val NEEDS_TWO = setOf(Kind.COMPLIMENTS, Kind.POTATO, Kind.LIKELY, Kind.MIME, Kind.DARE)

        /** "la Spezia" e "l'Aquila" valgono per la S e per la A: un articolo corto davanti non conta, ma vale anche la L. */
        fun startsWith(answer: String?, letter: String?): Boolean {
            val first = letter?.let(::normalize)?.firstOrNull() ?: return false
            val words = words(answer ?: return false)
            if (words.isEmpty()) return false
            return words[0][0] == first || hasArticle(words, first)
        }

        private fun words(answer: String): List<String> =
            normalize(answer.replace('\'', ' ').replace('’', ' ')).split(' ').filter(String::isNotEmpty)

        private fun hasArticle(words: List<String>, first: Char): Boolean = words.size > 1 && words[0].length <= 3 && words[1][0] == first

        /** La risposta da confrontare con le altre: "L'Aquila" e "Aquila" sono la stessa. */
        private fun bare(answer: String, letter: String?): String {
            val words = words(answer)
            val first = letter?.let(::normalize)?.firstOrNull()
            return (if (first != null && hasArticle(words, first)) words.drop(1) else words).joinToString(" ")
        }

        /**
         * Punti di "Nomi, cose, città": 20 se è l'unica risposta buona della categoria, 10 se nessun
         * altro l'ha scritta uguale, 5 se è doppia; 0 se la lettera è sbagliata o se la contesta più
         * della metà degli altri.
         */
        fun score(letter: String?, sheets: List<List<String?>>, contested: (sheet: Int, category: Int) -> Int): List<List<Answer>> {
            val against = (sheets.size - 1) / 2 + 1
            val valid = sheets.mapIndexed { sheet, answers ->
                answers.mapIndexed { category, text -> startsWith(text, letter) && contested(sheet, category) < against }
            }
            return sheets.mapIndexed { sheet, answers ->
                answers.mapIndexed { category, text ->
                    val good = sheets.indices.filter { valid[it][category] }
                    val points = when {
                        !valid[sheet][category] -> 0
                        good.size == 1 -> if (sheets.size > 1) 20 else 10
                        good.count { bare(sheets[it][category].orEmpty(), letter) == bare(text.orEmpty(), letter) } > 1 -> 5
                        else -> 10
                    }
                    Answer(text, contested(sheet, category), valid[sheet][category], points)
                }
            }
        }

        /**
         * Disegno valido: tratti separati da ";", ognuno "colore,x,y,x,y..." con colore 0–7 e
         * coordinate intere 0–1000 (la pagina le riduce alla tela quadrata).
         */
        fun validDrawing(value: String): Boolean {
            if (value.isEmpty() || value.length > MAX_DRAWING_LENGTH) return false
            if (!value.all { it.isDigit() || it == ',' || it == ';' }) return false
            val strokes = value.split(';')
            if (strokes.size > MAX_STROKES) return false
            return strokes.all { stroke ->
                val numbers = stroke.split(',')
                numbers.size >= 3 && numbers.size % 2 == 1 &&
                    numbers.all { it.isNotEmpty() && it.length <= 4 } &&
                    numbers[0].toInt() < COLORS && numbers.drop(1).all { it.toInt() <= 1000 }
            }
        }

        /** Tratti di un disegno valido: colore e coordinate 0–1 (x, y alternati). */
        fun strokes(value: String): List<Pair<Int, FloatArray>> {
            if (!validDrawing(value)) return emptyList()
            return value.split(';').map { stroke ->
                val numbers = stroke.split(',').map(String::toInt)
                numbers[0] to FloatArray(numbers.size - 1) { numbers[it + 1] / 1000f }
            }
        }

        /** Disegna e indovina: dopo un po' si vede quanto è lunga la parola, poi con che lettera comincia. */
        fun hint(word: String, elapsedMillis: Long): String? {
            if (elapsedMillis < HINT_LENGTH_MS) return null
            return word.mapIndexed { index, char ->
                when {
                    char == ' ' -> " "
                    index == 0 && elapsedMillis >= HINT_LETTER_MS || !char.isLetterOrDigit() -> char.uppercase()
                    else -> "_"
                }
            }.joinToString(" ")
        }

        /**
         * Gioco a sorpresa: i giochi da provare, in ordine. Prima quelli che stasera non si sono ancora fatti,
         * a caso, poi quelli fatti ([played], dal più lontano). Restano fuori quelli che durano tutta la festa.
         */
        fun surprises(played: List<Kind>, random: Random): List<Kind> {
            val kinds = Kind.entries - setOf(Kind.CAPSULE, Kind.MISSIONS, Kind.PAPARAZZI)
            return (kinds - played.toSet()).shuffled(random) + played.filter { it in kinds }
        }

        /** "Gatto", "il gatto!", "GATTÒ" valgono tutti "gatto"; nelle parole lunghe si perdona una lettera sbagliata. */
        fun guessMatches(guess: String, word: String): Boolean {
            val target = normalize(word)
            if (target.isEmpty()) return false
            val size = target.count { it == ' ' } + 1
            return normalize(guess).split(' ').windowed(size) { it.joinToString(" ") }
                .any { it == target || target.length >= FORGIVING_LENGTH && oneSlip(it, target) }
        }

        /** Una lettera in più, in meno, diversa o scambiata con la vicina: "chittarra", "bicicleta", "elefnate". */
        private fun oneSlip(typed: String, target: String): Boolean {
            if (kotlin.math.abs(typed.length - target.length) > 1) return false
            val same = typed.zip(target).takeWhile { (a, b) -> a == b }.size
            val left = typed.drop(same)
            val right = target.drop(same)
            return when {
                typed.length > target.length -> left.drop(1) == right
                typed.length < target.length -> left == right.drop(1)
                else -> left.drop(1) == right.drop(1) || left.length > 1 && left[0] == right[1] && left[1] == right[0] && left.drop(2) == right.drop(2)
            }
        }

        /**
         * Le frasi da votare sul telefono di [player]: tutte se sono poche, altrimenti [MAX_BALLOT], diverse da
         * un telefono all'altro, così nessuno ne scorre quaranta e nessuna frase resta fuori.
         */
        fun <T> ballotFor(player: String, lines: List<T>): List<T> {
            if (lines.size <= MAX_BALLOT) return lines
            val start = Math.floorMod(player.fold(0) { sum, char -> (sum * 31 + char.code) % 1_000_003 }, lines.size)
            return List(MAX_BALLOT) { lines[(start + it) % lines.size] }
        }

        private fun normalize(value: String): String =
            Normalizer.normalize(value.lowercase(), Normalizer.Form.NFD)
                .filter { it.isLetterOrDigit() || it == ' ' }
                .split(' ').filter(String::isNotEmpty).joinToString(" ")
    }
}
