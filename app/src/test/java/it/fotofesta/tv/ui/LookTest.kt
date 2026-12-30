package it.fotofesta.tv.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.luminance
import it.fotofesta.tv.calendar.CalendarTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** I colori si leggono dal divano: contrasti WCAG di testi, schede spente e schede accese. */
class LookTest {
    private fun contrast(a: Color, b: Color): Float {
        val (dark, light) = listOf(a.luminance(), b.luminance()).sorted()
        return (light + .05f) / (dark + .05f)
    }

    private fun readable(what: String, text: Color, on: Color, atLeast: Float) =
        assertTrue("$what: ${contrast(text, on)}", contrast(text, on) >= atLeast)

    @Test
    fun `texts are readable on every panel`() {
        for (panel in listOf(Background, SurfaceDark, SurfaceRaised)) {
            readable("testo", TextPrimary, panel, 7f)
            readable("testo secondario", TextSecondary, panel, 4.5f)
        }
        readable("etichetta", Lights.Amber, SurfaceDark, 4.5f)
        readable("accento", Accent, SurfaceDark, 4.5f)
        readable("scritte sull'accento", OnAccent, AccentFill, 4.5f)
        readable("errore", ErrorText, SurfaceDark, 4.5f)
        readable("con il fuoco", OnFocus, FocusWhite, 7f)
        readable("con il fuoco, secondario", OnFocusSecondary, FocusWhite, 4.5f)
    }

    @Test
    fun `tiles are readable both off and lit`() {
        for (light in Lights.all + TextSecondary) {
            readable("accesa", OnLight, light, 7f)
            readable("spenta", TextPrimary, light.unlit(), 7f)
            readable("spenta, descrizione", TextSecondary, light.unlit(), 4.5f)
            // Accesa e spenta si distinguono anche senza vedere i colori.
            readable("disegno e fuoco", light, light.unlit(), 3f)
        }
    }

    @Test
    fun `every calendar look is readable`() {
        val arts = CalendarTheme.entries.mapNotNull { theme -> CalendarArt.of(theme)?.let { theme to it } }
        assertEquals(CalendarTheme.entries - CalendarTheme.CLASSIC, arts.map { it.first })
        for ((theme, art) in arts) {
            art.inks.forEach { readable("$theme, casella", it.text, it.paper, it.atLeast) }
            // Il titolo e l'etichetta stanno nella parte alta del cielo; sotto, nelle schermate con i campi, c'è quietLow.
            for (sky in listOf(art.sky[0], art.quietLow)) {
                readable("$theme, titolo", TextPrimary, sky, 7f)
                readable("$theme, testo secondario", TextSecondary, sky, 4.5f)
                readable("$theme, etichetta", art.accent, sky, 4.5f)
                readable("$theme, pulsanti", TextPrimary, art.button.copy(alpha = .92f).compositeOver(sky), 4.5f)
            }
            readable("$theme, scelto", OnAccent, art.selected, 4.5f)
            readable("$theme, campi", TextPrimary, art.field, 7f)
            readable("$theme, etichetta dei campi", TextSecondary, art.field, 4.5f)
        }
    }

    @Test
    fun `boxes keep their photo and ring close to their place`() {
        val h = CalendarArt.BOX_HEIGHT
        for (theme in CalendarTheme.entries) {
            val art = CalendarArt.of(theme) ?: continue
            for (w in listOf(h / art.tall, h * art.wide)) {
                val photo = art.photo(w, h)
                assertTrue("$theme: $photo", photo.left >= 0 && photo.top >= 0 && photo.right <= w && photo.bottom <= h)
                assertTrue("$theme: la foto è troppo piccola", photo.width * photo.height > w * h * .4f)
            }
        }
    }

    @Test
    fun `lights repeat in order`() {
        assertEquals(Lights.Lilac, Lights.of(0))
        assertEquals(Lights.Lilac, Lights.of(Lights.all.size))
        assertEquals(Lights.Rose, Lights.of(4))
    }
}
