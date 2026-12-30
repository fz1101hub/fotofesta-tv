package it.fotofesta.tv.ui

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed as gridItemsIndexed
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.CompareArrows
import androidx.compose.material.icons.automirrored.rounded.MenuBook
import androidx.compose.material.icons.rounded.Apps
import androidx.compose.material.icons.rounded.AutoStories
import androidx.compose.material.icons.rounded.Block
import androidx.compose.material.icons.rounded.Brush
import androidx.compose.material.icons.rounded.CameraAlt
import androidx.compose.material.icons.rounded.Casino
import androidx.compose.material.icons.rounded.ChatBubble
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ConfirmationNumber
import androidx.compose.material.icons.rounded.EmojiEvents
import androidx.compose.material.icons.rounded.EmojiPeople
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Flag
import androidx.compose.material.icons.rounded.Forum
import androidx.compose.material.icons.rounded.Gavel
import androidx.compose.material.icons.rounded.GridOn
import androidx.compose.material.icons.rounded.Groups
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.HourglassTop
import androidx.compose.material.icons.rounded.Lightbulb
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.MyLocation
import androidx.compose.material.icons.rounded.NightsStay
import androidx.compose.material.icons.rounded.Palette
import androidx.compose.material.icons.rounded.Payments
import androidx.compose.material.icons.rounded.Psychology
import androidx.compose.material.icons.rounded.QrCode2
import androidx.compose.material.icons.rounded.RecordVoiceOver
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Replay
import androidx.compose.material.icons.rounded.Savings
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Shuffle
import androidx.compose.material.icons.rounded.SortByAlpha
import androidx.compose.material.icons.rounded.TheaterComedy
import androidx.compose.material.icons.rounded.ThumbsUpDown
import androidx.compose.material.icons.rounded.Timer
import androidx.compose.material.icons.rounded.TouchApp
import androidx.compose.material.icons.rounded.VisibilityOff
import androidx.compose.material.icons.rounded.VoiceOverOff
import androidx.compose.material.icons.rounded.Whatshot
import androidx.compose.material.icons.rounded.WineBar
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import it.fotofesta.tv.R
import it.fotofesta.tv.guests.ChoiceState
import it.fotofesta.tv.guests.ClueState
import it.fotofesta.tv.guests.ComicState
import it.fotofesta.tv.guests.MerchantState
import it.fotofesta.tv.guests.NumberState
import it.fotofesta.tv.guests.PartyBingo
import it.fotofesta.tv.guests.PartyPlay
import it.fotofesta.tv.guests.PartyTeams
import it.fotofesta.tv.guests.SequenceState
import it.fotofesta.tv.guests.StageState
import it.fotofesta.tv.guests.TabooState
import it.fotofesta.tv.guests.TimelineState
import it.fotofesta.tv.guests.WolvesState
import it.fotofesta.tv.model.FitMode
import it.fotofesta.tv.model.PhotoItem
import it.fotofesta.tv.model.PlayUiState
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// ---------------------------------------------------------------------------------------------
// Giochi con i telefoni: menu, gioco in corso, torneo, scommesse, brindisi e monete
// ---------------------------------------------------------------------------------------------

/** Colori dei disegni, nello stesso ordine della tavolozza della pagina dei telefoni. */
private val DrawingColors = listOf(
    Color(0xFF111111), Color(0xFFE53935), Color(0xFFFB8C00), Color(0xFFFDD835),
    Color(0xFF43A047), Color(0xFF1E88E5), Color(0xFF8E24AA), Color(0xFFFFFFFF),
)

private fun kindTitle(kind: PartyPlay.Kind): Int = when (kind) {
    PartyPlay.Kind.DRAW_GUESS -> R.string.play_title_draw_guess
    PartyPlay.Kind.DRAWING_WALL -> R.string.play_title_wall
    PartyPlay.Kind.STORY -> R.string.play_title_story
    PartyPlay.Kind.WHISPER -> R.string.play_title_whisper
    PartyPlay.Kind.COMPLIMENTS -> R.string.play_title_compliments
    PartyPlay.Kind.MISSIONS -> R.string.play_title_missions
    PartyPlay.Kind.PAPARAZZI -> R.string.play_title_paparazzi
    PartyPlay.Kind.SAME_MOMENT -> R.string.play_title_moment
    PartyPlay.Kind.RECREATE -> R.string.play_title_recreate
    PartyPlay.Kind.MOLE -> R.string.play_title_mole
    PartyPlay.Kind.CAPSULE -> R.string.play_title_capsule
    PartyPlay.Kind.CAPTION -> R.string.play_title_caption
    PartyPlay.Kind.TRUTHS -> R.string.play_title_truths
    PartyPlay.Kind.POTATO -> R.string.play_title_potato
    PartyPlay.Kind.LIKELY -> R.string.play_title_likely
    PartyPlay.Kind.CITIES -> R.string.play_title_cities
    PartyPlay.Kind.MIME -> R.string.play_title_mime
    PartyPlay.Kind.DARE -> R.string.play_title_dare
    PartyPlay.Kind.RATHER -> R.string.play_title_rather
    PartyPlay.Kind.CLOSEST -> R.string.play_title_closest
    PartyPlay.Kind.KNOW -> R.string.play_title_know
    PartyPlay.Kind.DICTIONARY -> R.string.play_title_dictionary
    PartyPlay.Kind.TABOO -> R.string.play_title_taboo
    PartyPlay.Kind.WOLVES -> R.string.play_title_wolves
    PartyPlay.Kind.SEQUENCE -> R.string.play_title_sequence
    PartyPlay.Kind.MERCHANT -> R.string.play_title_merchant
    PartyPlay.Kind.TALK -> R.string.play_title_talk
    PartyPlay.Kind.TIMELINE -> R.string.play_title_timeline
    PartyPlay.Kind.CLUE -> R.string.play_title_clue
    PartyPlay.Kind.COMIC -> R.string.play_title_comic
    PartyPlay.Kind.DUB -> R.string.play_title_dub
}

private fun kindBody(kind: PartyPlay.Kind): Int = when (kind) {
    PartyPlay.Kind.DRAW_GUESS -> R.string.play_body_draw_guess
    PartyPlay.Kind.DRAWING_WALL -> R.string.play_body_wall
    PartyPlay.Kind.STORY -> R.string.play_body_story
    PartyPlay.Kind.WHISPER -> R.string.play_body_whisper
    PartyPlay.Kind.COMPLIMENTS -> R.string.play_body_compliments
    PartyPlay.Kind.MISSIONS -> R.string.play_body_missions
    PartyPlay.Kind.PAPARAZZI -> R.string.play_body_paparazzi
    PartyPlay.Kind.SAME_MOMENT -> R.string.play_body_moment
    PartyPlay.Kind.RECREATE -> R.string.play_body_recreate
    PartyPlay.Kind.MOLE -> R.string.play_body_mole
    PartyPlay.Kind.CAPSULE -> R.string.play_body_capsule
    PartyPlay.Kind.CAPTION -> R.string.play_body_caption
    PartyPlay.Kind.TRUTHS -> R.string.play_body_truths
    PartyPlay.Kind.POTATO -> R.string.play_body_potato
    PartyPlay.Kind.LIKELY -> R.string.play_body_likely
    PartyPlay.Kind.CITIES -> R.string.play_body_cities
    PartyPlay.Kind.MIME -> R.string.play_body_mime
    PartyPlay.Kind.DARE -> R.string.play_body_dare
    PartyPlay.Kind.RATHER -> R.string.play_body_rather
    PartyPlay.Kind.CLOSEST -> R.string.play_body_closest
    PartyPlay.Kind.KNOW -> R.string.play_body_know
    PartyPlay.Kind.DICTIONARY -> R.string.play_body_dictionary
    PartyPlay.Kind.TABOO -> R.string.play_body_taboo
    PartyPlay.Kind.WOLVES -> R.string.play_body_wolves
    PartyPlay.Kind.SEQUENCE -> R.string.play_body_sequence
    PartyPlay.Kind.MERCHANT -> R.string.play_body_merchant
    PartyPlay.Kind.TALK -> R.string.play_body_talk
    PartyPlay.Kind.TIMELINE -> R.string.play_body_timeline
    PartyPlay.Kind.CLUE -> R.string.play_body_clue
    PartyPlay.Kind.COMIC -> R.string.play_body_comic
    PartyPlay.Kind.DUB -> R.string.play_body_dub
}

