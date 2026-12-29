#if os(macOS)
import FotoFestaCore
import SwiftUI

/// Home del Mac: la raccolta in uso in un riquadro con i due pulsanti principali, poi da dove prendere le
/// foto e i giochi. Le stesse voci stanno nella barra laterale.
struct MacHomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                hero
                // C'è una casella del calendario da aprire: è la sorpresa di oggi, va vista subito.
                if let waiting = model.calendar.waitingLabel, let calendar = model.calendar.calendar {
                    Button { model.open(.calendar) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "gift.fill").font(.system(size: 20)).foregroundStyle(.tint).frame(width: 28).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(waiting).font(.headline)
                                Text(calendar.displayTitle).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(14)
                        .background(Theme.panel(0.14))
                    }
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
                    LazyVGrid(columns: hubColumns, spacing: hubSpacing) {
                        tile(.games, L("games.title"))
                        tile(.partyGames, L("games.party_body"))
                        tile(.shows, L("games.shows_body"))
                    }
                }
            }
            .padding(24)
        }
        .navigationTitle(L("mac.home"))
    }

    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            HomeBackdrop(photos: Array(model.stillPhotos.prefix(12)))
            LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
            HStack(alignment: .bottom, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("home.collection_kicker")).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    Text(model.collectionTitle).font(.largeTitle.bold()).lineLimit(2)
                    Text(model.collectionDetail).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    Button { model.openParty() } label: { PartyLabel(active: model.guests.active) }
                    Button { model.play() } label: { Label(L("action.start_slideshow"), systemImage: "play.fill") }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
                .controlSize(.large)
                .fixedSize()
            }
            .padding(20)
        }
        .frame(height: 340)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        // Testi e pulsanti stanno sopra la foto: chiari anche con l'aspetto chiaro.
        .environment(\.colorScheme, .dark)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.title2.bold())
            content()
        }
    }

    private func tile(_ section: MacSection, _ text: String) -> some View {
        Button { model.open(section) } label: {
            HubTileLabel(title: section.title, text: text, systemImage: section.systemImage)
        }
        .cardButtonStyle()
    }

    private func inUse(_ source: CollectionSource) -> String? {
        model.collectionSource == source ? L("home.in_use") : nil
    }
}
#endif
