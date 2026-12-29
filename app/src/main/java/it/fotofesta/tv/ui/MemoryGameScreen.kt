package it.fotofesta.tv.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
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
import it.fotofesta.tv.model.FitMode
import it.fotofesta.tv.model.MemoryCard
import it.fotofesta.tv.model.PhotoItem
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@Composable
fun MemoryGameScreen(photos: List<PhotoItem>, onBack: () -> Unit) {
    if (photos.size < MIN_GAME_PHOTOS) {
        NotEnoughPhotos(stringResource(R.string.memory_title), onBack)
        return
    }
    var round by remember { mutableIntStateOf(0) }
    var cards by remember(round, photos) {
        val chosen = photos.shuffled().take(4)
        mutableStateOf((chosen + chosen).mapIndexed { index, photo -> MemoryCard(index, photo) }.shuffled())
    }
    var moves by remember(round, photos) { mutableIntStateOf(0) }
    var pendingCheck by remember { mutableStateOf<Job?>(null) }
    val scope = rememberCoroutineScope()
    val complete = cards.all { it.matched }

    fun newGame() {
        pendingCheck?.cancel()
        pendingCheck = null
        round++
    }

    Column(Modifier.fillMaxSize().stage().padding(horizontal = 48.dp, vertical = 27.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(Modifier.fillMaxWidth()) {
            SectionTitle(
                stringResource(R.string.memory_kicker, moves),
                if (complete) stringResource(R.string.memory_complete, moves) else stringResource(R.string.memory_find_pairs),
                modifier = Modifier.weight(1f),
            )
            Spacer(Modifier.width(16.dp))
            TvButton(stringResource(R.string.memory_new_game), ::newGame, icon = Icons.Rounded.Refresh)
            Spacer(Modifier.padding(6.dp))
            TvButton(stringResource(R.string.action_back), onBack, icon = Icons.AutoMirrored.Rounded.ArrowBack)
        }
        LazyVerticalGrid(
            columns = GridCells.Fixed(4),
            modifier = Modifier.weight(1f),
            // Spazio per la carta scelta, che si ingrandisce: l'elenco la taglierebbe.
            contentPadding = PaddingValues(vertical = 10.dp),
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            itemsIndexed(cards, key = { _, card -> card.key }) { index, card ->
                val cardDescription = when {
                    card.matched -> stringResource(R.string.memory_card_matched, card.photo.title)
                    card.revealed -> card.photo.title
                    else -> stringResource(R.string.memory_card_covered, index + 1)
                }
                FocusSurface(
                    onClick = click@{
                        if (pendingCheck != null || card.revealed || card.matched) return@click
                        val now = cards.toMutableList().also { it[index] = card.copy(revealed = true) }
                        cards = now
                        val open = now.withIndex().filter { it.value.revealed && !it.value.matched }
                        if (open.size == 2) {
                            moves++
                            val same = open[0].value.photo.id == open[1].value.photo.id
                            pendingCheck = scope.launch {
                                delay(if (same) 450 else 900)
                                cards = cards.mapIndexed { cardIndex, value ->
                                    if (cardIndex == open[0].index || cardIndex == open[1].index) {
                                        if (same) value.copy(matched = true) else value.copy(revealed = false)
                                    } else value
                                }
                                pendingCheck = null
                            }
                        }
                    },
                    modifier = Modifier.aspectRatio(1.45f)
                        .then(if (index == 0) Modifier.initialFocus(round) else Modifier)
                        .semantics { contentDescription = cardDescription },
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
        }
    }
}
