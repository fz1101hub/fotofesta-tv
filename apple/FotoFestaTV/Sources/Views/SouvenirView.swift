import FotoFestaCore
import SwiftUI
#if os(macOS)
import UniformTypeIdentifiers
#endif

/// Fumetto e copertina di rivista con le foto della festa: ogni pressione è una versione nuova.
struct SouvenirView: View {
    @Environment(AppModel.self) private var model
    @Namespace private var namespace
    #if os(macOS)
    @State private var saving = false
    #endif

    var body: some View {
        let souvenir = model.guests.souvenir
        ZStack(alignment: .topLeading) {
            Theme.background.ignoresSafeArea()
            if let ready = souvenir.ready {
                page(ready, souvenir: souvenir).windowTitle(L("show.souvenir"))
            } else {
                choice(souvenir)
            }
        }
        .focusScope(namespace)
        #if os(macOS)
        .fileExporter(isPresented: $saving, document: SouvenirDocument(data: souvenir.ready?.jpeg), contentType: .jpeg, defaultFilename: "FotoFesta.jpg") { result in
            if case .failure = result { model.showMessage(L("message.export_failed")) } else { model.showMessage(L("souvenir.saved")) }
        }
        #endif
    }

    private func choice(_ souvenir: PartySouvenir) -> some View {
        VStack(alignment: .leading, spacing: pageSpacing) {
            ScreenTitle(title: L("show.souvenir"), subtitle: L("souvenir.intro"), systemImage: "newspaper.fill")
            VStack(alignment: .leading, spacing: tv(28, mac: 12)) {
                problem(souvenir)
                if let obstacle = model.souvenirObstacle {
                    Text(obstacle)
                        .font(.title3)
                        .fixedSize(horizontal: false, vertical: true)
                        .passiveScreen()
                } else {
                    HStack(spacing: tv(32, mac: 8)) {
                        Button { model.createSouvenir(.comic) } label: { Label(L("souvenir.comic"), systemImage: "text.bubble.fill") }
                            .buttonStyle(.borderedProminent)
                            .prefersDefaultFocus(true, in: namespace)
                        Button { model.createSouvenir(.cover) } label: { Label(L("souvenir.cover"), systemImage: "newspaper.fill") }
                    }
                    if souvenir.working { Text(L("souvenir.working")).foregroundStyle(Theme.secondaryText) }
                }
            }
            .frame(maxWidth: tv(1100, mac: 560), alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func page(_ ready: PartySouvenir.Ready, souvenir: PartySouvenir) -> some View {
        let comic = ready.page.kind == .comic
        return HStack(alignment: .center, spacing: tv(56, mac: 20)) {
            Image(decorative: ready.picture, scale: 1)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(false)
                .accessibilityLabel(L(comic ? "souvenir.comic" : "souvenir.cover"))
            VStack(spacing: tv(26, mac: 10)) {
                if let address = model.guests.url {
                    QRCodeView(text: address.replacingOccurrences(of: "/?k=", with: "/souvenir?k="), accessibilityLabel: L("souvenir.qr"), size: tv(300, mac: 180))
                        .clipShape(RoundedRectangle(cornerRadius: tv(24, mac: 10), style: .continuous))
                    Text(L("souvenir.qr"))
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button { model.createSouvenir(ready.page.kind) } label: { Label(L("souvenir.again"), systemImage: "arrow.clockwise") }
                    .buttonStyle(.borderedProminent)
                    .prefersDefaultFocus(true, in: namespace)
                Button { model.createSouvenir(comic ? .cover : .comic) } label: {
                    Label(L(comic ? "souvenir.cover" : "souvenir.comic"), systemImage: comic ? "newspaper.fill" : "text.bubble.fill")
                }
                #if os(macOS)
                Button { saving = true } label: { Label(L("recap.save"), systemImage: "square.and.arrow.down") }
                #endif
                if souvenir.working { Text(L("souvenir.working")).font(.callout).foregroundStyle(Theme.secondaryText) }
                problem(souvenir)
            }
            .frame(width: tv(460, mac: 220))
        }
    }

    @ViewBuilder
    private func problem(_ souvenir: PartySouvenir) -> some View {
        if let problem = souvenir.problem {
            Label(L(problem == .photoRemoved ? "souvenir.removed" : "souvenir.failed"), systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
                .foregroundStyle(Theme.highlight)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#if os(macOS)
/// L'immagine da salvare sul Mac con il pannello di sistema.
private struct SouvenirDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.jpeg]
    let data: Data?

    init(data: Data?) { self.data = data }

    init(configuration: ReadConfiguration) throws { data = nil }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        guard let data else { throw CocoaError(.fileNoSuchFile) }
        return FileWrapper(regularFileWithContents: data)
    }
}
#endif