private fun kindIcon(kind: PartyPlay.Kind): ImageVector = when (kind) {
    PartyPlay.Kind.DRAW_GUESS -> Icons.Rounded.Brush
    PartyPlay.Kind.DRAWING_WALL -> Icons.Rounded.Palette
    PartyPlay.Kind.STORY -> Icons.Rounded.AutoStories
    PartyPlay.Kind.WHISPER -> Icons.Rounded.RecordVoiceOver
    PartyPlay.Kind.COMPLIMENTS -> Icons.Rounded.Favorite
    PartyPlay.Kind.MISSIONS -> Icons.Rounded.Flag
    PartyPlay.Kind.PAPARAZZI -> Icons.Rounded.CameraAlt
    PartyPlay.Kind.SAME_MOMENT -> Icons.Rounded.Timer
    PartyPlay.Kind.RECREATE -> Icons.Rounded.Replay
    PartyPlay.Kind.MOLE -> Icons.Rounded.Search
    PartyPlay.Kind.CAPSULE -> Icons.Rounded.HourglassTop
    PartyPlay.Kind.CAPTION -> Icons.Rounded.ChatBubble
    PartyPlay.Kind.TRUTHS -> Icons.Rounded.Psychology
    PartyPlay.Kind.POTATO -> Icons.Rounded.Whatshot
    PartyPlay.Kind.LIKELY -> Icons.Rounded.ThumbsUpDown
    PartyPlay.Kind.CITIES -> Icons.Rounded.SortByAlpha
    PartyPlay.Kind.MIME -> Icons.Rounded.TheaterComedy
    PartyPlay.Kind.DARE -> Icons.Rounded.Casino
    PartyPlay.Kind.RATHER -> Icons.AutoMirrored.Rounded.CompareArrows
    PartyPlay.Kind.CLOSEST -> Icons.Rounded.MyLocation
    PartyPlay.Kind.KNOW -> Icons.Rounded.EmojiPeople
    PartyPlay.Kind.DICTIONARY -> Icons.AutoMirrored.Rounded.MenuBook
    PartyPlay.Kind.TABOO -> Icons.Rounded.Block
    PartyPlay.Kind.WOLVES -> Icons.Rounded.NightsStay
    PartyPlay.Kind.SEQUENCE -> Icons.Rounded.TouchApp
    PartyPlay.Kind.MERCHANT -> Icons.Rounded.Gavel
    PartyPlay.Kind.TALK -> Icons.Rounded.Mic
    PartyPlay.Kind.TIMELINE -> Icons.Rounded.History
    PartyPlay.Kind.CLUE -> Icons.Rounded.VisibilityOff
    PartyPlay.Kind.COMIC -> Icons.Rounded.Forum
    PartyPlay.Kind.DUB -> Icons.Rounded.VoiceOverOff
}

private class PlayTile(val title: Int, val body: Int, val icon: ImageVector, val onClick: () -> Unit)

/** Tutti i giochi con i telefoni, a gruppi; in fondo i telefoni come luci. La modalità Essenziale mostra solo il primo gruppo. */
@Composable
fun PartyGamesScreen(
    partyActive: Boolean,
    play: PlayUiState,
    onStart: (PartyPlay.Kind) -> Boolean,
    onSurprise: () -> Unit,
    onTournament: () -> Unit,
    onBets: () -> Unit,
    onToast: () -> Unit,
    onCoins: () -> Unit,
    onTreasure: () -> Unit,
    onLights: (PartyPlay.Lights?) -> Unit,
    onBingo: () -> Unit,
    onTeams: () -> Unit,
    onTombola: () -> Unit,
    onBack: () -> Unit,
    showAll: Boolean = true,
    onShowAll: () -> Unit = {},
) {
    fun kind(kind: PartyPlay.Kind) = PlayTile(kindTitle(kind), kindBody(kind), kindIcon(kind)) { onStart(kind) }
    fun kinds(vararg list: PartyPlay.Kind) = list.map(::kind)
    val main = listOf(PlayTile(R.string.play_title_surprise, R.string.play_body_surprise, Icons.Rounded.Shuffle, onSurprise)) +
        kinds(PartyPlay.Kind.DRAW_GUESS, PartyPlay.Kind.DRAWING_WALL, PartyPlay.Kind.MISSIONS, PartyPlay.Kind.STORY) + listOf(
            PlayTile(R.string.play_title_tombola, R.string.play_body_tombola, Icons.Rounded.ConfirmationNumber, onTombola),
            PlayTile(R.string.play_title_tournament, R.string.play_body_tournament, Icons.Rounded.EmojiEvents, onTournament),
        )
    val groups = listOf(
        R.string.play_group_start to main + kind(PartyPlay.Kind.MERCHANT),
        R.string.play_group_photos to kinds(
            PartyPlay.Kind.TALK, PartyPlay.Kind.CLUE, PartyPlay.Kind.COMIC, PartyPlay.Kind.TIMELINE,
            PartyPlay.Kind.DUB, PartyPlay.Kind.CAPTION, PartyPlay.Kind.RECREATE, PartyPlay.Kind.PAPARAZZI,
        ),
        R.string.play_group_people to kinds(
            PartyPlay.Kind.KNOW, PartyPlay.Kind.RATHER, PartyPlay.Kind.LIKELY, PartyPlay.Kind.TRUTHS,
            PartyPlay.Kind.DARE, PartyPlay.Kind.COMPLIMENTS, PartyPlay.Kind.MOLE, PartyPlay.Kind.CAPSULE,
        ),
        R.string.play_group_words to kinds(PartyPlay.Kind.CITIES, PartyPlay.Kind.DICTIONARY, PartyPlay.Kind.WHISPER, PartyPlay.Kind.CLOSEST),
        R.string.play_group_action to kinds(PartyPlay.Kind.MIME, PartyPlay.Kind.POTATO, PartyPlay.Kind.SEQUENCE, PartyPlay.Kind.SAME_MOMENT),
        R.string.play_group_prizes to listOf(PlayTile(R.string.play_title_teams, R.string.play_body_teams, Icons.Rounded.Groups, onTeams)) +
            kinds(PartyPlay.Kind.TABOO, PartyPlay.Kind.WOLVES) + listOf(
                PlayTile(R.string.play_title_bingo, R.string.play_body_bingo, Icons.Rounded.GridOn, onBingo),
                PlayTile(R.string.play_title_toast, R.string.play_body_toast, Icons.Rounded.WineBar, onToast),
                PlayTile(R.string.play_title_treasure, R.string.play_body_treasure, Icons.Rounded.QrCode2, onTreasure),
                PlayTile(R.string.play_title_bets, R.string.play_body_bets, Icons.Rounded.Payments, onBets),
                PlayTile(R.string.play_title_coins, R.string.play_body_coins, Icons.Rounded.Savings, onCoins),
            ),
    )
    val grid = rememberLazyGridState()
    // La prima scheda nuova prende il posto di "Mostra tutto"; davanti c'è il titolo del gruppo.
    val expandFocus = rememberGridExpandFocus(showAll, grid, main.size + 1)
    Box(Modifier.fillMaxSize().stage()) {
        Column(Modifier.fillMaxSize().padding(horizontal = 48.dp, vertical = 36.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(Modifier.fillMaxWidth()) {
                SectionTitle(
                    stringResource(R.string.party_games_kicker),
                    stringResource(R.string.games_party_title),
                    stringResource(if (partyActive) R.string.games_party_body else R.string.games_poll_unavailable),
                    modifier = Modifier.weight(1f),
                )
                Spacer(Modifier.width(16.dp))
                TvButton(stringResource(R.string.action_back), onBack, icon = Icons.AutoMirrored.Rounded.ArrowBack)
            }
            LampGrid(grid, Modifier.weight(1f), bleed = false, titled = showAll) {
                var first = 0
                (if (showAll) groups else listOf(null to main + PlayTile(R.string.hub_show_all, R.string.hub_show_all_games, Icons.Rounded.Apps, onShowAll))).forEach { (title, tiles) ->
                    if (title != null) item(key = "title$title", span = { GridItemSpan(maxLineSpan) }) {
                        Text(stringResource(title), Modifier.padding(top = if (title == R.string.play_group_start) 0.dp else 8.dp), style = MaterialTheme.typography.titleMedium, color = Lights.Amber)
                    }
                    val start = first
                    gridItemsIndexed(tiles, key = { _, tile -> tile.title }) { index, tile ->
                        val focus = when (start + index) {
                            0 -> Modifier.initialFocus()
                            main.size -> Modifier.focusRequester(expandFocus)
                            else -> Modifier
                        }
                        LampTile(stringResource(tile.title), stringResource(tile.body), tile.icon, Lights.of(start + index), tile.onClick, focus, partyActive || tile.title == R.string.hub_show_all)
                    }
                    first += tiles.size
                }
            }
            Row(Modifier.padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Rounded.Lightbulb, contentDescription = null, tint = Accent)
                Text(stringResource(R.string.play_title_lights), style = MaterialTheme.typography.titleSmall, color = TextPrimary)
                listOf(
                    PartyPlay.Lights.RAINBOW to R.string.lights_rainbow,
                    PartyPlay.Lights.WAVE to R.string.lights_wave,
                    PartyPlay.Lights.PULSE to R.string.lights_pulse,
                    PartyPlay.Lights.CANDLE to R.string.lights_candle,
                ).forEach { (lights, label) ->
                    TvButton(stringResource(label), { onLights(lights) }, selected = play.lights == lights, enabled = partyActive)
                }
                TvButton(stringResource(R.string.lights_off), { onLights(null) }, ghost = true, enabled = partyActive && play.lights != null)
            }
        }
        play.treasureUrl?.let { TreasureOverlay(it, play.treasureFinders) }
    }
}

