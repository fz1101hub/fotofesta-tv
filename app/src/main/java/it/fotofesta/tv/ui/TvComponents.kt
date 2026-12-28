package it.fotofesta.tv.ui

import androidx.annotation.PluralsRes
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Tv
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.focus.onFocusEvent
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.offset
import androidx.compose.ui.unit.sp
import it.fotofesta.tv.R
import it.fotofesta.tv.tv.TvFeatures

/**
 * Superficie selezionabile con il telecomando. A riposo ha il colore [color]; con il fuoco diventa
 * bianca con il testo scuro, si ingrandisce di [focusScale] e proietta un'ombra, così si vede da
 * lontano dove si trova il fuoco. [content] riceve se ha il fuoco, per adattare i colori secondari.
 */
@Composable
fun FocusSurface(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    shape: Shape = RoundedCornerShape(12.dp),
    color: Color = SurfaceRaised,
    contentColor: Color = TextPrimary,
    border: BorderStroke? = null,
    focusScale: Float = 1.06f,
    enabled: Boolean = true,
    role: Role = Role.Button,
    /** Scheda-lampadina: con il fuoco si accende di questo colore invece di diventare bianca. */
    light: Color? = null,
    content: @Composable (focused: Boolean) -> Unit,
) {
    // Non da collectIsFocusedAsState: se il pulsante è l'unico della schermata, Android gli dà il
    // fuoco mentre quella di prima sparisce, prima che qualcuno ascolti, e non diventerebbe mai bianco.
    // Se si disabilita mentre ha il fuoco nessuno avvisa che l'ha perso: si riparte da spento.
    var focused by remember(enabled) { mutableStateOf(false) }
    // Con "Riduci movimento" il fuoco cambia di colpo: resta il bianco pieno a segnalarlo.
    val scale by animateFloatAsState(
        if (focused) focusScale else 1f,
        animationSpec = if (LocalReducedMotion.current) snap() else spring(),
        label = "focusScale",
    )
    // Ombra e trasparenza stanno in livelli sempre presenti: shadow(0.dp) e alpha(1f) toglierebbero il
    // loro livello dalla catena, e nell'emulatore dopo il cambio lo sfondo del pulsante spariva
    // (pulsanti riabilitati, come "Connetti" dopo un errore o "Mostra la foto" a foto caricata).
    val surfaceShape = shape
    var base = modifier
        .graphicsLayer {
            scaleX = scale
            scaleY = scale
            shadowElevation = if (focused) 14.dp.toPx() else 0f
            this.shape = surfaceShape
            clip = false
            // Da Android 9 l'ombra prende il colore della luce, come un alone sul muro.
            if (light != null) spotShadowColor = light
        }
        .then(if (light != null) Modifier.halo(light) { focused } else Modifier)
        .clip(shape)
        .background(if (!focused) color else light ?: FocusWhite, shape)
    if (border != null && !focused) base = base.border(border, shape)
    Box(
        base
            .graphicsLayer { alpha = if (enabled) 1f else .45f }
            // Nessun effetto "ripple": su TV il fuoco bianco è già il segnale.
            .onFocusEvent { focused = it.isFocused }
            .clickable(interactionSource = null, indication = null, enabled = enabled, role = role, onClick = onClick),
        propagateMinConstraints = true,
    ) {
        CompositionLocalProvider(LocalContentColor provides if (!focused) contentColor else if (light != null) OnAccent else OnFocus) {
            content(focused)
        }
    }
}

/**
 * Pulsante a pillola. [selected] lo colora con l'accento (opzione scelta, azione principale già
 * attiva); [ghost] lo rende trasparente con un bordo, per le azioni secondarie o distruttive.
 */
