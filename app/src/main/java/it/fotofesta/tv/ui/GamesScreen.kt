package it.fotofesta.tv.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Apps
import androidx.compose.material.icons.rounded.CameraAlt
import androidx.compose.material.icons.rounded.ChildCare
import androidx.compose.material.icons.rounded.LibraryMusic
import androidx.compose.material.icons.rounded.Quiz
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.SportsEsports
import androidx.compose.material.icons.rounded.Casino
import androidx.compose.material.icons.rounded.Celebration
import androidx.compose.material.icons.rounded.Theaters
import androidx.compose.material.icons.rounded.Extension
import androidx.compose.material.icons.rounded.GridView
import androidx.compose.material.icons.rounded.Headphones
import androidx.compose.material.icons.rounded.PhoneDisabled
import androidx.compose.material.icons.rounded.PhotoCamera
import androidx.compose.material.icons.rounded.Poll
import androidx.compose.material.icons.rounded.Videocam
import androidx.compose.material.icons.rounded.ViewColumn
import androidx.compose.material.icons.rounded.Visibility
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import it.fotofesta.tv.R
import it.fotofesta.tv.model.Destination

/** Numero minimo di foto perché i giochi abbiano senso (almeno due coppie / due risposte). */
const val MIN_GAME_PHOTOS = 2

