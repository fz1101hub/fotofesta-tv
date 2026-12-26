package it.fotofesta.tv.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Movie
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import it.fotofesta.tv.R
import it.fotofesta.tv.media.PartyRecap
import it.fotofesta.tv.model.FitMode
import it.fotofesta.tv.model.PhotoItem
import it.fotofesta.tv.model.PhotoRef
import it.fotofesta.tv.model.RecapPlan
import it.fotofesta.tv.model.SourceType
import kotlin.math.max

/**
 * Video ricordo: si sceglie la durata, la TV lo monta mentre la festa va avanti, e alla fine un QR lo
 * fa guardare e scaricare sui telefoni.
 */
@Composable
fun RecapScreen(
    recap: PartyRecap.State,
    /** Perché il video non si può fare adesso; null se si può. */
    obstacle: String?,
    /** Pagina del video per i telefoni; null se la rete non è pronta. */
    url: String?,
    onCreate: (length: RecapPlan.Length, music: Boolean) -> Unit,
    onCancel: () -> Unit,
    onAudible: (Boolean) -> Unit,
    onBack: () -> Unit,
) {
    var watching by rememberSaveable { mutableStateOf(false) }
    val ready = recap as? PartyRecap.State.Ready
    if (watching && ready != null) {
        BackHandler { watching = false }
        VideoSlide(
            item = PhotoItem(
                id = "recap",
                title = stringResource(R.string.recap_title),
                ref = PhotoRef.LocalFile(ready.file.absolutePath),
                source = SourceType.GUESTS,
                video = true,
            ),
            fitMode = FitMode.CONTAIN,
            active = true,
            playing = true,
            sound = true,
            loop = false,
            onEnded = { watching = false },
            onAudible = onAudible,
            modifier = Modifier.fillMaxSize(),
        )
        return
    }
    Column(
        Modifier.fillMaxSize().background(Background).padding(horizontal = 48.dp, vertical = 36.dp),
        verticalArrangement = Arrangement.spacedBy(28.dp),
    ) {
        ShowHeader(
            stringResource(R.string.recap_title),
            if (ready == null) stringResource(R.string.recap_body) else null,
            onBack,
            focusBack = obstacle != null && recap !is PartyRecap.State.Working && ready == null,
        )
        // Ogni stato ha i suoi pulsanti: quando cambia, il fuoco va sul primo di quelli nuovi.
        key(recap::class) {
            when (recap) {
                PartyRecap.State.None, is PartyRecap.State.Failed -> Setup(recap as? PartyRecap.State.Failed, obstacle, onCreate)
                is PartyRecap.State.Working -> Working(recap.progress, onCancel)
                is PartyRecap.State.Ready -> Ready(recap, url, onWatch = { watching = true }, onAgain = onCancel)
            }
        }
    }
}

@Composable
private fun Setup(failed: PartyRecap.State.Failed?, obstacle: String?, onCreate: (RecapPlan.Length, Boolean) -> Unit) {
    var long by rememberSaveable { mutableStateOf(false) }
    var music by rememberSaveable { mutableStateOf(true) }
    Column(Modifier.widthIn(max = 640.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        if (failed != null) {
            Text(
                stringResource(
                    when (failed.reason) {
                        PartyRecap.Problem.SPACE -> R.string.recap_failed_space
                        PartyRecap.Problem.ENCODER -> R.string.recap_failed
                        PartyRecap.Problem.PHOTO_REMOVED -> R.string.recap_removed
                    }
                ),
                style = MaterialTheme.typography.titleMedium,
                color = ErrorText,
            )
        }
        if (obstacle != null) {
            Text(obstacle, style = MaterialTheme.typography.titleMedium, color = TextPrimary)
            return@Column
        }
        SettingsItem(
            stringResource(R.string.recap_length),
            { long = !long },
            value = stringResource(if (long) R.string.recap_length_long else R.string.recap_length_short),
        )
        SettingsItem(
            stringResource(R.string.recap_music),
            { music = !music },
            checked = music,
        )
        TvButton(
            stringResource(R.string.recap_create),
            { onCreate(if (long) RecapPlan.Length.LONG else RecapPlan.Length.SHORT, music) },
            modifier = Modifier.padding(top = 10.dp).initialFocus(),
            icon = Icons.Rounded.Movie,
        )
    }
}

@Composable
private fun Working(progress: Int, onCancel: () -> Unit) {
    Column(Modifier.widthIn(max = 640.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.recap_working), style = MaterialTheme.typography.headlineSmall, color = TextPrimary, modifier = Modifier.weight(1f))
            Text("$progress%", style = MaterialTheme.typography.headlineSmall, color = Accent)
        }
        Box(Modifier.fillMaxWidth().height(12.dp).clip(CircleShape).background(SurfaceRaised)) {
            Box(Modifier.fillMaxWidth(progress / 100f).fillMaxHeight().background(Accent))
        }
        Text(stringResource(R.string.recap_working_body), style = MaterialTheme.typography.bodyLarge, color = TextSecondary)
        TvButton(stringResource(R.string.pin_cancel), onCancel, modifier = Modifier.initialFocus())
    }
}

@Composable
private fun Ready(recap: PartyRecap.State.Ready, url: String?, onWatch: () -> Unit, onAgain: () -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(44.dp), verticalAlignment = Alignment.CenterVertically) {
        if (url != null) {
            QrCode(url, stringResource(R.string.recap_qr), Modifier.clip(RoundedCornerShape(16.dp)), size = 260.dp, padding = 16.dp)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Text(stringResource(R.string.recap_ready), style = MaterialTheme.typography.headlineMedium, color = TextPrimary)
            Text(stringResource(R.string.recap_ready_body), style = MaterialTheme.typography.bodyLarge, color = TextSecondary)
            Text(
                stringResource(R.string.recap_details, "%d:%02d".format(recap.seconds / 60, recap.seconds % 60), max(1, (recap.sizeBytes / 1_000_000).toInt())),
                style = MaterialTheme.typography.titleMedium,
                color = Accent,
            )
            Row(Modifier.padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                TvButton(stringResource(R.string.recap_watch), onWatch, modifier = Modifier.initialFocus(), icon = Icons.Rounded.PlayArrow)
                TvButton(stringResource(R.string.recap_again), onAgain, icon = Icons.Rounded.Refresh)
            }
        }
    }
}
