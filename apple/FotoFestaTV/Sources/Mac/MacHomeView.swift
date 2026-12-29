#if os(macOS)
import FotoFestaCore
import SwiftUI

/// Home del Mac: la raccolta in uso a tutta larghezza, sotto la barra degli strumenti e quella laterale,
/// con i due pulsanti principali; poi da dove prendere le foto e i giochi. Le stesse voci stanno nella
/// barra laterale.
struct MacHomeView: View {
    @Environment(AppModel.self) private var model
    private static let heroHeight: CGFloat = 390

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                hero
                VStack(alignment: .leading, spacing: 32) {
                    // C'è una casella del calendario da aprire: è la sorpresa di oggi, va vista subito.
                    if let waiting = model.calendar.waitingLabel, let calendar = model.calendar.calendar {
                        Button { model.open(.calendar) } label: { surprise(waiting, calendar.displayTitle) }
                            .cardButtonStyle()
                    }
                    group(L("home.choose_photos")) {
                        CardShelf {
                            ShelfCard(title: L("home.library_title"), subtitle: L("home.tile_library_body"), systemImage: "photo.on.rectangle.angled", artwork: "demo_coast.jpg", badge: inUse(.library)) { model.open(.library) }
                            if model.isGoogleConfigured {
                                ShelfCard(title: L("home.google_title"), subtitle: L("home.tile_google_body"), systemImage: "photo.stack", artwork: "demo_mountains.jpg", badge: inUse(.google)) { model.open(.google) }
                            }
                            ShelfCard(title: L("home.network_title"), subtitle: L("home.tile_network_body"), systemImage: "server.rack", badge: inUse(.network)) { model.open(.network) }
                            ShelfCard(title: L("home.tile_guests_title"), subtitle: L("home.tile_guests_body"), systemImage: "person.2", artwork: "demo_birthday.jpg", badge: inUse(.guests)) { model.open(.guests) }
                            ShelfCard(title: L("collection.demo"), subtitle: L("home.tile_demo_body"), systemImage: "sparkles", artwork: "demo_picnic.jpg", badge: inUse(.demo)) { model.startDemo() }
                        }
                    }
                    group(L("home.tile_games")) {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: hubSpacing)], spacing: hubSpacing) {
                            tile(.games, L("games.title"), "puzzlepiece.fill")
                            tile(.partyGames, L("games.party_body"), "iphone")
                            tile(.shows, L("games.shows_body"), "theatermasks.fill")
                        }
                    }
                }
                .padding(.horizontal, 28)
            }
            .padding(.bottom, 32)
        }
        .ignoresSafeArea(edges: .top)
        .modifier(UnderToolbar(height: Self.heroHeight))
        .modifier(TitleInContent(title: L("mac.home")))
    }

    private var hero: some View {
        HomeBackdrop(photos: Array(model.stillPhotos.prefix(12)))
            .overlay { LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .init(x: 0.5, y: 0.35), endPoint: .bottom) }
            .frame(maxWidth: .infinity)
            .frame(height: Self.heroHeight)
            .underSidebar()
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("home.collection_kicker")).font(.headline).opacity(0.8)
                        Text(model.collectionTitle).font(.system(size: 46, weight: .bold)).lineLimit(2).minimumScaleFactor(0.6)
                        Text(model.collectionDetail).font(.title3).opacity(0.85).lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 1)
                    HStack(spacing: 12) {
                        Button { model.play() } label: { Label(L("action.start_slideshow"), systemImage: "play.fill") }
                            .glassButton(prominent: true)
                            .keyboardShortcut(.defaultAction)
                        Button { model.openParty() } label: { PartyLabel(active: model.guests.active) }
                            .glassButton()
                    }
                    .controlSize(.extraLarge)
                    .buttonBorderShape(.capsule)
                    .fixedSize()
                }
                .padding(28)
            }
            // Testi e pulsanti stanno sopra la foto: chiari anche con l'aspetto chiaro.
            .environment(\.colorScheme, .dark)
    }

    private func surprise(_ waiting: String, _ calendar: String) -> some View {
        HStack(spacing: 14) {
            MacIcon(systemImage: "gift.fill", size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(waiting).font(.headline)
                Text(calendar).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.headline).foregroundStyle(.tertiary).accessibilityHidden(true)
        }
        .padding(16)
        .background(LinearGradient(colors: [macTint("gift").opacity(0.22), macTint("gift").opacity(0.07)], startPoint: .leading, endPoint: .trailing))
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title2.bold())
            content()
        }
    }

    private func tile(_ section: MacSection, _ text: String, _ symbol: String) -> some View {
        Button { model.open(section) } label: {
            MacFeatureCard(title: section.title, text: text, systemImage: symbol)
        }
        .cardButtonStyle()
    }

    private func inUse(_ source: CollectionSource) -> String? {
        model.collectionSource == source ? L("home.in_use") : nil
    }
}
#endif
