package it.fotofesta.tv.guests

/**
 * Come la TV chiama i numeri della tombola: con i nomi della smorfia, con quelli del bingo inglese, cifra
 * per cifra o con le descrizioni scritte da chi organizza, che vengono prima di tutto il resto.
 *
 * È la stessa logica dell'app Apple (`TombolaCalls.swift`).
 */
object TombolaCalls {
    /** [TRADITION]: i nomi nella lingua dell'app; dove quella lingua non ne ha, questo modo non si propone. */
    enum class Style(val key: String) {
        TRADITION("tradition"),
        SMORFIA("smorfia"),
        BINGO("bingo"),
        DIGITS("digits"),
        NUMBER("number"),
        ;

        companion object {
            fun of(key: String?): Style? = entries.firstOrNull { it.key == key }
        }
    }

    /** Quello che si è scelto; [style] null è il primo modo disponibile, [names] le descrizioni per numero. */
    data class Settings(val style: Style? = null, val custom: Boolean = true, val names: Map<Int, String> = emptyMap())

    /**
     * Un numero da chiamare; [voice] è la lingua con cui va letto, null quella dell'app. [meaning] traduce un nome
     * in napoletano: si scrive sotto e non si legge ad alta voce.
     */
    data class Call(val number: Int, val name: String?, val voice: String?, val meaning: String? = null) {
        val spoken: String get() = if (name == null) "$number" else "$number. $name"
    }

    const val MAX_NAME = 60

    /** I modi da proporre; [tradition] sono i nomi nella lingua dell'app ("1=L’Italia|2=…"). */
    fun styles(tradition: String): List<Style> = Style.entries.filter { it != Style.TRADITION || '=' in tradition }

    fun style(settings: Settings, tradition: String): Style = styles(tradition).let { list -> settings.style?.takeIf { it in list } ?: list.first() }

    /** Il nome di [number] nel modo [style]; null se non ne ha. */
    fun name(number: Int, style: Style, tradition: String): String? = when (style) {
        Style.TRADITION -> tradition.split('|').firstOrNull { it.substringBefore('=') == "$number" }?.substringAfter('=')
        Style.SMORFIA -> SMORFIA.getOrNull(number - 1)
        Style.BINGO -> BINGO.getOrNull(number - 1)
        Style.DIGITS -> if (number < 10) null else "${number / 10}, ${number % 10}"
        Style.NUMBER -> null
    }

    /** [meanings] traduce la smorfia napoletana, scritto come [tradition]. */
    fun call(number: Int, settings: Settings, tradition: String, meanings: String = ""): Call {
        if (settings.custom) settings.names[number]?.let { return Call(number, it, null) }
        val style = style(settings, tradition)
        val voice = when (style) {
            Style.SMORFIA -> "it"
            Style.BINGO -> "en"
            else -> null
        }
        val name = name(number, style, tradition)
        // "Natale" è uguale nelle due lingue: non si scrive due volte.
        val meaning = if (style == Style.SMORFIA) name(number, Style.TRADITION, meanings)?.takeIf { !it.equals(name, ignoreCase = true) } else null
        return Call(number, name, voice, meaning)
    }

    /** Descrizioni scritte una per riga ("77 Le gambe della zia"); le righe senza un numero da 1 a 90 si saltano. */
    fun parse(text: String): Map<Int, String> = text.lineSequence().mapNotNull { line ->
        val match = LINE.find(line) ?: return@mapNotNull null
        val number = match.groupValues[1].toInt().takeIf { it in 1..PartyTombola.NUMBERS } ?: return@mapNotNull null
        clean(match.groupValues[2])?.let { number to it }
    }.toMap().toSortedMap()

    /** Il contrario di [parse]. */
    fun text(names: Map<Int, String>): String = names.toSortedMap().entries.joinToString("\n") { "${it.key} ${it.value}" }

    fun clean(name: String?): String? = GuestSender.clean(name, MAX_NAME)

