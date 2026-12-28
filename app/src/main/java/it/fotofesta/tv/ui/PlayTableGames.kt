package it.fotofesta.tv.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import it.fotofesta.tv.R
import it.fotofesta.tv.guests.Choice
import it.fotofesta.tv.guests.ChoiceState
import it.fotofesta.tv.guests.NumberState
import it.fotofesta.tv.guests.SequenceState
import it.fotofesta.tv.guests.TabooState
import it.fotofesta.tv.guests.WolvesState
import it.fotofesta.tv.media.Fanfare
import it.fotofesta.tv.model.FitMode
import it.fotofesta.tv.model.PhotoItem
import java.text.NumberFormat
import kotlin.math.abs
import kotlinx.coroutines.delay

// ---------------------------------------------------------------------------------------------
// Giochi con regole loro: preferiresti, chi ci va più vicino, quanto mi conosci, dizionario pazzo,
// parole vietate, lupi e villaggio, ripeti la sequenza
// ---------------------------------------------------------------------------------------------

private val Card = RoundedCornerShape(20.dp)

/** Le due scelte una accanto all'altra; alla fine quanti stanno da una parte e dall'altra. */
@Composable
internal fun RatherContent(state: ChoiceState, revealed: Boolean) {
    val total = state.options.sumOf { it.voters.size }
    val most = state.options.maxOf { it.voters.size }
    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            state.options.forEachIndexed { index, side ->
                val light = if (index == 0) Lights.Coral else Lights.Sky
                val winner = revealed && total > 0 && side.voters.size == most
                val color = if (winner) OnAccent else TextPrimary
                Column(
                    Modifier.weight(1f).fillMaxHeight().clip(Card).background(if (winner) light else SurfaceDark)
                        .drawBehind { drawRect(light, size = Size(size.width, 5.dp.toPx())) }.padding(20.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterVertically),
                ) {
                    if (revealed) Text("${if (total == 0) 0 else (side.voters.size * 100f / total).let(Math::round)}%", style = MaterialTheme.typography.displayMedium, color = color)
                    Text(
                        side.text,
                        style = if (revealed) MaterialTheme.typography.titleLarge else MaterialTheme.typography.headlineMedium,
                        color = color, textAlign = TextAlign.Center, maxLines = if (revealed) 4 else 5, overflow = TextOverflow.Ellipsis,
                    )
                    if (revealed && side.voters.isNotEmpty()) {
                        Text(side.voters.joinToString(" · "), style = MaterialTheme.typography.bodyLarge, color = if (winner) OnAccent else TextSecondary, textAlign = TextAlign.Center, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
        }
        if (!revealed) Text(quantityStringResource(R.plurals.poll_votes, state.answered), Modifier.fillMaxWidth(), style = MaterialTheme.typography.titleLarge, color = Accent, textAlign = TextAlign.Center)
    }
}

/** Chi si fa indovinare, la domanda con le quattro risposte e, alla fine, quella giusta e chi l'ha presa. */
@Composable
internal fun KnowContent(state: ChoiceState, revealed: Boolean) {
    val person = state.person
    if (person == null) {
        Column(
            Modifier.fillMaxSize().background(SurfaceDark, Card).padding(28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically),
        ) {
            Text("🙋", style = MaterialTheme.typography.displayMedium)
            Text(stringResource(R.string.know_who), style = MaterialTheme.typography.headlineMedium, color = TextPrimary, textAlign = TextAlign.Center, maxLines = 6, overflow = TextOverflow.Ellipsis)
        }
        return
    }
    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text("$person: ${state.question.orEmpty()}", style = MaterialTheme.typography.headlineSmall, color = TextPrimary, maxLines = 2, overflow = TextOverflow.Ellipsis)
        state.options.chunked(2).forEach { pair ->
            Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                pair.forEach { option -> AnswerCard(option, Modifier.weight(1f).fillMaxHeight()) }
            }
        }
        if (revealed && state.scores.isNotEmpty()) {
            Text(
                "${stringResource(R.string.know_best, person)}: ${state.scores.joinToString(" · ") { "${it.first} ${it.second}" }}",
                style = MaterialTheme.typography.titleMedium, color = Accent, maxLines = 1, overflow = TextOverflow.Ellipsis,
            )
        } else if (!revealed) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                Text(
                    stringResource(if (state.personReady) R.string.know_ready else R.string.know_thinking, person),
                    Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, color = Accent, maxLines = 1, overflow = TextOverflow.Ellipsis,
                )
                Text(stringResource(R.string.play_answers, state.answered), style = MaterialTheme.typography.titleMedium, color = TextSecondary)
            }
        }
    }
}

