import FotoFestaCore
import SwiftUI

/// Scheda di una sorgente o di una sezione nella home, nello stile delle schede di tvOS: immagine a
/// tutta superficie, titolo in basso e, con il fuoco, sollevamento e ombra del sistema (`.card`).
struct ShelfCard: View {
    let title: String
    let subtitle: String
    let systemImage: String
    /// Foto demo usata come immagine della scheda (nome del file nel bundle).
    var artwork: String?
    var badge: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ShelfCardLabel(title: title, subtitle: subtitle, systemImage: systemImage, artwork: artwork, badge: badge)
        }
        .cardButtonStyle()
    }
}

/// Contenuto di una scheda, riusato anche dai NavigationLink.
struct ShelfCardLabel: View {
    let title: String
    let subtitle: String
    let systemImage: String
    var artwork: String?
    var badge: String?

    #if os(macOS)
    var body: some View {
        MacPictureCard(
            title: title,
            subtitle: subtitle,
            photo: artwork.map { Photo(id: "artwork:\($0)", title: title, source: .bundled(fileName: $0)) },
            systemImage: systemImage,
            badge: badge
        )
    }
    #else
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let artwork {
                PhotoImage(
                    photo: Photo(id: "artwork:\(artwork)", title: title, source: .bundled(fileName: artwork)),
                    fitMode: .crop,
                    maxPixelSize: 900,
                    placeholder: false
                )
                .accessibilityHidden(true)
            } else {
                LinearGradient(colors: [Theme.panel(0.26), Theme.panel(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: systemImage).font(.system(size: 40, weight: .semibold))
                Spacer(minLength: 0)
                // In alcune lingue i titoli sono lunghi: meglio un po' più piccoli che tagliati.
                Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                Text(subtitle).font(.caption).foregroundStyle(Theme.secondaryText).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(.white)
            .padding(28)
        }
        .frame(width: 420, height: 236)
        .overlay(alignment: .topTrailing) {
            if let badge { Badge(text: badge).padding(20) }
        }
        .accessibilityElement(children: .combine)
    }
    #endif
}

/// Schede una accanto all'altra: su Apple TV una fila che scorre di lato, sul Mac vanno a capo.
struct CardShelf<Content: View>: View {
    var spacing: CGFloat = 48
    /// Sul Mac larghezza minima di una scheda.
    var minimum: CGFloat = 230
    /// Sul Mac la griglia scorre da sola, se non sta già in una schermata che scorre.
    var scrolls = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        #if os(tvOS)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: spacing) { content() }
                // Spazio per il sollevamento delle schede con il fuoco.
                .padding(.vertical, 40)
        }
        .scrollClipDisabled()
        #else
        if scrolls { ScrollView { grid }.cardScroll() } else { grid }
        #endif
    }

    #if os(macOS)
    private var grid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum), spacing: hubSpacing, alignment: .top)], alignment: .leading, spacing: hubSpacing) {
            content()
        }
    }
    #endif
}

// Griglia di "Giochi con i telefoni" e "Spettacoli", e distanza fra le parti di una schermata.
#if os(tvOS)
let pageSpacing: CGFloat = 48
let hubSpacing: CGFloat = 32
let hubColumns = Array(repeating: GridItem(.flexible(), spacing: hubSpacing), count: 4)
#else
let pageSpacing: CGFloat = 16
let hubSpacing: CGFloat = 16
let hubColumns = [GridItem(.adaptive(minimum: 210), spacing: hubSpacing)]
#endif

extension View {
    /// Griglia di schede che scorre sotto un titolo fisso: su Apple TV senza ritaglio, per il sollevamento
    /// con il fuoco; sul Mac ritagliata sotto il titolo, con il margine per le ombre ai bordi.
    @ViewBuilder
    func cardScroll() -> some View {
        #if os(tvOS)
        scrollClipDisabled()
        #else
        contentMargins(.all, 10, for: .scrollContent).padding(-10)
        #endif
    }
}

/// Domande e frasi pronte da premere: su Apple TV pulsanti uno sotto l'altro, sul Mac schede affiancate.
struct PresetList<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        #if os(tvOS)
        VStack(alignment: .leading, spacing: stage(20)) { content() }
        #else
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: hubSpacing)], spacing: hubSpacing) { content() }
        #endif
    }
}

struct PresetButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        #if os(tvOS)
        Button(action: action) { Label(title, systemImage: systemImage) }
        #else
        Button(action: action) {
            HStack(spacing: 14) {
                MacIcon(systemImage: systemImage, size: 40)
                Text(title).font(.title3.weight(.semibold)).lineLimit(3).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
            .background(macCardBackground(systemImage))
        }
        .cardButtonStyle()
        #endif
    }
}

/// Contenuto delle schede piccole di "Giochi con i telefoni" e "Spettacoli": tutte alte uguali, con il
/// titolo su due righe perché in alcune lingue è lungo.
struct HubTileLabel: View {
    let title: String
    let text: String
    let systemImage: String

