#if os(macOS)
import FotoFestaCore
import SwiftUI

// L'aspetto delle schede del Mac: un colore per ogni voce, l'icona in un quadrato arrotondato come in
// Impostazioni di Sistema, foto e colori a tutta scheda, vetro sull'ultimo macOS.

/// Colore di una voce, di un gioco o di uno spettacolo, dal suo simbolo: lo stesso nella barra laterale,
/// in Home e nelle griglie. Vicini nella griglia i colori non si ripetono.
func macTint(_ symbol: String) -> Color {
    switch symbol.replacingOccurrences(of: ".fill", with: "") {
    case "house", "icloud", "square.grid.2x2", "tv", "paintbrush.pointed", "text.bubble", "rectangle.split.3x1": .blue
    case "photo.on.rectangle.angled", "camera.on.rectangle", "backward", "paintpalette", "heart", "scope", "megaphone", "waveform": .pink
    case "photo.stack", "person.2", "person.2.wave.2", "camera", "questionmark.bubble", "newspaper", "book", "person.3", "shuffle": .orange
    case "server.rack", "chart.bar", "chart.bar.xaxis", "person.questionmark", "qrcode", "hand.thumbsup", "eye.slash": .teal
    case "theatermasks", "eye", "square.grid.3x3", "wineglass", "camera.aperture", "music.mic": .purple
    case "calendar", "gift", "dice", "video", "film", "music.note", "ticket", "flame", "nosign", "tag": .red
    case "puzzlepiece", "book.pages", "flag", "arrow.counterclockwise", "banknote", "checkmark.circle": .green
    case "iphone", "magnifyingglass", "film.stack", "sparkles", "timer", "arrow.left.arrow.right", "moon.stars": .indigo
    case "clock.arrow.circlepath", "building.columns", "hourglass", "character.book.closed", "door.left.hand.open": .brown
    case "trophy", "textformat.abc", "dollarsign.circle": Color(hex: 0xD99A00)
    case "figure.and.child.holdinghands", "figure.wave": .mint
    case "cloud", "bubble.left.and.bubble.right", "quote.bubble": .cyan
    case "barcode", "iphone.slash": .gray
    default: .accentColor
    }
}

/// Fondo delle schede: il colore della voce, appena accennato.
func macCardBackground(_ symbol: String) -> LinearGradient {
    let tint = macTint(symbol)
    return LinearGradient(colors: [tint.opacity(0.2), tint.opacity(0.07)], startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// Simbolo bianco su un quadrato arrotondato del suo colore.
struct MacIcon: View {
    let systemImage: String
    var size: CGFloat = 36

    /// Nelle icone piccole il simbolo occupa più spazio, o non si riconosce.
    private var glyph: CGFloat { size < 30 ? 0.7 : 0.6 }

    var body: some View {
        // Dentro un riquadro fisso: alcuni simboli sono molto più larghi degli altri.
        Image(systemName: systemImage)
            .resizable()
            .scaledToFit()
            .fontWeight(.semibold)
            .foregroundStyle(.white)
            .frame(width: size * glyph, height: size * glyph * 0.88)
            .frame(width: size, height: size)
            .background(macTint(systemImage).gradient, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Una sezione nella Home: una foto sfumata nel colore della voce, con il simbolo e il nome.
struct MacSectionCard: View {
    let title: String
    let systemImage: String
    let photo: Photo

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 124)
            .overlay { PhotoImage(photo: photo, fitMode: .crop, maxPixelSize: 600, placeholder: false).accessibilityHidden(true) }
            .overlay { LinearGradient(colors: [macTint(systemImage).opacity(0.1), macTint(systemImage).opacity(0.75)], startPoint: .top, endPoint: .bottom) }
            .overlay { LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .init(x: 0.5, y: 0.3), endPoint: .bottom) }
            .overlay(alignment: .bottomLeading) {
                Text(title)
                    .font(.headline)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
                    .padding(12)
            }
            .overlay(alignment: .topLeading) { MacIcon(systemImage: systemImage, size: 28).padding(10) }
            .accessibilityElement(children: .combine)
    }
}

extension View {
    /// Pulsante di vetro sull'ultimo macOS, con il bordo sui precedenti.
    @ViewBuilder
    func glassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if prominent { buttonStyle(.glassProminent) } else { buttonStyle(.glass) }
        } else {
            if prominent { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
        }
    }
}

/// La foto della Home arriva fino in cima: sull'ultimo macOS la barra degli strumenti non la sfuma.
struct ClearToolbarEdge: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) { content.scrollEdgeEffectHidden(true, for: .top) } else { content }
    }
}

/// Titolo della finestra per le schermate che lo mostrano già in grande nel contenuto: resta nel menu
/// Finestra e per VoiceOver, ma non si ripete nella barra (da macOS 15).
struct TitleInContent: ViewModifier {
    let title: String

    static var supported: Bool {
        if #available(macOS 15.0, *) { true } else { false }
    }

    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.navigationTitle(title).toolbar(removing: .title)
        } else {
            content.navigationTitle(title)
        }
    }
}
#endif
