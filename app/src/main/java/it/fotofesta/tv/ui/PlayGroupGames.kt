package it.fotofesta.tv.ui

import androidx.compose.foundation.background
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
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import it.fotofesta.tv.R
import it.fotofesta.tv.guests.PartyPlay
import kotlinx.coroutines.delay

// ---------------------------------------------------------------------------------------------
// Giochi di gruppo: chi è più probabile, nomi cose città, mimo, obbligo o verità
// ---------------------------------------------------------------------------------------------

/** Secondi che mancano a [deadline] (epoch ms), aggiornati da soli. */
@Composable
internal fun secondsLeft(deadline: Long): Int {
    fun now() = ((deadline - System.currentTimeMillis() + 999) / 1000).coerceAtLeast(0).toInt()
    val seconds by produceState(now(), deadline) {
        while (true) {
            value = now()
            if (value == 0) return@produceState
            delay(200)
        }
    }
    return seconds
}

/** La domanda in grande e quanti hanno votato; alla fine chi ha vinto e i voti di tutti. */
@Composable
internal fun LikelyContent(game: PartyPlay.State) {
    val total = game.votes.values.sum()
    if (!game.revealed) {
        Column(
            Modifier.fillMaxSize().background(SurfaceDark, RoundedCornerShape(20.dp)).padding(28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(20.dp, Alignment.CenterVertically),
        ) {
            Text(game.secret.orEmpty(), style = MaterialTheme.typography.displaySmall, color = TextPrimary, textAlign = TextAlign.Center, maxLines = 4, overflow = TextOverflow.Ellipsis)
            // Quanti, ma non per chi: vedere i voti farebbe cambiare idea.
            Text(quantityStringResource(R.plurals.poll_votes, total), style = MaterialTheme.typography.titleLarge, color = Accent)
        }
        return
    }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(game.secret.orEmpty(), style = MaterialTheme.typography.titleLarge, color = TextPrimary, maxLines = 2, overflow = TextOverflow.Ellipsis)
        val ranking = game.votes.entries.sortedByDescending { it.value }
        val best = ranking.filter { it.value == ranking.first().value }.joinToString(" · ") { it.key }
        BigText(
            when {
                ranking.isEmpty() -> stringResource(R.string.play_likely_none)
                ranking.count { it.value == ranking.first().value } > 1 -> stringResource(R.string.play_likely_tie, best)
                else -> stringResource(R.string.play_likely_winner, best)
            },
        )
        LazyColumn(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            items(ranking, key = { it.key }) { (name, votes) -> VoteBar(name, votes, votes.toFloat() / total.coerceAtLeast(1), Modifier.readable()) }
        }
    }
}

