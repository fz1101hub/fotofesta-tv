import Foundation

/// Come la TV chiama i numeri della tombola: con i nomi della smorfia, con quelli del bingo inglese, cifra
/// per cifra o con le descrizioni scritte da chi organizza, che vengono prima di tutto il resto.
///
/// È la stessa logica dell'app Android (`TombolaCalls.kt`).
public enum TombolaCalls {
    /// `tradition`: i nomi nella lingua dell'app; dove quella lingua non ne ha, questo modo non si propone.
    public enum Style: String, CaseIterable, Sendable {
        case tradition, smorfia, bingo, digits, number
    }

    /// Quello che si è scelto; `style` nil è il primo modo disponibile, `names` le descrizioni per numero.
    public struct Settings: Equatable, Sendable {
        public var style: Style?
        public var custom: Bool
        public var names: [Int: String]

        public init(style: Style? = nil, custom: Bool = true, names: [Int: String] = [:]) {
            self.style = style
            self.custom = custom
            self.names = names
        }
    }

    /// Un numero da chiamare; `voice` è la lingua con cui va letto, nil quella dell'app. `meaning` traduce un
    /// nome in napoletano: si scrive sotto e non si legge ad alta voce.
    public struct Call: Equatable, Sendable {
        public let number: Int
        public let name: String?
        public let voice: String?
        public let meaning: String?

        public init(number: Int, name: String?, voice: String?, meaning: String? = nil) {
            self.number = number
            self.name = name
            self.voice = voice
            self.meaning = meaning
        }

        public var spoken: String { name.map { "\(number). \($0)" } ?? "\(number)" }
    }

    public static let maxName = 60

    /// I modi da proporre; `tradition` sono i nomi nella lingua dell'app ("1=L’Italia|2=…").
    public static func styles(_ tradition: String) -> [Style] {
        Style.allCases.filter { $0 != .tradition || tradition.contains("=") }
    }

    public static func style(_ settings: Settings, tradition: String) -> Style {
        let list = styles(tradition)
        if let chosen = settings.style, list.contains(chosen) { return chosen }
        return list[0]
    }

    /// Il nome di `number` nel modo `style`; nil se non ne ha.
    public static func name(_ number: Int, style: Style, tradition: String) -> String? {
        switch style {
        case .tradition:
            let prefix = "\(number)="
            return tradition.components(separatedBy: "|").first { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
        case .smorfia: return smorfia.indices.contains(number - 1) ? smorfia[number - 1] : nil
        case .bingo: return bingo.indices.contains(number - 1) ? bingo[number - 1] : nil
        case .digits: return number < 10 ? nil : "\(number / 10), \(number % 10)"
        case .number: return nil
        }
    }

    /// `meanings` traduce la smorfia napoletana, scritto come `tradition`.
    public static func call(_ number: Int, settings: Settings, tradition: String, meanings: String = "") -> Call {
        if settings.custom, let own = settings.names[number] { return Call(number: number, name: own, voice: nil) }
        let style = style(settings, tradition: tradition)
        let voice: String?
        switch style {
        case .smorfia: voice = "it"
        case .bingo: voice = "en"
        default: voice = nil
        }
        let name = name(number, style: style, tradition: tradition)
        // "Natale" è uguale nelle due lingue: non si scrive due volte.
        var meaning = style == .smorfia ? self.name(number, style: .tradition, tradition: meanings) : nil
        if meaning?.lowercased() == name?.lowercased() { meaning = nil }
        return Call(number: number, name: name, voice: voice, meaning: meaning)
    }

    /// Descrizioni scritte una per riga ("77 Le gambe della zia"); le righe senza un numero da 1 a 90 si saltano.
    public static func parse(_ text: String) -> [Int: String] {
        var names: [Int: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.drop(while: \.isWhitespace)
            let digits = trimmed.prefix { $0.isASCII && $0.isNumber }
            guard (1...2).contains(digits.count), let number = Int(digits), (1...PartyTombola.numbers).contains(number) else { continue }
            var rest = trimmed.dropFirst(digits.count).drop(while: \.isWhitespace)
            if let first = rest.first, "-–—:.=)".contains(first) { rest = rest.dropFirst() }
            if let name = clean(String(rest)) { names[number] = name }
        }
        return names
    }

    /// Il contrario di `parse`.
    public static func text(_ names: [Int: String]) -> String {
        names.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: "\n")
    }

