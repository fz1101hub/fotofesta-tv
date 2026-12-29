#if os(macOS)
import FotoFestaCore
import SwiftUI

/// Scheda con l'immagine a tutta superficie e il testo sopra, come le raccolte dell'app Foto. Per album,
/// sorgenti e feste passate; senza immagine, il colore della voce con il suo simbolo.
struct MacPictureCard: View {
    let title: String
    let subtitle: String
    var photo: Photo?
    var systemImage = "photo"
    var badge: String?

    var body: some View {
        Color.clear
            .aspectRatio(16 / 10, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay {
                if let photo {
                    PhotoImage(photo: photo, fitMode: .crop, maxPixelSize: 900, placeholder: false).accessibilityHidden(true)
                } else {
                    macTint(systemImage)
                        .overlay {
                            Image(systemName: systemImage)
                                .font(.system(size: 44, weight: .medium))
                                .foregroundStyle(.white.opacity(0.9))
                                .padding(.bottom, 34)
                                .accessibilityHidden(true)
                        }
                }
            }
            .overlay { LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .init(x: 0.5, y: 0.3), endPoint: .bottom) }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).lineLimit(1)
                    Text(subtitle).font(.subheadline).opacity(0.85).lineLimit(2)
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
                .multilineTextAlignment(.leading)
                .padding(14)
            }
            .overlay(alignment: .topTrailing) {
                if let badge { Badge(text: badge).padding(10) }
            }
            .background(Theme.panel(0.12))
            .accessibilityElement(children: .combine)
    }
}

/// Cartelle di rete sul Mac: server trovati e indirizzo in un modulo, poi le cartelle in un elenco.
struct MacNetworkView: View {
    @Environment(AppModel.self) private var model
    @State private var address = ""

    var body: some View {
        Group {
            if let browse = model.networkBrowse { folder(browse) } else { servers }
        }
        .navigationTitle(L("network.title"))
        .onExitCommand {
            if model.networkBrowse != nil { model.networkUp() } else { model.goBack() }
        }
    }

    private var servers: some View {
        Form {
            if let saved = model.networkSaved {
                Section {
                    row(L("network.in_use", saved.title), "checkmark.circle.fill") { model.openSavedNetworkFolder() }
                }
            }
            Section {
                ForEach(model.networkServers, id: \.udn) { server in
                    row(server.name, "server.rack") { model.openNetworkServer(server) }
                }
                if model.networkSearching {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(L("network.searching")).foregroundStyle(.secondary)
                    }
                } else {
                    if model.networkServers.isEmpty { Text(L("network.none")).foregroundStyle(.secondary) }
                    Button { model.searchNetwork() } label: { Label(L("network.search_again"), systemImage: "arrow.clockwise") }
                }
            } header: {
                Text(L("network.servers"))
            } footer: {
                Text(L("network.subtitle")).frame(maxWidth: .infinity, alignment: .leading)
            }
            Section {
                HStack(spacing: 8) {
                    TextField(L("network.add_title"), text: $address, prompt: Text(L("network.address_placeholder")))
                        .labelsHidden()
                        .autocorrectionDisabled()
                        .onSubmit { model.addNetworkAddress(address) }
                    if model.networkLoading { ProgressView().controlSize(.small) }
                    Button(L("network.add")) { model.addNetworkAddress(address) }
                        .disabled(model.networkLoading)
                }
            } header: {
                Text(L("network.add_title"))
            } footer: {
                Text(L("network.add_hint")).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity)
    }

    private func folder(_ browse: NetworkBrowse) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Button { model.networkUp() } label: { Label(L("network.up"), systemImage: "arrow.up") }
                    .labelStyle(.iconOnly)
                    .help(L("network.up"))
                Text(browse.trail.map(\.title).joined(separator: " › ")).font(.headline).lineLimit(1).truncationMode(.head)
                Spacer(minLength: 12)
                if model.networkLoading { ProgressView().controlSize(.small) }
                Text(LP("network.photos_here", browse.photosHere)).foregroundStyle(.secondary).fixedSize()
                Button(L("network.use_folder")) { model.useNetworkFolder() }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.networkLoading)
            }
            if browse.folders.isEmpty {
                ContentUnavailableView(L("network.no_subfolders"), systemImage: "folder")
            } else {
                List(browse.folders, id: \.id) { container in
                    row(container.title, container.musicOrVideo ? "music.note.list" : "folder.fill") { model.openNetworkFolder(container) }
                        .disabled(model.networkLoading)
                }
                .listStyle(.bordered(alternatesRowBackgrounds: true))
            }
        }
    }

    private func row(_ title: String, _ image: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label(title, systemImage: image).lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary).accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
#endif
