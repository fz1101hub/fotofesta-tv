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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import it.fotofesta.tv.R
import it.fotofesta.tv.guests.PastParty
import it.fotofesta.tv.model.FitMode
import it.fotofesta.tv.model.PhotoItem
import it.fotofesta.tv.model.PhotoRef
import it.fotofesta.tv.model.SourceType
import kotlinx.coroutines.delay
import java.text.DateFormat
import java.util.Date
import java.util.Locale

/** Nome della festa, o la sua data se non ne aveva uno. */
@Composable
internal fun partyTitle(party: PastParty): String = party.name.ifBlank { stringResource(R.string.history_untitled, partyDate(party)) }

// Il giorno in cui è cominciata: una festa finita alle due di notte è della sera prima.
private fun partyDate(party: PastParty): String =
    DateFormat.getDateInstance(DateFormat.LONG, Locale.getDefault()).format(Date(party.startedAtMillis.takeIf { it > 0 } ?: party.endedAtMillis))

/** Foto di una festa passata come elementi dello slideshow. */
internal fun PastParty.toPhotoItems(): List<PhotoItem> = photos.map { photo ->
    PhotoItem(
        id = "past:$id:${photo.file.name}",
        title = photo.sender.orEmpty(),
        ref = PhotoRef.LocalFile(photo.file.absolutePath),
        source = SourceType.PAST_PARTY,
        sender = photo.sender,
        receivedAtMillis = photo.receivedAtMillis,
    )
}

/** Feste passate rimaste sulla TV, dalla più recente. */
@Composable
fun HistoryScreen(parties: List<PastParty>, enabled: Boolean, onOpen: (PastParty) -> Unit, onBack: () -> Unit) {
    Column(Modifier.fillMaxSize().background(Background).padding(horizontal = 48.dp, vertical = 36.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
        Row(Modifier.fillMaxWidth()) {
            SectionTitle(
                stringResource(R.string.history_kicker),
                stringResource(R.string.history_title),
                stringResource(if (parties.isNotEmpty()) R.string.history_body else if (enabled) R.string.history_empty else R.string.history_off),
                modifier = Modifier.weight(1f),
            )
            Spacer(Modifier.width(16.dp))
            TvButton(
                stringResource(R.string.action_back),
                onBack,
                modifier = if (parties.isEmpty()) Modifier.initialFocus() else Modifier,
                icon = Icons.AutoMirrored.Rounded.ArrowBack,
            )
        }
        LazyVerticalGrid(
            GridCells.Fixed(3),
            horizontalArrangement = Arrangement.spacedBy(18.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
            contentPadding = PaddingValues(10.dp),
        ) {
            itemsIndexed(parties, key = { _, party -> party.id }) { index, party ->
                FocusSurface(
                    onClick = { onOpen(party) },
                    modifier = if (index == 0) Modifier.initialFocus() else Modifier,
                    shape = RoundedCornerShape(16.dp),
                    color = SurfaceDark,
                    focusScale = 1.03f,
                ) { focused ->
                    Column {
                        Box(Modifier.fillMaxWidth().aspectRatio(16f / 9f).background(SurfaceRaised)) {
                            party.cover?.let { cover ->
                                val item = remember(party) { party.toPhotoItems()[party.photos.indexOf(cover)] }
                                PhotoContent(item, FitMode.CROP, Modifier.fillMaxSize(), contentDescription = null, placeholder = false)
                            }
                        }
                        Column(Modifier.padding(horizontal = 16.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(partyTitle(party), style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(
                                partyCounts(party),
                                style = MaterialTheme.typography.bodySmall,
                                color = if (focused) OnFocusSecondary else TextSecondary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun partyCounts(party: PastParty): String = listOfNotNull(
    quantityStringResource(R.plurals.awards_photo_count, party.photos.size),
    party.messages.size.takeIf { it > 0 }?.let { quantityStringResource(R.plurals.guestbook_count, it) },
).joinToString(" · ")

/** Una festa passata: slideshow delle sue foto, classifiche e dediche. */
@Composable
fun PastPartyScreen(party: PastParty, onPlay: () -> Unit, onDelete: () -> Unit, onBack: () -> Unit) {
    // Come per la fine della festa: la prima pressione arma, la seconda cancella.
    var armed by remember { mutableStateOf(false) }
    LaunchedEffect(armed) {
        if (armed) {
            delay(4_000)
            armed = false
        }
    }
    Column(Modifier.fillMaxSize().background(Background).padding(horizontal = 48.dp, vertical = 36.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
        SectionTitle(partyDate(party), partyTitle(party), partyCounts(party))
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            if (party.photos.isNotEmpty()) {
                TvButton(stringResource(R.string.history_play), onPlay, modifier = Modifier.initialFocus(), icon = Icons.Rounded.PlayArrow)
            }
            TvButton(
                stringResource(R.string.action_back),
                onBack,
                modifier = if (party.photos.isEmpty()) Modifier.initialFocus() else Modifier,
                icon = Icons.AutoMirrored.Rounded.ArrowBack,
            )
            TvButton(
                stringResource(if (armed) R.string.history_delete_confirm else R.string.history_delete),
                { if (armed) onDelete() else armed = true },
                icon = Icons.Rounded.Delete,
                selected = armed,
                ghost = !armed,
            )
        }
        Row(Modifier.fillMaxWidth().weight(1f), horizontalArrangement = Arrangement.spacedBy(28.dp)) {
            val tables = listOf(
                R.string.history_photographers to party.photographers,
                R.string.history_quiz to party.quiz,
                R.string.history_coins to party.coins,
            ).filter { it.second.isNotEmpty() }
            if (tables.isNotEmpty()) {
                LazyColumn(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(12.dp), contentPadding = PaddingValues(4.dp)) {
                    items(tables) { (title, ranks) -> RankCard(stringResource(title), ranks) }
                }
            }
            if (party.messages.isNotEmpty()) {
                LazyColumn(Modifier.weight(1.3f), verticalArrangement = Arrangement.spacedBy(12.dp), contentPadding = PaddingValues(4.dp)) {
                    items(party.messages) { message ->
                        Column(
                            Modifier.fillMaxWidth().readable().background(SurfaceDark, RoundedCornerShape(14.dp)).padding(horizontal = 20.dp, vertical = 14.dp),
                            verticalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            Kicker(message.name ?: stringResource(R.string.guestbook_anonymous))
                            Text(message.text, style = MaterialTheme.typography.titleMedium, color = TextPrimary)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun RankCard(title: String, ranks: List<PastParty.Rank>) {
    Column(
        Modifier.fillMaxWidth().readable().clip(RoundedCornerShape(14.dp)).background(SurfaceDark).padding(horizontal = 20.dp, vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Kicker(title)
        ranks.take(5).forEachIndexed { index, rank ->
            Row(Modifier.fillMaxWidth()) {
                Text(
                    "${index + 1}. ${rank.name}",
                    Modifier.weight(1f),
                    style = MaterialTheme.typography.bodyLarge,
                    color = TextPrimary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(rank.points.toString(), style = MaterialTheme.typography.bodyLarge, color = TextSecondary)
            }
        }
    }
}
