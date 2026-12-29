package it.fotofesta.tv.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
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
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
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
    Column(Modifier.fillMaxSize().stage().padding(horizontal = 48.dp, vertical = 36.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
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
            Column(Modifier.width(372.dp).fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                if (drawn.isNotEmpty()) LastNumber(drawn, calls, Modifier.weight(1f))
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

/** I novanta numeri, dieci per riga come sul tabellone di cartone: accesi quelli usciti, l'ultimo del colore della sua pallina. */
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
                        Modifier.weight(1f).fillMaxHeight().background(if (number == last) ballLight(drawn.lastIndex) else if (hit) AccentFill else SurfaceDark, Corners.Tiny),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            "$number",
                            style = MaterialTheme.typography.titleMedium,
                            fontWeight = if (hit) FontWeight.Black else FontWeight.Medium,
                            color = if (number == last) OnLight else if (hit) OnAccent else TextSecondary,
                        )
                    }
                }
            }
        }
    }
}

/**
 * L'ultimo numero: la pallina appena pescata e, grande quanto ci sta, come si chiama (smorfia, bingo o la
 * descrizione di chi organizza), da leggere dal divano. Un nome in napoletano ha sotto la traduzione. In
 * fondo, le palline di prima.
 */
@Composable
private fun LastNumber(drawn: List<Int>, calls: TombolaCalls.Settings, modifier: Modifier = Modifier) {
    val number = drawn.last()
    val light = ballLight(drawn.lastIndex)
    val call = TombolaCalls.call(number, calls, stringResource(R.string.tombola_calls), stringResource(R.string.tombola_meanings))
    val name = call.name
    val reduced = LocalReducedMotion.current
    val pop = remember(number) { Animatable(if (reduced) 1f else .5f) }
    LaunchedEffect(number) { pop.animateTo(1f, spring(dampingRatio = .45f, stiffness = 320f)) }
    Column(
        modifier.fillMaxWidth().background(NUMBER_BOX, Corners.Large).padding(horizontal = 16.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            val ball = minOf(maxHeight, MAX_BALL)
            Row(
                Modifier.fillMaxSize(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(18.dp, if (name == null) Alignment.CenterHorizontally else Alignment.Start),
            ) {
                Ball(
                    number, light, ball,
                    Modifier.graphicsLayer {
                        scaleX = pop.value
                        scaleY = pop.value
                    }.drawBehind { drawCircle(Brush.radialGradient(listOf(light.copy(alpha = .5f), light.copy(alpha = 0f)), radius = size.width * .72f), size.width * .72f) },
                )
                if (name != null) {
                    Column(Modifier.weight(1f).fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically)) {
                        FittedTitle(name, Modifier.weight(1f, fill = false))
                        call.meaning?.let {
                            Text(it, style = MaterialTheme.typography.headlineSmall.copy(fontSize = 20.sp, lineHeight = 24.sp), color = light, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        }
                    }
                }
            }
        }
        if (drawn.size > 1) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp, if (name == null) Alignment.CenterHorizontally else Alignment.Start)) {
                for (index in drawn.lastIndex - 1 downTo maxOf(0, drawn.lastIndex - BEFORE)) Ball(drawn[index], ballLight(index), 34.dp)
            }
        }
    }
}

/** Pallina della tombola: colorata, con il numero scuro sul tondo chiaro. Il numero segue la pallina, non i caratteri di sistema. */
@Composable
private fun Ball(number: Int, light: Color, size: Dp, modifier: Modifier = Modifier) {
    Box(
        modifier.size(size).drawBehind {
            val r = this.size.minDimension / 2
            drawCircle(
                Brush.radialGradient(
                    0f to lerp(light, Color.White, .45f), .55f to light, 1f to lerp(light, Color.Black, .3f),
                    center = Offset(r * .7f, r * .5f), radius = r * 1.7f,
                ),
            )
            drawCircle(TextPrimary, r * .76f)
        },
        contentAlignment = Alignment.Center,
    ) {
        val text = with(LocalDensity.current) { (size * .45f).toSp() }
        Text("$number", style = MaterialTheme.typography.displayLarge.copy(fontSize = text, lineHeight = text), color = OnFocus, maxLines = 1, softWrap = false)
    }
}

/** Il colore della pallina uscita per [index]-esima: cambia a ogni numero. Senza l'azzurro, che sul tabellone è di quelle già uscite. */
private fun ballLight(index: Int): Color = BALLS[index.mod(BALLS.size)]

/**
 * [text] nel carattere dei titoli, nella misura più grande che sta nello spazio senza spezzare le parole.
 * L'articolo ("’A Maronna") resta con la sua parola, se così la scritta è comunque grande.
 */
@Composable
private fun FittedTitle(text: String, modifier: Modifier = Modifier) {
    val measurer = rememberTextMeasurer()
    val base = MaterialTheme.typography.displayLarge
    BoxWithConstraints(modifier, contentAlignment = Alignment.CenterStart) {
        val width = constraints.maxWidth
        val height = constraints.maxHeight
        val (shown, style) = remember(text, width, height, base, measurer) {
            fun fits(candidate: String, style: TextStyle) =
                candidate.split(' ').all { measurer.measure(it, style, softWrap = false).size.width <= width } &&
                    measurer.measure(candidate, style, constraints = Constraints(maxWidth = width)).size.height <= height
            val styles = NAME_SIZES.map { base.copy(fontSize = it.sp, lineHeight = (it * 1.18f).sp) }
            val tied = text.replace(ARTICLE, "$1\u00A0")
            styles.filter { it.fontSize.value >= TIED_FROM }.firstOrNull { fits(tied, it) }?.let { tied to it }
                ?: (text to (styles.firstOrNull { fits(text, it) } ?: styles.last()))
        }
        Text(shown, style = style, color = TextPrimary, overflow = TextOverflow.Ellipsis)
    }
}

/** I cinque premi: quelli presi con chi li ha vinti, quello in palio in evidenza. */
@Composable
private fun Prizes(tombola: PartyTombola.State) {
    Column(Modifier.fillMaxWidth().background(SurfaceDark, Corners.Medium).padding(horizontal = 14.dp, vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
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
private const val BEFORE = 6
private val MAX_BALL = 132.dp
/** Antracite come il riquadro sui telefoni: le palline sono la cosa più luminosa. */
private val NUMBER_BOX = Color(0xFF20253A)
private val BALLS = listOf(Lights.Amber, Lights.Rose, Lights.Mint, Lights.Lilac)
private val NAME_SIZES = listOf(40, 37, 34, 31, 28, 26, 24, 22, 20, 18, 16)
private const val TIED_FROM = 28f
private val ARTICLE = Regex("^(\\S{1,2}) ")
private const val AUTO_MS = 6_000L
private const val AUTO_AFTER_WIN_MS = 12_000L