@Composable
fun TvButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    selected: Boolean = false,
    enabled: Boolean = true,
    ghost: Boolean = false,
) {
    FocusSurface(
        onClick = onClick,
        modifier = modifier,
        shape = CircleShape,
        color = when {
            selected -> Accent
            ghost -> Color.Transparent
            else -> SurfaceRaised.copy(alpha = .92f)
        },
        contentColor = if (selected) OnAccent else TextPrimary,
        border = if (ghost) BorderStroke(1.dp, TextPrimary.copy(alpha = .28f)) else null,
        enabled = enabled,
    ) {
        Row(
            Modifier.padding(horizontal = if (ghost) 18.dp else 22.dp, vertical = 11.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.Center,
        ) {
            if (icon != null) {
                Icon(icon, contentDescription = null, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(9.dp))
            }
            Text(
                text,
                style = MaterialTheme.typography.labelLarge,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

/** Pulsante rotondo con la sola icona, per comandi ovvi come precedente e successiva. [label] è letto da TalkBack. */
@Composable
fun TvIconButton(
    label: String,
    onClick: () -> Unit,
    icon: ImageVector,
    modifier: Modifier = Modifier,
) {
    FocusSurface(onClick = onClick, modifier = modifier, shape = CircleShape, color = SurfaceRaised.copy(alpha = .92f), focusScale = 1.1f) {
        Box(Modifier.padding(11.dp), contentAlignment = Alignment.Center) {
            Icon(icon, contentDescription = label, modifier = Modifier.size(22.dp))
        }
    }
}

/**
 * Scheda della home e della guida: icona, nome e, per le sorgenti di foto, una descrizione. I nomi stanno
 * tutti alla stessa altezza, con qualunque descrizione. [badge] segna la sorgente in uso.
 */
@Composable
fun SourceTile(
    title: String,
    subtitle: String?,
    icon: ImageVector,
    light: Color,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    badge: String? = null,
) {
    FocusSurface(
        onClick = onClick,
        modifier = modifier.height(HOME_TILE_HEIGHT),
        shape = RoundedCornerShape(TILE_CORNER),
        color = SurfaceDark,
        focusScale = 1.04f,
        light = light,
    ) { focused ->
        Column(Modifier.fillMaxSize().padding(horizontal = 12.dp, vertical = 12.dp)) {
            Row(Modifier.fillMaxWidth().height(26.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(icon, contentDescription = null, tint = if (focused) OnAccent else light, modifier = Modifier.size(26.dp))
                Spacer(Modifier.weight(1f))
                if (badge != null) {
                    Text(badge, style = MaterialTheme.typography.labelSmall, color = if (focused) OnAccent else light, maxLines = 1)
                }
            }
            Text(title, Modifier.padding(top = 8.dp), style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.ExtraBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (subtitle != null) {
                // Due righe: in francese e in tedesco una sola taglierebbe quasi tutte le descrizioni.
                Text(
                    subtitle,
                    style = MaterialTheme.typography.bodySmall.copy(lineHeight = 16.sp),
                    color = if (focused) OnAccent else TextSecondary,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

private val HOME_TILE_HEIGHT = 112.dp

/** Etichetta piccola con l'accento, come "In uso". */
@Composable
fun Badge(text: String, modifier: Modifier = Modifier) {
    Text(
        text,
        modifier = modifier.background(Accent, CircleShape).padding(horizontal = 9.dp, vertical = 3.dp),
        style = MaterialTheme.typography.labelSmall,
        color = OnAccent,
        maxLines = 1,
    )
}

/** Voce di un elenco di impostazioni: titolo, descrizione e a destra il valore o un interruttore. */
/**
 * Margini (percentuale per lato) e correzione trapezio per TV e proiettori: il contenuto si
 * stringe e, con [keystone], si inclina un poco all'indietro o in avanti.
 */
fun Modifier.screenAdjust(marginPercent: Int, keystone: Int): Modifier {
    if (marginPercent == 0 && keystone == 0) return this
    return this
        .layout { measurable, constraints ->
            val dx = (constraints.maxWidth * marginPercent / 100f).toInt()
            val dy = (constraints.maxHeight * marginPercent / 100f).toInt()
            val placeable = measurable.measure(constraints.offset(-2 * dx, -2 * dy))
            layout(constraints.maxWidth, constraints.maxHeight) { placeable.place(dx, dy) }
        }
        .graphicsLayer {
            rotationX = keystone * KEYSTONE_DEGREES
            cameraDistance = 24f * density
        }
}

private const val KEYSTONE_DEGREES = 1.6f

/** Quanto della riga può occupare il valore di una voce. */
private const val VALUE_WIDTH = .45f

@Composable
fun SettingsItem(
    title: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    value: String? = null,
    checked: Boolean? = null,
    enabled: Boolean = true,
) {
    val state = checked?.let { stringResource(if (it) R.string.settings_on else R.string.settings_off) }
    FocusSurface(
        onClick = onClick,
        modifier = modifier.fillMaxWidth().semantics { if (state != null) stateDescription = state },
        shape = RoundedCornerShape(12.dp),
        color = SurfaceDark,
        focusScale = 1.025f,
        enabled = enabled,
        role = if (checked != null) Role.Switch else Role.Button,
    ) { focused ->
        Row(
            Modifier.heightIn(min = 52.dp).padding(horizontal = 18.dp, vertical = 11.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Column(Modifier.weight(1f)) {
                Text(title, style = MaterialTheme.typography.titleSmall)
                if (subtitle != null) {
                    Text(subtitle, style = MaterialTheme.typography.bodySmall, color = if (focused) OnFocusSecondary else TextSecondary)
                }
            }
            when {
                checked != null -> TvSwitch(checked)
                value != null -> Text(
                    "$value ›",
                    // Un valore lungo (il nome di una stampante, un indirizzo) lascia posto al titolo.
                    Modifier.layout { measurable, constraints ->
                        val placeable = measurable.measure(constraints.copy(minWidth = 0, maxWidth = (constraints.maxWidth * VALUE_WIDTH).toInt()))
                        layout(placeable.width, placeable.height) { placeable.place(0, 0) }
                    },
                    style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold),
                    color = if (focused) OnFocusSecondary else TextSecondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

/**
 * Voce da leggere di un elenco più lungo dello schermo: prende il fuoco solo per farlo scorrere con
 * il telecomando, e un bordo bianco dice dove si è arrivati.
 */
@Composable
fun Modifier.readable(shape: Shape = RoundedCornerShape(14.dp)): Modifier {
    var focused by remember { mutableStateOf(false) }
    return this.onFocusChanged { focused = it.isFocused }
        .border(2.dp, if (focused) FocusWhite else Color.Transparent, shape)
        .focusable()
}

/** Interruttore acceso/spento, solo visivo: lo comanda la voce che lo contiene. */
@Composable
fun TvSwitch(checked: Boolean, modifier: Modifier = Modifier) {
    Box(modifier.size(width = 40.dp, height = 22.dp).background(if (checked) Accent else SwitchOff, CircleShape)) {
        Box(
            Modifier.align(if (checked) Alignment.CenterEnd else Alignment.CenterStart)
                .padding(3.dp)
                .size(16.dp)
                .background(if (checked) TextPrimary else SwitchThumbOff, CircleShape)
        )
    }
}

/**
 * Sezione nella colonna di sinistra delle impostazioni. Quella aperta ha lo sfondo più chiaro e una
 * barra con l'accento; spostando il fuoco su una sezione la si apre ([onFocused]).
 */
@Composable
fun CategoryItem(
    label: String,
    icon: ImageVector,
    selected: Boolean,
    onClick: () -> Unit,
    onFocused: () -> Unit,
    modifier: Modifier = Modifier,
) {
    FocusSurface(
        onClick = onClick,
        modifier = modifier.fillMaxWidth().onFocusChanged { if (it.isFocused) onFocused() },
        shape = RoundedCornerShape(10.dp),
        color = if (selected) SurfaceRaised else Color.Transparent,
        contentColor = if (selected) TextPrimary else TextSecondary,
        focusScale = 1.03f,
    ) { focused ->
        Row(
            Modifier.fillMaxWidth()
                .drawBehind { if (selected && !focused) drawRect(Accent, size = Size(4.dp.toPx(), size.height)) }
                .padding(horizontal = 14.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(icon, contentDescription = null, tint = if (focused) OnFocus else if (selected) Accent else TextSecondary, modifier = Modifier.size(20.dp))
            Spacer(Modifier.width(10.dp))
            Text(label, style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold), maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
    }
}

/** Logo e nome dell'app, in alto a sinistra. */
@Composable
fun BrandMark(modifier: Modifier = Modifier) {
    Row(modifier, verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(30.dp).background(Accent, RoundedCornerShape(8.dp)), contentAlignment = Alignment.Center) {
            Icon(Icons.Rounded.Tv, contentDescription = null, tint = OnAccent, modifier = Modifier.size(19.dp))
        }
        Spacer(Modifier.width(10.dp))
        Text(stringResource(R.string.app_name), style = MaterialTheme.typography.headlineMedium.copy(fontSize = 18.sp, lineHeight = 24.sp), color = TextPrimary, maxLines = 1)
    }
}

/** Indicatore della festa in corso, con il pallino dell'accento. */
@Composable
fun PartyChip(text: String, modifier: Modifier = Modifier) {
    Row(
        modifier.background(Background.copy(alpha = .72f), CircleShape)
            .border(1.dp, TextPrimary.copy(alpha = .18f), CircleShape)
            .padding(horizontal = 11.dp, vertical = 5.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(7.dp).background(Accent, CircleShape))
        Spacer(Modifier.width(6.dp))
        Text(text, style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold), color = TextPrimary, maxLines = 1)
    }
}

/** Ora attuale, aggiornata a ogni minuto. */
@Composable
fun ClockText(modifier: Modifier = Modifier) {
    Text(
        rememberCurrentTime(),
        modifier = modifier,
        style = MaterialTheme.typography.titleMedium.copy(fontSize = 18.sp, fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"),
        color = TextPrimary,
    )
}

/** Etichetta sopra un titolo, del giallo delle lampadine. */
@Composable
fun Kicker(text: String, modifier: Modifier = Modifier) {
    Text(
        text,
        modifier = modifier,
        style = MaterialTheme.typography.labelMedium,
        color = Lights.Amber,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
    )
}

/** Intestazione delle schermate: etichetta, titolo ed eventuale descrizione. */
@Composable
fun SectionTitle(kicker: String, title: String, subtitle: String? = null, modifier: Modifier = Modifier, large: Boolean = false) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Kicker(kicker)
        Text(
            title,
            style = if (large) MaterialTheme.typography.headlineLarge else MaterialTheme.typography.headlineMedium,
            color = TextPrimary,
        )
        if (subtitle != null) Text(subtitle, style = MaterialTheme.typography.bodyLarge, color = TextSecondary)
    }
}

/** Testo descrittivo su sfondo scuro, ad esempio per un elenco vuoto. */
/**
 * Ricorda che si può scrivere con la tastiera del telefono: app Amazon Fire TV o Google TV, che fanno
 * da telecomando. Va sotto i campi di testo più lunghi (password Wi‑Fi, indirizzi, annunci).
 */
@Composable
fun PhoneKeyboardHint(modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val fireTv = remember { TvFeatures.isFireTv(context) }
    HintText(stringResource(if (fireTv) R.string.keyboard_hint_fire else R.string.keyboard_hint_google), modifier)
}

@Composable
fun HintText(text: String, modifier: Modifier = Modifier, color: Color = TextSecondary) {
    Text(text, modifier = modifier.fillMaxWidth(), style = MaterialTheme.typography.bodyLarge, color = color)
}

/** Testo plurale localizzato con [count] come unico argomento di formato. */
@Composable
fun quantityStringResource(@PluralsRes id: Int, count: Int): String =
    LocalContext.current.resources.getQuantityString(id, count, count)

/**
 * Dà il focus a questo elemento quando compare, o di nuovo quando cambia [key]. Sulla TV, senza
 * un elemento a fuoco, la prima pressione del telecomando andrebbe persa.
 */
@Composable
fun Modifier.initialFocus(key: Any? = Unit): Modifier {
    val requester = remember { FocusRequester() }
    LaunchedEffect(key) { runCatching { requester.requestFocus() } }
    return this.focusRequester(requester)
}

/**
 * Fuoco sulla prima scheda comparsa dopo "Mostra tutto": quella premuta non c'è più, e senza un
 * elemento a fuoco il telecomando non risponderebbe. [prepare] porta in vista quella scheda, se serve:
 * in una griglia fuori dallo schermo non esiste ancora.
 */
@Composable
fun rememberExpandFocus(expanded: Boolean, prepare: suspend () -> Unit = {}): FocusRequester {
    val requester = remember { FocusRequester() }
    val alreadyExpanded = remember { expanded }
    LaunchedEffect(expanded) {
        if (expanded && !alreadyExpanded) {
            // Le schede nuove si dispongono al fotogramma dopo.
            repeat(2) { withFrameNanos { } }
            prepare()
            withFrameNanos { }
            runCatching { requester.requestFocus() }
        }
    }
    return requester
}

/** Riga di un elenco: icona, nome e, se serve, un dettaglio. */
@Composable
fun ListRow(
    label: String,
    icon: ImageVector,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    detail: String? = null,
    enabled: Boolean = true,
) {
    FocusSurface(
        onClick = onClick,
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(12.dp),
        color = SurfaceDark,
        focusScale = 1.02f,
        enabled = enabled,
    ) { focused ->
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(icon, contentDescription = null, tint = if (focused) OnFocus else Accent, modifier = Modifier.size(26.dp))
            Spacer(Modifier.width(16.dp))
            Column(Modifier.weight(1f)) {
                Text(label, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (detail != null) {
                    Text(
                        detail,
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

/**
 * Campo di testo per il telecomando. Con le frecce il fuoco si ferma sul campo senza aprire la
 * tastiera, che coprirebbe metà schermata (errori, pulsanti, la didascalia del QR): si scrive dopo
 * aver premuto OK, che dà il fuoco al campo vero e apre la tastiera. Spostandosi su un'altra voce si
 * torna come prima. Compose apre la tastiera appena un campo riceve il fuoco, anche con
 * KeyboardOptions(showKeyboardOnFocus = false) e la tastiera nascosta nell'attività.
 */
@Composable
fun TvTextField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    modifier: Modifier = Modifier,
    placeholder: String? = null,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    keyboardActions: KeyboardActions = KeyboardActions.Default,
    visualTransformation: VisualTransformation = VisualTransformation.None,
    /** Dove porta "giù": di suo sceglie il pulsante sotto la metà del campo, che può essere quello sbagliato. */
    below: FocusRequester = FocusRequester.Default,
) {
    var editing by remember { mutableStateOf(false) }
    val field = remember { FocusRequester() }
    var selected by remember { mutableStateOf(false) }
    LaunchedEffect(editing) { if (editing) runCatching { field.requestFocus() } }
    // Con il fuoco sulla cornice il campo appare selezionato come quando si scrive.
    val colors = OutlinedTextFieldDefaults.colors(
        focusedBorderColor = FocusWhite,
        unfocusedBorderColor = if (selected) FocusWhite else Outline,
        focusedLabelColor = TextPrimary,
        unfocusedLabelColor = if (selected) TextPrimary else TextSecondary,
        focusedTextColor = TextPrimary,
        unfocusedTextColor = TextPrimary,
        focusedContainerColor = SurfaceDark,
        unfocusedContainerColor = SurfaceDark,
        cursorColor = Accent,
    )
    Box(modifier.focusProperties { down = below }.onFocusChanged { selected = it.isFocused }.clickable(interactionSource = null, indication = null) { editing = true }) {
        OutlinedTextField(
            value = value,
            onValueChange = onValueChange,
            label = { Text(label) },
            placeholder = if (placeholder != null) { { Text(placeholder) } } else null,
            singleLine = true,
            keyboardOptions = keyboardOptions,
            keyboardActions = keyboardActions,
            visualTransformation = visualTransformation,
            colors = colors,
            shape = RoundedCornerShape(12.dp),
            textStyle = MaterialTheme.typography.bodyLarge,
            modifier = Modifier.fillMaxWidth()
                .focusRequester(field)
                .focusProperties {
                    canFocus = editing
                    down = below
                }
                .onFocusChanged { if (!it.hasFocus) editing = false },
        )
    }
}
