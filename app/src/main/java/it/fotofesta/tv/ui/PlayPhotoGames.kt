package it.fotofesta.tv.ui

import android.content.Context
import android.text.format.DateUtils
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import it.fotofesta.tv.R
import it.fotofesta.tv.guests.ClueState
import it.fotofesta.tv.guests.ComicState
import it.fotofesta.tv.guests.MerchantState
import it.fotofesta.tv.guests.PartyPlay
import it.fotofesta.tv.guests.StageState
import it.fotofesta.tv.guests.TimelineState
import it.fotofesta.tv.model.FitMode
import it.fotofesta.tv.model.PhotoItem

// ---------------------------------------------------------------------------------------------
// Giochi con le foto della raccolta: mercante in fiera, la conferenza, doppiaggio dal vivo,
// prima o dopo, foto e indizio, finisci il fumetto. Le foto si vedono solo qui: i telefoni hanno i numeri.
// ---------------------------------------------------------------------------------------------

/** "Risposte: 5 di 7": quante ne mancano tra i telefoni con la pagina aperta. */
@Composable
internal fun answersText(answered: Int, waiting: Int?): String = when {
    waiting == null || waiting == 0 && answered == 0 -> stringResource(R.string.play_answers, answered)
    waiting == 0 -> stringResource(R.string.play_everyone)
    else -> stringResource(R.string.play_answers_of, answered, answered + waiting)
}

/** Foto di un gioco, con il suo numero nell'angolo; [photo] manca se intanto è stata tolta dalla raccolta. */
@Composable
private fun NumberedPhoto(photo: PhotoItem?, number: Int?, modifier: Modifier, fitMode: FitMode = FitMode.CROP, lit: Boolean = false, large: Boolean = false) {
    val shape = if (large) Corners.Medium else Corners.Small
    Box(modifier.clip(shape).background(SurfaceDark, shape).then(if (lit) Modifier.border(3.dp, Accent, shape) else Modifier)) {
        if (photo != null) PhotoContent(photo, fitMode, Modifier.fillMaxSize(), placeholder = large)
        if (number != null) {
            Text(
                "$number",
                Modifier.align(Alignment.TopStart).padding(6.dp).background(if (lit) AccentFill else Color.Black.copy(alpha = .74f), CircleShape).padding(horizontal = if (large) 16.dp else 9.dp, vertical = 2.dp),
                style = if (large) MaterialTheme.typography.headlineMedium else MaterialTheme.typography.titleMedium,
                color = if (lit) OnAccent else Color.White,
            )
        }
    }
}

// Mercante in fiera

@Composable
internal fun MerchantContent(state: MerchantState, photo: (String) -> PhotoItem?) {
    val photos = remember(state.cards.map { it.photo }) { state.cards.map { photo(it.photo) } }
    val lot = state.lot
    when {
        state.phase == MerchantState.Phase.OVER -> MerchantPodium(state, photos)
        state.phase == MerchantState.Phase.SALE && lot != null -> Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(22.dp)) {
            NumberedPhoto(photos.getOrNull(lot), lot + 1, Modifier.weight(1.1f).fillMaxHeight(), FitMode.CONTAIN, large = true)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(stringResource(R.string.merchant_lot, lot + 1), style = MaterialTheme.typography.titleLarge, color = TextPrimary)
                val bidder = state.bidder
                BigText(
                    when {
                        state.sold && bidder != null -> stringResource(R.string.merchant_sold, bidder, state.bid)
                        state.sold -> stringResource(R.string.merchant_unsold)
                        bidder != null -> stringResource(R.string.merchant_bid, bidder, state.bid)
                        else -> stringResource(R.string.merchant_start)
                    },
                )
                Row(horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                    // Durante l'annuncio il tempo non scorre: niente zero.
                    if (state.deadlineMillis > 0) Text("⏱ ${secondsLeft(state.deadlineMillis)}", style = MaterialTheme.typography.titleLarge, color = TextPrimary)
                    Text(stringResource(R.string.merchant_lots, state.lots), style = MaterialTheme.typography.titleMedium, color = TextSecondary)
                }
                MerchantCards(state, photos, Modifier.weight(1f), columns = if (state.cards.size > 15) 6 else 5, owners = false)
            }
        }
        else -> Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            val out = state.lastOut
            val left = state.cards.count { !it.out && it.prize == null }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    if (out == null) stringResource(R.string.merchant_draw) else {
                        val card = state.cards[out]
                        val owner = card.owners.joinToString(" + ").ifEmpty { stringResource(R.string.merchant_bank) }
                        stringResource(if (card.prize != null) R.string.merchant_finalist else R.string.merchant_out, out + 1, owner)
                    },
                    Modifier.weight(1f),
                    style = MaterialTheme.typography.headlineSmall, color = Accent, maxLines = 1, overflow = TextOverflow.Ellipsis,
                )
                Text(stringResource(R.string.merchant_left, left), style = MaterialTheme.typography.titleMedium, color = TextSecondary, maxLines = 1)
            }
            MerchantCards(state, photos, Modifier.weight(1f), columns = if (state.cards.size > 16) 8 else if (state.cards.size > 10) 6 else 5, owners = true)
        }
    }
}

