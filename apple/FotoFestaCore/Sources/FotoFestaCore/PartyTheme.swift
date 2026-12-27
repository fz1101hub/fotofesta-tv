import Foundation

/// Aspetto di una festa a tema: tre colori chiari, leggibili sia sul fondo scuro sia sotto il testo
/// scuro, e i simboli che cadono con i coriandoli e stanno agli angoli della cornice. Vale per TV,
/// telefoni, fumetto, copertina e fotolibro. Gli stessi valori di `PartyTheme.kt`; adesivi ed emoji
/// della pagina dei telefoni stanno in `guest/index.html`, con le stesse chiavi.
public struct PartyTheme: Equatable, Sendable {
    public let key: String
    /// Come 0xRRGGBB.
    public let colors: [UInt32]
    public let symbols: [String]

    /// Tema per la pagina dei telefoni: chiave e colori.
    public var json: String {
        let list = colors.map { String(format: "\"#%06x\"", $0) }.joined(separator: ",")
        return #"{"key":"\#(key)","colors":[\#(list)]}"#
    }
}

extension PartyTemplate {
    public var theme: PartyTheme {
        switch self {
        // Colori dell'app: la festa senza un tema.
        case .none: PartyTheme(key: "none", colors: [0xFF7A57, 0xFF4F9A, 0x8B6CFF], symbols: ["🎉", "🎈", "🎊", "✨"])
        case .birthday: PartyTheme(key: "birthday", colors: [0xFFC145, 0xFF6FAE, 0x9D86FF], symbols: ["🎂", "🎈", "🎁", "🥳"])
        case .wedding: PartyTheme(key: "wedding", colors: [0xF2C4A4, 0xEDA9BD, 0xCBB8EA], symbols: ["💍", "🌸", "🥂", "💕"])
        case .newYear: PartyTheme(key: "new_year", colors: [0xFFD54A, 0xFF9550, 0x92A2FF], symbols: ["🎆", "🥂", "✨", "🍾"])
        case .graduation: PartyTheme(key: "graduation", colors: [0xFF7B72, 0xFFC145, 0x55CF8A], symbols: ["🎓", "📚", "🏆", "🌿"])
        case .kids: PartyTheme(key: "kids", colors: [0x4FD6C6, 0xFFC145, 0xFF86BD], symbols: ["🦄", "🎈", "🚀", "🍭"])
        case .reunion: PartyTheme(key: "reunion", colors: [0xF3AA68, 0xE58A94, 0x97B4D1], symbols: ["📷", "🎶", "🍻", "💛"])
        case .christmas: PartyTheme(key: "christmas", colors: [0xFF7F6E, 0xFFD76A, 0x58C98A], symbols: ["🎄", "❄️", "🎁", "⭐"])
        case .halloween: PartyTheme(key: "halloween", colors: [0xFF9638, 0xB98CF5, 0x86D66A], symbols: ["🎃", "🦇", "👻", "🕸️"])
        }
    }
}
