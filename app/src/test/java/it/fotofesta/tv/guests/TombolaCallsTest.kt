package it.fotofesta.tv.guests

import it.fotofesta.tv.guests.TombolaCalls.Settings
import it.fotofesta.tv.guests.TombolaCalls.Style
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class TombolaCallsTest {
    @get:Rule val folder = TemporaryFolder()

    private val tradition = "1=L’Italia|7=Il vaso|77=I diavoli"

    @Test
    fun `every number has a name in the smorfia and in the English bingo`() {
        for (style in listOf(Style.SMORFIA, Style.BINGO)) {
            val names = (1..90).map { TombolaCalls.name(it, style, "-") }
            assertTrue("$style", names.all { !it.isNullOrBlank() && it.length <= TombolaCalls.MAX_NAME })
            assertNull(TombolaCalls.name(0, style, "-"))
            assertNull(TombolaCalls.name(91, style, "-"))
        }
        assertEquals("’E riavulille", TombolaCalls.name(77, Style.SMORFIA, tradition))
        assertEquals("’A paura", TombolaCalls.name(90, Style.SMORFIA, tradition))
        assertEquals("Top of the shop", TombolaCalls.name(90, Style.BINGO, tradition))
    }

    @Test
    fun `each style calls a number its own way, with the right voice`() {
        fun call(number: Int, style: Style?) = TombolaCalls.call(number, Settings(style), tradition)
        assertEquals("77. I diavoli", call(77, null).spoken)
        assertEquals("il 7 non è il 77", "7. Il vaso", call(7, Style.TRADITION).spoken)
        assertEquals("un numero senza nome si chiama e basta", "8", call(8, Style.TRADITION).spoken)
        assertEquals("77. 7, 7", call(77, Style.DIGITS).spoken)
        assertEquals("5", call(5, Style.DIGITS).spoken)
        assertEquals("77", call(77, Style.NUMBER).spoken)
        assertEquals(listOf(null, "it", "en", null, null), Style.entries.map { call(77, it).voice })
    }

    @Test
    fun `without traditional names that style is not offered`() {
        assertEquals(Style.entries, TombolaCalls.styles(tradition))
        assertFalse(Style.TRADITION in TombolaCalls.styles("-"))
        assertEquals(Style.SMORFIA, TombolaCalls.style(Settings(Style.TRADITION), "-"))
        assertEquals(Style.TRADITION, TombolaCalls.style(Settings(), tradition))
    }

    @Test
    fun `own descriptions come first unless they are switched off`() {
        val settings = Settings(Style.SMORFIA, names = mapOf(77 to "Le gambe della zia"))
        assertEquals(TombolaCalls.Call(77, "Le gambe della zia", null), TombolaCalls.call(77, settings, tradition))
        assertEquals("’A paura", TombolaCalls.call(90, settings, tradition).name)
        assertEquals("’E riavulille", TombolaCalls.call(77, settings.copy(custom = false), tradition).name)
    }

    @Test
    fun `descriptions are written one per line`() {
        val names = TombolaCalls.parse("77 Le gambe  della zia\n 90: La paura\n5) La mano\n100 Cento\n0 Zero\n91 Fuori\nsenza numero\n12\n13-\n07 Sette\n77 - Le gambe\r\n33. ${"a".repeat(80)}")
        assertEquals(listOf(5, 7, 33, 77, 90), names.keys.toList())
        assertEquals("Le gambe", names[77])
        assertEquals("La paura", names[90])
        assertEquals(TombolaCalls.MAX_NAME, names[33]!!.length)
        assertEquals(names, TombolaCalls.parse(TombolaCalls.text(names)))
        val full = TombolaCalls.text((1..90).associateWith { "x".repeat(TombolaCalls.MAX_NAME) })
        assertTrue("novanta descrizioni piene stanno nel modulo della regia", full.length <= HostRemote.MAX_SETUP_TEXT)
    }

    @Test
    fun `style and descriptions survive a restart and travel with the party file`() {
        val directory = folder.newFolder()
        val setup = PartySetup(directory)
        setup.setTombolaStyle(Style.SMORFIA)
        setup.setTombolaCustom(false)
        setup.setTombolaName(77, "  Le gambe della zia ")
        setup.setTombolaName(90, "La paura del conto")
        setup.setTombolaName(91, "Non esiste")
        assertTrue("chi scrive una descrizione la vuole sentire", setup.state.value.tombola.custom)
        setup.setTombolaName(90, " ")
        setup.setTombolaCustom(false)
        val expected = Settings(Style.SMORFIA, custom = false, names = mapOf(77 to "Le gambe della zia"))
        assertEquals(expected, PartySetup(directory).state.value.tombola)
        assertEquals("77 Le gambe della zia", JSONObject(setup.json()).getString("tombola"))
        assertFalse(setup.publicJson().contains("gambe"))
        val copy = PartySetup(folder.newFolder())
        assertTrue(copy.importJson(setup.exportJson()))
        assertEquals(expected, copy.state.value.tombola)
        copy.setTombolaNames(null)
        assertEquals(Settings(Style.SMORFIA, custom = false), copy.state.value.tombola)
    }

    @Test
    fun `phones read how the last number is called`() {
        val play = PartyPlay(PartyHub())
        play.tombola.caller = { TombolaCalls.Call(it, if (it == 90) null else "nome del $it", null, if (it < 10) "vuol dire $it" else null) }
        play.tombola.start()
        fun phone() = JSONObject(play.phoneJson("telefono-prova-1")).getJSONObject("tombola")
        assertFalse(phone().has("call"))
        repeat(5) {
            val number = play.drawTombola()!!.number
            assertEquals(if (number == 90) "" else "nome del $number", phone().optString("call"))
            assertEquals(if (number < 10) "vuol dire $number" else "", phone().optString("meaning"))
        }
    }

    @Test
    fun `a Neapolitan name comes with its translation`() {
        val meanings = "8=La Madonna|25=Natale|77=I diavoli"
        fun call(number: Int, settings: Settings) = TombolaCalls.call(number, settings, "8=Altro", meanings)
        assertEquals(TombolaCalls.Call(8, "’A Maronna", "it", "La Madonna"), call(8, Settings(Style.SMORFIA)))
        assertEquals("si legge solo il nome", "8. ’A Maronna", call(8, Settings(Style.SMORFIA)).spoken)
        assertEquals("uguale nelle due lingue: una volta sola", null, call(25, Settings(Style.SMORFIA)).meaning)
        assertEquals("la descrizione della festa non si traduce", null, call(77, Settings(Style.SMORFIA, names = mapOf(77 to "Le gambe"))).meaning)
        (Style.entries - Style.SMORFIA).forEach { assertEquals(it.key, null, call(8, Settings(it)).meaning) }
    }

    @Test
    fun `every language translates the ninety names, the same on Apple`() {
        val root = generateSequence(java.io.File("").absoluteFile) { it.parentFile }.first { java.io.File(it, "apple").isDirectory }
        mapOf("" to "en", "-it" to "it", "-fr" to "fr", "-es" to "es", "-de" to "de").forEach { (folder, language) ->
            val android = java.io.File(root, "app/src/main/res/values$folder/strings.xml").readText()
                .substringAfter("<string name=\"tombola_meanings\">").substringBefore("</string>")
            val apple = java.io.File(root, "apple/FotoFestaTV/Resources/$language.lproj/Localizable.strings").readText()
                .substringAfter("\"tombola.meanings\" = \"").substringBefore("\";")
            assertEquals(language, android, apple)
            assertEquals(language, (1..90).toList(), android.split('|').map { it.substringBefore('=').toInt() })
            assertTrue(language, android.split('|').all { it.substringAfter('=').isNotBlank() })
        }
    }

    @Test
    fun `the Apple app has the same names`() {
        val names = Regex("\"([^\"]*\\|[^\"]*)\"")
        fun lists(path: String) = File(path).readText().substringAfter("/** La smorfia in napoletano").substringAfter("/// La smorfia in napoletano")
            .let { text -> names.findAll(text).flatMap { it.groupValues[1].split('|') }.filter(String::isNotEmpty).toList() }
        val android = lists("src/main/java/it/fotofesta/tv/guests/TombolaCalls.kt")
        assertEquals(180, android.size)
        assertEquals(android, lists("../apple/FotoFestaCore/Sources/FotoFestaCore/TombolaCalls.swift"))
    }
}