/** Tutte le carte; quelle uscite si spengono, e quelle all'asta non hanno ancora un nome. */
@Composable
private fun MerchantCards(state: MerchantState, photos: List<PhotoItem?>, modifier: Modifier, columns: Int, owners: Boolean) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        state.cards.indices.chunked(columns).forEach { row ->
            Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                row.forEach { index ->
                    val card = state.cards[index]
                    val current = if (state.phase == MerchantState.Phase.SALE) state.lot == index else card.prize != null
                    Box(Modifier.weight(1f).fillMaxHeight().alpha(if (card.out) .16f else 1f)) {
                        NumberedPhoto(photos.getOrNull(index), index + 1, Modifier.fillMaxSize(), lit = current)
                        if (owners) {
                            Text(
                                card.owners.joinToString(" + ").ifEmpty { stringResource(R.string.merchant_bank) },
                                Modifier.align(Alignment.BottomStart).fillMaxWidth().background(Color.Black.copy(alpha = .74f)).padding(horizontal = 8.dp, vertical = 3.dp),
                                style = MaterialTheme.typography.bodySmall, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
                // L'ultima riga può essere più corta: le carte restano tutte della stessa misura.
                repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

@Composable
private fun MerchantPodium(state: MerchantState, photos: List<PhotoItem?>) {
    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        BigText(stringResource(R.string.merchant_over))
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            state.cards.indices.filter { state.cards[it].prize != null }.sortedBy { state.cards[it].prize }.forEach { index ->
                val card = state.cards[index]
                val prize = card.prize ?: 1
                Column(Modifier.weight(if (prize == 1) 1.25f else 1f).fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    NumberedPhoto(photos.getOrNull(index), index + 1, Modifier.fillMaxWidth().weight(1f), lit = prize == 1, large = true)
                    Text(
                        "${MEDALS[prize - 1]} ${card.owners.joinToString(" + ").ifEmpty { stringResource(R.string.merchant_bank) }}",
                        style = MaterialTheme.typography.titleLarge, color = if (prize == 1) Accent else TextPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

// La conferenza e il doppiaggio dal vivo

@Composable
internal fun StageContent(state: StageState, dub: Boolean, waiting: Int?, photo: (String) -> PhotoItem?) {
    val media = remember(state.media) { state.media.map(photo) }
    when (state.phase) {
        StageState.Phase.READY -> Column(
            Modifier.fillMaxSize().background(SurfaceDark, Corners.Large).padding(28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(14.dp, Alignment.CenterVertically),
        ) {
            val names = state.performers
            Text(
                if (names.size > 1) stringResource(R.string.stage_up_two, names[0], names[1]) else stringResource(R.string.stage_up_one, names.firstOrNull() ?: "?"),
                style = MaterialTheme.typography.headlineSmall, color = Accent, textAlign = TextAlign.Center, maxLines = 2, overflow = TextOverflow.Ellipsis,
            )
            Text("«${state.title}»", style = MaterialTheme.typography.displaySmall, color = TextPrimary, textAlign = TextAlign.Center, maxLines = 4, overflow = TextOverflow.Ellipsis)
            Text(
                stringResource(if (dub) R.string.stage_dub_hint else R.string.stage_talk_hint),
                style = MaterialTheme.typography.titleMedium, color = TextSecondary, textAlign = TextAlign.Center, maxLines = 3, overflow = TextOverflow.Ellipsis,
            )
        }
        StageState.Phase.SHOW -> Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(18.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("«${state.title}»", Modifier.weight(1f), style = MaterialTheme.typography.titleLarge, color = Accent, maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (state.media.size > 1) Text("${state.index + 1}/${state.media.size}", style = MaterialTheme.typography.titleLarge, color = TextPrimary)
                Text("⏱ ${secondsLeft(state.deadlineMillis)}", style = MaterialTheme.typography.titleLarge, color = TextPrimary)
            }
            val item = media.getOrNull(state.index)
            Box(Modifier.fillMaxWidth().weight(1f).clip(Corners.Medium).background(SurfaceDark)) {
                if (item != null) key(item.id) {
                    if (item.video) {
                        // Senza audio: la voce la mette chi è sul palco. Se il video è corto ricomincia.
                        VideoSlide(item, FitMode.CONTAIN, active = true, playing = true, sound = false, loop = true, onEnded = {}, onAudible = {}, modifier = Modifier.fillMaxSize())
                    } else {
                        PhotoContent(item, FitMode.CONTAIN, Modifier.fillMaxSize())
                    }
                }
            }
        }
        StageState.Phase.VOTE -> Column(
            Modifier.fillMaxSize().background(SurfaceDark, Corners.Large).padding(28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically),
        ) {
            Text("👏", style = MaterialTheme.typography.displayLarge)
            Text(stringResource(R.string.stage_vote), style = MaterialTheme.typography.headlineMedium, color = TextPrimary, textAlign = TextAlign.Center, maxLines = 3, overflow = TextOverflow.Ellipsis)
            Text(answersText(state.answered, waiting), style = MaterialTheme.typography.titleLarge, color = Accent)
        }
        StageState.Phase.OVER -> Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            val labels = stringResource(R.string.stage_marks).split('|')
            val average = state.average
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                Text(state.performers.joinToString(" + "), Modifier.weight(1f, fill = false), style = MaterialTheme.typography.titleLarge, color = TextPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (average != null) Text(stringResource(R.string.stage_verdict), style = MaterialTheme.typography.titleSmall, color = TextSecondary, maxLines = 1)
            }
            if (average == null) {
                PlayWaiting(stringResource(R.string.stage_no_votes))
                return@Column
            }
            val verdict = Math.round(average)
            BigText("${MARKS[verdict]} ${labels.getOrElse(verdict) { "" }}")
            val total = state.marks.sum().coerceAtLeast(1)
            state.marks.indices.reversed().forEach { mark ->
                // Quattro voti in una colonna bassa: le righe si stringono invece di uscire dal fondo.
                VoteBar("${MARKS[mark]}  ${labels.getOrElse(mark) { "" }}", state.marks[mark], state.marks[mark].toFloat() / total, Modifier.weight(1f, fill = false))
            }
        }
    }
}

// Prima o dopo?

@Composable
internal fun TimelineContent(state: TimelineState, waiting: Int?, photo: (String) -> PhotoItem?) {
    val context = LocalContext.current
    val current = remember(state.photo) { photo(state.photo) }
    if (state.phase == TimelineState.Phase.OVER) {
        Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            TimelineRow(state, null, photo, Modifier.weight(1f))
            Text(stringResource(R.string.timeline_final), style = MaterialTheme.typography.titleMedium, color = TextSecondary)
            Text(
                if (state.scores.isEmpty()) stringResource(R.string.timeline_none) else
                    state.scores.withIndex().joinToString("   ") { (index, score) -> "${MEDALS.getOrElse(index) { "·" }} ${score.first} ${score.second}" },
                style = MaterialTheme.typography.headlineSmall, color = Accent, maxLines = 2, overflow = TextOverflow.Ellipsis,
            )
        }
        return
    }
    Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(22.dp)) {
        Box(Modifier.weight(1f).fillMaxHeight()) {
            NumberedPhoto(current, null, Modifier.fillMaxSize(), FitMode.CONTAIN, lit = state.photoMillis != null, large = true)
            Text(
                state.photoMillis?.let { photoMoment(context, it, state.grain) } ?: "?",
                Modifier.align(Alignment.BottomCenter).padding(10.dp).background(if (state.photoMillis != null) AccentFill else Color.Black.copy(alpha = .74f), Corners.Medium).padding(horizontal = 18.dp, vertical = 5.dp),
                style = MaterialTheme.typography.headlineSmall, color = if (state.photoMillis != null) OnAccent else Color.White,
            )
        }
        Column(Modifier.weight(1.25f), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(stringResource(R.string.timeline_round, state.round, state.rounds), style = MaterialTheme.typography.titleMedium, color = TextSecondary)
            BigText(
                when {
                    state.gap == null -> stringResource(R.string.timeline_where)
                    state.right.isEmpty() -> stringResource(R.string.timeline_none)
                    else -> stringResource(R.string.timeline_right, state.right.joinToString(" · "))
                },
            )
            if (state.gap == null) {
                Row(horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                    Text("⏱ ${secondsLeft(state.deadlineMillis)}", style = MaterialTheme.typography.titleLarge, color = TextPrimary)
                    Text(answersText(state.answered, waiting), style = MaterialTheme.typography.titleLarge, color = TextSecondary)
                }
            }
            TimelineRow(state, state.gap, photo, Modifier.weight(1f))
        }
    }
}

/** Le foto già in fila con la loro data; con il risultato la nuova si infila al suo posto. */
@Composable
private fun TimelineRow(state: TimelineState, gap: Int?, photo: (String) -> PhotoItem?, modifier: Modifier) {
    val context = LocalContext.current
    val millis = state.photoMillis
    val row = if (gap != null && millis != null) state.line.toMutableList().apply { add(gap, TimelineState.Placed(state.photo, millis)) } else state.line
    val items = remember(row.map { it.photo }) { row.map { photo(it.photo) } }
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        row.forEachIndexed { index, placed ->
            val fresh = gap == index
            Column(Modifier.weight(1f).fillMaxHeight(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                NumberedPhoto(items.getOrNull(index), null, Modifier.fillMaxWidth().weight(1f), lit = fresh)
                Text(
                    photoMoment(context, placed.millis, state.grain),
                    style = MaterialTheme.typography.bodyMedium, color = if (fresh) Accent else TextPrimary, textAlign = TextAlign.Center, maxLines = 2, overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

/** La data quanto basta per distinguere le foto in fila. */
private fun photoMoment(context: Context, millis: Long, grain: TimelineState.Grain): String {
    val day = DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_ABBREV_MONTH
    val flags = when (grain) {
        TimelineState.Grain.MONTH -> day or DateUtils.FORMAT_NO_MONTH_DAY or DateUtils.FORMAT_SHOW_YEAR
        TimelineState.Grain.DAY -> day or DateUtils.FORMAT_SHOW_YEAR
        TimelineState.Grain.TIME -> DateUtils.FORMAT_SHOW_TIME
        TimelineState.Grain.MOMENT -> day or DateUtils.FORMAT_NO_YEAR or DateUtils.FORMAT_SHOW_TIME
    }
    return DateUtils.formatDateTime(context, millis, flags)
}

// Foto e indizio

@Composable
internal fun ClueContent(state: ClueState, waiting: Int?, photo: (String) -> PhotoItem?) {
    val photos = remember(state.photos) { state.photos.map(photo) }
    val right = state.right
    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        val clue = state.clue
        if (clue == null) {
            BigText(stringResource(R.string.clue_writing, state.narrator))
        } else {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.clue_from, state.narrator), style = MaterialTheme.typography.titleSmall, color = TextSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text("«$clue»", style = MaterialTheme.typography.headlineSmall, color = Accent, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
                Text(
                    if (right == null) answersText(state.answered, waiting) else {
                        val found = state.voters[right].size
                        stringResource(
                            when {
                                found == 0 -> R.string.clue_nobody
                                found == state.answered && found > 1 -> R.string.clue_everybody
                                else -> R.string.clue_perfect
                            },
                        )
                    },
                    style = MaterialTheme.typography.titleMedium, color = TextPrimary, maxLines = 2, overflow = TextOverflow.Ellipsis,
                )
            }
        }
        photos.indices.chunked(PER_ROW).forEach { row ->
            Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                row.forEach { index ->
                    Box(Modifier.weight(1f).fillMaxHeight().alpha(if (right == null || right == index) 1f else .4f)) {
                        NumberedPhoto(photos[index], index + 1, Modifier.fillMaxSize(), lit = right == index)
                        val voters = state.voters.getOrNull(index).orEmpty()
                        if (voters.isNotEmpty()) {
                            Text(
                                voters.joinToString(" · "),
                                Modifier.align(Alignment.BottomStart).fillMaxWidth().background(Color.Black.copy(alpha = .74f)).padding(horizontal = 10.dp, vertical = 4.dp),
                                style = MaterialTheme.typography.bodyMedium, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
                repeat(PER_ROW - row.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

// Finisci il fumetto

@Composable
internal fun ComicContent(state: ComicState, voting: Boolean, revealed: Boolean, waiting: Int?, photo: (String) -> PhotoItem?) {
    val photos = remember(state.photos) { state.photos.map(photo) }
    val best = state.best
    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        when {
            best != null -> BigText(stringResource(R.string.play_caption_winner, best.author ?: "?"))
            revealed -> BigText(stringResource(R.string.play_caption_none))
            voting -> Text(
                "${stringResource(R.string.play_caption_vote)} · ${answersText(state.answered, waiting)}",
                style = MaterialTheme.typography.titleLarge, color = Accent, maxLines = 1, overflow = TextOverflow.Ellipsis,
            )
            else -> Text(
                if (state.answered == 0) stringResource(R.string.play_waiting_lines) else answersText(state.answered, waiting),
                style = MaterialTheme.typography.titleLarge, color = Accent, maxLines = 1, overflow = TextOverflow.Ellipsis,
            )
        }
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            listOf(state.opening, state.middle, best?.text ?: "…").forEachIndexed { index, line ->
                Panel(photos.getOrNull(index), line, best?.author.takeIf { index == photos.lastIndex }, Modifier.weight(1f).fillMaxHeight(), lit = best != null && index == photos.lastIndex)
            }
            if (voting || revealed && state.options.size > 1) {
                val shown = if (revealed) state.options.sortedByDescending { it.voters.size } else state.options
                key(revealed) {
                    LazyColumn(Modifier.weight(1.25f), verticalArrangement = Arrangement.spacedBy(7.dp)) {
                        items(shown, key = { it.id }) { option ->
                            val color = if (option.right) OnAccent else TextPrimary
                            Column(Modifier.fillMaxWidth().readable().background(if (option.right) AccentFill else SurfaceDark, Corners.Medium).padding(horizontal = 14.dp, vertical = 8.dp)) {
                                Text(option.text, style = MaterialTheme.typography.titleMedium, color = color, maxLines = 3, overflow = TextOverflow.Ellipsis)
                                if (option.author != null) {
                                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                        Text(option.author, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, color = if (option.right) OnAccent else TextSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        Text(quantityStringResource(R.plurals.poll_votes, option.voters.size), style = MaterialTheme.typography.bodyMedium, color = if (option.right) OnAccent else TextSecondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/** Una vignetta: la foto e, sopra, la battuta in un fumetto bianco. */
@Composable
private fun Panel(photo: PhotoItem?, line: String, author: String?, modifier: Modifier, lit: Boolean) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Column(Modifier.fillMaxWidth().height(BALLOON).background(if (lit) AccentFill else Color.White, Corners.Medium).padding(horizontal = 12.dp, vertical = 6.dp), verticalArrangement = Arrangement.Center) {
            Text(
                line,
                Modifier.fillMaxWidth(),
                style = MaterialTheme.typography.titleMedium, color = if (lit) OnAccent else Color.Black, textAlign = TextAlign.Center, maxLines = if (author == null) 4 else 3, overflow = TextOverflow.Ellipsis,
            )
            if (author != null) Text(author, Modifier.fillMaxWidth(), style = MaterialTheme.typography.bodySmall, color = OnAccent, textAlign = TextAlign.Center, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        NumberedPhoto(photo, null, Modifier.fillMaxWidth().weight(1f), lit = lit)
    }
}

/** Il pulsante che porta avanti questi giochi, se ce n'è uno: il testo, e true per la fase dopo o false per il risultato. */
internal fun photoGameStep(state: it.fotofesta.tv.guests.TableState, voting: Boolean): Pair<Int, Boolean>? = when (state) {
    is MerchantState -> when (state.phase) {
        // Mentre si annuncia com'è andata il pulsante resta, così il fuoco non finisce su "Nuovo turno".
        MerchantState.Phase.SALE -> (if (state.sold) R.string.merchant_next_card else R.string.merchant_close_lot) to true
        MerchantState.Phase.DRAW -> R.string.merchant_next_card to true
        MerchantState.Phase.OVER -> null
    }
    is StageState -> when (state.phase) {
        StageState.Phase.READY -> R.string.stage_start to true
        StageState.Phase.SHOW -> (if (state.index < state.media.lastIndex) R.string.stage_next else R.string.stage_end) to true
        StageState.Phase.VOTE -> R.string.play_reveal to false
        StageState.Phase.OVER -> null
    }
    is TimelineState -> when (state.phase) {
        TimelineState.Phase.GUESS -> R.string.play_reveal to true
        TimelineState.Phase.RESULT -> R.string.stage_next to true
        TimelineState.Phase.OVER -> null
    }
    is ClueState -> (R.string.play_reveal to false).takeIf { state.clue != null }
    is ComicState -> if (voting) R.string.play_reveal to false else (R.string.play_vote to true).takeIf { state.answered > 0 }
    else -> null
}

/** Questi giochi hanno bisogno di tutta la larghezza: le foto vanno viste dal divano. */
internal fun needsWidth(state: it.fotofesta.tv.guests.TableState?): Boolean = when (state) {
    is MerchantState, is TimelineState, is ClueState, is ComicState -> true
    is StageState -> state.phase == StageState.Phase.SHOW
    else -> false
}

private val MEDALS = listOf("🥇", "🥈", "🥉")

/** Le facce dei quattro giudizi, uguali sulla pagina dei telefoni. */
private val MARKS = listOf("😴", "🤔", "👏", "🏆")
private const val PER_ROW = 4
private val BALLOON = 92.dp
