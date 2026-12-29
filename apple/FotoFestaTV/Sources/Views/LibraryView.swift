import FotoFestaCore
import SwiftUI

/// Foto di iCloud: gli album della libreria Foto della Apple TV (tutte le foto, preferiti, album e
/// album condivisi). Si sceglie un album e diventa la raccolta dello slideshow.
struct LibraryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    #if os(macOS)
    // Tante colonne quante ne entrano nella finestra.
    private let columns = [GridItem(.adaptive(minimum: 200), spacing: hubSpacing, alignment: .top)]
    #else
    private let columns = Array(repeating: GridItem(.fixed(400), spacing: 48), count: 4)
    #endif

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: tv(40, mac: 16)) {
                SourceHeader(kicker: L("library.kicker"), title: L("library.title"), subtitle: L("library.subtitle"), systemImage: "photo.on.rectangle.angled")
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .padding(tv(80, mac: 0))
            if model.libraryLoading, !model.libraryAlbums.isEmpty {
                ProgressView()
                    .padding(tv(40, mac: 20))
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: tv(24, mac: 12), style: .continuous))
            }
        }
        // Tornando dalle Impostazioni il permesso può essere cambiato.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.refreshLibrary() }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.libraryAccess {
        case .notDetermined:
            message(L("library.ask")) {
                Button(L("library.allow")) { model.requestLibraryAccess() }
            }
        case .denied:
            message(L("library.denied")) {
                Button(L("library.retry")) { model.refreshLibrary() }
            }
        case .authorized:
            if model.libraryAlbums.isEmpty {
                if model.libraryLoading {
                    ProgressView()
                } else {
                    message(L("library.none")) {
                        Button(L("library.retry")) { model.refreshLibrary() }
                    }
                }
            } else {
                albums
            }
        }
    }

    @ViewBuilder
    private func message<Actions: View>(_ text: String, @ViewBuilder actions: () -> Actions) -> some View {
        #if os(macOS)
        ContentUnavailableView {
            Label(L("library.title"), systemImage: "photo.on.rectangle.angled")
        } description: {
            Text(text)
        } actions: {
            actions()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #else
        VStack(alignment: .leading, spacing: 32) {
            Text(text)
                .font(.title3)
                .frame(maxWidth: 1200, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            actions()
        }
        .padding(48)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
        #endif
    }

    private var albums: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: tv(48, mac: 20)) {
                section(L("library.section_library"), kinds: [.all, .favorites])
                section(L("library.section_albums"), kinds: [.album])
                section(L("library.section_shared"), kinds: [.shared])
            }
            // Spazio per il sollevamento delle schede con il fuoco.
            .padding(.vertical, tv(30, mac: 0))
        }
        .scrollClipDisabled()
    }

    @ViewBuilder
    private func section(_ title: String, kinds: Set<LibraryAlbum.Kind>) -> some View {
        let items = model.libraryAlbums.filter { kinds.contains($0.kind) }
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: tv(24, mac: 8)) {
                Text(title).font(.headline).foregroundStyle(Theme.secondaryText)
                LazyVGrid(columns: columns, alignment: .leading, spacing: tv(48, mac: 16)) {
                    ForEach(items) { album in
                        Button {
                            model.useLibraryAlbum(album)
                        } label: {
                            AlbumCard(album: album, inUse: model.libraryAlbumInUse == album.id)
                        }
                        .cardButtonStyle()
                        .disabled(model.libraryLoading)
                    }
                }
            }
        }
    }
}

/// Scheda di un album: copertina, nome e numero di elementi.
private struct AlbumCard: View {
    let album: LibraryAlbum
    let inUse: Bool

    #if os(macOS)
    var body: some View {
        MacPictureCard(
            title: album.title,
            subtitle: LP("library.count", album.count),
            photo: album.cover,
            systemImage: "rectangle.stack",
            badge: inUse ? L("home.in_use") : nil
        )
    }
    #else
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let cover = album.cover {
                PhotoImage(photo: cover, fitMode: .crop, maxPixelSize: 800, placeholder: false)
                    .accessibilityHidden(true)
            } else {
                LinearGradient(colors: [Theme.panel(0.26), Theme.panel(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                Text(album.title).font(.headline).lineLimit(1)
                Text(LP("library.count", album.count)).font(.caption).foregroundStyle(Theme.secondaryText)
            }
            .foregroundStyle(.white)
            .padding(24)
        }
        .frame(width: 400, height: 225)
        .clipped()
        .overlay(alignment: .topTrailing) {
            if inUse { Badge(text: L("home.in_use")).padding(18) }
        }
        .accessibilityElement(children: .combine)
    }
    #endif
}
