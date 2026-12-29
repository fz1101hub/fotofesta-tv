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
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Extension
import androidx.compose.material.icons.rounded.Groups
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import it.fotofesta.tv.R
import it.fotofesta.tv.media.Fanfare
import it.fotofesta.tv.model.FitMode
import it.fotofesta.tv.model.MemoryCard
import it.fotofesta.tv.model.MemoryGame
import it.fotofesta.tv.model.MemoryLevel
import it.fotofesta.tv.model.PhotoItem
import kotlinx.coroutines.delay

/** "Trova la coppia", in tre livelli; tutti insieme o due squadre che si passano il telecomando. */
@Composable
fun MemoryGameScreen(photos: List<PhotoItem>, onBack: () -> Unit) {
    if (photos.size < MIN_GAME_PHOTOS) {
        NotEnoughPhotos(stringResource(R.string.memory_title), onBack)
        return
    }
    var level by remember { mutableStateOf(MemoryLevel.EASY) }
    var teams by remember { mutableStateOf(false) }
    // La partita tiene le sue carte anche se intanto arrivano foto nuove dagli invitati.
    var game by remember { mutableStateOf(MemoryGame.deal(photos, level, teams)) }
    // Il fuoco torna sulla prima carta solo con "Nuova partita": cambiando livello resta sul pulsante.
    var started by remember { mutableIntStateOf(0) }

    fun deal() {
        game = MemoryGame.deal(photos, level, teams)
    }

    LaunchedEffect(game.open) {
        if (game.open.size != 2) return@LaunchedEffect
        delay(if (game.pair) 450 else 900)
        game = game.settle()
        if (game.complete) Fanfare.play()
    }

    Column(Modifier.fillMaxSize().stage().padding(horizontal = 48.dp, vertical = 27.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
        Row(Modifier.fillMaxWidth()) {
            val names = listOf("A", "B").map { stringResource(R.string.taboo_side, it) }
            val leader = game.leader
            SectionTitle(
                if (teams) names.indices.joinToString(" · ") { "${names[it]}: ${game.scores[it]}" } else stringResource(R.string.memory_kicker, game.moves),
                when {
                    !teams -> if (game.complete) stringResource(R.string.memory_complete, game.moves) else stringResource(R.string.memory_find_pairs)
                    !game.complete -> stringResource(R.string.memory_turn, names[game.turn])
                    leader != null -> stringResource(R.string.teams_winner, names[leader])
                    else -> stringResource(R.string.teams_tie, names.joinToString(" · "))
                },
                modifier = Modifier.weight(1f),
            )
            Spacer(Modifier.width(16.dp))
            if (game.fresh) {
                val levels = MemoryGame.levels(photos.size)
                if (levels.size > 1) {
                    TvButton(
                        stringResource(R.string.memory_level, stringResource(level.labelRes)),
                        {
                            level = levels[(levels.indexOf(level) + 1) % levels.size]
                            deal()
                        },
                        icon = Icons.Rounded.Extension,
                    )
                    Spacer(Modifier.width(12.dp))
                }
                TvButton(
                    stringResource(if (teams) R.string.memory_solo else R.string.memory_teams),
                    {
                        teams = !teams
                        deal()
                    },
                    icon = Icons.Rounded.Groups,
                )
            } else {
                TvButton(
                    stringResource(R.string.memory_new_game),
                    {
                        deal()
                        started++
                    },
                    icon = Icons.Rounded.Refresh,
                )
            }
            Spacer(Modifier.width(12.dp))
            TvButton(stringResource(R.string.action_back), onBack, icon = Icons.AutoMirrored.Rounded.ArrowBack)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            game.cards.chunked(game.columns).forEach { row ->
                Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    row.forEach { card ->
                        Card(card, { game = game.reveal(card.key) }, Modifier.weight(1f).fillMaxHeight().then(if (card.key == 0) Modifier.initialFocus(started) else Modifier))
                    }
                    // Con poche foto l'ultima riga è più corta: le carte restano tutte della stessa misura.
                    repeat(game.columns - row.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
    }
}

@Composable
private fun Card(card: MemoryCard, onClick: () -> Unit, modifier: Modifier) {
    val description = when {
        card.matched -> stringResource(R.string.memory_card_matched, card.photo.title)
        card.revealed -> card.photo.title
        else -> stringResource(R.string.memory_card_covered, card.key + 1)
    }
    FocusSurface(
        onClick = onClick,
        modifier = modifier.semantics { contentDescription = description },
        shape = Corners.Medium,
        color = SurfaceDark,
        focusScale = 1.05f,
    ) { focused ->
        // Con il fuoco la carta ha una cornice bianca.
        Box(Modifier.fillMaxSize().padding(if (focused) 5.dp else 0.dp)) {
            if (card.revealed || card.matched) {
                PhotoContent(card.photo, FitMode.CROP, Modifier.fillMaxSize().clip(Corners.Small), contentDescription = null)
            } else {
                Box(
                    Modifier.fillMaxSize().clip(Corners.Small).background(Brush.linearGradient(listOf(AccentFill, Color(0xFF234A73)))),
                    contentAlignment = Alignment.Center,
                ) { Text("?", style = MaterialTheme.typography.displayLarge, color = OnAccent) }
            }
        }
    }
}

private val MemoryLevel.labelRes: Int
    get() = when (this) {
        MemoryLevel.EASY -> R.string.puzzle_level_easy
        MemoryLevel.MEDIUM -> R.string.puzzle_level_medium
        MemoryLevel.HARD -> R.string.puzzle_level_hard
    }