    #if os(macOS)
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            MacIcon(systemImage: systemImage)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline).lineLimit(2)
                Text(text).font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 148, maxHeight: 148, alignment: .topLeading)
        .background(macCardBackground(systemImage))
        // Il testo intero, quando nella scheda non ci sta.
        .help(text)
        .accessibilityElement(children: .combine)
    }
    #else
    private static let height: CGFloat = 226

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            Image(systemName: systemImage)
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(Theme.highlight)
                .frame(width: 52)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.callout.bold()).lineLimit(2)
                Text(text).font(.caption).foregroundStyle(Theme.secondaryText).lineLimit(4).minimumScaleFactor(0.8)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .topLeading)
    }
    #endif
}

/// Etichetta di un pulsante che resta acceso: sull'arancione il testo del sistema è chiaro e non si legge.
#if os(tvOS)
struct SwitchLabel: View {
    let title: String
    var systemImage: String?
    let on: Bool

    var body: some View {
        if on { label.foregroundStyle(Theme.onHighlight) } else { label }
    }

    @ViewBuilder private var label: some View {
        if let systemImage { Label(title, systemImage: systemImage) } else { Text(title) }
    }
}
#endif

/// Pulsante acceso o spento: su Apple TV colorato quando è acceso, sul Mac un pulsante a due stati.
struct SwitchButton: View {
    let title: String
    var systemImage: String?
    let on: Bool
    let action: () -> Void

    var body: some View {
        #if os(tvOS)
        Button(action: action) { SwitchLabel(title: title, systemImage: systemImage, on: on) }
            .tint(on ? Theme.highlight : nil)
        #else
        Toggle(isOn: Binding(get: { on }, set: { _ in action() })) {
            if let systemImage { Label(title, systemImage: systemImage) } else { Text(title) }
        }
        .toggleStyle(.button)
        #endif
    }
}

/// Etichetta piccola evidenziata, come "In uso".
struct Badge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.bold())
            .foregroundStyle(Theme.onHighlight)
            #if os(tvOS)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            #else
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            #endif
            .background(Capsule().fill(Theme.highlight))
    }
}

/// Ora attuale, aggiornata a ogni minuto.
struct ClockText: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            Text(context.date.formatted(date: .omitted, time: .shortened))
                .font(stageFont(.title3).monospacedDigit())
        }
    }
}

/// Titolo di una schermata: titolo grande ed eventuale descrizione. Sul Mac con macOS 14 il titolo sta nella
/// barra della finestra e qui resta la descrizione, salvo nelle schermate da guardare.
struct ScreenTitle: View {
    let title: String
    var subtitle: String?
    /// Titolo nel contenuto anche sul Mac: nella guida iniziale non c'è una barra che lo mostri.
    var prominent = false
    /// Sul Mac il simbolo della schermata accanto al titolo, nel suo colore.
    var systemImage: String?

    #if os(macOS)
    @Environment(\.onStage) private var onStage

    @ViewBuilder
    var body: some View {
        if prominent {
            // La finestra tiene il nome dell'app.
            HStack(spacing: 16) {
                if let systemImage { MacIcon(systemImage: systemImage, size: 56) }
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.largeTitle.bold())
                    if let subtitle {
                        Text(subtitle).font(.title3).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        } else if onStage {
            VStack(alignment: .leading, spacing: stage(12)) {
                Text(title).font(stageFont(.title).bold())
                if let subtitle {
                    Text(subtitle).font(stageFont(.title3)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .modifier(TitleInContent(title: title))
        } else {
            HStack(spacing: 14) {
                if let systemImage { MacIcon(systemImage: systemImage, size: 48) }
                VStack(alignment: .leading, spacing: 4) {
                    if TitleInContent.supported {
                        Text(title).font(.largeTitle.bold()).fixedSize(horizontal: false, vertical: true)
                    } else {
                        // Anche senza descrizione deve restare una vista, o il titolo della finestra si perde.
                        Color.clear.frame(width: 0, height: 0)
                    }
                    if let subtitle {
                        Text(subtitle)
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: 760, alignment: .leading)
                    }
                }
            }
            .modifier(TitleInContent(title: title))
        }
    }
    #else
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.largeTitle.bold())
            if let subtitle {
                Text(subtitle)
                    .font(.title3)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    #endif
}

/// Intestazione delle schermate che scelgono le foto: occhiello, titolo e spiegazione. Sul Mac il titolo
/// come nelle altre schermate, con il suo simbolo.
struct SourceHeader: View {
    let kicker: String
    let title: String
    let subtitle: String
    var systemImage: String?

    var body: some View {
        #if os(tvOS)
        VStack(alignment: .leading, spacing: 10) {
            Text(kicker).font(.headline).foregroundStyle(Theme.secondaryText)
            Text(title).font(.largeTitle.bold())
            Text(subtitle)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        #else
        ScreenTitle(title: title, subtitle: subtitle, systemImage: systemImage)
        #endif
    }
}

extension View {
    /// Nome nella barra della finestra per le schermate senza ScreenTitle. Su tvOS non c'è una barra: niente.
    func windowTitle(_ title: String) -> some View {
        #if os(macOS)
        navigationTitle(title)
        #else
        self
        #endif
    }
}
