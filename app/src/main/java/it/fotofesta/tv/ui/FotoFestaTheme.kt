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
// notte, testi bianco caldo (almeno 7:1), il corallo del logo come colore dell'app e cinque luci
// (Lights) per distinguere le schede. Il fuoco del telecomando resta la cosa più luminosa: bianco pieno
// sui pulsanti, la luce accesa sulle schede.
val Background = Color(0xFF0D1530)
val SurfaceDark = Color(0xFF212D5E)
val SurfaceRaised = Color(0xFF32407A)
val Outline = Color(0xFF4F5F9C)
val TextPrimary = Color(0xFFFFF9F0)
val TextSecondary = Color(0xFFCFD7F0)
val TextTertiary = Color(0xFFA3AFD6)
val Accent = Color(0xFFFF7A57)
val OnAccent = Color(0xFF1A0B06)
val FocusWhite = Color(0xFFFFFFFF)
val OnFocus = Color(0xFF0D1530)
val OnFocusSecondary = Color(0xFF3D4871)
val SwitchOff = Color(0xFF5B6AA0)
val SwitchThumbOff = Color(0xFFDCE2F5)
val ErrorText = Color(0xFFFFA48F)

/** Gli angoli di schede, riquadri, pulsanti ed etichette: tutti qui, così si cambiano in un punto solo. */
object Corners {
    val Large = RoundedCornerShape(LARGE_CORNER)
    val Medium = RoundedCornerShape(10.dp)
    val Small = RoundedCornerShape(8.dp)
    val Tiny = RoundedCornerShape(6.dp)
}

val LARGE_CORNER = 12.dp

/** Le lampadine della festa: una per scheda, sempre nello stesso ordine. Sopra ci si scrive con [OnAccent]. */
object Lights {
    val Coral = Accent
    val Amber = Color(0xFFFFC145)
    val Mint = Color(0xFF5FDDB4)
    val Sky = Color(0xFF78C2FF)
    val Rose = Color(0xFFFF8DB8)
    val all = listOf(Coral, Amber, Mint, Sky, Rose)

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
 * Caprasimo (licenza SIL OFL): morbido e caldo come un invito, solo per i titoli e i numeri grandi. Ha un
 * peso solo, dichiarato per tutti: altrimenti Android ingrosserebbe da sé i titoli chiesti in grassetto.
 */
val Caprasimo = FontFamily(
    listOf(FontWeight.Normal, FontWeight.Medium, FontWeight.SemiBold, FontWeight.Bold, FontWeight.ExtraBold, FontWeight.Black)
        .map { Font(R.font.caprasimo, it) },
)

private val FotoColors = darkColorScheme(
    primary = Accent,
    onPrimary = OnAccent,
    secondary = TextSecondary,
    onSecondary = Background,
    tertiary = Accent,
    onTertiary = OnAccent,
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
    fontFamily = Caprasimo,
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
    displayLarge = title(50, 52),
    displayMedium = title(40, 46),
    displaySmall = title(33, 39),
    headlineLarge = title(38, 44),
    headlineMedium = title(29, 34),
    headlineSmall = style(22, FontWeight.Bold, 29, tracking = -0.1),
    titleLarge = title(22, 27),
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
