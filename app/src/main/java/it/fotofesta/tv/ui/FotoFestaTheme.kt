package it.fotofesta.tv.ui

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import it.fotofesta.tv.R

// "Ora blu": una festa in giardino quando il cielo è ancora blu e si accendono le lampadine. Fondi blu
// notte, testi bianco caldo (almeno 7:1), l'azzurro come colore dell'app (chiaro per le scritte, pieno sotto
// le scritte bianche) e cinque luci
// (Lights) per distinguere le schede. Il fuoco del telecomando resta la cosa più luminosa: bianco pieno
// sui pulsanti, la luce accesa sulle schede.
val Background = Color(0xFF0D1530)
val SurfaceDark = Color(0xFF212D5E)
val SurfaceRaised = Color(0xFF32407A)
val Outline = Color(0xFF4F5F9C)
val TextPrimary = Color(0xFFFFF9F0)
val TextSecondary = Color(0xFFCFD7F0)
val TextTertiary = Color(0xFFA3AFD6)
/** L'azzurro delle scritte, delle icone e delle barre sottili. */
val Accent = Color(0xFF78C2FF)
/** Lo stesso azzurro, pieno: pulsanti accesi, interruttori, risposte giuste, numeri usciti. Sopra va [OnAccent]. */
val AccentFill = Color(0xFF3A74A8)
val OnAccent = Color(0xFFFFF9F0)
/** Scritte e disegni sopra le [Lights] accese e gli altri colori chiari. */
val OnLight = Color(0xFF1A0B06)
val FocusWhite = Color(0xFFFFFFFF)
val OnFocus = Color(0xFF0D1530)
val OnFocusSecondary = Color(0xFF3D4871)
val SwitchOff = Color(0xFF46538A)
val SwitchThumbOff = Color(0xFFDCE2F5)
val ErrorText = Color(0xFFFF9FA8)

/** Gli angoli di schede, riquadri, pulsanti ed etichette: tutti qui, così si cambiano in un punto solo. */
object Corners {
    val Large = RoundedCornerShape(LARGE_CORNER)
    val Medium = RoundedCornerShape(10.dp)
    val Small = RoundedCornerShape(8.dp)
    val Tiny = RoundedCornerShape(6.dp)
}

val LARGE_CORNER = 12.dp

/** Le lampadine della festa: una per scheda, sempre nello stesso ordine. Sopra ci si scrive con [OnLight]. */
object Lights {
    val Lilac = Color(0xFFBFA2FF)
    val Amber = Color(0xFFFFC145)
    val Mint = Color(0xFF5FDDB4)
    val Sky = Color(0xFF78C2FF)
    val Rose = Color(0xFFFF8DB8)
    val all = listOf(Lilac, Amber, Mint, Sky, Rose)

    fun of(index: Int): Color = all[index.mod(all.size)]
}

/** Figtree (licenza SIL OFL, testo in assets/licenses): titoli decisi e cifre leggibili da lontano. */
val Figtree = FontFamily(
    Font(R.font.figtree_regular, FontWeight.Normal),
    Font(R.font.figtree_medium, FontWeight.Medium),
    Font(R.font.figtree_semibold, FontWeight.SemiBold),
    Font(R.font.figtree_bold, FontWeight.Bold),
    Font(R.font.figtree_extrabold, FontWeight.ExtraBold),
)

/**
 * DynaPuff (licenza SIL OFL): gonfio come i palloncini, solo per i titoli e i numeri grandi. Qui ha un
 * peso solo (600), dichiarato per tutti: altrimenti Android ingrosserebbe da sé i titoli chiesti in grassetto.
 */
val DynaPuff = FontFamily(
    listOf(FontWeight.Normal, FontWeight.Medium, FontWeight.SemiBold, FontWeight.Bold, FontWeight.ExtraBold, FontWeight.Black)
        .map { Font(R.font.dynapuff, it) },
)

private val FotoColors = darkColorScheme(
    primary = Accent,
    onPrimary = OnLight,
    secondary = TextSecondary,
    onSecondary = Background,
    tertiary = Accent,
    onTertiary = OnLight,
    background = Background,
    onBackground = TextPrimary,
    surface = SurfaceDark,
    onSurface = TextPrimary,
    surfaceVariant = SurfaceRaised,
    onSurfaceVariant = TextSecondary,
    outline = Outline,
    error = ErrorText,
)

private fun style(size: Int, weight: FontWeight, lineHeight: Int, tracking: Double = 0.0) = TextStyle(
    fontFamily = Figtree,
    fontSize = size.sp,
    fontWeight = weight,
    lineHeight = lineHeight.sp,
    letterSpacing = tracking.sp,
)

private fun title(size: Int, lineHeight: Int) = TextStyle(
    fontFamily = DynaPuff,
    fontSize = size.sp,
    fontWeight = FontWeight.Normal,
    lineHeight = lineHeight.sp,
)

/**
 * Scala tipografica per una TV vista dal divano (960×540 dp). I nomi seguono Material 3:
 * display per il titolo della home, headline per i titoli delle schermate, title per schede e voci,
 * body per i testi, label per pulsanti ed etichette.
 */
private val TvTypography = Typography(
    displayLarge = title(48, 52),
    displayMedium = title(38, 45),
    displaySmall = title(31, 38),
    headlineLarge = title(36, 43),
    headlineMedium = title(28, 34),
    headlineSmall = style(22, FontWeight.Bold, 29, tracking = -0.1),
    titleLarge = title(21, 27),
    titleMedium = style(16, FontWeight.Bold, 21),
    titleSmall = style(15, FontWeight.Bold, 20),
    bodyLarge = style(17, FontWeight.Normal, 24),
    bodyMedium = style(15, FontWeight.Normal, 21),
    bodySmall = style(13, FontWeight.Normal, 18),
    labelLarge = style(16, FontWeight.Bold, 20),
    labelMedium = style(14, FontWeight.Bold, 18),
    labelSmall = style(11, FontWeight.ExtraBold, 14),
)

/**
 * "Riduci movimento" delle impostazioni: oltre a transizioni e movimento lento dello slideshow,
 * spegne l'ingrandimento animato del fuoco e la dissolvenza delle foto nella home.
 */
val LocalReducedMotion = staticCompositionLocalOf { false }

@Composable
fun FotoFestaTheme(content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = FotoColors, typography = TvTypography, content = content)
}