/** Larghezza delle schede dei giochi: nella fila, che scorre di lato, se ne vedono tre. */
@Composable
fun GamesScreen(
    photoCount: Int,
    whoTookItPlayable: Boolean,
    onBack: () -> Unit,
    onMemory: () -> Unit,
    onMystery: () -> Unit,
    onPuzzle: () -> Unit,
    onWhoTookIt: () -> Unit,
    /** La festa è in corso: i sondaggi si votano dai telefoni. */
    partyActive: Boolean = false,
    onPoll: () -> Unit = {},
    onLottery: () -> Unit = {},
    onPartyGames: () -> Unit = {},
    onShows: () -> Unit = {},
    onDirector: () -> Unit = {},
    onQuiet: () -> Unit = {},
    onBuzzer: () -> Unit = {},
    onCamera: () -> Unit = {},
    /** Silent disco accesa: la musica è nelle cuffie dei telefoni. */
    silentDisco: Boolean = false,
    onSilentDisco: () -> Unit = {},
    onPhoneWall: () -> Unit = {},
    /** Giochi dell'ondata 11: trova le differenze e i quiz sui festeggiati, da piccoli e delle canzoni. */
    onMoreGame: (Destination) -> Unit = {},
    /** In Essenziale si vedono i giochi principali e una scheda per mostrare gli altri. */
    showAll: Boolean = true,
    onShowAll: () -> Unit = {},
) {
    val playable = photoCount >= MIN_GAME_PHOTOS
    val main = listOf(
        GameEntry(stringResource(R.string.games_memory_title), stringResource(R.string.games_memory_body), Icons.Rounded.GridView, enabled = playable, onClick = onMemory),
        GameEntry(stringResource(R.string.games_mystery_title), stringResource(R.string.games_mystery_body), Icons.Rounded.Visibility, enabled = playable, onClick = onMystery),
        GameEntry(stringResource(R.string.games_puzzle_title), stringResource(R.string.games_puzzle_body), Icons.Rounded.Extension, enabled = playable, onClick = onPuzzle),
        GameEntry(stringResource(R.string.games_who_title), stringResource(if (whoTookItPlayable) R.string.games_who_body else R.string.games_who_unavailable), Icons.Rounded.PhotoCamera, enabled = whoTookItPlayable, onClick = onWhoTookIt),
        GameEntry(stringResource(R.string.games_party_title), stringResource(if (partyActive) R.string.games_party_body else R.string.games_poll_unavailable), Icons.Rounded.Celebration, enabled = partyActive, onClick = onPartyGames),
        GameEntry(stringResource(R.string.games_shows_title), stringResource(R.string.games_shows_body), Icons.Rounded.Theaters, onClick = onShows),
        GameEntry(stringResource(R.string.games_poll_title), stringResource(if (partyActive) R.string.games_poll_body else R.string.games_poll_unavailable), Icons.Rounded.Poll, enabled = partyActive, onClick = onPoll),
        GameEntry(stringResource(R.string.games_lottery_title), stringResource(R.string.games_lottery_body), Icons.Rounded.Casino, onClick = onLottery),
    )
    val others = if (showAll) {
        listOf(
            GameEntry(stringResource(R.string.games_director_title), stringResource(if (partyActive) R.string.games_director_body else R.string.games_poll_unavailable), Icons.Rounded.Videocam, enabled = partyActive, onClick = onDirector),
            GameEntry(stringResource(R.string.games_quiet_title), stringResource(if (partyActive) R.string.games_quiet_body else R.string.games_poll_unavailable), Icons.Rounded.PhoneDisabled, enabled = partyActive, onClick = onQuiet),
            GameEntry(stringResource(if (silentDisco) R.string.games_disco_title_on else R.string.games_disco_title), stringResource(if (silentDisco) R.string.games_disco_body_on else if (partyActive) R.string.games_disco_body else R.string.games_poll_unavailable), Icons.Rounded.Headphones, enabled = partyActive || silentDisco, onClick = onSilentDisco),
            GameEntry(stringResource(R.string.games_phone_wall_title), stringResource(if (partyActive) R.string.games_phone_wall_body else R.string.games_poll_unavailable), Icons.Rounded.ViewColumn, enabled = partyActive, onClick = onPhoneWall),
            GameEntry(stringResource(R.string.games_buzzer_title), stringResource(R.string.games_buzzer_body), Icons.Rounded.SportsEsports, onClick = onBuzzer),
            GameEntry(stringResource(R.string.games_camera_title), stringResource(R.string.games_camera_body), Icons.Rounded.CameraAlt, onClick = onCamera),
            GameEntry(stringResource(R.string.games_differences_title), stringResource(R.string.games_differences_body), Icons.Rounded.Search, enabled = playable, onClick = { onMoreGame(Destination.DIFFERENCES) }),
            GameEntry(stringResource(R.string.games_quiz_hosts_title), stringResource(R.string.games_quiz_hosts_body), Icons.Rounded.Quiz, onClick = { onMoreGame(Destination.QUIZ_HOSTS) }),
            GameEntry(stringResource(R.string.games_quiz_kids_title), stringResource(R.string.games_quiz_kids_body), Icons.Rounded.ChildCare, onClick = { onMoreGame(Destination.QUIZ_KIDS) }),
            GameEntry(stringResource(R.string.games_quiz_songs_title), stringResource(R.string.games_quiz_songs_body), Icons.Rounded.LibraryMusic, onClick = { onMoreGame(Destination.QUIZ_SONGS) }),
        )
    } else {
        listOf(
            GameEntry(stringResource(R.string.hub_show_all), stringResource(R.string.hub_show_all_games), Icons.Rounded.Apps, onClick = onShowAll),
        )
    }
    val tiles = main + others
    // Il fuoco dopo "Mostra tutto": la prima scheda nuova che si può usare, che senza festa non è la prima.
    val firstNew = (main.size until tiles.size).firstOrNull { tiles[it].enabled }
    val grid = rememberLazyGridState()
    val expandFocus = rememberGridExpandFocus(showAll, grid, firstNew)
    Column(Modifier.fillMaxSize().stage(Lights.Rose).padding(start = 48.dp, end = 48.dp, top = 36.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Row(Modifier.fillMaxWidth()) {
            SectionTitle(
                if (playable) quantityStringResource(R.plurals.games_active_collection, photoCount) else stringResource(R.string.games_kicker),
                stringResource(R.string.games_title),
                if (playable) stringResource(R.string.games_subtitle) else stringResource(R.string.games_need_photos, MIN_GAME_PHOTOS),
                modifier = Modifier.weight(1f),
            )
            Spacer(Modifier.width(16.dp))
            TvButton(
                stringResource(R.string.action_back),
                onBack,
                modifier = if (playable) Modifier else Modifier.initialFocus(),
                icon = Icons.AutoMirrored.Rounded.ArrowBack,
            )
        }
        // La stessa griglia degli spettacoli e dei giochi con i telefoni: dodici schede in vista invece di tre.
        LampGrid(grid, Modifier.weight(1f)) {
            itemsIndexed(tiles, key = { index, _ -> lampKey(index, showAll, main.size) }) { index, entry ->
                val focus = when {
                    index == 0 && playable -> Modifier.initialFocus()
                    index == firstNew -> Modifier.focusRequester(expandFocus)
                    else -> Modifier
                }
                LampTile(entry.title, entry.body, entry.icon, Lights.of(index), entry.onClick, focus, entry.enabled)
            }
        }
    }
}

/** Un gioco dell'elenco: se non si può fare, [body] dice cosa manca. */
private class GameEntry(val title: String, val body: String, val icon: ImageVector, val enabled: Boolean = true, val onClick: () -> Unit)

@Composable
fun NotEnoughPhotos(title: String, onBack: () -> Unit) {
    Column(Modifier.fillMaxSize().stage().padding(horizontal = 48.dp, vertical = 36.dp), verticalArrangement = Arrangement.spacedBy(24.dp)) {
        SectionTitle(
            title,
            stringResource(R.string.games_more_photos_title),
            stringResource(R.string.games_more_photos_body, MIN_GAME_PHOTOS),
        )
        TvButton(stringResource(R.string.action_back), onBack, modifier = Modifier.initialFocus(), icon = Icons.AutoMirrored.Rounded.ArrowBack)
    }
}