@Composable
private fun AnswerCard(option: Choice, modifier: Modifier) {
    Column(
        modifier.background(if (option.right) Accent else SurfaceDark, RoundedCornerShape(16.dp)).padding(horizontal = 18.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(2.dp, Alignment.CenterVertically),
    ) {
        Text(option.text, style = MaterialTheme.typography.titleLarge, color = if (option.right) OnAccent else TextPrimary, maxLines = 2, overflow = TextOverflow.Ellipsis)
        if (option.voters.isNotEmpty()) {
            Text(option.voters.joinToString(" · "), style = MaterialTheme.typography.bodyMedium, color = if (option.right) OnAccent else TextSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

/** La parola strana, poi le definizioni tutte uguali e infine chi le ha inventate. */
@Composable
internal fun DictionaryContent(state: ChoiceState, voting: Boolean, revealed: Boolean) {
    if (state.options.isEmpty()) {
        Column(
            Modifier.fillMaxSize().background(SurfaceDark, Card).padding(28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically),
        ) {
            Text(state.question.orEmpty(), style = MaterialTheme.typography.displayMedium, color = Accent, textAlign = TextAlign.Center, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(stringResource(R.string.dictionary_writing), style = MaterialTheme.typography.titleLarge, color = TextPrimary, textAlign = TextAlign.Center, maxLines = 4, overflow = TextOverflow.Ellipsis)
            Text(stringResource(R.string.play_answers, state.answered), style = MaterialTheme.typography.titleLarge, color = TextSecondary)
        }
        return
    }
    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(state.question.orEmpty(), Modifier.weight(1f), style = MaterialTheme.typography.headlineMedium, color = Accent, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (voting) Text(quantityStringResource(R.plurals.poll_votes, state.answered), style = MaterialTheme.typography.titleMedium, color = TextSecondary)
        }
        // Alla fine quella vera va in cima.
        val lines = if (revealed) state.options.sortedByDescending { it.right } else state.options
        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(lines, key = { "${it.id}$revealed" }) { line ->
                Column(
                    Modifier.fillMaxWidth().readable().background(if (line.right) Accent else SurfaceDark, RoundedCornerShape(14.dp)).padding(horizontal = 18.dp, vertical = 10.dp),
                    verticalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    val color = if (line.right) OnAccent else TextPrimary
                    Text(line.text, style = MaterialTheme.typography.titleMedium, color = color, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    if (revealed) {
                        val origin = line.author?.let { stringResource(R.string.dictionary_by, it) } ?: stringResource(R.string.dictionary_truth)
                        val note = if (line.voters.isEmpty()) origin else "$origin ← ${line.voters.joinToString(" · ")}"
                        Text(note, style = MaterialTheme.typography.bodyMedium, color = if (line.right) OnAccent else TextSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
        }
    }
}

/** Gli anni si leggono senza punti ("1969"), i numeri grandi con ("86.400"). */
internal fun readableNumber(value: Long): String = if (abs(value) < 10_000) "$value" else NumberFormat.getIntegerInstance().format(value)

/** La domanda (con la foto, se l'ha scritta un invitato) e poi chi si è avvicinato di più. */
@Composable
internal fun ClosestContent(state: NumberState, photo: PhotoItem?, revealed: Boolean) {
    Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(20.dp)) {
        if (photo != null && state.asker != null) {
            PhotoContent(photo, FitMode.CONTAIN, Modifier.weight(1f).fillMaxHeight().background(SurfaceDark, RoundedCornerShape(16.dp)))
        }
        val question = state.question
        val target = state.target
        if (!revealed || target == null) {
            Column(
                Modifier.weight(1f).fillMaxHeight().background(SurfaceDark, Card).padding(24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(18.dp, Alignment.CenterVertically),
            ) {
                Text(
                    question ?: stringResource(R.string.closest_writing, state.asker ?: "?"),
                    style = if (state.asker == null) MaterialTheme.typography.displaySmall else MaterialTheme.typography.headlineSmall,
                    color = TextPrimary, textAlign = TextAlign.Center, maxLines = 6, overflow = TextOverflow.Ellipsis,
                )
                if (question != null) Text(stringResource(R.string.play_answers, state.answered), style = MaterialTheme.typography.titleLarge, color = Accent)
            }
            return@Row
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(question.orEmpty(), style = MaterialTheme.typography.titleMedium, color = TextSecondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
            BigText(stringResource(R.string.closest_answer, readableNumber(target)))
            if (state.ranking.isEmpty()) Text(stringResource(R.string.play_answers, 0), style = MaterialTheme.typography.titleMedium, color = TextSecondary)
            LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                itemsIndexed(state.ranking) { _, guess ->
                    val first = guess.distance == state.ranking.first().distance
                    Row(
                        Modifier.fillMaxWidth().readable().background(if (first) Accent else SurfaceDark, RoundedCornerShape(12.dp)).padding(horizontal = 16.dp, vertical = 9.dp),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        val color = if (first) OnAccent else TextPrimary
                        Text(guess.name, Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, color = color, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(
                            if (guess.distance == 0L) stringResource(R.string.closest_exact) else "± ${readableNumber(guess.distance)}",
                            style = MaterialTheme.typography.bodyMedium, color = if (first) OnAccent else TextSecondary, maxLines = 1,
                        )
                        Text(readableNumber(guess.value), style = MaterialTheme.typography.titleLarge, color = color, maxLines = 1)
                    }
                }
            }
        }
    }
}

@Composable
private fun sideName(state: TabooState, side: Int): String =
    state.names.getOrNull(side) ?: stringResource(R.string.taboo_side, if (side == 0) "A" else "B")

/** Il turno di una squadra: la parola non si vede mai prima della fine, chi deve indovinarla guarda la TV. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun TabooContent(state: TabooState, describer: String, revealed: Boolean) {
    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            state.scores.forEachIndexed { side, points ->
                val playing = side == state.side && !revealed
                Row(
                    Modifier.background(if (playing) Accent else SurfaceDark, RoundedCornerShape(14.dp)).padding(horizontal = 18.dp, vertical = 8.dp),
                    horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(sideName(state, side), style = MaterialTheme.typography.titleMedium, color = if (playing) OnAccent else TextPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text("$points", style = MaterialTheme.typography.headlineSmall, color = if (playing) OnAccent else Accent)
                }
            }
        }
        if (!revealed) {
            val seconds = secondsLeft(state.deadlineMillis)
            Row(Modifier.fillMaxWidth().weight(1f).background(SurfaceDark, Card).padding(horizontal = 24.dp, vertical = 16.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(20.dp)) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(sideName(state, state.side), style = MaterialTheme.typography.titleLarge, color = Accent, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(stringResource(R.string.taboo_speaks, describer), style = MaterialTheme.typography.headlineMedium, color = TextPrimary, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    // Se il nome è lungo si accorcia la spiegazione, mai il punteggio.
                    Text(stringResource(R.string.taboo_rivals), Modifier.weight(1f, fill = false), style = MaterialTheme.typography.bodyMedium, color = TextSecondary, maxLines = 4, overflow = TextOverflow.Ellipsis)
                    Text("✓ ${state.guessed.size}   ✗ ${state.burned.size}", style = MaterialTheme.typography.titleLarge, color = TextPrimary)
                }
                Text("$seconds", style = MaterialTheme.typography.displayLarge.copy(fontSize = 100.sp, lineHeight = 110.sp), color = if (seconds <= 10) Accent else TextPrimary)
            }
            return@Column
        }
        state.last?.let { BigText(stringResource(R.string.taboo_time_up, it)) }
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            listOf(R.string.taboo_guessed to state.guessed, R.string.taboo_burned to state.burned).forEach { (title, words) ->
                Column(Modifier.weight(1f).fillMaxHeight().background(SurfaceDark, RoundedCornerShape(16.dp)).padding(18.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("${stringResource(title)}: ${words.size}", style = MaterialTheme.typography.titleMedium, color = Accent)
                    Text(words.joinToString(" · "), style = MaterialTheme.typography.titleMedium, color = TextPrimary, maxLines = 5, overflow = TextOverflow.Ellipsis)
                }
            }
        }
    }
}

internal fun roleName(role: WolvesState.Role): Int = when (role) {
    WolvesState.Role.WOLF -> R.string.wolves_role_wolf
    WolvesState.Role.SEER -> R.string.wolves_role_seer
    WolvesState.Role.GUARD -> R.string.wolves_role_guard
    WolvesState.Role.VILLAGER -> R.string.wolves_role_villager
}

private fun roleEmoji(role: WolvesState.Role): String = when (role) {
    WolvesState.Role.WOLF -> "🐺"
    WolvesState.Role.SEER -> "🔮"
    WolvesState.Role.GUARD -> "🛡️"
    WolvesState.Role.VILLAGER -> "🏡"
}

/** Quello che il narratore dice a ogni fase: la TV lo scrive e lo legge ad alta voce. */
internal fun wolvesStory(state: WolvesState, text: (Int, Array<Any>) -> String): String {
    fun say(id: Int, vararg values: Any) = text(id, arrayOf(*values))
    val victim = state.victim
    val role = victim?.role?.let { say(roleName(it)) }.orEmpty()
    // A partita finita i voti dicono se l'ultimo è uscito di giorno o di notte.
    val byVote = state.phase == WolvesState.Phase.VERDICT || state.seats.any { it.votes > 0 }
    val news = when {
        victim != null -> say(if (byVote) R.string.wolves_out else R.string.wolves_dawn_victim, victim.name, role)
        byVote -> say(R.string.wolves_tie)
        state.saved -> say(R.string.wolves_dawn_saved)
        else -> say(R.string.wolves_dawn_quiet)
    }
    return when (state.phase) {
        WolvesState.Phase.ROLES -> say(R.string.wolves_roles)
        WolvesState.Phase.NIGHT -> say(R.string.wolves_night)
        WolvesState.Phase.DAY -> "$news ${say(R.string.wolves_day)}"
        WolvesState.Phase.VOTE -> say(R.string.wolves_vote)
        WolvesState.Phase.VERDICT -> news
        WolvesState.Phase.OVER -> "$news ${say(if (state.villageWon == true) R.string.wolves_village_won else R.string.wolves_wolves_won)}"
    }
}

/** Il racconto, il tempo e gli abitanti: chi è fuori resta con il suo ruolo, gli altri si scoprono alla fine. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun WolvesContent(state: WolvesState) {
    val resources = androidx.compose.ui.platform.LocalContext.current.resources
    val story = wolvesStory(state) { id, values -> resources.getString(id, *values) }
    val over = state.phase == WolvesState.Phase.OVER
    val dark = state.phase == WolvesState.Phase.NIGHT
    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(
            Modifier.fillMaxWidth().background(if (over) Accent else if (dark) NightSky else SurfaceDark, Card).padding(22.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            Text(
                when (state.phase) {
                    WolvesState.Phase.ROLES -> "📱"
                    WolvesState.Phase.NIGHT -> "🌙"
                    WolvesState.Phase.DAY -> "🌅"
                    WolvesState.Phase.VOTE, WolvesState.Phase.VERDICT -> "🗳️"
                    WolvesState.Phase.OVER -> if (state.villageWon == true) "🏡" else "🐺"
                },
                style = MaterialTheme.typography.displaySmall,
            )
            Text(story, Modifier.weight(1f), style = if (story.length > 120) MaterialTheme.typography.titleMedium else MaterialTheme.typography.titleLarge, color = if (over) OnAccent else TextPrimary, maxLines = 6, overflow = TextOverflow.Ellipsis)
            if (!over) {
                val seconds = secondsLeft(state.deadlineMillis)
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("%d:%02d".format(seconds / 60, seconds % 60), style = MaterialTheme.typography.headlineLarge, color = if (seconds <= 10) Accent else TextPrimary)
                    if (state.phase in setOf(WolvesState.Phase.ROLES, WolvesState.Phase.NIGHT, WolvesState.Phase.VOTE)) {
                        Text(stringResource(R.string.wolves_acted, state.acted, state.living), style = MaterialTheme.typography.bodyMedium, color = TextSecondary)
                    }
                }
            }
        }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            state.seats.forEach { seat ->
                Row(
                    Modifier.alpha(if (seat.alive || over) 1f else 0.6f).background(SurfaceDark, RoundedCornerShape(12.dp)).padding(horizontal = 14.dp, vertical = 8.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically,
                ) {
                    seat.role?.let { Text(roleEmoji(it), style = MaterialTheme.typography.titleMedium) }
                    Text(
                        seat.name, style = MaterialTheme.typography.titleMedium, color = TextPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis,
                        textDecoration = if (seat.alive) null else TextDecoration.LineThrough,
                    )
                    if (seat.votes > 0) Text("${seat.votes}", style = MaterialTheme.typography.titleMedium, color = Accent)
                }
            }
        }
    }
}

private val NightSky = Color(0xFF14163A)

/** Colori e forme dei quattro tasti, gli stessi dei telefoni: chi non distingue i colori guarda la forma. */
private val Pads = listOf(
    Color(0xFFE53935) to "●",
    Color(0xFF1E88E5) to "▲",
    Color(0xFF43A047) to "■",
    Color(0xFFFDD835) to "★",
)

/** I quattro tasti che si accendono uno alla volta, ognuno con la sua nota, e chi è ancora in gioco. */
@Composable
internal fun SequenceContent(state: SequenceState) {
    var lit by remember { mutableIntStateOf(-1) }
    LaunchedEffect(state.showAtMillis) {
        lit = -1
        state.sequence.forEachIndexed { index, pad ->
            val at = state.showAtMillis + index * state.stepMillis
            val now = System.currentTimeMillis()
            // Chi arriva a metà non sente tutte insieme le note già passate.
            if (now > at + state.stepMillis) return@forEachIndexed
            delay(at - now)
            lit = pad
            Fanfare.note(pad)
            delay(state.stepMillis * 7 / 10)
            lit = -1
        }
    }
    val over = state.phase == SequenceState.Phase.OVER
    Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(24.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.fillMaxHeight().aspectRatio(1f), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Pads.withIndex().chunked(2).forEach { pair ->
                Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    pair.forEach { (index, pad) ->
                        val on = lit == index
                        Box(
                            Modifier.weight(1f).fillMaxHeight().alpha(if (on) 1f else 0.28f).background(if (on) pad.first else pad.first.copy(alpha = 0.7f), Card),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(pad.second, style = MaterialTheme.typography.displayLarge, color = Color.White)
                        }
                    }
                }
            }
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (over) {
                BigText(if (state.winners.isEmpty()) stringResource(R.string.sequence_nobody) else stringResource(R.string.sequence_winner, state.winners.joinToString(" · ")))
                if (state.winners.isNotEmpty()) Text(stringResource(R.string.sequence_reached, state.level), style = MaterialTheme.typography.titleLarge, color = TextPrimary)
            } else {
                Text(stringResource(R.string.sequence_level, state.level), style = MaterialTheme.typography.headlineMedium, color = Accent)
                val seconds = secondsLeft(if (state.phase == SequenceState.Phase.REPEAT) state.deadlineMillis else 0)
                Text(
                    when (state.phase) {
                        SequenceState.Phase.SHOW -> stringResource(if (state.level == 1 && lit < 0) R.string.sequence_ready else R.string.sequence_watch)
                        SequenceState.Phase.REPEAT -> stringResource(R.string.sequence_repeat)
                        else -> stringResource(R.string.sequence_ready)
                    },
                    style = MaterialTheme.typography.headlineSmall, color = TextPrimary, maxLines = 3, overflow = TextOverflow.Ellipsis,
                )
                if (state.phase == SequenceState.Phase.REPEAT) Text("$seconds", style = MaterialTheme.typography.displayMedium, color = if (seconds <= 3) Accent else TextPrimary)
            }
            if (!over) {
                val still = state.passed.map { "✓\u00a0$it" } + state.waiting
                if (still.isNotEmpty()) PeopleLine(R.string.sequence_in, still)
            }
            if (state.out.isNotEmpty()) PeopleLine(R.string.sequence_out, state.out)
        }
    }
}

@Composable
private fun PeopleLine(title: Int, names: List<String>) {
    Text(
        "${stringResource(title)}: ${names.joinToString(" · ")}",
        style = MaterialTheme.typography.titleMedium, color = TextSecondary, maxLines = 3, overflow = TextOverflow.Ellipsis,
    )
}
