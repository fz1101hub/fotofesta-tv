import FotoFestaCore
import ImageIO
import SwiftUI
#if os(macOS)
import UniformTypeIdentifiers
#endif

/// Fotolibro della festa: si crea, si sfoglia sullo schermo e si scarica in PDF con il QR.
struct BookView: View {
    @Environment(AppModel.self) private var model
    @Namespace private var namespace
    @State private var page = 0
    @State private var picture: CGImage?
    #if os(macOS)
    @State private var saving = false
    #endif

    var body: some View {
        let book = model.guests.book
        ZStack(alignment: .topLeading) {
            Theme.background.ignoresSafeArea()
            switch book.state {
            case .none: setup(failure: nil)
            case let .failed(problem): setup(failure: problem)
            case let .working(percent): working(percent)
            case let .ready(pages, bytes): reader(book.shelf, pages: pages, bytes: bytes).windowTitle(L("book.title"))
            }
        }
        .focusScope(namespace)
        #if os(macOS)
        .fileExporter(isPresented: $saving, document: BookDocument(url: book.shelf.value?.url), contentType: .pdf, defaultFilename: "FotoFesta.pdf") { result in
            if case .failure = result { model.showMessage(L("message.export_failed")) } else { model.showMessage(L("book.saved")) }
        }
        #endif
        // Un libro nuovo si apre dalla copertina.
        .onChange(of: book.state) { _, state in
            if case .ready = state { return }
            page = 0
            picture = nil
        }
    }

    private func setup(failure: PartyBook.Problem?) -> some View {
        VStack(alignment: .leading, spacing: pageSpacing) {
            ScreenTitle(title: L("book.title"), subtitle: L("book.body"), systemImage: "book.pages.fill")
            VStack(alignment: .leading, spacing: tv(28, mac: 12)) {
                if let failure {
                    Label(text(for: failure), systemImage: "exclamationmark.triangle.fill")
                        .font(.headline)
                        .foregroundStyle(Theme.highlight)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let obstacle = model.bookObstacle {
                    Text(obstacle)
                        .font(.title3)
                        .fixedSize(horizontal: false, vertical: true)
                        .passiveScreen()
                } else {
                    Button { model.createBook() } label: { Label(L("book.create"), systemImage: "book.pages.fill") }
                        .buttonStyle(.borderedProminent)
                        .prefersDefaultFocus(true, in: namespace)
                }
            }
            .frame(maxWidth: tv(1100, mac: 560), alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func working(_ percent: Int) -> some View {
        VStack(alignment: .leading, spacing: pageSpacing) {
            ScreenTitle(title: L("book.title"), subtitle: L("book.body"), systemImage: "book.pages.fill")
            VStack(alignment: .leading, spacing: tv(32, mac: 12)) {
                HStack {
                    Text(L("book.working")).font(.title2.bold())
                    Spacer(minLength: 40)
                    Text("\(percent)%").font(.title2.bold()).monospacedDigit().foregroundStyle(Theme.highlight)
                }
                ProgressView(value: Double(percent), total: 100).tint(Theme.highlight)
                Text(L("book.working_body"))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Button(L("action.cancel")) { model.guests.book.clear() }
            }
            .frame(maxWidth: tv(1100, mac: 560), alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func reader(_ shelf: BookShelf, pages: Int, bytes: Int) -> some View {
        let number = L("book.page", page + 1, pages)
        return HStack(alignment: .center, spacing: tv(56, mac: 20)) {
            VStack(spacing: tv(28, mac: 12)) {
                ZStack {
                    Color.clear
                    if let picture {
                        Image(decorative: picture, scale: 1)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                            .accessibilityHidden(false)
                            .accessibilityLabel(number)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                HStack(spacing: tv(32, mac: 12)) {
                    // Dall'ultima si torna alla copertina: i pulsanti restano sempre accesi e il fuoco non salta via.
                    Button { page = page == 0 ? pages - 1 : page - 1 } label: { Label(L("book.previous"), systemImage: "arrow.left") }
                    Text(number).font(.headline).monospacedDigit().frame(minWidth: tv(300, mac: 140))
                    Button { page = page >= pages - 1 ? 0 : page + 1 } label: { Label(L("book.next"), systemImage: "arrow.right") }
                        .buttonStyle(.borderedProminent)
                        .prefersDefaultFocus(true, in: namespace)
                }
            }
            .focusSection()
            VStack(spacing: tv(26, mac: 10)) {
                if let address = model.guests.url {
                    QRCodeView(text: address.replacingOccurrences(of: "/?k=", with: "/book?k="), accessibilityLabel: L("book.qr"), size: tv(300, mac: 180))
                        .clipShape(RoundedRectangle(cornerRadius: tv(24, mac: 10), style: .continuous))
                    Text(L("book.qr"))
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(L("book.details", pages, max(1, bytes / 1_000_000)))
                    .font(.headline)
                    .foregroundStyle(Theme.highlight)
                #if os(macOS)
                Button { saving = true } label: { Label(L("recap.save"), systemImage: "square.and.arrow.down") }
                #endif
                Button { model.createBook() } label: { Label(L("book.again"), systemImage: "arrow.clockwise") }
            }
            .frame(width: tv(420, mac: 220))
            .focusSection()
        }
        // La pagina di prima resta finché la nuova non è aperta: niente lampi neri sfogliando.
        .task(id: page) {
            let wanted = page
            let opened = await Task.detached(priority: .userInitiated) { shelf.page(wanted).flatMap(Self.decode) }.value
            if !Task.isCancelled, let opened { picture = opened }
        }
    }

    /// La pagina alla misura dello schermo.
    private nonisolated static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: 1800,
        ] as CFDictionary)
    }

    private func text(for problem: PartyBook.Problem) -> String {
        switch problem {
        case .space: L("book.failed_space")
        case .drawing: L("book.failed")
        case .photoRemoved: L("book.removed")
        }
    }
}

#if os(macOS)
/// Il PDF da salvare sul Mac con il pannello di sistema.
private struct BookDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.pdf]
    let url: URL?

    init(url: URL?) { self.url = url }

    init(configuration: ReadConfiguration) throws { url = nil }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        guard let url else { throw CocoaError(.fileNoSuchFile) }
        return try FileWrapper(url: url, options: .immediate)
    }
}
#endif