    public static func clean(_ name: String?) -> String? { GuestSender.clean(name, maxLength: maxName) }

    /// La smorfia in napoletano, da 1 a 90; il 71 è nella versione che si può dire davanti ai bambini.
    private static let smorfia = [
        "L’Italia|’A piccerella|’A gatta|’O puorco|’A mano|Chella ca guarda ’nterra|’O vasetto|’A Maronna|’A figliata|’E fasule",
        "’E suricille|’O surdato|Sant’Antonio|’O mbriaco|’O guaglione|’O culo|’A disgrazia|’O sanghe|’A resata|’A festa",
        "’A femmena annura|’O pazzo|’O scemo|’E gguardie|Natale|Nanninella|’O cantero|’E zizze|’O pate d’ ’e criature|’E ppalle d’ ’o tenente",
        "’O padrone ’e casa|’O capitone|L’anne ’e Cristo|’A capa|L’aucelluzzo|’E castagnelle|’O monaco|’E mmazzate|’A funa ’nganna|’A paposcia",
        "’O curtiello|’O ccafè|’Onna Pereta fore ’o barcone|’E ccancelle|’O vino bbuono|’E denare|’O muorto|’O muorto che parla|’O piezzo ’e carne|’O ppane",
        "’O ciardino|’A mamma|’O viecchio|’O cappiello|’A museca|’A caruta|’O scartellato|’O paccotto|’E pile|’O lamento",
        "’O cacciatore|’O muorto acciso|’A sposa|’A sciammeria|’O chianto|’E ddoie zetelle|’O totaro int’ ’a chitarra|’A zuppa cotta|Sott’e ’ncoppa|’O palazzo",
        "L’ommo ’e niente|’A maraviglia|’O spitale|’A rotta|Pullecenella|’A funtana|’E riavulille|’A bella figliola|’O mariuolo|’A vocca",
        "’E sciure|’A tavula ’mbandita|’O maletiempo|’A cchiesa|L’aneme ’o priatorio|’A puteca|’E perucchie|’E casecavalle|’A vecchia|’A paura",
    ].flatMap { $0.components(separatedBy: "|") }

    /// I nomi del bingo inglese, da 1 a 90.
    private static let bingo = [
        "Kelly’s eye|One little duck|Cup of tea|Knock at the door|Man alive|Half a dozen|Lucky seven|Garden gate|Doctor’s orders|Prime Minister’s den",
        "Legs eleven|One dozen|Unlucky for some|Valentine’s Day|Young and keen|Sweet sixteen|Dancing queen|Coming of age|Goodbye teens|One score",
        "Key of the door|Two little ducks|The Lord is my shepherd|Two dozen|Duck and dive|Pick and mix|Gateway to heaven|In a state|Rise and shine|Burlington Bertie",
        "Get up and run|Buckle my shoe|All the threes|Ask for more|Jump and jive|Three dozen|More than eleven|Christmas cake|Steps|Life begins",
        "Time for fun|Winnie the Pooh|Down on your knees|All the fours|Halfway there|Up to tricks|Four and seven|Four dozen|PC|Half a century",
        "Tweak of the thumb|Weeks in a year|Here comes Herbie|Clean the floor|Snakes alive|Shotts bus|Heinz varieties|Make them wait|Brighton line|Five dozen",
        "Baker’s bun|Tickety-boo|Tickle me|Almost retired|Retirement age|Clickety click|Stairway to heaven|Saving grace|Any way up|Three score and ten",
        "Bang on the drum|Six dozen|Queen bee|Candy store|Strive and strive|Trombones|Sunset Strip|Heaven’s gate|One more time|Eight and blank",
        "Stop and run|Straight on through|Time for tea|Seven dozen|Staying alive|Between the sticks|Torquay in Devon|All the eights|Nearly there|Top of the shop",
    ].flatMap { $0.components(separatedBy: "|") }
}
