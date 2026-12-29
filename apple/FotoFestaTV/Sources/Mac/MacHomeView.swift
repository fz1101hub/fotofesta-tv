#if os(macOS)
import FotoFestaCore
import SwiftUI

/// Home del Mac, come al cinema: la foto della raccolta riempie tutta la finestra, anche sotto la barra
/// laterale di vetro. In basso il titolo, i pulsanti principali e le sezioni; le stesse voci stanno nella
/// barra laterale, che si nasconde per lasciare tutto lo spazio alla foto.
struct MacHomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        GeometryReader { space in
            // Di norma sta tutto nella finestra: scorre solo se è molto bassa.
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    collection
                    sections
                }
                .padding(.horizontal, 32)
                .padding(.top, 120)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity, minHeight: space.size.height, alignment: .bottomLeading)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background { backdrop.ignoresSafeArea() }
        .modifier(ClearToolbarEdge())
        .modifier(TitleInContent(title: L("mac.home")))
        // Testi e pulsanti stanno sulla foto: chiari anche con l'aspetto chiaro.
        .environment(\.colorScheme, .dark)
    }

    private var backdrop: some View {
        HomeBackdrop(photos: Array(model.stillPhotos.prefix(12)))
            .overlay { LinearGradient(colors: [.black.opacity(0.5), .clear], startPoint: .leading, endPoint: .init(x: 0.6, y: 0.5)) }
            .overlay { LinearGradient(colors: [.clear, .black.opacity(0.88)], startPoint: .init(x: 0.5, y: 0.35), endPoint: .bottom) }
    }

    private var collection: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("home.collection_kicker")).font(.title3.weight(.semibold)).opacity(0.85)
                Text(model.collectionTitle).font(.system(size: 60, weight: .bold)).lineLimit(2).minimumScaleFactor(0.5)
                Text(model.collectionDetail).font(.title3).opacity(0.85).lineLimit(1)
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.4), radius: 10, y: 1)
            // In una finestra stretta i pulsanti vanno su due righe.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    mainButtons
                    otherButtons
                }
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) { mainButtons }
                    HStack(spacing: 12) { otherButtons }
                }
            }
            .controlSize(.extraLarge)
            .buttonBorderShape(.capsule)
        }
    }

    @ViewBuilder
    private var mainButtons: some View {
        Button { model.play() } label: { Label(L("action.start_slideshow"), systemImage: "play.fill") }
            .glassButton(prominent: true)
            .keyboardShortcut(.defaultAction)
            .fixedSize()
        Button { model.openParty() } label: { PartyLabel(active: model.guests.active) }
            .glassButton()
            .fixedSize()
    }

    @ViewBuilder
    private var otherButtons: some View {
        Menu {
            source(.library, L("home.library_title"), "photo.on.rectangle.angled") { model.open(.library) }
            if model.isGoogleConfigured {
                source(.google, L("home.google_title"), "photo.stack") { model.open(.google) }
            }
            source(.network, L("home.network_title"), "server.rack") { model.open(.network) }
            source(.guests, L("home.tile_guests_title"), "person.2") { model.open(.guests) }
            source(.demo, L("collection.demo"), "sparkles") { model.startDemo() }
        } label: {
            Label(L("home.choose_photos"), systemImage: "photo.on.rectangle.angled")
        }
        .menuStyle(.button)
        .glassButton()
        .fixedSize()
        // C'è una casella del calendario da aprire: è la sorpresa di oggi, va vista subito.
        if let waiting = model.calendar.waitingLabel {
            Button { model.open(.calendar) } label: { Label(waiting, systemImage: "gift.fill") }
                .glassButton()
                .fixedSize()
        }
    }

    /// Una raccolta nel menu, con il segno di spunta se è quella in uso.
    private func source(_ source: CollectionSource, _ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Toggle(isOn: Binding { model.collectionSource == source } set: { _ in action() }) {
            Label(title, systemImage: symbol)
        }
    }

    private var sections: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 146), spacing: 12)], spacing: 12) {
            card(.library, 0, "demo_coast.jpg")
            card(.network, 1, "demo_mountains.jpg")
            card(.guests, 2, "demo_birthday.jpg")
            card(.shows, 3, "demo_picnic.jpg")
            card(.games, 4, "demo_mountains.jpg")
            card(.partyGames, 5, "demo_birthday.jpg")
        }
    }

    /// Una sezione con una foto della raccolta in uso, se ce ne sono abbastanza da non ripeterle.
    private func card(_ section: MacSection, _ index: Int, _ demo: String) -> some View {
        let photos = model.stillPhotos
        let own = model.collectionSource != .demo && photos.count >= 6
        return Button { model.open(section) } label: {
            MacSectionCard(
                title: section.title,
                systemImage: section.systemImage,
                photo: own ? photos[index * photos.count / 6] : Photo(id: "artwork:\(demo)", title: section.title, source: .bundled(fileName: demo))
            )
        }
        .cardButtonStyle()
    }
}
#endif