/** La lettera e il tempo, poi la tabella delle risposte: da contestare, e alla fine con i punti. */
@Composable
internal fun CitiesContent(game: PartyPlay.State) {
    if (!game.voting && !game.revealed) {
        val seconds = secondsLeft(game.deadlineMillis)
        Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(24.dp)) {
            Box(Modifier.weight(1f).fillMaxHeight().background(Accent, RoundedCornerShape(20.dp)), contentAlignment = Alignment.Center) {
                Text(game.secret.orEmpty(), style = MaterialTheme.typography.displayLarge.copy(fontSize = 170.sp, lineHeight = 190.sp), color = OnAccent)
            }
            Column(Modifier.weight(1f).fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("$seconds", style = MaterialTheme.typography.displayLarge, color = if (seconds <= 15) Accent else TextPrimary)
                game.categories.forEach { Text(it, style = MaterialTheme.typography.titleMedium, color = TextPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis) }
                Spacer(Modifier.weight(1f))
                Text(quantityStringResource(R.plurals.play_cities_sheets, game.sheets.size), style = MaterialTheme.typography.titleMedium, color = TextSecondary)
            }
        }
        return
    }
    if (game.sheets.isEmpty()) {
        PlayWaiting(stringResource(R.string.play_cities_nobody))
        return
    }
    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        val best = game.sheets.maxOf { it.points }
        val winners = game.sheets.filter { it.points == best && best > 0 }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            Text(game.secret.orEmpty(), style = MaterialTheme.typography.displaySmall, color = Accent)
            Text(
                when {
                    !game.revealed -> stringResource(R.string.play_cities_contest)
                    winners.size == 1 -> stringResource(R.string.play_cities_winner, winners[0].name)
                    winners.isEmpty() -> ""
                    else -> stringResource(R.string.play_likely_tie, winners.joinToString(" · ") { it.name })
                },
                style = MaterialTheme.typography.headlineSmall, color = if (game.revealed) Accent else TextPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis,
            )
        }
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Spacer(Modifier.weight(1.1f))
            game.categories.forEach { Text(it, Modifier.weight(1f), style = MaterialTheme.typography.titleSmall, color = TextSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis) }
            if (game.revealed) Spacer(Modifier.width(52.dp))
        }
        // Alla fine l'ordine cambia: la lista riparte dall'alto, dal migliore.
        key(game.revealed) {
            LazyColumn(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                itemsIndexed(game.sheets) { _, sheet ->
                    Row(
                        Modifier.fillMaxWidth().readable().background(SurfaceDark, RoundedCornerShape(12.dp)).padding(horizontal = 16.dp, vertical = 8.dp),
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(sheet.name, Modifier.weight(1.1f), style = MaterialTheme.typography.titleSmall, color = TextPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        sheet.answers.forEach { answer -> AnswerCell(answer, game.revealed, Modifier.weight(1f)) }
                        if (game.revealed) {
                            Text("${sheet.points}", Modifier.width(52.dp), style = MaterialTheme.typography.titleLarge, color = if (sheet.points == best) Accent else TextPrimary, textAlign = TextAlign.End)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun AnswerCell(answer: PartyPlay.Answer, points: Boolean, modifier: Modifier) {
    Column(modifier) {
        Text(
            answer.text ?: "—",
            style = MaterialTheme.typography.bodyMedium,
            color = if (answer.valid) TextPrimary else TextSecondary,
            textDecoration = if (answer.text != null && !answer.valid) TextDecoration.LineThrough else null,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        val note = when {
            points -> "${answer.points}"
            answer.contested > 0 -> "👎 ${answer.contested}"
            else -> ""
        }
        Text(note, style = MaterialTheme.typography.bodySmall, color = if (points && answer.points > 0) Accent else TextSecondary, maxLines = 1)
    }
}

/** Chi mima e quanto manca: la parola non si vede, è solo sul suo telefono. */
@Composable
internal fun MimeContent(game: PartyPlay.State) {
    val name = game.special?.name ?: "?"
    val count = quantityStringResource(R.plurals.play_mime_count, game.entries.size)
    if (!game.revealed) {
        val seconds = secondsLeft(game.deadlineMillis)
        Row(Modifier.fillMaxSize().background(SurfaceDark, RoundedCornerShape(20.dp)).padding(28.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("🎭", style = MaterialTheme.typography.displayMedium)
                Text(stringResource(R.string.play_mime_who), style = MaterialTheme.typography.titleLarge, color = TextSecondary)
                Text(name, style = MaterialTheme.typography.displaySmall, color = TextPrimary, maxLines = 2, overflow = TextOverflow.Ellipsis)
                Text(count, style = MaterialTheme.typography.titleMedium, color = Accent)
            }
            Text("$seconds", style = MaterialTheme.typography.displayLarge.copy(fontSize = 110.sp, lineHeight = 120.sp), color = if (seconds <= 10) Accent else TextPrimary)
        }
        return
    }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        BigText(if (game.entries.isEmpty()) stringResource(R.string.play_mime_none) else "$name: $count")
        game.secret?.let { Text(stringResource(R.string.play_mime_last, it), style = MaterialTheme.typography.titleMedium, color = TextSecondary) }
        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(game.entries, key = { it.id }) { entry ->
                Row(Modifier.fillMaxWidth().readable().background(SurfaceDark, RoundedCornerShape(14.dp)).padding(horizontal = 20.dp, vertical = 12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(entry.text.orEmpty(), Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, color = TextPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(entry.name ?: stringResource(R.string.play_mime_someone), style = MaterialTheme.typography.titleMedium, color = Accent, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
    }
}

/** Chi è di turno, poi la verità o l'obbligo che gli è toccato, il giudizio degli altri e com'è finita. */
@Composable
internal fun DareContent(game: PartyPlay.State) {
    val name = game.special?.name ?: "?"
    val dare = game.dare
    val done = game.revealed && game.passed == true
    Column(
        Modifier.fillMaxSize().background(if (done) Accent else SurfaceDark, RoundedCornerShape(20.dp)).padding(28.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(14.dp, Alignment.CenterVertically),
    ) {
        val main: Color = if (done) OnAccent else TextPrimary
        if (dare == null) {
            Text("🎲", style = MaterialTheme.typography.displayMedium)
            Text(stringResource(R.string.play_dare_choose, name), style = MaterialTheme.typography.displaySmall, color = main, textAlign = TextAlign.Center, maxLines = 3, overflow = TextOverflow.Ellipsis)
            return@Column
        }
        Text(
            "$name · ${stringResource(if (dare) R.string.play_dare_dare else R.string.play_dare_truth)}",
            style = MaterialTheme.typography.titleLarge, color = if (done) OnAccent else Accent, maxLines = 1, overflow = TextOverflow.Ellipsis,
        )
        Text(game.secret.orEmpty(), style = MaterialTheme.typography.headlineMedium, color = main, textAlign = TextAlign.Center, maxLines = 4, overflow = TextOverflow.Ellipsis)
        when (game.passed) {
            null -> {
                Text("👍 ${game.ayes}     👎 ${game.noes}", style = MaterialTheme.typography.headlineSmall, color = main)
                Text(stringResource(R.string.play_dare_judge), style = MaterialTheme.typography.bodyLarge, color = TextSecondary)
            }
            else -> Text(
                stringResource(if (done) R.string.play_dare_passed else R.string.play_dare_failed, name),
                style = MaterialTheme.typography.headlineSmall, color = main, textAlign = TextAlign.Center, maxLines = 2, overflow = TextOverflow.Ellipsis,
            )
        }
    }
}
