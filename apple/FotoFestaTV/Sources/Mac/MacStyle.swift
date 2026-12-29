#if os(macOS)
import SwiftUI

// L'aspetto delle schede del Mac: un colore per ogni voce, l'icona in un quadrato arrotondato come in
// Impostazioni di Sistema, foto e colori a tutta scheda, vetro sull'ultimo macOS.

/// Colore di una voce, di un gioco o di uno spettacolo, dal suo simbolo: lo stesso nella barra laterale,
/// in Home e nelle griglie. Vicini nella griglia i colori non si ripetono.
func macTint(_ symbol: String) -> Color {
    switch symbol.replacingOccurrences(of: ".fill", with: "") {
    case "house", "icloud", "square.grid.2x2", "tv", "paintbrush.pointed", "text.bubble", "rectangle.split.3x1": .blue
    case "photo.on.rectangle.angled", "camera.on.rectangle", "backward", "paintpalette", "heart", "scope", "megaphone": .pink
    case "photo.stack", "person.2", "person.2.wave.2", "camera", "questionmark.bubble", "newspaper", "book", "person.3": .orange
    case "server.rack", "chart.bar", "chart.bar.xaxis", "person.questionmark", "qrcode", "hand.thumbsup": .teal
    case "theatermasks", "eye", "square.grid.3x3", "wineglass", "camera.aperture": .purple
    case "calendar", "gift", "dice", "video", "film", "music.note", "ticket", "flame", "nosign": .red
    case "puzzlepiece", "book.pages", "flag", "arrow.counterclockwise", "banknote", "checkmark.circle": .green
    case "iphone", "magnifyingglass", "film.stack", "sparkles", "timer", "arrow.left.arrow.right", "moon.stars": .indigo
    case "clock.arrow.circlepath", "building.columns", "hourglass", "character.book.closed", "door.left.hand.open": .brown
    case "trophy", "textformat.abc", "dollarsign.circle": Color(hex: 0xD99A00)
    case "figure.and.child.holdinghands", "figure.wave": .mint
    case "cloud", "bubble.left.and.bubble.right": .cyan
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

/// Scheda grande a tutto colore, per le poche voci principali della Home.
struct MacFeatureCard: View {
    let title: String
    let text: String
    let systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: systemImage).font(.system(size: 30, weight: .semibold)).accessibilityHidden(true)
            Spacer(minLength: 12)
            Text(title).font(.title3.bold()).lineLimit(1)
            Text(text).font(.subheadline).opacity(0.9).lineLimit(2)
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.leading)
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 150, maxHeight: 150, alignment: .topLeading)
        .background {
            ZStack(alignment: .topTrailing) {
                macTint(systemImage)
                // Più scuro in basso, dove c'è il testo.
                LinearGradient(colors: [.white.opacity(0.12), .black.opacity(0.42)], startPoint: .top, endPoint: .bottom)
                Image(systemName: systemImage)
                    .font(.system(size: 120, weight: .bold))
                    .foregroundStyle(.white.opacity(0.13))
                    .offset(x: 22, y: -14)
                    .accessibilityHidden(true)
            }
        }
        .help(text)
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

    /// Un'immagine in cima alla finestra continua, sfocata, sotto la barra laterale di vetro.
    @ViewBuilder
    func underSidebar() -> some View {
        if #available(macOS 26.0, *) { backgroundExtensionEffect() } else { self }
    }
}

/// La foto in cima alla Home arriva fino al bordo della finestra: sull'ultimo macOS la barra degli
/// strumenti sfuma il contenuto solo quando ci passano sotto le schede.
struct UnderToolbar: ViewModifier {
    let height: CGFloat
    @State private var past = false

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content
                .scrollEdgeEffectHidden(!past, for: .top)
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > height - 60 } action: { past = $1 }
        } else {
            content
        }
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