/** Gioco in corso: cosa succede sui telefoni, con il QR della festa e le monete a lato. */
@Composable
fun PlayScreen(
    play: PlayUiState,
    url: String?,
    photos: (String) -> List<PhotoItem>,
    original: PhotoItem?,
    onReveal: () -> Unit,
    onVote: () -> Unit,
    onAgain: () -> Unit,
    onBack: () -> Unit,
    onTick: () -> Unit = {},
    onDare: (Boolean) -> Unit = {},
    /** Cambia il livello di "Obbligo o verità"; null se si gioca solo a quello per tutti. */
    onLevel: (() -> Unit)? = null,
    /** "Quanto mi conosci?": si fa indovinare qualcun altro. */
    onChangePerson: () -> Unit = {},
    /** "Chi ci va più vicino?": la prossima domanda la scrive un invitato guardando una foto. */
    onAskGuest: () -> Unit = {},
    onVoice: () -> Unit = {},
    /** Foto della raccolta con quell'identificativo, per i giochi che le mostrano. */
    onPhoto: (String) -> PhotoItem? = { null },
) {
    val game = play.game
    if (game != null && game.kind in PartyPlay.TIMED && game.open) {
        // È la TV a far scoppiare la patata e a fermare il tempo, anche se nessun telefono risponde.
        LaunchedEffect(game.round) {
            while (true) {
                onTick()
                delay(250)
            }
        }
    }
    Column(Modifier.fillMaxSize().stage().padding(horizontal = 48.dp, vertical = 36.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
        Row(Modifier.fillMaxWidth()) {
            SectionTitle(
                stringResource(R.string.party_games_kicker),
                game?.let { stringResource(kindTitle(it.kind)) } ?: stringResource(R.string.games_party_title),
                game?.prompt,
                modifier = Modifier.weight(1f),
            )
            Spacer(Modifier.width(16.dp))
            TvButton(stringResource(R.string.action_back), onBack, modifier = if (game == null) Modifier.initialFocus() else Modifier, icon = Icons.AutoMirrored.Rounded.ArrowBack)
        }
        if (game == null) return@Column
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(28.dp)) {
            Box(Modifier.weight(1f).fillMaxHeight()) {
                PlayContent(game, photos, original, onPhoto)
            }
            // La tabella di "Nomi, cose, città" e un villaggio numeroso hanno bisogno di tutta la larghezza.
            val village = (game.table as? WolvesState)?.seats?.size ?: 0
            if ((game.kind != PartyPlay.Kind.CITIES || !game.voting && !game.revealed) && village <= 12 && !needsWidth(game.table)) PlaySidePanel(play, url, Modifier.width(320.dp))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            // Il pulsante che porta avanti il gioco; senza battute o senza le tre frasi non c'è niente da votare.
            val waiting = game.kind == PartyPlay.Kind.CAPTION && game.entries.isEmpty() || game.kind == PartyPlay.Kind.TRUTHS && game.statements.isEmpty()
            val step = when {
                game.revealed || waiting -> null
                game.table != null -> tableStep(game)?.let { (label, votes) -> label to if (votes) onVote else onReveal }
                game.kind == PartyPlay.Kind.DARE && game.dare == null -> null
                game.kind == PartyPlay.Kind.CITIES && !game.voting -> R.string.play_cities_stop to onVote
                (game.kind == PartyPlay.Kind.MOLE || game.kind == PartyPlay.Kind.CAPTION) && !game.voting -> R.string.play_vote to onVote
                game.kind in setOf(PartyPlay.Kind.COMPLIMENTS, PartyPlay.Kind.DRAWING_WALL, PartyPlay.Kind.POTATO, PartyPlay.Kind.MIME) -> null
                else -> R.string.play_reveal to onReveal
            }
            if (step != null) {
                TvButton(stringResource(step.first), step.second, modifier = Modifier.initialFocus(game.round to step.first), icon = Icons.Rounded.Check, selected = true)
            }
            // Chi non ha il telefono in mano sceglie a voce, e il pulsante lo preme chi ha il telecomando.
            val choosing = game.kind == PartyPlay.Kind.DARE && game.dare == null && !game.revealed
            if (choosing) {
                TvButton(stringResource(R.string.play_dare_truth), { onDare(false) }, modifier = Modifier.initialFocus(game.round), selected = true)
                TvButton(stringResource(R.string.play_dare_dare), { onDare(true) }, selected = true)
            }
            TvButton(
                stringResource(R.string.play_new_round),
                onAgain,
                modifier = if (step == null && !choosing) Modifier.initialFocus(game.round to game.revealed) else Modifier,
                icon = Icons.Rounded.Refresh,
            )
            if (game.kind == PartyPlay.Kind.DARE && onLevel != null) {
                TvButton(stringResource(if (play.adultDares) R.string.play_dare_level_adult else R.string.play_dare_level_all), onLevel)
            }
            if (game.kind == PartyPlay.Kind.KNOW && game.special != null) TvButton(stringResource(R.string.know_change), onChangePerson)
            if (game.kind == PartyPlay.Kind.CLOSEST) TvButton(stringResource(R.string.closest_ask), onAskGuest)
            if (game.kind == PartyPlay.Kind.WOLVES || game.kind == PartyPlay.Kind.MERCHANT) TvButton(stringResource(R.string.tombola_voice), onVoice, icon = Icons.Rounded.RecordVoiceOver, selected = play.gameVoice)
        }
    }
}

/** Pulsante che porta avanti un gioco con regole sue e se fa partire la fase dopo (true) o mostra il risultato. */
private fun tableStep(game: PartyPlay.State): Pair<Int, Boolean>? = when (val table = game.table) {
    is ChoiceState -> when {
        game.kind == PartyPlay.Kind.KNOW -> (R.string.play_reveal to false).takeIf { table.personReady }
        game.kind == PartyPlay.Kind.DICTIONARY && !game.voting -> (R.string.play_vote to true).takeIf { table.answered > 0 }
        else -> R.string.play_reveal to false
    }
    is NumberState -> (R.string.play_reveal to false).takeIf { table.question != null }
    is WolvesState -> when (table.phase) {
        WolvesState.Phase.ROLES, WolvesState.Phase.VERDICT -> R.string.wolves_start_night
        WolvesState.Phase.NIGHT -> R.string.wolves_end_night
        WolvesState.Phase.DAY -> R.string.wolves_start_vote
        else -> R.string.wolves_end_vote
    } to true
    // Qui a mandare avanti il gioco è il tempo.
    is TabooState, is SequenceState, null -> null
    is MerchantState, is StageState, is TimelineState, is ClueState, is ComicState -> photoGameStep(table, game.voting)
}

