package it.fotofesta.tv.ui

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.AutoStories
import androidx.compose.material.icons.rounded.Newspaper
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import it.fotofesta.tv.R
import it.fotofesta.tv.media.PartySouvenir
import it.fotofesta.tv.model.SouvenirPlan

/** Fumetto e copertina di rivista con le foto della festa: ogni pressione è una versione nuova. */
@Composable
fun SouvenirScreen(
    souvenir: PartySouvenir.State,
    /** Perché adesso non si può fare; null se si può. */
    obstacle: String?,
    /** Pagina del ricordo per i telefoni; null se la rete non è pronta. */
    url: String?,
    onCreate: (SouvenirPlan.Kind) -> Unit,
    onBack: () -> Unit,
) {
    val ready = souvenir.ready
    // Dalla scelta alla pagina i pulsanti cambiano: il fuoco va sul primo di quelli nuovi.
    key(ready == null) {
        if (ready != null) Page(ready, souvenir, url, onCreate, onBack) else Choice(souvenir, obstacle, onCreate, onBack)
    }
}

@Composable
private fun Choice(souvenir: PartySouvenir.State, obstacle: String?, onCreate: (SouvenirPlan.Kind) -> Unit, onBack: () -> Unit) {
    Column(
        Modifier.fillMaxSize().background(Background).padding(horizontal = 48.dp, vertical = 36.dp),
        verticalArrangement = Arrangement.spacedBy(28.dp),
    ) {
        ShowHeader(stringResource(R.string.show_souvenir), stringResource(R.string.souvenir_intro), onBack, focusBack = obstacle != null)
        Column(Modifier.widthIn(max = 640.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Problem(souvenir)
            if (obstacle != null) {
                Text(obstacle, style = MaterialTheme.typography.titleMedium, color = TextPrimary)
            } else {
                Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    TvButton(stringResource(R.string.souvenir_comic), { onCreate(SouvenirPlan.Kind.COMIC) }, modifier = Modifier.initialFocus(), icon = Icons.Rounded.AutoStories)
                    TvButton(stringResource(R.string.souvenir_cover), { onCreate(SouvenirPlan.Kind.COVER) }, icon = Icons.Rounded.Newspaper)
                }
                if (souvenir.working) Text(stringResource(R.string.souvenir_working), style = MaterialTheme.typography.titleMedium, color = TextSecondary)
            }
        }
    }
}

@Composable
private fun Page(
    ready: PartySouvenir.Ready,
    souvenir: PartySouvenir.State,
    url: String?,
    onCreate: (SouvenirPlan.Kind) -> Unit,
    onBack: () -> Unit,
) {
    val comic = ready.kind == SouvenirPlan.Kind.COMIC
    Row(
        Modifier.fillMaxSize().background(Background).padding(horizontal = 40.dp, vertical = 28.dp),
        horizontalArrangement = Arrangement.spacedBy(28.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.weight(1f).fillMaxHeight(), contentAlignment = Alignment.Center) {
            Image(
                remember(ready) { ready.picture.asImageBitmap() },
                contentDescription = stringResource(if (comic) R.string.souvenir_comic else R.string.souvenir_cover),
                contentScale = ContentScale.Fit,
                modifier = Modifier.fillMaxSize(),
            )
        }
        Column(Modifier.width(236.dp), verticalArrangement = Arrangement.spacedBy(12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            if (url != null) {
                QrCode(url, stringResource(R.string.souvenir_qr), Modifier.clip(RoundedCornerShape(14.dp)), size = 148.dp, padding = 12.dp)
                Text(stringResource(R.string.souvenir_qr), style = MaterialTheme.typography.titleSmall, color = TextPrimary, textAlign = TextAlign.Center)
            }
            TvButton(stringResource(R.string.souvenir_again), { onCreate(ready.kind) }, modifier = Modifier.initialFocus(), icon = Icons.Rounded.Refresh)
            TvButton(
                stringResource(if (comic) R.string.souvenir_cover else R.string.souvenir_comic),
                { onCreate(if (comic) SouvenirPlan.Kind.COVER else SouvenirPlan.Kind.COMIC) },
                icon = if (comic) Icons.Rounded.Newspaper else Icons.Rounded.AutoStories,
            )
            TvButton(stringResource(R.string.action_back), onBack, icon = Icons.AutoMirrored.Rounded.ArrowBack)
            if (souvenir.working) Text(stringResource(R.string.souvenir_working), style = MaterialTheme.typography.bodyMedium, color = TextSecondary, textAlign = TextAlign.Center)
            Problem(souvenir)
        }
    }
}

@Composable
private fun Problem(souvenir: PartySouvenir.State) {
    val text = when (souvenir.problem) {
        PartySouvenir.Problem.DRAWING -> R.string.souvenir_failed
        PartySouvenir.Problem.PHOTO_REMOVED -> R.string.souvenir_removed
        null -> return
    }
    Text(stringResource(text), style = MaterialTheme.typography.titleMedium, color = ErrorText)
}
