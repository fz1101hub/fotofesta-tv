package it.fotofesta.tv.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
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
    fun `lights repeat in order`() {
        assertEquals(Lights.Lilac, Lights.of(0))
        assertEquals(Lights.Lilac, Lights.of(Lights.all.size))
        assertEquals(Lights.Rose, Lights.of(4))
    }
}
