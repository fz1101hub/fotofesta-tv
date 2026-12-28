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
                LinearGradient(colors: [Color(white: 0.26), Color(white: 0.12)], startPoint: .topLeading, endPoint: .bottomTrailing)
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
}

/// Contenuto delle schede piccole di "Giochi con i telefoni" e "Spettacoli": tutte alte uguali, con il
/// titolo su due righe perché in alcune lingue è lungo.
struct HubTileLabel: View {
    let title: String
    let text: String
    let systemImage: String

    #if os(tvOS)
    private static let height: CGFloat = 226
    #else
    private static let height: CGFloat = 170
    #endif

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
}

/// Etichetta di un pulsante che resta acceso: sull'arancione il testo del sistema è chiaro e non si legge.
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

/// Etichetta piccola evidenziata, come "In uso".
struct Badge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.bold())
            .foregroundStyle(Theme.onHighlight)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .background(Capsule().fill(Theme.highlight))
    }
}

/// Ora attuale, aggiornata a ogni minuto.
struct ClockText: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            Text(context.date.formatted(date: .omitted, time: .shortened))
                .font(.title3.monospacedDigit())
        }
    }
}

/// Titolo di una schermata nello stile di tvOS: titolo grande ed eventuale descrizione.
struct ScreenTitle: View {
    let title: String
    var subtitle: String?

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
}
