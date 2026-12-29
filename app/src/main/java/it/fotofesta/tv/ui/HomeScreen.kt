package it.fotofesta.tv.ui

import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CardGiftcard
import androidx.compose.material.icons.rounded.Cloud
import androidx.compose.material.icons.rounded.FolderOpen
import androidx.compose.material.icons.rounded.Groups
import androidx.compose.material.icons.rounded.Image
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.SportsEsports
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import it.fotofesta.tv.R
import it.fotofesta.tv.model.AppState
import it.fotofesta.tv.model.FitMode
import it.fotofesta.tv.model.PhotoItem
import it.fotofesta.tv.model.SourceType
import kotlinx.coroutines.delay

private const val BACKDROP_INTERVAL_MS = 6_000L
private const val BACKDROP_PHOTOS = 12

/**
 * Home: le foto della raccolta in uso appese al filo delle lampadine, con "Avvia slideshow" già a fuoco
 * e "Avvia la festa" accanto; sotto, la riga delle sorgenti (quella in uso segnata "In uso"), Giochi e Impostazioni.
 */
@Composable
fun HomeScreen(
    state: AppState,
    showGoogle: Boolean,
    onGoogle: () -> Unit,
    onGuests: () -> Unit,
    onUsb: () -> Unit,
    onDemo: () -> Unit,
    onPlay: () -> Unit,
    onStartParty: () -> Unit,
    onSettings: () -> Unit,
    onGames: () -> Unit,
    onCalendar: () -> Unit = {},
) {
    val collection = state.collection
    val inUse = stringResource(R.string.home_in_use)
    Box(Modifier.fillMaxSize().stage()) {
        PhotoLine(state)
        Row(Modifier.padding(start = 48.dp, top = 48.dp), verticalAlignment = Alignment.CenterVertically) {
            BrandMark()
            Spacer(Modifier.width(18.dp))
            ClockText()
        }

        // Ancorato in basso, sopra le schede: un titolo su due righe cresce verso l'alto.
        Column(
            Modifier.align(Alignment.BottomStart).padding(start = 48.dp, bottom = 198.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (state.guests.active) {
                PartyChip(quantityStringResource(R.plurals.home_party_chip, state.guests.shown))
            } else {
                Kicker(stringResource(R.string.home_collection_kicker))
            }
            Text(
                collection.title,
                Modifier.width(HERO_WIDTH),
                style = heroStyle(collection.title),
                color = TextPrimary,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                collectionDetail(state),
                Modifier.width(HERO_WIDTH),
                style = MaterialTheme.typography.bodyLarge,
                color = TextSecondary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Row(Modifier.padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                TvButton(
                    stringResource(R.string.action_start_slideshow),
                    onPlay,
                    modifier = Modifier.initialFocus(),
                    icon = Icons.Rounded.PlayArrow,
                    selected = true,
                )
                TvButton(
                    stringResource(if (state.guests.active) R.string.home_party_running else R.string.home_start_party),
                    if (state.guests.active) onGuests else onStartParty,
                    icon = Icons.Rounded.Groups,
                )
                // C'è una casella del calendario da aprire: è la sorpresa di oggi, va vista subito.
                state.calendar.calendar?.waiting(state.calendar.today)?.takeIf { it.isNotEmpty() }?.let { waiting ->
                    TvButton(
                        if (waiting.size == 1) stringResource(R.string.calendar_home_one, waiting.first()) else stringResource(R.string.calendar_home_many, waiting.size),
                        onCalendar,
                        icon = Icons.Rounded.CardGiftcard,
                    )
                }
            }
        }

        Column(
            Modifier.align(Alignment.BottomStart).fillMaxWidth().padding(start = 48.dp, end = 48.dp, bottom = 40.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Text(stringResource(R.string.home_choose_photos), style = MaterialTheme.typography.titleSmall, color = TextSecondary)
            Row(Modifier.fillMaxWidth().height(112.dp), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                SourceTile(
                    stringResource(R.string.home_tile_guests_title),
                    stringResource(R.string.home_tile_guests_body),
                    Icons.Rounded.Groups,
                    Lights.Lilac,
                    onGuests,
                    Modifier.weight(1f),
                    badge = inUse.takeIf { collection.source == SourceType.GUESTS },
                )
                // Una build di release senza client OAuth non mostra Google Foto.
                if (showGoogle) {
                    SourceTile(
                        stringResource(R.string.home_google_title),
                        stringResource(R.string.home_tile_google_body),
                        Icons.Rounded.Cloud,
                        Lights.Sky,
                        onGoogle,
                        Modifier.weight(1f),
                        badge = inUse.takeIf { collection.source == SourceType.GOOGLE_PHOTOS },
                    )
                }
                // Cartelle di un disco USB o di un server della rete di casa, dal browser di cartelle.
                val folders = collection.source == SourceType.USB || collection.source == SourceType.NETWORK || collection.source == SourceType.ICLOUD
                SourceTile(
                    stringResource(R.string.home_folders_title),
                    if (folders) {
                        quantityStringResource(R.plurals.home_collection_count, collection.count)
                    } else {
                        stringResource(R.string.home_tile_usb_body)
                    },
                    Icons.Rounded.FolderOpen,
                    Lights.Amber,
                    onUsb,
                    Modifier.weight(1f),
                    badge = inUse.takeIf { folders },
                )
                SourceTile(
                    stringResource(R.string.collection_demo),
                    stringResource(R.string.home_tile_demo_body),
                    Icons.Rounded.Image,
                    Lights.Mint,
                    onDemo,
                    Modifier.weight(1f),
                    badge = inUse.takeIf { collection.source == SourceType.DEMO },
                )
                SmallTile(stringResource(R.string.home_tile_games), Icons.Rounded.SportsEsports, Lights.Rose, onGames, Modifier.width(108.dp))
                SmallTile(stringResource(R.string.action_settings), Icons.Rounded.Settings, TextSecondary, onSettings, Modifier.width(108.dp))
            }
        }
    }
}

/** "248 foto · Hard disk USB · 12 dagli invitati": quante foto, da dove, e quelle degli invitati in più. */
@Composable
private fun collectionDetail(state: AppState): String {
    val collection = state.collection
    val parts = mutableListOf(quantityStringResource(R.plurals.home_collection_count, collection.count))
    parts += when (collection.source) {
        SourceType.USB -> stringResource(R.string.home_usb_title)
        SourceType.NETWORK -> stringResource(R.string.home_network_title)
        SourceType.ICLOUD -> stringResource(R.string.home_icloud_title)
        SourceType.GOOGLE_PHOTOS -> stringResource(R.string.home_google_title)
        SourceType.DEMO -> stringResource(R.string.home_tile_demo_body)
        SourceType.GUESTS -> stringResource(R.string.home_tile_guests_body)
        SourceType.PAST_PARTY -> stringResource(R.string.history_title)
    }
    if (collection.source != SourceType.GUESTS && collection.source != SourceType.DEMO && state.guests.shown > 0) {
        parts += quantityStringResource(R.plurals.home_collection_guests, state.guests.shown)
    }
    return parts.joinToString(" · ")
}

/** Il titolo riempie la colonna: una parola lunga ("Geburtstagsparty") si scrive più piccola invece di spezzarla. */
@Composable
private fun heroStyle(title: String): TextStyle {
    val longest = title.split(' ').maxOfOrNull { it.length } ?: 0
    val large = MaterialTheme.typography.displayLarge
    return when {
        longest <= 11 -> large
        longest <= 14 -> large.copy(fontSize = 40.sp, lineHeight = 43.sp)
        else -> large.copy(fontSize = 31.sp, lineHeight = 35.sp)
    }
}

private val HERO_WIDTH = 400.dp

/** Una stampa appesa: dove sta la molletta (con [y] a zero, sul filo), quanto è grande, quanto è storta. */
private class Hook(val x: Dp, val y: Dp, val width: Dp, val height: Dp, val tilt: Float, val peg: Color)

// La più grande vicino al titolo; a destra due più piccole, una appesa sotto l'altra. In ordine di disegno.
private val HOOKS = listOf(
    Hook(850.dp, 202.dp, 190.dp, 122.dp, 3f, Lights.Sky),
    Hook(838.dp, 0.dp, 214.dp, 148.dp, -3f, Lights.Rose),
    Hook(604.dp, 0.dp, 316.dp, 226.dp, -2f, Lights.Mint),
)

/**
 * Il filo della festa: lampadine accese quando si ricevono foto e le foto della raccolta appese con le
 * mollette. A turno una si cambia con la successiva e dondola un momento.
 */
@Composable
private fun PhotoLine(state: AppState) {
    val photos = remember(state.photos) { state.photos.asSequence().filterNot { it.video }.take(BACKDROP_PHOTOS).toList() }
    val count = minOf(HOOKS.size, photos.size)
    val hooks = HOOKS.takeLast(count)
    var turn by remember(photos) { mutableIntStateOf(0) }
    LaunchedEffect(photos) {
        while (photos.size > HOOKS.size) {
            delay(BACKDROP_INTERVAL_MS)
            turn++
        }
    }
    // Il posto più grande è l'ultimo della lista ed è il primo a cambiare. Ogni posto avanza di [count] foto.
    fun shown(place: Int): PhotoItem {
        val order = count - 1 - place
        return photos[(order + count * ((turn + count - 1 - order) / count)) % photos.size]
    }
    Garland(state.guests.active, spans = 1, drop = LINE_DROP, bulbs = 15)
    hooks.forEachIndexed { place, hook ->
        val photo = shown(place)
        val swing = remember { Animatable(0f) }
        val reduced = LocalReducedMotion.current
        LaunchedEffect(photo.id) {
            if (turn > 0 && !reduced) {
                swing.snapTo(5f)
                swing.animateTo(0f, spring(dampingRatio = .18f, stiffness = 26f))
            }
        }
        val x = hook.x.value / SCREEN_WIDTH
        HangingPrint(
            hook.width,
            hook.height,
            hook.tilt,
            hook.peg,
            Modifier.offset(x = hook.x - hook.width / 2, y = if (hook.y > 0.dp) hook.y else LINE_DROP * (4 * x * (1 - x)) - 8.dp).graphicsLayer {
                rotationZ = swing.value
                transformOrigin = TransformOrigin(.5f, 0f)
            },
            caption = photo.sender,
            string = if (hook.y > 0.dp) 16.dp else 0.dp,
        ) {
            Crossfade(photo, animationSpec = if (reduced) snap() else tween(900), label = "homePrint") {
                PhotoContent(it, FitMode.CROP, Modifier.fillMaxSize(), contentDescription = null, placeholder = false)
            }
        }
    }
}

private val LINE_DROP = 34.dp
private const val SCREEN_WIDTH = 960f
