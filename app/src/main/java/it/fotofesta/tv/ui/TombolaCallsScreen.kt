package it.fotofesta.tv.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.RecordVoiceOver
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import it.fotofesta.tv.R
import it.fotofesta.tv.guests.PartyTombola
import it.fotofesta.tv.guests.TombolaCalls
import kotlinx.coroutines.delay

private fun styleName(style: TombolaCalls.Style): Int = when (style) {
    TombolaCalls.Style.TRADITION -> R.string.tombola_style_tradition
    TombolaCalls.Style.SMORFIA -> R.string.tombola_style_smorfia
    TombolaCalls.Style.BINGO -> R.string.tombola_style_bingo
    TombolaCalls.Style.DIGITS -> R.string.tombola_style_digits
    TombolaCalls.Style.NUMBER -> R.string.tombola_style_number
}

/** Come si chiamano i numeri della tombola: un modo per tutti e, numero per numero, la propria descrizione. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun TombolaCallsScreen(
    calls: TombolaCalls.Settings,
    onStyle: (TombolaCalls.Style) -> Unit,
    onCustom: (Boolean) -> Unit,
    onName: (Int, String?) -> Unit,
    onClear: () -> Unit,
    onHear: (TombolaCalls.Call) -> Unit,
    onBack: () -> Unit,
) {
    val tradition = stringResource(R.string.tombola_calls)
    val style = TombolaCalls.style(calls, tradition)
    var editing by rememberSaveable { mutableStateOf<Int?>(null) }
    // Tornando all'elenco il telecomando riparte dal numero appena scritto.
    var edited by rememberSaveable { mutableStateOf<Int?>(null) }
    var clearing by remember { mutableStateOf(false) }
    val grid = rememberLazyGridState()
    editing?.let { number ->
        BackHandler { editing = null }
        NumberEditor(
            number = number,
            calls = calls,
            tradition = tradition,
            onSave = { name, next ->
                onName(number, name)
                val following = if (next && number < PartyTombola.NUMBERS) number + 1 else null
                edited = following ?: number
                editing = following
            },
            onHear = onHear,
            onBack = { editing = null },
        )
        return
    }
    LaunchedEffect(Unit) {
        val number = edited ?: return@LaunchedEffect
        if (grid.layoutInfo.visibleItemsInfo.none { it.key == number }) grid.scrollToItem(number - 1)
    }
    LaunchedEffect(clearing) {
        if (clearing) {
            delay(4_000)
            clearing = false
        }
    }
    Column(Modifier.fillMaxSize().background(Background).padding(start = 48.dp, end = 48.dp, top = 30.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(Modifier.fillMaxWidth()) {
            SectionTitle(stringResource(R.string.play_title_tombola), stringResource(R.string.tombola_calls_title), stringResource(R.string.tombola_calls_body), modifier = Modifier.weight(1f))
            Spacer(Modifier.width(16.dp))
            TvButton(stringResource(R.string.action_back), onBack, icon = Icons.AutoMirrored.Rounded.ArrowBack)
        }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            TombolaCalls.styles(tradition).forEach { option ->
                TvButton(
                    stringResource(styleName(option)),
                    { onStyle(option) },
                    modifier = if (option == style && edited == null) Modifier.initialFocus("modo") else Modifier,
                    selected = option == style,
                )
            }
        }
        if (calls.names.isEmpty()) {
            HintText(stringResource(R.string.tombola_custom_phone))
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                TvButton(stringResource(R.string.tombola_custom_on, calls.names.size), { onCustom(!calls.custom) }, icon = Icons.Rounded.Edit, selected = calls.custom)
                TvButton(
                    stringResource(if (clearing) R.string.guests_end_confirm else R.string.tombola_custom_clear),
                    {
                        if (clearing) onClear()
                        clearing = !clearing
                    },
                    icon = Icons.Rounded.Delete,
                    ghost = true,
                )
            }
        }
        LazyVerticalGrid(
            columns = GridCells.Fixed(3),
            state = grid,
            modifier = Modifier.weight(1f).fillMaxWidth(),
            contentPadding = PaddingValues(start = 8.dp, end = 8.dp, top = 6.dp, bottom = 30.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            items((1..PartyTombola.NUMBERS).toList(), key = { it }) { number ->
                NumberRow(
                    number = number,
                    name = TombolaCalls.call(number, calls, tradition).name,
                    own = number in calls.names,
                    modifier = if (number == edited) Modifier.initialFocus("numero") else Modifier,
                    onClick = {
                        edited = number
                        editing = number
                    },
                )
            }
        }
    }
}

@Composable
private fun NumberRow(number: Int, name: String?, own: Boolean, modifier: Modifier, onClick: () -> Unit) {
    FocusSurface(onClick, modifier.fillMaxWidth().height(42.dp), color = if (own) SurfaceRaised else SurfaceDark, focusScale = 1.03f) { focused ->
        Row(Modifier.padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("$number", Modifier.width(30.dp), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Black, color = if (focused) LocalContentColor.current else Accent, maxLines = 1)
            Text(name.orEmpty(), Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (own) Icon(Icons.Rounded.Edit, contentDescription = null, tint = if (focused) LocalContentColor.current else Accent, modifier = Modifier.size(16.dp))
        }
    }
}

/** La descrizione di un numero: si scrive, si ascolta e si passa al numero dopo. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun NumberEditor(
    number: Int,
    calls: TombolaCalls.Settings,
    tradition: String,
    onSave: (name: String, next: Boolean) -> Unit,
    onHear: (TombolaCalls.Call) -> Unit,
    onBack: () -> Unit,
) {
    var text by rememberSaveable(number) { mutableStateOf(calls.names[number].orEmpty()) }
    val save = remember { FocusRequester() }
    val usual = TombolaCalls.call(number, calls.copy(custom = false), tradition)
    // In alto: la tastiera della TV copre la metà di sotto.
    Column(Modifier.fillMaxSize().background(Background).padding(horizontal = 48.dp, vertical = 30.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(24.dp)) {
            Box(Modifier.size(132.dp).background(Accent, RoundedCornerShape(20.dp)), contentAlignment = Alignment.Center) {
                Text("$number", style = MaterialTheme.typography.displayLarge, fontSize = 72.sp, lineHeight = 80.sp, fontWeight = FontWeight.Black, color = OnAccent)
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                usual.name?.let {
                    Text(stringResource(R.string.tombola_custom_style, it), style = MaterialTheme.typography.titleMedium, color = TextSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                TvTextField(
                    text,
                    { text = it.take(TombolaCalls.MAX_NAME) },
                    stringResource(R.string.tombola_custom_field),
                    modifier = Modifier.fillMaxWidth().initialFocus(number),
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { onSave(text, false) }),
                    below = save,
                )
            }
        }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            TvButton(stringResource(R.string.wifi_save), { onSave(text, false) }, modifier = Modifier.focusRequester(save), icon = Icons.Rounded.Check, selected = true)
            if (number < PartyTombola.NUMBERS) TvButton(stringResource(R.string.tombola_custom_next), { onSave(text, true) }, icon = Icons.Rounded.SkipNext)
            TvButton(
                stringResource(R.string.tombola_custom_listen),
                { onHear(TombolaCalls.clean(text)?.let { TombolaCalls.Call(number, it, null) } ?: usual) },
                icon = Icons.Rounded.RecordVoiceOver,
            )
            if (number in calls.names) TvButton(stringResource(R.string.tombola_custom_remove), { onSave("", false) }, icon = Icons.Rounded.Delete)
            TvButton(stringResource(R.string.action_back), onBack, icon = Icons.AutoMirrored.Rounded.ArrowBack, ghost = true)
        }
        PhoneKeyboardHint()
    }
}
