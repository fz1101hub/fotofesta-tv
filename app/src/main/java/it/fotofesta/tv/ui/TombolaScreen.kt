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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Casino
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.RecordVoiceOver
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import it.fotofesta.tv.R
import it.fotofesta.tv.guests.PartyTombola
import it.fotofesta.tv.guests.TombolaCalls
import kotlinx.coroutines.delay

/** Nome del premio nella lingua dell'app. */
internal fun prizeName(prize: PartyTombola.Prize): Int = when (prize) {
    PartyTombola.Prize.AMBO -> R.string.tombola_prize_ambo
    PartyTombola.Prize.TERNO -> R.string.tombola_prize_terno
    PartyTombola.Prize.QUATERNA -> R.string.tombola_prize_quaterna
    PartyTombola.Prize.CINQUINA -> R.string.tombola_prize_cinquina
    PartyTombola.Prize.TOMBOLA -> R.string.tombola_prize_tombola
}

/** Tombola: il tabellone da 1 a 90, l'ultimo numero in grande e i premi con chi li ha vinti. */
@Composable
fun TombolaScreen(
    partyActive: Boolean,
    tombola: PartyTombola.State?,
    voice: Boolean,
    url: String?,
    onStart: () -> Unit,
    onDraw: () -> Unit,
    onVoice: () -> Unit,
    onBack: () -> Unit,
    calls: TombolaCalls.Settings = TombolaCalls.Settings(),
    onCalls: () -> Unit = {},
) {
    var auto by remember { mutableStateOf(false) }
    var restarting by remember { mutableStateOf(false) }
    val drawn = tombola?.drawn.orEmpty()
    val finished = tombola?.finished == true
    val ready = tombola != null && tombola.cards > 0
    if (auto && ready && !finished) {
        LaunchedEffect(drawn.size) {
            // Dopo una vincita c'è il tempo di festeggiare.
            delay(if (tombola?.wins?.lastOrNull()?.number == drawn.lastOrNull() && drawn.isNotEmpty()) AUTO_AFTER_WIN_MS else AUTO_MS)
            onDraw()
        }
    }
    LaunchedEffect(finished) { if (finished) auto = false }
    LaunchedEffect(restarting) {
        if (restarting) {
            delay(4_000)
            restarting = false
        }
    }
    Column(Modifier.fillMaxSize().background(Background).padding(horizontal = 48.dp, vertical = 36.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        Row(Modifier.fillMaxWidth()) {
            SectionTitle(
                stringResource(R.string.party_games_kicker),
                stringResource(R.string.play_title_tombola),
                when {
                    !partyActive -> stringResource(R.string.games_poll_unavailable)
                    tombola == null -> stringResource(R.string.play_body_tombola)
                    finished -> stringResource(R.string.tombola_over)
                    drawn.isEmpty() -> stringResource(R.string.tombola_in_play, tombola.players, tombola.cards)
                    else -> stringResource(R.string.tombola_drawn, drawn.size) + "  ·  " + stringResource(R.string.tombola_in_play, tombola.players, tombola.cards)
                },
                modifier = Modifier.weight(1f),
            )
            Spacer(Modifier.width(16.dp))
            // Anche senza festa: le descrizioni si preparano prima.
            TvButton(stringResource(R.string.tombola_calls_button), onCalls, icon = Icons.Rounded.Edit)
            Spacer(Modifier.width(12.dp))
            TvButton(stringResource(R.string.action_back), onBack, modifier = if (!partyActive) Modifier.initialFocus() else Modifier, icon = Icons.AutoMirrored.Rounded.ArrowBack)
        }
        if (!partyActive) return@Column
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(24.dp)) {
            Box(Modifier.weight(1f).fillMaxHeight()) {
                when {
                    tombola == null -> PlayWaiting(stringResource(R.string.tombola_intro))
                    !ready -> PlayWaiting(stringResource(R.string.tombola_empty))
                    else -> TombolaBoard(drawn)
                }
            }
            Column(Modifier.width(290.dp).fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                drawn.lastOrNull()?.let { LastNumber(it, drawn.dropLast(1).takeLast(4).asReversed(), calls) }
                if (drawn.isEmpty() && url != null) QrPanel(url, Modifier.fillMaxWidth(), text = stringResource(R.string.tombola_scan))
                else if (tombola != null) Prizes(tombola)
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            when {
                tombola == null -> TvButton(stringResource(R.string.tombola_start), onStart, modifier = Modifier.initialFocus("inizio"), icon = Icons.Rounded.Casino, selected = true)
                finished -> TvButton(stringResource(R.string.tombola_again), onStart, modifier = Modifier.initialFocus("fine"), icon = Icons.Rounded.Refresh, selected = true)
                else -> {
                    TvButton(stringResource(R.string.tombola_draw), onDraw, modifier = Modifier.initialFocus("gioco"), icon = Icons.Rounded.Casino, selected = true)
                    TvButton(stringResource(if (auto) R.string.tombola_auto_stop else R.string.tombola_auto), { auto = !auto }, icon = if (auto) Icons.Rounded.Pause else Icons.Rounded.PlayArrow, enabled = ready)
                }
            }
            if (tombola != null) TvButton(stringResource(R.string.tombola_voice), onVoice, icon = Icons.Rounded.RecordVoiceOver, selected = voice)
            if (drawn.isNotEmpty() && !finished) {
                TvButton(
                    stringResource(if (restarting) R.string.tombola_restart_confirm else R.string.tombola_restart),
                    {
                        if (restarting) {
                            auto = false
                            restarting = false
                            onStart()
                        } else {
                            restarting = true
                        }
                    },
                    icon = Icons.Rounded.Refresh,
                    ghost = true,
                )
            }
        }
    }
}

/** I novanta numeri, dieci per riga come sul tabellone di cartone: accesi quelli usciti, in evidenza l'ultimo. */
@Composable
private fun TombolaBoard(drawn: List<Int>) {
    val out = remember(drawn) { drawn.toSet() }
    val last = drawn.lastOrNull()
    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(5.dp)) {
        (1..PartyTombola.NUMBERS).chunked(BOARD_COLUMNS).forEach { row ->
            Row(Modifier.weight(1f).fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                row.forEach { number ->
                    val hit = number in out
                    Box(
                        Modifier.weight(1f).fillMaxHeight().background(if (number == last) FocusWhite else if (hit) Accent else SurfaceDark, RoundedCornerShape(8.dp)),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            "$number",
                            style = MaterialTheme.typography.titleMedium,
                            fontWeight = if (hit) FontWeight.Black else FontWeight.Medium,
                            color = if (number == last) OnFocus else if (hit) OnAccent else TextSecondary,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun LastNumber(number: Int, before: List<Int>, calls: TombolaCalls.Settings) {
    val tradition = stringResource(R.string.tombola_calls)
    Column(
        Modifier.fillMaxWidth().background(Accent, RoundedCornerShape(20.dp)).padding(horizontal = 16.dp, vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text("$number", style = MaterialTheme.typography.displayLarge, fontSize = 88.sp, lineHeight = 92.sp, fontWeight = FontWeight.Black, color = OnAccent)
        TombolaCalls.call(number, calls, tradition).name?.let {
            Text(it, style = MaterialTheme.typography.titleMedium, color = OnAccent, textAlign = TextAlign.Center, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        if (before.isNotEmpty()) Text(before.joinToString("  ·  "), style = MaterialTheme.typography.bodyMedium, color = OnAccent)
    }
}

/** I cinque premi: quelli presi con chi li ha vinti, quello in palio in evidenza. */
@Composable
private fun Prizes(tombola: PartyTombola.State) {
    Column(Modifier.fillMaxWidth().background(SurfaceDark, RoundedCornerShape(16.dp)).padding(horizontal = 14.dp, vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
        PartyTombola.Prize.entries.forEach { prize ->
            val win = tombola.wins.firstOrNull { it.prize == prize }
            val color: Color = when {
                win != null -> TextPrimary
                prize == tombola.next -> Accent
                else -> TextSecondary
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                // Il nome del premio si legge sempre intero; se i vincitori sono tanti si accorciano loro.
                Text(stringResource(prizeName(prize)), style = MaterialTheme.typography.titleSmall, color = color, maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (win != null) {
                    Text(
                        win.names.joinToString(" · "),
                        Modifier.weight(1f),
                        style = MaterialTheme.typography.bodyMedium,
                        color = Accent,
                        textAlign = TextAlign.End,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                } else if (prize == tombola.next) {
                    Spacer(Modifier.weight(1f))
                    Icon(Icons.Rounded.Casino, contentDescription = null, tint = Accent, modifier = Modifier.size(18.dp))
                }
            }
        }
    }
}

private const val BOARD_COLUMNS = 10
private const val AUTO_MS = 6_000L
private const val AUTO_AFTER_WIN_MS = 12_000L
