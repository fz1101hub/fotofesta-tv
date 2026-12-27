package it.fotofesta.tv.ui

import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.automirrored.rounded.MenuBook
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import it.fotofesta.tv.R
import it.fotofesta.tv.media.PartyBook
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Fotolibro della festa: si crea, si sfoglia sullo schermo e si scarica in PDF con il QR. */
@Composable
fun BookScreen(
    book: PartyBook.State,
    /** Perché adesso non si può fare; null se si può. */
    obstacle: String?,
    /** Pagina del fotolibro per i telefoni; null se la rete non è pronta. */
    url: String?,
    loadPage: (Int) -> ByteArray?,
    onCreate: () -> Unit,
    onCancel: () -> Unit,
    onBack: () -> Unit,
) {
    // Ogni stato ha i suoi pulsanti: quando cambia, il fuoco va sul primo di quelli nuovi.
    key(book::class) {
        if (book is PartyBook.State.Ready) {
            Reader(book, url, loadPage, onAgain = onCreate, onBack = onBack)
        } else {
            Column(
                Modifier.fillMaxSize().background(Background).padding(horizontal = 48.dp, vertical = 36.dp),
                verticalArrangement = Arrangement.spacedBy(28.dp),
            ) {
                ShowHeader(stringResource(R.string.book_title), stringResource(R.string.book_body), onBack, focusBack = obstacle != null && book !is PartyBook.State.Working)
                if (book is PartyBook.State.Working) Working(book.progress, onCancel) else Start((book as? PartyBook.State.Failed)?.reason, obstacle, onCreate)
            }
        }
    }
}

@Composable
private fun Start(problem: PartyBook.Problem?, obstacle: String?, onCreate: () -> Unit) {
    Column(Modifier.widthIn(max = 640.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        problem?.let {
            val text = when (it) {
                PartyBook.Problem.SPACE -> R.string.book_failed_space
                PartyBook.Problem.DRAWING -> R.string.book_failed
                PartyBook.Problem.PHOTO_REMOVED -> R.string.book_removed
            }
            Text(stringResource(text), style = MaterialTheme.typography.titleMedium, color = ErrorText)
        }
        if (obstacle != null) Text(obstacle, style = MaterialTheme.typography.titleMedium, color = TextPrimary)
        else TvButton(stringResource(R.string.book_create), onCreate, modifier = Modifier.initialFocus(), icon = Icons.AutoMirrored.Rounded.MenuBook)
    }
}

@Composable
private fun Working(progress: Int, onCancel: () -> Unit) {
    Column(Modifier.widthIn(max = 640.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.book_working), style = MaterialTheme.typography.headlineSmall, color = TextPrimary, modifier = Modifier.weight(1f))
            Text("$progress%", style = MaterialTheme.typography.headlineSmall, color = Accent)
        }
        Box(Modifier.fillMaxWidth().height(12.dp).clip(CircleShape).background(SurfaceRaised)) {
            Box(Modifier.fillMaxWidth(progress / 100f).fillMaxHeight().background(Accent))
        }
        Text(stringResource(R.string.book_working_body), style = MaterialTheme.typography.bodyLarge, color = TextSecondary)
        TvButton(stringResource(R.string.pin_cancel), onCancel, modifier = Modifier.initialFocus())
    }
}

@Composable
private fun Reader(book: PartyBook.State.Ready, url: String?, loadPage: (Int) -> ByteArray?, onAgain: () -> Unit, onBack: () -> Unit) {
    var page by remember(book) { mutableIntStateOf(0) }
    val last = book.pages.lastIndex
    // La pagina di prima resta finché la nuova non è aperta: niente lampi neri sfogliando.
    val picture by produceState<ImageBitmap?>(null, book, page) {
        withContext(Dispatchers.IO) {
            runCatching { loadPage(page)?.let { BitmapFactory.decodeByteArray(it, 0, it.size, BitmapFactory.Options().apply { inSampleSize = 2 })?.asImageBitmap() } }.getOrNull()
        }?.let { value = it }
    }
    val number = stringResource(R.string.book_page, page + 1, last + 1)
    Row(
        Modifier.fillMaxSize().background(Background).padding(horizontal = 40.dp, vertical = 24.dp),
        horizontalArrangement = Arrangement.spacedBy(28.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f).fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(14.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                picture?.let { Image(it, contentDescription = number, contentScale = ContentScale.Fit, modifier = Modifier.fillMaxSize()) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(18.dp), verticalAlignment = Alignment.CenterVertically) {
                // Dall'ultima si torna alla copertina: i pulsanti restano sempre accesi e il fuoco non salta via.
                TvButton(stringResource(R.string.book_previous), { page = if (page == 0) last else page - 1 }, icon = Icons.AutoMirrored.Rounded.ArrowBack)
                Text(number, style = MaterialTheme.typography.titleMedium, color = TextPrimary, textAlign = TextAlign.Center, modifier = Modifier.width(150.dp))
                TvButton(stringResource(R.string.book_next), { page = if (page == last) 0 else page + 1 }, modifier = Modifier.initialFocus(), icon = Icons.AutoMirrored.Rounded.ArrowForward)
            }
        }
        Column(Modifier.width(220.dp), verticalArrangement = Arrangement.spacedBy(12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            if (url != null) {
                QrCode(url, stringResource(R.string.book_qr), Modifier.clip(RoundedCornerShape(14.dp)), size = 176.dp, padding = 12.dp)
                Text(stringResource(R.string.book_qr), style = MaterialTheme.typography.titleSmall, color = TextPrimary, textAlign = TextAlign.Center)
            }
            Text(
                stringResource(R.string.book_details, book.pages.size, maxOf(1, (book.sizeBytes / 1_000_000).toInt())),
                style = MaterialTheme.typography.titleSmall,
                color = Accent,
                textAlign = TextAlign.Center,
            )
            TvButton(stringResource(R.string.book_again), onAgain, icon = Icons.Rounded.Refresh)
            TvButton(stringResource(R.string.action_back), onBack, icon = Icons.AutoMirrored.Rounded.ArrowBack)
        }
    }
}
