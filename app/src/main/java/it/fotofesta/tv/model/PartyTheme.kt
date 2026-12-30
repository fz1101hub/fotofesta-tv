package it.fotofesta.tv.model

/**
 * Aspetto di una festa a tema: tre colori chiari, leggibili sia sul fondo scuro sia sotto il testo
 * scuro, e i simboli che cadono con i coriandoli e stanno agli angoli della cornice. Vale per TV,
 * telefoni, fumetto, copertina e fotolibro. Gli stessi valori di `PartyTheme.swift`; adesivi ed emoji
 * della pagina dei telefoni stanno in `guest/index.html`, con le stesse chiavi.
 */
class PartyTheme(val key: String, val colors: List<Int>, val symbols: List<String>) {
    /** Tema per la pagina dei telefoni: chiave e colori. */
    fun json(): String = """{"key":"$key","colors":[${colors.joinToString(",") { "\"#%06x\"".format(java.util.Locale.ROOT, it and 0xFFFFFF) }}]}"""

    companion object {
        /** Colori dell'app: la festa senza un tema. */
        val NONE = theme("none", 0x78C2FF, 0xBFA2FF, 0xFF8DB8, "🎉", "🎈", "🎊", "✨")
        val BIRTHDAY = theme("birthday", 0xFFC145, 0xFF6FAE, 0x9D86FF, "🎂", "🎈", "🎁", "🥳")
        val WEDDING = theme("wedding", 0xF2C4A4, 0xEDA9BD, 0xCBB8EA, "💍", "🌸", "🥂", "💕")
        val NEW_YEAR = theme("new_year", 0xFFD54A, 0xFF9550, 0x92A2FF, "🎆", "🥂", "✨", "🍾")
        val GRADUATION = theme("graduation", 0xFF7B72, 0xFFC145, 0x55CF8A, "🎓", "📚", "🏆", "🌿")
        val KIDS = theme("kids", 0x4FD6C6, 0xFFC145, 0xFF86BD, "🦄", "🎈", "🚀", "🍭")
        val REUNION = theme("reunion", 0xF3AA68, 0xE58A94, 0x97B4D1, "📷", "🎶", "🍻", "💛")
        val CHRISTMAS = theme("christmas", 0xFF7F6E, 0xFFD76A, 0x58C98A, "🎄", "❄️", "🎁", "⭐")
        val HALLOWEEN = theme("halloween", 0xFF9638, 0xB98CF5, 0x86D66A, "🎃", "🦇", "👻", "🕸️")

        // Solo per i coriandoli del calendario a sorpresa: non sono occasioni di una festa.
        val TRIP = theme("trip", 0x7FC4FF, 0xFFD487, 0xFF9C7A, "✈️", "🌍", "📷", "⭐")
        val BIRTH = theme("birth", 0xFFB3C7, 0xA8E6D9, 0xFFD98A, "🍼", "👣", "⭐", "🎀")
        val HOLIDAY = theme("holiday", 0xFF8F78, 0xFFE08A, 0x59D0C4, "☀️", "🐚", "🍉", "🌴")

        private fun theme(key: String, first: Int, second: Int, third: Int, vararg symbols: String) =
            PartyTheme(key, listOf(first, second, third).map { it or (0xFF shl 24) }, symbols.toList())
    }
}