@Composable
private fun PlayContent(game: PartyPlay.State, photos: (String) -> List<PhotoItem>, original: PhotoItem?, photo: (String) -> PhotoItem?) {
    when (game.kind) {
        PartyPlay.Kind.DRAW_GUESS -> Row(horizontalArrangement = Arrangement.spacedBy(24.dp)) {
            val drawing = game.entries.lastOrNull { it.drawing != null }?.drawing
            DrawingCanvas(drawing, Modifier.fillMaxHeight().aspectRatio(1f))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                game.special?.let { Text(stringResource(R.string.play_drawer, it.name), style = MaterialTheme.typography.headlineSmall, color = TextPrimary) }
                val winner = game.winner
                when {
                    winner != null -> BigText(stringResource(R.string.play_guessed, winner.name, game.secret.orEmpty()))
                    game.revealed -> BigText(stringResource(R.string.play_word, game.secret.orEmpty()))
                    else -> {
                        DrawingHint(game)
                        game.entries.filter { it.text != null }.takeLast(GUESSES_SHOWN).asReversed().forEach { guess ->
                            Text("${guess.name ?: "?"}: ${guess.text}", style = MaterialTheme.typography.titleMedium, color = TextSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                    }
                }
            }
        }
        PartyPlay.Kind.DRAWING_WALL -> {
            val drawings = game.entries.filter { it.drawing != null }
            if (drawings.isEmpty()) PlayWaiting(stringResource(R.string.play_waiting)) else LazyVerticalGrid(columns = GridCells.Fixed(5), horizontalArrangement = Arrangement.spacedBy(14.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                gridItemsIndexed(drawings.takeLast(MAX_WALL), key = { _, entry -> entry.id }) { _, entry ->
                    Column(Modifier.readable(Corners.Medium), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        DrawingCanvas(entry.drawing, Modifier.fillMaxWidth().aspectRatio(1f))
                        Text(entry.name ?: "?", style = MaterialTheme.typography.bodyMedium, color = TextSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
        }
        PartyPlay.Kind.STORY, PartyPlay.Kind.CAPSULE -> {
            if (!game.revealed) {
                val plural = if (game.kind == PartyPlay.Kind.STORY) R.plurals.play_sentences else R.plurals.play_capsule_entries
                PlayWaiting(quantityStringResource(plural, game.entries.size))
            } else {
                LazyColumn(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    if (game.kind == PartyPlay.Kind.STORY) game.secret?.let { item { StoryLine(it, null) } }
                    items(game.entries, key = { it.id }) { entry -> StoryLine(entry.text.orEmpty(), entry.name) }
                }
            }
        }
        PartyPlay.Kind.WHISPER -> {
            if (!game.revealed) {
                PlayWaiting(stringResource(R.string.play_whisper_steps, game.entries.size, PartyPlay.MAX_WHISPER_STEPS))
            } else {
                LazyRow(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                    game.secret?.let { item { WhisperCard(it, null, null) } }
                    items(game.entries, key = { it.id }) { entry -> WhisperCard(entry.text, entry.drawing, entry.name) }
                }
            }
        }
        PartyPlay.Kind.COMPLIMENTS -> PlayWaiting(stringResource(R.string.play_compliments_hint))
        PartyPlay.Kind.MISSIONS, PartyPlay.Kind.PAPARAZZI -> Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
            if (game.kind == PartyPlay.Kind.PAPARAZZI) game.special?.let { BigText(stringResource(R.string.play_paparazzi_star, it.name)) }
            PhotoGrid(photos(game.round), stringResource(R.string.play_waiting_photos))
        }
        PartyPlay.Kind.SAME_MOMENT -> {
            val now by produceState(System.currentTimeMillis(), game.round) {
                while (true) {
                    value = System.currentTimeMillis()
                    delay(250)
                }
            }
            val left = ((game.momentAtMillis - now + 999) / 1000).toInt()
            when {
                left > 0 -> PlayWaiting(stringResource(R.string.play_moment_in, left), large = true)
                now < game.momentAtMillis + PartyPlay.MOMENT_WINDOW_MS -> Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    BigText(stringResource(R.string.play_moment_now))
                    PhotoGrid(photos(game.round), null)
                }
                else -> PhotoGrid(photos(game.round), stringResource(R.string.play_waiting_photos))
            }
        }
        PartyPlay.Kind.RECREATE -> Row(horizontalArrangement = Arrangement.spacedBy(20.dp)) {
            if (original != null) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Kicker(stringResource(R.string.play_original))
                    PhotoContent(original, FitMode.CONTAIN, Modifier.fillMaxWidth().weight(1f).background(SurfaceDark, Corners.Medium))
                }
            }
            Box(Modifier.weight(1f)) { PhotoGrid(photos(game.round), stringResource(R.string.play_waiting_photos), columns = 2) }
        }
        PartyPlay.Kind.MOLE -> Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            val mole = game.special
            when {
                game.revealed && mole != null -> {
                    val caught = game.votes.maxByOrNull { it.value }?.key == mole.name && game.votes.isNotEmpty()
                    BigText(stringResource(if (caught) R.string.play_mole_caught else R.string.play_mole_free, mole.name))
                    game.secret?.let { Text(stringResource(R.string.play_mole_mission, it), style = MaterialTheme.typography.titleMedium, color = TextSecondary) }
                }
                game.voting -> {
                    Text(stringResource(R.string.play_mole_voting), style = MaterialTheme.typography.headlineSmall, color = TextPrimary)
                    val total = game.votes.values.sum().coerceAtLeast(1)
                    LazyColumn(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        items(game.votes.entries.sortedByDescending { it.value }, key = { it.key }) { (name, votes) ->
                            VoteBar(name, votes, votes.toFloat() / total, Modifier.readable())
                        }
                    }
                }
                else -> PlayWaiting(stringResource(R.string.play_mole_playing))
            }
        }
        PartyPlay.Kind.CAPTION -> CaptionContent(game, original)
        PartyPlay.Kind.TRUTHS -> TruthsContent(game)
        PartyPlay.Kind.POTATO -> PotatoContent(game)
        PartyPlay.Kind.LIKELY -> LikelyContent(game)
        PartyPlay.Kind.CITIES -> CitiesContent(game)
        PartyPlay.Kind.MIME -> MimeContent(game)
        PartyPlay.Kind.DARE -> DareContent(game)
        PartyPlay.Kind.RATHER, PartyPlay.Kind.CLOSEST, PartyPlay.Kind.KNOW, PartyPlay.Kind.DICTIONARY,
        PartyPlay.Kind.TABOO, PartyPlay.Kind.WOLVES, PartyPlay.Kind.SEQUENCE,
        PartyPlay.Kind.MERCHANT, PartyPlay.Kind.TALK, PartyPlay.Kind.TIMELINE, PartyPlay.Kind.CLUE, PartyPlay.Kind.COMIC, PartyPlay.Kind.DUB,
        -> when (val table = game.table) {
            is ChoiceState -> when (game.kind) {
                PartyPlay.Kind.KNOW -> KnowContent(table, game.revealed, game.waiting)
                PartyPlay.Kind.DICTIONARY -> DictionaryContent(table, game.voting, game.revealed, game.waiting)
                else -> RatherContent(table, game.revealed, game.waiting)
            }
            is NumberState -> ClosestContent(table, original, game.revealed, game.waiting)
            is TabooState -> TabooContent(table, game.special?.name ?: "?", game.revealed)
            is WolvesState -> WolvesContent(table)
            is SequenceState -> SequenceContent(table)
            is MerchantState -> MerchantContent(table, photo)
            is StageState -> StageContent(table, dub = game.kind == PartyPlay.Kind.DUB, game.waiting, photo)
            is TimelineState -> TimelineContent(table, game.waiting, photo)
            is ClueState -> ClueContent(table, game.waiting, photo)
            is ComicState -> ComicContent(table, game.voting, game.revealed, game.waiting, photo)
            null -> Unit
        }
    }
}

/** Disegna e indovina: dopo un po' quante lettere ha la parola, poi anche la prima. */
@Composable
private fun DrawingHint(game: PartyPlay.State) {
    val word = game.secret ?: return
    fun now() = PartyPlay.hint(word, System.currentTimeMillis() - game.startedAtMillis)
    val hint by produceState(now(), game.round) {
        while (true) {
            value = now()
            delay(1_000)
        }
    }
    hint?.let { Text(stringResource(R.string.play_hint, it), style = MaterialTheme.typography.headlineSmall, color = Accent, maxLines = 2) }
}

/** La foto e, accanto, quante battute sono arrivate, poi le battute da votare e alla fine la vincente. */
@Composable
private fun CaptionContent(game: PartyPlay.State, original: PhotoItem?) {
    Row(horizontalArrangement = Arrangement.spacedBy(24.dp)) {
        if (original != null) {
            Box(Modifier.weight(1f).fillMaxHeight().background(SurfaceDark, Corners.Medium)) {
                PhotoContent(original, FitMode.CONTAIN, Modifier.fillMaxSize())
                game.best?.let { WinningCaption(it.text.orEmpty(), it.name, Modifier.align(Alignment.BottomCenter).padding(12.dp), small = true) }
            }
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (!game.voting && !game.revealed) {
                PlayWaiting(
                    if (game.entries.isEmpty()) stringResource(R.string.play_waiting_lines) else
                        "${quantityStringResource(R.plurals.play_captions, game.entries.size)}\n\n${answersText(game.entries.distinctBy { it.player }.size, game.waiting)}",
                )
                return@Column
            }
            val best = game.best
            when {
                best != null -> Text(
                    stringResource(R.string.play_caption_winner, best.name ?: "?"),
                    style = MaterialTheme.typography.headlineSmall,
                    color = Accent,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
                game.revealed -> BigText(stringResource(R.string.play_caption_none))
                else -> Column {
                    Text(stringResource(R.string.play_caption_vote), style = MaterialTheme.typography.headlineSmall, color = TextPrimary)
                    Text(answersText(game.entryVotes.values.sum(), game.waiting), style = MaterialTheme.typography.titleMedium, color = Accent)
                }
            }
            val shown = if (game.revealed) game.entries.sortedByDescending { game.entryVotes[it.id] ?: 0 } else game.entries
            // Alla fine l'ordine cambia: la lista riparte dall'alto, dalla vincente.
            key(game.revealed) {
                LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    items(shown, key = { it.id }) { entry ->
                        val won = entry.id == best?.id
                        Column(Modifier.fillMaxWidth().readable().background(if (won) AccentFill else SurfaceDark, Corners.Medium).padding(horizontal = 16.dp, vertical = 10.dp)) {
                            Text(entry.text.orEmpty(), style = MaterialTheme.typography.titleMedium, color = if (won) OnAccent else TextPrimary, maxLines = 3, overflow = TextOverflow.Ellipsis)
                            // Chi l'ha scritta si scopre solo alla fine: si vota la battuta, non la persona.
                            if (game.revealed) {
                                val votes = quantityStringResource(R.plurals.poll_votes, game.entryVotes[entry.id] ?: 0)
                                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                    Text(entry.name ?: "?", Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, color = if (won) OnAccent else TextSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Text(votes, style = MaterialTheme.typography.titleSmall, color = if (won) OnAccent else TextSecondary)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/** Didascalia vincente sopra la foto, come una vignetta: anche nello slideshow. */
@Composable
fun WinningCaption(text: String, name: String?, modifier: Modifier = Modifier, small: Boolean = false) {
    Column(
        modifier.background(Color.Black.copy(alpha = .72f), Corners.Medium).padding(horizontal = if (small) 14.dp else 24.dp, vertical = if (small) 8.dp else 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        val style = if (small) MaterialTheme.typography.titleMedium else MaterialTheme.typography.headlineSmall
        Text("«$text»", style = style, color = Color.White, textAlign = TextAlign.Center, maxLines = if (small) 5 else 3, overflow = TextOverflow.Ellipsis)
        if (name != null) Text("💬 $name", style = MaterialTheme.typography.bodyMedium, color = Accent, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** Le tre frasi con i voti; alla fine la bugia si accende. */
@Composable
private fun TruthsContent(game: PartyPlay.State) {
    val teller = game.special?.name ?: "?"
    if (game.statements.isEmpty()) {
        PlayWaiting(stringResource(R.string.play_truths_writing, teller))
        return
    }
    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(18.dp)) {
            Text(
                stringResource(R.string.play_truths_question, teller),
                Modifier.weight(1f),
                style = MaterialTheme.typography.headlineSmall,
                color = Accent,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            if (!game.revealed) Text(answersText(game.statementVotes.sum(), game.waiting), style = MaterialTheme.typography.titleMedium, color = TextSecondary)
        }
        val total = game.statementVotes.sum().coerceAtLeast(1)
        game.statements.forEachIndexed { index, statement ->
            val votes = game.statementVotes.getOrElse(index) { 0 }
            val lie = game.lie == index
            // Tre righe alte uguali: con frasi lunghe l'ultima non deve restare schiacciata.
            Box(Modifier.fillMaxWidth().weight(1f).background(if (lie) AccentFill else SurfaceDark, Corners.Medium)) {
                // Chi ha votato cosa si vede solo alla fine: prima farebbe cambiare idea.
                if (game.revealed && !lie) Box(Modifier.fillMaxHeight().fillMaxWidth(votes.toFloat() / total).background(SurfaceRaised, Corners.Medium))
                Row(Modifier.fillMaxSize().padding(horizontal = 24.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                    val color = if (lie) OnAccent else TextPrimary
                    Text("${index + 1}", style = MaterialTheme.typography.headlineMedium, color = if (lie) OnAccent else Accent)
                    val style = if (statement.length > LONG_STATEMENT) MaterialTheme.typography.titleMedium else MaterialTheme.typography.titleLarge
                    Text(statement, Modifier.weight(1f), style = style, color = color, maxLines = 3, overflow = TextOverflow.Ellipsis)
                    if (game.revealed) {
                        Column(horizontalAlignment = Alignment.End) {
                            Text(stringResource(if (lie) R.string.play_truths_false else R.string.play_truths_true), style = MaterialTheme.typography.titleMedium, color = color)
                            Text(quantityStringResource(R.plurals.poll_votes, votes), style = MaterialTheme.typography.bodyMedium, color = if (lie) OnAccent else TextSecondary)
                        }
                    }
                }
            }
        }
    }
}

/** Chi ha in mano la patata, che trema; quando scoppia, la penitenza. */
@Composable
private fun PotatoContent(game: PartyPlay.State) {
    val reduced = LocalReducedMotion.current
    val shake = if (reduced || game.revealed) 0f else {
        val transition = rememberInfiniteTransition(label = "patata")
        transition.animateFloat(-7f, 7f, infiniteRepeatable(tween(140, easing = LinearEasing), RepeatMode.Reverse), label = "tremolio").value
    }
    Column(
        Modifier.fillMaxSize().background(if (game.revealed) AccentFill else SurfaceDark, Corners.Large).padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        val name = game.special?.name ?: "?"
        val color = if (game.revealed) OnAccent else TextPrimary
        Text(if (game.revealed) "💥" else "🥔", style = MaterialTheme.typography.displayLarge.copy(fontSize = 96.sp, lineHeight = 110.sp), modifier = Modifier.graphicsLayer { rotationZ = shake })
        Spacer(Modifier.height(12.dp))
        if (!game.revealed) Text(stringResource(R.string.play_potato_holder), style = MaterialTheme.typography.headlineSmall, color = TextSecondary)
        Text(
            if (game.revealed) stringResource(R.string.play_potato_burst, name) else name,
            style = MaterialTheme.typography.displayMedium,
            color = color,
            textAlign = TextAlign.Center,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
        if (game.revealed) game.secret?.let {
            Spacer(Modifier.height(16.dp))
            Text(stringResource(R.string.play_potato_forfeit, it), style = MaterialTheme.typography.headlineMedium, color = color, textAlign = TextAlign.Center)
        }
    }
}

@Composable
internal fun BigText(text: String) {
    Text(text, style = MaterialTheme.typography.headlineMedium, color = Accent, maxLines = 3, overflow = TextOverflow.Ellipsis)
}

@Composable
internal fun PlayWaiting(text: String, large: Boolean = false) {
    Box(Modifier.fillMaxSize().background(SurfaceDark, Corners.Large), contentAlignment = Alignment.Center) {
        Text(
            text,
            style = if (large) MaterialTheme.typography.displayLarge else MaterialTheme.typography.headlineSmall,
            color = TextPrimary,
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(32.dp),
        )
    }
}

@Composable
private fun StoryLine(text: String, name: String?) {
    Column(Modifier.fillMaxWidth().readable().background(SurfaceDark, Corners.Medium).padding(horizontal = 20.dp, vertical = 12.dp)) {
        Text(text, style = MaterialTheme.typography.titleLarge, color = TextPrimary)
        if (name != null) Text(name, style = MaterialTheme.typography.bodyMedium, color = TextSecondary)
    }
}

@Composable
private fun WhisperCard(text: String?, drawing: String?, name: String?) {
    Column(Modifier.width(300.dp).readable(Corners.Medium), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (drawing != null) {
            DrawingCanvas(drawing, Modifier.fillMaxWidth().aspectRatio(1f))
        } else {
            Box(Modifier.fillMaxWidth().aspectRatio(1f).background(SurfaceRaised, Corners.Medium).padding(20.dp), contentAlignment = Alignment.Center) {
                Text(text.orEmpty(), style = MaterialTheme.typography.headlineSmall, color = TextPrimary, textAlign = TextAlign.Center)
            }
        }
        Text(name ?: stringResource(R.string.play_whisper_start), style = MaterialTheme.typography.bodyMedium, color = TextSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun PhotoGrid(photos: List<PhotoItem>, empty: String?, columns: Int = 4) {
    if (photos.isEmpty()) {
        if (empty != null) PlayWaiting(empty)
        return
    }
    LazyVerticalGrid(columns = GridCells.Fixed(columns), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        gridItemsIndexed(photos.takeLast(MAX_GRID_PHOTOS), key = { _, photo -> photo.id }) { _, photo ->
            Column(Modifier.readable(Corners.Small), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                PhotoContent(photo, FitMode.CROP, Modifier.fillMaxWidth().aspectRatio(16f / 10f).background(SurfaceDark, Corners.Small), placeholder = false)
                photo.sender?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = TextSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis) }
            }
        }
    }
}

@Composable
internal fun VoteBar(label: String, votes: Int, fraction: Float, modifier: Modifier = Modifier) {
    Box(modifier.fillMaxWidth().height(54.dp).background(SurfaceDark, Corners.Medium)) {
        Box(Modifier.fillMaxHeight().fillMaxWidth(fraction.coerceIn(0f, 1f)).background(SurfaceRaised, Corners.Medium))
        Row(Modifier.fillMaxSize().padding(horizontal = 20.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(label, modifier = Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, color = TextPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(quantityStringResource(R.plurals.poll_votes, votes), style = MaterialTheme.typography.titleMedium, color = TextSecondary)
        }
    }
}

/** QR della festa e le monete dei primi tre, a lato del gioco. */
@Composable
private fun PlaySidePanel(play: PlayUiState, url: String?, modifier: Modifier) {
    Column(modifier.background(SurfaceDark, Corners.Medium).padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        if (url != null) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                QrCode(url, stringResource(R.string.phone_scan), size = 84.dp, padding = 6.dp)
                Text(stringResource(R.string.phone_scan), style = MaterialTheme.typography.bodySmall, color = TextSecondary, maxLines = 5, overflow = TextOverflow.Ellipsis)
            }
        }
        play.teams?.let { teams ->
            Kicker(stringResource(R.string.play_title_teams))
            teams.teams.forEachIndexed { index, team ->
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Box(Modifier.size(14.dp).background(TeamColors[index % TeamColors.size], CircleShape))
                    Text(team.name, modifier = Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = TextPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text("${team.points}", style = MaterialTheme.typography.titleMedium, color = TextPrimary)
                }
            }
        }
        val count = play.game?.entries?.size ?: 0
        // Nel mimo le parole indovinate si leggono già a fianco.
        if (count > 0 && play.game?.kind != PartyPlay.Kind.MIME) Text(quantityStringResource(R.plurals.play_contributions, count), style = MaterialTheme.typography.titleSmall, color = TextPrimary)
        if (play.coins.isNotEmpty()) {
            Kicker(stringResource(R.string.play_title_coins))
            play.coins.take(3).forEachIndexed { index, coins ->
                Row(Modifier.fillMaxWidth()) {
                    Text("${index + 1}. ${coins.name}", modifier = Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = TextPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(quantityStringResource(R.plurals.coins_count, coins.coins), style = MaterialTheme.typography.bodyMedium, color = TextSecondary)
                }
            }
        }
    }
}

/** Disegno di un telefono: tratti colorati su fondo bianco, nelle coordinate 0–1 della tela. */
@Composable
fun DrawingCanvas(drawing: String?, modifier: Modifier = Modifier) {
    val strokes = remember(drawing) { drawing?.let(PartyPlay::strokes).orEmpty() }
    Canvas(modifier.background(Color.White, Corners.Medium)) {
        val side = size.minDimension
        val width = side * .012f
        strokes.forEach { (color, points) ->
            val paint = DrawingColors.getOrElse(color) { DrawingColors[0] }
            if (points.size == 2) {
                drawCircle(paint, radius = width, center = Offset(points[0] * size.width, points[1] * size.height))
                return@forEach
            }
            val path = Path()
            path.moveTo(points[0] * size.width, points[1] * size.height)
            var index = 2
            while (index + 1 < points.size) {
                path.lineTo(points[index] * size.width, points[index + 1] * size.height)
                index += 2
            }
            drawPath(path, paint, style = Stroke(width = width, cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
    }
}

/** Foto nata in un gioco: la sua etichetta in alto al centro dello slideshow. */
@Composable
fun GameTagBadge(text: String) {
    Text(
        text,
        modifier = Modifier
            .background(AccentFill, Corners.Large)
            .padding(horizontal = 24.dp, vertical = 10.dp),
        style = MaterialTheme.typography.titleMedium,
        color = OnAccent,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
    )
}

/** Caccia al QR: il codice grande in basso a destra finché qualcuno non lo trova. */
@Composable
fun BoxScope.TreasureOverlay(url: String, finders: List<String> = emptyList()) {
    Column(
        Modifier.align(Alignment.BottomEnd).padding(36.dp)
            .background(SurfaceRaised.copy(alpha = .96f), Corners.Large)
            .padding(20.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text(stringResource(R.string.treasure_title), style = MaterialTheme.typography.titleMedium, color = Accent, textAlign = TextAlign.Center)
        QrCode(url, stringResource(R.string.treasure_title), size = 220.dp)
        if (finders.isNotEmpty()) Text(stringResource(R.string.treasure_found, finders.joinToString(" · ")), style = MaterialTheme.typography.bodyMedium, color = TextPrimary)
    }
}

// ---------------------------------------------------------------------------------------------
// Torneo delle foto
// ---------------------------------------------------------------------------------------------

/** Torneo a eliminazione: due foto alla volta, i telefoni votano, la più votata passa il turno. */
@Composable
fun TournamentScreen(photos: List<PhotoItem>, play: PhonePlay?, onBack: () -> Unit) {
    val entrants = remember { photos.shuffled().take(if (photos.size >= 8) 8 else 4) }
    var round by remember { mutableStateOf(entrants) }
    var winners by remember { mutableStateOf(emptyList<PhotoItem>()) }
    var match by remember { mutableIntStateOf(0) }
    StopPhoneGameOnExit(play, active = true)
    val question = stringResource(R.string.tournament_question)
    val choices = listOf(stringResource(R.string.tournament_a), stringResource(R.string.tournament_b))
    val champion = round.singleOrNull()
    // Con meno di quattro foto il torneo non parte: ai telefoni non si chiede nulla.
    val pair = if (entrants.size >= 4 && champion == null && round.size >= 2) round[match * 2] to round[match * 2 + 1] else null
    LaunchedEffect(pair?.first?.id, pair?.second?.id) {
        if (pair != null) play?.game?.askPoll(question, choices)
    }
    val tally by produceState(listOf(0, 0), play, pair) {
        while (true) {
            value = play?.game?.tally()?.takeIf { it.size == 2 } ?: listOf(0, 0)
            delay(500)
        }
    }
    Column(Modifier.fillMaxSize().stage().padding(horizontal = 48.dp, vertical = 36.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
        Row(Modifier.fillMaxWidth()) {
            SectionTitle(
                stringResource(R.string.party_games_kicker),
                stringResource(R.string.play_title_tournament),
                when {
                    entrants.size < 4 || play == null -> stringResource(if (play == null) R.string.games_poll_unavailable else R.string.tournament_need)
                    champion != null -> stringResource(R.string.tournament_champion)
                    round.size == 2 -> stringResource(R.string.tournament_final)
                    round.size == 4 -> stringResource(R.string.tournament_semi)
                    else -> stringResource(R.string.tournament_quarter)
                },
                modifier = Modifier.weight(1f),
            )
            Spacer(Modifier.width(16.dp))
            TvButton(stringResource(R.string.action_back), onBack, modifier = if (pair == null) Modifier.initialFocus() else Modifier, icon = Icons.AutoMirrored.Rounded.ArrowBack)
        }
        if (entrants.size < 4 || play == null) return@Column
        if (champion != null) {
            PhotoContent(champion, FitMode.CONTAIN, Modifier.fillMaxWidth().weight(1f).background(SurfaceDark, Corners.Large))
            return@Column
        }
        if (pair == null) return@Column
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(24.dp)) {
            listOf(pair.first, pair.second).forEachIndexed { index, photo ->
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    PhotoContent(photo, FitMode.CONTAIN, Modifier.fillMaxWidth().weight(1f).background(SurfaceDark, Corners.Medium))
                    ChoiceLabel("${choices[index]} · ${quantityStringResource(R.plurals.poll_votes, tally.getOrElse(index) { 0 })}", highlighted = tally.getOrElse(index) { 0 } > tally.getOrElse(1 - index) { 0 })
                }
            }
        }
        TvButton(
            stringResource(R.string.tournament_next),
            onClick = {
                val votes = play.game.tally()
                val first = votes.getOrElse(0) { 0 }
                val second = votes.getOrElse(1) { 0 }
                val winner = when {
                    first > second -> pair.first
                    second > first -> pair.second
                    else -> listOf(pair.first, pair.second).random()
                }
                val next = winners + winner
                if (match * 2 + 2 >= round.size) {
                    round = next
                    winners = emptyList()
                    match = 0
                    if (next.size == 1) play.game.stop()
                } else {
                    winners = next
                    match++
                }
            },
            modifier = Modifier.initialFocus(pair.first.id),
            icon = Icons.Rounded.Check,
            selected = true,
        )
    }
}

// ---------------------------------------------------------------------------------------------
// Scommesse
// ---------------------------------------------------------------------------------------------

private class BetPreset(val question: String, val choices: List<String>?)

/** Scommesse con i telefoni: si scommette, si chiude, e chi aveva ragione vince monete. */
@Composable
fun BetsScreen(play: PhonePlay?, candidates: () -> List<String>, onSettle: (Int) -> Int, onBack: () -> Unit) {
    val presets = listOf(
        BetPreset(stringResource(R.string.bets_q_cake), null),
        BetPreset(stringResource(R.string.bets_q_last), null),
        BetPreset(stringResource(R.string.bets_q_song), stringResource(R.string.bets_c_song).split('|')),
        BetPreset(stringResource(R.string.bets_q_photos), stringResource(R.string.bets_c_photos).split('|')),
        BetPreset(stringResource(R.string.bets_q_speech), stringResource(R.string.bets_c_speech).split('|')),
    )
    var question by remember { mutableStateOf<String?>(null) }
    var choices by remember { mutableStateOf(emptyList<String>()) }
    var closed by remember { mutableStateOf(false) }
    var winners by remember { mutableStateOf<Int?>(null) }
    StopPhoneGameOnExit(play, active = question != null)
    val names = rememberCandidates(candidates)
    val firstReady = remember(question) { presets.indexOfFirst { it.choices != null || names.size >= 2 } }
    Column(Modifier.fillMaxSize().stage().padding(horizontal = 48.dp, vertical = 36.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
        Row(Modifier.fillMaxWidth()) {
            SectionTitle(
                stringResource(R.string.party_games_kicker),
                question ?: stringResource(R.string.play_title_bets),
                when {
                    play == null -> stringResource(R.string.games_poll_unavailable)
                    question == null -> stringResource(R.string.bets_choose)
                    winners != null -> quantityStringResource(R.plurals.bets_winners, winners!!)
                    closed -> stringResource(R.string.bets_outcome)
                    else -> stringResource(R.string.play_body_bets)
                },
                modifier = Modifier.weight(1f),
            )
            Spacer(Modifier.width(16.dp))
            TvButton(stringResource(R.string.action_back), onBack, modifier = if (play == null) Modifier.initialFocus() else Modifier, icon = Icons.AutoMirrored.Rounded.ArrowBack)
        }
        if (play == null) return@Column
        val current = question
        if (current == null) {
            LazyColumn(verticalArrangement = Arrangement.spacedBy(10.dp), contentPadding = PaddingValues(vertical = 6.dp)) {
                itemsIndexed(presets) { index, preset ->
                    TvButton(
                        preset.question,
                        onClick = {
                            val options = preset.choices ?: candidates().shuffled().take(4)
                            if (options.size >= 2) {
                                question = preset.question
                                choices = options
                                closed = false
                                winners = null
                                play.game.askPoll(preset.question, options)
                            }
                        },
                        modifier = if (index == firstReady) Modifier.initialFocus() else Modifier,
                        icon = Icons.Rounded.Payments,
                        enabled = preset.choices != null || names.size >= 2,
                    )
                }
            }
            return@Column
        }
        val tally by produceState(emptyList<Int>(), play, current) {
            while (true) {
                value = play.game.tally()
                delay(500)
            }
        }
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(28.dp)) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                choices.forEachIndexed { index, choice ->
                    val votes = tally.getOrElse(index) { 0 }
                    if (closed && winners == null) {
                        // Si sceglie com'è andata: chi l'aveva detto vince le monete.
                        TvButton(
                            "$choice · ${quantityStringResource(R.plurals.poll_votes, votes)}",
                            { winners = onSettle(index) },
                            modifier = Modifier.fillMaxWidth().then(if (index == 0) Modifier.initialFocus(current to closed) else Modifier),
                        )
                    } else {
                        VoteBar(choice, votes, if (closed) votes.toFloat() / tally.sum().coerceAtLeast(1) else 0f)
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    if (!closed) {
                        TvButton(stringResource(R.string.bets_close), { closed = true; play.game.reveal() }, modifier = Modifier.initialFocus(current), icon = Icons.Rounded.Check, selected = true)
                    }
                    if (winners != null || !closed) {
                        TvButton(stringResource(R.string.bets_new), { play.game.stop(); question = null }, modifier = if (winners != null) Modifier.initialFocus(winners) else Modifier, icon = Icons.Rounded.Refresh)
                    }
                }
            }
            PhonePlayPanel(play, revealed = false, modifier = Modifier.width(340.dp))
        }
    }
}

// ---------------------------------------------------------------------------------------------
// Roulette dei brindisi
// ---------------------------------------------------------------------------------------------

/** La roulette sceglie chi fa il prossimo brindisi; il nome arriva anche sui telefoni. */
@Composable
fun ToastScreen(candidates: () -> List<String>, onAnnounce: (String) -> Unit, onBack: () -> Unit) {
    var shown by remember { mutableStateOf<String?>(null) }
    var spinning by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val reduced = LocalReducedMotion.current
    val names = rememberCandidates(candidates)
    Column(Modifier.fillMaxSize().stage().padding(horizontal = 48.dp, vertical = 36.dp), verticalArrangement = Arrangement.spacedBy(24.dp)) {
        Row(Modifier.fillMaxWidth()) {
            SectionTitle(
                stringResource(R.string.party_games_kicker),
                stringResource(R.string.play_title_toast),
                if (names.isEmpty()) stringResource(R.string.lottery_none) else stringResource(R.string.play_body_toast),
                modifier = Modifier.weight(1f),
            )
            Spacer(Modifier.width(16.dp))
            TvButton(stringResource(R.string.action_back), onBack, modifier = if (names.isEmpty()) Modifier.initialFocus() else Modifier, icon = Icons.AutoMirrored.Rounded.ArrowBack)
        }
        Box(Modifier.fillMaxWidth().weight(1f).background(SurfaceDark, Corners.Large), contentAlignment = Alignment.Center) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
                Icon(Icons.Rounded.WineBar, contentDescription = null, tint = Accent, modifier = Modifier.size(64.dp))
                Text(
                    shown?.let { if (spinning) it else stringResource(R.string.toast_winner, it) } ?: stringResource(R.string.toast_ready),
                    style = MaterialTheme.typography.displayMedium,
                    color = TextPrimary,
                    textAlign = TextAlign.Center,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        TvButton(
            stringResource(R.string.toast_spin),
            onClick = {
                if (spinning || names.isEmpty()) return@TvButton
                val winner = names.random()
                spinning = true
                scope.launch {
                    if (!reduced) {
                        val start = System.nanoTime()
                        while (System.nanoTime() - start < TOAST_SPIN_NANOS) {
                            shown = names.random()
                            delay(85)
                        }
                    }
                    shown = winner
                    spinning = false
                    onAnnounce(winner)
                }
            },
            modifier = if (names.isNotEmpty()) Modifier.initialFocus() else Modifier,
            icon = Icons.Rounded.WineBar,
            selected = true,
            enabled = names.isNotEmpty(),
        )
    }
}

// ---------------------------------------------------------------------------------------------
// Monete della festa
// ---------------------------------------------------------------------------------------------

@Composable
fun CoinsScreen(coins: List<PartyPlay.Coins>, onBack: () -> Unit) {
    Column(Modifier.fillMaxSize().stage().padding(horizontal = 48.dp, vertical = 36.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
        Row(Modifier.fillMaxWidth()) {
            SectionTitle(stringResource(R.string.party_games_kicker), stringResource(R.string.play_title_coins), stringResource(R.string.coins_how), modifier = Modifier.weight(1f))
            Spacer(Modifier.width(16.dp))
            TvButton(stringResource(R.string.action_back), onBack, modifier = Modifier.initialFocus(), icon = Icons.AutoMirrored.Rounded.ArrowBack)
        }
        if (coins.isEmpty()) {
            PlayWaiting(stringResource(R.string.coins_empty))
            return@Column
        }
        LazyColumn(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            itemsIndexed(coins) { index, entry ->
                Row(
                    Modifier.fillMaxWidth().readable().background(if (index == 0) AccentFill else SurfaceDark, Corners.Medium).padding(horizontal = 24.dp, vertical = 14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    val color = if (index == 0) OnAccent else TextPrimary
                    Text("${index + 1}.", style = MaterialTheme.typography.headlineSmall, color = color, modifier = Modifier.width(56.dp))
                    Text(entry.name, style = MaterialTheme.typography.headlineSmall, color = color, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(quantityStringResource(R.plurals.coins_count, entry.coins), style = MaterialTheme.typography.titleLarge, color = color)
                }
            }
        }
    }
}

// ---------------------------------------------------------------------------------------------
// Bingo della festa
// ---------------------------------------------------------------------------------------------

/** Bingo che dura tutta la sera: le cartelle degli invitati, dalla più vicina alla tombola. */
@Composable
fun BingoScreen(partyActive: Boolean, bingo: PartyBingo.State?, url: String?, onStart: () -> Unit, onFinish: () -> Unit, onBack: () -> Unit) {
    Column(Modifier.fillMaxSize().stage().padding(horizontal = 48.dp, vertical = 36.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
        Row(Modifier.fillMaxWidth()) {
            SectionTitle(
                stringResource(R.string.party_games_kicker),
                stringResource(R.string.play_title_bingo),
                stringResource(if (!partyActive) R.string.games_poll_unavailable else if (bingo?.finished == true) R.string.bingo_over else R.string.play_body_bingo),
                modifier = Modifier.weight(1f),
            )
            Spacer(Modifier.width(16.dp))
            TvButton(stringResource(R.string.action_back), onBack, modifier = if (!partyActive) Modifier.initialFocus() else Modifier, icon = Icons.AutoMirrored.Rounded.ArrowBack)
        }
        if (!partyActive) return@Column
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(28.dp)) {
            Box(Modifier.weight(1f).fillMaxHeight()) {
                when {
                    bingo == null -> PlayWaiting(stringResource(R.string.bingo_intro))
                    bingo.cards.isEmpty() -> PlayWaiting(stringResource(R.string.bingo_empty))
                    else -> LazyVerticalGrid(
                        columns = GridCells.Fixed(3),
                        horizontalArrangement = Arrangement.spacedBy(14.dp),
                        verticalArrangement = Arrangement.spacedBy(14.dp),
                    ) { gridItemsIndexed(bingo.cards) { index, card -> BingoCard(index, card) } }
                }
            }
            if (url != null) QrPanel(url, Modifier.width(280.dp))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            val playing = bingo != null && !bingo.finished
            if (playing) TvButton(stringResource(R.string.bingo_finish), onFinish, modifier = Modifier.initialFocus("gioco"), icon = Icons.Rounded.Check, selected = true)
            else TvButton(stringResource(if (bingo == null) R.string.bingo_start else R.string.bingo_again), onStart, modifier = Modifier.initialFocus("inizio"), icon = Icons.Rounded.GridOn, selected = true)
        }
    }
}

@Composable
private fun BingoCard(index: Int, card: PartyBingo.Card) {
    Row(
        Modifier.fillMaxWidth().readable().background(if (card.full) AccentFill else SurfaceDark, Corners.Medium).padding(14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        val color = if (card.full) OnAccent else TextPrimary
        // La cartella in piccolo: quali caselle ha già visto.
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            card.marks.chunked(PartyBingo.SIDE).forEach { row ->
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    row.forEach { marked -> Box(Modifier.size(16.dp).background(if (marked) (if (card.full) OnAccent else Accent) else SurfaceRaised, RoundedCornerShape(4.dp))) }
                }
            }
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text("${index + 1}. ${card.name}", style = MaterialTheme.typography.titleMedium, color = color, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(
                when {
                    card.full -> stringResource(R.string.bingo_full)
                    card.line -> stringResource(R.string.bingo_line)
                    else -> quantityStringResource(R.plurals.bingo_spotted, card.marks.count { it })
                },
                style = MaterialTheme.typography.bodyMedium,
                color = if (card.full) OnAccent else if (card.line) Accent else TextSecondary,
                maxLines = 2,
            )
        }
    }
}

/** Il QR della festa, per chi arriva a gioco iniziato. */
@Composable
internal fun QrPanel(url: String, modifier: Modifier, size: Dp = 180.dp, text: String = stringResource(R.string.phone_scan)) {
    Column(modifier.background(SurfaceDark, Corners.Medium).padding(20.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        QrCode(url, text, size = size)
        Text(text, style = MaterialTheme.typography.bodyMedium, color = TextSecondary, textAlign = TextAlign.Center)
    }
}

// ---------------------------------------------------------------------------------------------
// Sfida a squadre
// ---------------------------------------------------------------------------------------------

/** Colori delle squadre, nello stesso ordine della pagina dei telefoni. */
private val TeamColors = listOf(Color(0xFFFF5A5F), Color(0xFF3DA9FC), Color(0xFF4CD787), Color(0xFFFFC145))

/** Tabellone della sfida: si scelgono le squadre, poi i punti di ogni gioco si sommano qui. */
@Composable
fun TeamsScreen(
    partyActive: Boolean,
    teams: PartyTeams.State?,
    url: String?,
    onStart: (List<String>) -> Unit,
    onPoint: (Int) -> Unit,
    onFinish: () -> Unit,
    onStop: () -> Unit,
    onBack: () -> Unit,
) {
    val presets = listOf(R.string.teams_set_couple, R.string.teams_set_family, R.string.teams_set_ages, R.string.teams_set_colors, R.string.teams_set_tables)
        .map { stringResource(it).split('|') }
    Column(Modifier.fillMaxSize().stage().padding(horizontal = 48.dp, vertical = 36.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
        Row(Modifier.fillMaxWidth()) {
            SectionTitle(
                stringResource(R.string.party_games_kicker),
                stringResource(R.string.play_title_teams),
                when {
                    !partyActive -> stringResource(R.string.games_poll_unavailable)
                    teams == null -> stringResource(R.string.teams_choose)
                    teams.finished -> null
                    else -> stringResource(R.string.teams_how)
                },
                modifier = Modifier.weight(1f),
            )
            Spacer(Modifier.width(16.dp))
            TvButton(stringResource(R.string.action_back), onBack, modifier = if (!partyActive) Modifier.initialFocus() else Modifier, icon = Icons.AutoMirrored.Rounded.ArrowBack)
        }
        if (!partyActive) return@Column
        if (teams == null) {
            LazyColumn(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(12.dp), contentPadding = PaddingValues(vertical = 6.dp)) {
                itemsIndexed(presets) { index, names ->
                    TvButton(names.joinToString("  ·  "), { onStart(names) }, modifier = if (index == 0) Modifier.initialFocus() else Modifier, icon = Icons.Rounded.Groups)
                }
            }
            Text(stringResource(R.string.teams_custom), style = MaterialTheme.typography.bodyLarge, color = TextSecondary)
            return@Column
        }
        if (teams.finished) {
            val names = teams.leaders.joinToString(" · ") { it.name }
            BigText(
                when (teams.leaders.size) {
                    0 -> stringResource(R.string.teams_nobody)
                    1 -> stringResource(R.string.teams_winner, names)
                    else -> stringResource(R.string.teams_tie, names)
                },
            )
        }
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(20.dp)) {
            val most = teams.teams.maxOf { it.points }.coerceAtLeast(1)
            teams.teams.forEachIndexed { index, team ->
                val color = TeamColors[index % TeamColors.size]
                FocusSurface(
                    onClick = { onPoint(index) },
                    modifier = Modifier.weight(1f).fillMaxHeight().then(if (index == 0 && !teams.finished) Modifier.initialFocus("squadre") else Modifier),
                    enabled = !teams.finished,
                ) { focused ->
                    Column(Modifier.fillMaxSize().padding(top = 16.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        val text = if (focused) OnFocus else TextPrimary
                        Text(team.name, Modifier.padding(horizontal = 12.dp), style = MaterialTheme.typography.titleLarge, color = text, textAlign = TextAlign.Center,
                            // Stesso spazio per tutti i nomi: le colonne partono tutte alla stessa altezza.
                            minLines = if (teams.teams.size > 2) 2 else 1, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        Text(quantityStringResource(R.plurals.teams_members, team.members), style = MaterialTheme.typography.bodyMedium, color = if (focused) OnFocus else TextSecondary)
                        Text("${team.points}", style = MaterialTheme.typography.displayMedium, color = text)
                        // La colonna sale con i punti, come un termometro, sotto ai numeri per non coprirli.
                        Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.BottomCenter) {
                            Box(Modifier.fillMaxWidth().fillMaxHeight((team.points.toFloat() / most).coerceAtLeast(.04f)).background(color))
                        }
                    }
                }
            }
            if (url != null && !teams.finished) QrPanel(url, Modifier.width(220.dp), size = 140.dp)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            if (teams.finished) {
                TvButton(stringResource(R.string.teams_rematch), { onStart(teams.teams.map { it.name }) }, modifier = Modifier.initialFocus("fine"), icon = Icons.Rounded.Refresh, selected = true)
                TvButton(stringResource(R.string.teams_other), onStop, icon = Icons.Rounded.Groups)
            } else {
                TvButton(stringResource(R.string.teams_finish), onFinish, icon = Icons.Rounded.EmojiEvents, selected = true)
            }
        }
    }
}

private const val GUESSES_SHOWN = 6
private const val LONG_STATEMENT = 50
private const val MAX_WALL = 20
private const val MAX_GRID_PHOTOS = 24
private const val TOAST_SPIN_NANOS = 3_000_000_000L