    private val LINE = Regex("""^\s*(\d{1,2})(?!\d)\s*[-–—:.=)]?+\s*(.+)$""")

    /** La smorfia in napoletano, da 1 a 90; il 71 è nella versione che si può dire davanti ai bambini. */
    private val SMORFIA = (
        "L’Italia|’A piccerella|’A gatta|’O puorco|’A mano|Chella ca guarda ’nterra|’O vasetto|’A Maronna|’A figliata|’E fasule|" +
        "’E suricille|’O surdato|Sant’Antonio|’O mbriaco|’O guaglione|’O culo|’A disgrazia|’O sanghe|’A resata|’A festa|" +
        "’A femmena annura|’O pazzo|’O scemo|’E gguardie|Natale|Nanninella|’O cantero|’E zizze|’O pate d’ ’e criature|’E ppalle d’ ’o tenente|" +
        "’O padrone ’e casa|’O capitone|L’anne ’e Cristo|’A capa|L’aucelluzzo|’E castagnelle|’O monaco|’E mmazzate|’A funa ’nganna|’A paposcia|" +
        "’O curtiello|’O ccafè|’Onna Pereta fore ’o barcone|’E ccancelle|’O vino bbuono|’E denare|’O muorto|’O muorto che parla|’O piezzo ’e carne|’O ppane|" +
        "’O ciardino|’A mamma|’O viecchio|’O cappiello|’A museca|’A caruta|’O scartellato|’O paccotto|’E pile|’O lamento|" +
        "’O cacciatore|’O muorto acciso|’A sposa|’A sciammeria|’O chianto|’E ddoie zetelle|’O totaro int’ ’a chitarra|’A zuppa cotta|Sott’e ’ncoppa|’O palazzo|" +
        "L’ommo ’e niente|’A maraviglia|’O spitale|’A rotta|Pullecenella|’A funtana|’E riavulille|’A bella figliola|’O mariuolo|’A vocca|" +
        "’E sciure|’A tavula ’mbandita|’O maletiempo|’A cchiesa|L’aneme ’o priatorio|’A puteca|’E perucchie|’E casecavalle|’A vecchia|’A paura"
        ).split('|')

    /** I nomi del bingo inglese, da 1 a 90. */
    private val BINGO = (
        "Kelly’s eye|One little duck|Cup of tea|Knock at the door|Man alive|Half a dozen|Lucky seven|Garden gate|Doctor’s orders|Prime Minister’s den|" +
        "Legs eleven|One dozen|Unlucky for some|Valentine’s Day|Young and keen|Sweet sixteen|Dancing queen|Coming of age|Goodbye teens|One score|" +
        "Key of the door|Two little ducks|The Lord is my shepherd|Two dozen|Duck and dive|Pick and mix|Gateway to heaven|In a state|Rise and shine|Burlington Bertie|" +
        "Get up and run|Buckle my shoe|All the threes|Ask for more|Jump and jive|Three dozen|More than eleven|Christmas cake|Steps|Life begins|" +
        "Time for fun|Winnie the Pooh|Down on your knees|All the fours|Halfway there|Up to tricks|Four and seven|Four dozen|PC|Half a century|" +
        "Tweak of the thumb|Weeks in a year|Here comes Herbie|Clean the floor|Snakes alive|Shotts bus|Heinz varieties|Make them wait|Brighton line|Five dozen|" +
        "Baker’s bun|Tickety-boo|Tickle me|Almost retired|Retirement age|Clickety click|Stairway to heaven|Saving grace|Any way up|Three score and ten|" +
        "Bang on the drum|Six dozen|Queen bee|Candy store|Strive and strive|Trombones|Sunset Strip|Heaven’s gate|One more time|Eight and blank|" +
        "Stop and run|Straight on through|Time for tea|Seven dozen|Staying alive|Between the sticks|Torquay in Devon|All the eights|Nearly there|Top of the shop"
        ).split('|')
}
