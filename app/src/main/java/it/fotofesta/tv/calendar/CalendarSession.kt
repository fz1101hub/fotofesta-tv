package it.fotofesta.tv.calendar

import android.content.Context
import android.util.Log
import it.fotofesta.tv.R
import it.fotofesta.tv.model.PhotoItem
import it.fotofesta.tv.network.LocalAddress
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import java.util.UUID

/** Calendario a sorpresa come lo vedono le schermate. */
data class CalendarUiState(
    val calendar: SurpriseCalendar? = null,
    val today: LocalDate = LocalDate.now(),
    /** L'app sta pescando le sorprese. */
    val filling: Boolean = false,
    /** Casella premuta, mentre si prepara la sua foto. */
    val opening: Int? = null,
    val shown: Shown? = null,
    /** "Rivedi tutto": le caselle aperte vanno avanti da sole. */
    val replaying: Boolean = false,
    /** Ultima casella guardata: tornando alla griglia il fuoco sta lì. */
    val last: Int? = null,
    /** Casella che si sta preparando. */
    val editing: Int = 1,
    val copying: Boolean = false,
    /** Indirizzo della pagina per il telefono; vuoto se la TV non è in rete. */
    val pageUrl: String? = null,
) {
    class Shown(val number: Int, val item: PhotoItem, /** Aperta adesso per la prima volta: si vede lo sportello. */ val fresh: Boolean)
}

/**
 * Quello che si può fare con il calendario dalla TV: prepararlo, riempirlo, aprirne le caselle. Vive
 * quanto la schermata ([scope]); quello che resta sta in [CalendarStore].
 */
class CalendarSession(
    private val context: Context,
    private val keeper: CalendarKeeper,
    private val scope: CoroutineScope,
    /** Raccolta da cui pescare. */
    private val collection: () -> List<PhotoItem>,
    /** Con le foto demo non si pesca in anticipo: si aspetta che si scelga la raccolta vera. */
    private val isDemo: () -> Boolean,
    private val message: (String) -> Unit,
) {
    private val store = keeper.store
    private val _state = MutableStateFlow(CalendarUiState())
    val state: StateFlow<CalendarUiState> = _state.asStateFlow()

    private var fillJob: Job? = null
    private var showJob: Job? = null
    private var server: CalendarPageServer? = null

    /** Le scritture del calendario, una dopo l'altra e fuori dal thread dello schermo. */
    @OptIn(ExperimentalCoroutinesApi::class)
    private val disk = Dispatchers.IO.limitedParallelism(1)

    init {
        scope.launch {
            withContext(disk) { if (store.calendar.value == null) store.load() }
            store.calendar.collect { calendar -> _state.update { it.copy(calendar = calendar) } }
        }
    }

    /** Ogni tanto: a mezzanotte si può aprire la casella nuova. */
    fun tick() {
        val today = LocalDate.now()
        if (today != _state.value.today) _state.update { it.copy(today = today) }
    }

    fun plan(occasion: CalendarOccasion, title: String, lastDay: LocalDate, count: Int, theme: CalendarTheme?, then: () -> Unit) {
        scope.launch {
            withContext(disk) { store.plan(occasion, title, lastDay, count, theme) }
            // Subito, senza aspettare il giro della raccolta: la schermata dopo cerca il calendario nello stato.
            _state.update { it.copy(calendar = store.calendar.value, last = null) }
            then()
            fill()
        }
    }

    fun delete(then: () -> Unit) {
        fillJob?.cancel()
        showJob?.cancel()
        scope.launch {
            withContext(disk) { store.delete() }
            _state.update { CalendarUiState() }
            then()
            message(context.getString(R.string.calendar_deleted))
        }
    }

    /** Pesca le sorprese per le caselle vuote, se si può; quelle che mancano si pescano quando si aprono. */
    fun fill() {
        val empty = { store.calendar.value?.boxes.orEmpty().any { it.media == null } }
        if (fillJob?.isActive == true || isDemo() || !empty()) return
        fillJob = scope.launch {
            _state.update { it.copy(filling = true) }
            try {
                // Mentre si pesca, altre caselle possono tornare vuote.
                while (empty() && keeper.fill(collection())) Unit
            } finally {
                _state.update { it.copy(filling = false) }
            }
        }
    }

    /** Altre sorprese nelle caselle chiuse che non ha scelto nessuno. */
    fun drawAgain() {
        if (isDemo()) {
            message(context.getString(R.string.calendar_demo_hint))
            return
        }
        scope.launch {
            withContext(disk) { store.emptySurprises() }
            message(context.getString(R.string.calendar_drawn_again))
            fill()
        }
    }

    /** Apre la casella [number], o la fa rivedere se è già aperta. */
    fun open(number: Int) {
        val current = _state.value
        val calendar = current.calendar ?: return
        val box = calendar.box(number) ?: return
        if (showJob?.isActive == true) return
        if (!box.opened && !calendar.canOpen(number, current.today)) {
            message(context.getString(R.string.calendar_not_yet, number, day(calendar.dayOf(number))))
            return
        }
        showJob = scope.launch {
            _state.update { it.copy(opening = number) }
            val item = keeper.open(number, collection())
            _state.update {
                it.copy(
                    opening = null,
                    shown = if (item != null) CalendarUiState.Shown(number, item, fresh = !box.opened) else it.shown,
                    last = if (item != null) number else it.last,
                    replaying = it.replaying && item != null,
                )
            }
            if (item == null) message(context.getString(R.string.calendar_open_failed))
        }
    }

    /** Tutte le caselle aperte, una dopo l'altra. */
    fun replay() {
        val first = _state.value.calendar?.opened?.firstOrNull() ?: return
        _state.update { it.copy(replaying = true) }
        open(first.number)
    }

    /** Casella aperta prima o dopo quella che si guarda; dopo l'ultima, rivedendole tutte, si torna alla griglia. */
    fun step(delta: Int) {
        val current = _state.value
        val opened = current.calendar?.opened.orEmpty()
        val index = opened.indexOfFirst { it.number == current.shown?.number }
        val next = opened.getOrNull(index + delta)
        if (next != null) open(next.number) else if (current.replaying && delta > 0) close()
    }

    /** Chi prende il telecomando decide da sé quanto guardare. */
    fun stopReplay() = _state.update { it.copy(replaying = false) }

    fun close() {
        showJob?.cancel()
        _state.update { it.copy(shown = null, opening = null, replaying = false) }
    }

    fun edit(number: Int) = _state.update { it.copy(editing = number) }

    fun setNote(number: Int, note: String) {
        scope.launch(disk) { store.setNote(number, note) }
    }

    /** La casella torna una sorpresa. */
    fun surprise(number: Int) {
        scope.launch {
            withContext(disk) { store.empty(number) }
            fill()
        }
    }

    fun choose(number: Int, item: PhotoItem, then: () -> Unit) {
        if (_state.value.copying) return
        scope.launch {
            _state.update { it.copy(copying = true) }
            val result = try {
                keeper.choose(number, item)
            } finally {
                _state.update { it.copy(copying = false) }
            }
            when (result) {
                CalendarKeeper.Result.OK -> then()
                CalendarKeeper.Result.TOO_BIG -> message(context.getString(R.string.calendar_too_big))
                CalendarKeeper.Result.FAILED -> message(context.getString(R.string.calendar_choose_failed))
            }
        }
    }

    fun picture(box: SurpriseCalendar.Box): PhotoItem? = keeper.picture(box)

    /** Apre la pagina per il telefono e ne mette l'indirizzo in [CalendarUiState.pageUrl]. */
    fun startPage() {
        stopPage()
        _state.update { it.copy(pageUrl = null) }
        scope.launch {
            var started: CalendarPageServer? = null
            val url = withContext(Dispatchers.IO) {
                runCatching {
                    val address = LocalAddress.current(context) ?: return@runCatching null
                    val page = CalendarPageServer(
                        key = UUID.randomUUID().toString().replace("-", ""),
                        page = { context.assets.open(CalendarPageServer.PAGE_ASSET).bufferedReader().use { it.readText() } },
                        title = { store.calendar.value?.let { title(context, it) }.orEmpty() },
                        store = store,
                        poster = keeper::poster,
                        maxSide = keeper.maxSide,
                    )
                    page.start(address).also { started = page }
                }.onFailure { Log.w(TAG, "Pagina del calendario non avviata", it) }.getOrNull()
            }
            server = started
            _state.update { it.copy(pageUrl = url.orEmpty()) }
        }
    }

    fun stopPage() {
        val page = server ?: return
        server = null
        // Non con il lavoro della schermata: alla chiusura dell'app non partirebbe più.
        Thread { page.close() }.start()
    }

    companion object {
        private const val TAG = "FotoFestaCalendar"

        fun title(context: Context, calendar: SurpriseCalendar): String = calendar.title.ifBlank { context.getString(title(calendar.occasion)) }

        fun title(occasion: CalendarOccasion): Int = when (occasion) {
            CalendarOccasion.ADVENT -> R.string.calendar_title_advent
            CalendarOccasion.BIRTHDAY -> R.string.calendar_title_birthday
            CalendarOccasion.WEDDING -> R.string.calendar_title_wedding
            CalendarOccasion.TRIP -> R.string.calendar_title_trip
            CalendarOccasion.BIRTH -> R.string.calendar_title_birth
            CalendarOccasion.HOLIDAY -> R.string.calendar_title_holiday
            CalendarOccasion.HALLOWEEN -> R.string.calendar_title_halloween
            CalendarOccasion.GRADUATION -> R.string.calendar_title_graduation
            CalendarOccasion.OTHER -> R.string.calendar_title_other
        }

        /** Nome di un'occasione; [CalendarTheme.CLASSIC] ne ha uno suo, gli altri temi quello della loro. */
        fun name(occasion: CalendarOccasion): Int = when (occasion) {
            CalendarOccasion.ADVENT -> R.string.calendar_occasion_advent
            CalendarOccasion.BIRTHDAY -> R.string.calendar_occasion_birthday
            CalendarOccasion.WEDDING -> R.string.calendar_occasion_wedding
            CalendarOccasion.TRIP -> R.string.calendar_occasion_trip
            CalendarOccasion.BIRTH -> R.string.calendar_occasion_birth
            CalendarOccasion.HOLIDAY -> R.string.calendar_occasion_holiday
            CalendarOccasion.HALLOWEEN -> R.string.calendar_occasion_halloween
            CalendarOccasion.GRADUATION -> R.string.calendar_occasion_graduation
            CalendarOccasion.OTHER -> R.string.calendar_occasion_other
        }

        fun name(theme: CalendarTheme): Int =
            if (theme == CalendarTheme.CLASSIC) R.string.calendar_theme_classic else name(CalendarOccasion.entries.first { it.theme == theme })

        /** "giovedì 24 dicembre 2026", nella lingua della TV. */
        fun day(date: LocalDate): String = date.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).withLocale(Locale.getDefault()))

        /** "24 dic". */
        fun shortDay(date: LocalDate): String {
            val locale = Locale.getDefault()
            return date.format(DateTimeFormatter.ofPattern(android.text.format.DateFormat.getBestDateTimePattern(locale, "dMMM"), locale))
        }
    }
}
