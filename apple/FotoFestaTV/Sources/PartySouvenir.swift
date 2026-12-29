import CoreGraphics
import FotoFestaCore
import Foundation

/// Che cosa c'è scritto e disegnato nel fumetto o nella copertina.
enum SouvenirPage: Sendable {
    struct Comic: Sendable {
        let title: String
        let issue: String
        let panels: [SouvenirPlan.Panel]
        /// Colori della testata e delle didascalie, come 0xRRGGBB.
        let paint: UInt32
        let dots: UInt32
    }

    struct Cover: Sendable {
        let title: String
        let issue: String
        let masthead: String
        let headline: String
        let lines: [String]
        let price: String
        let credit: String?
        let photoID: String
        /// Colore della testata e delle righe, come 0xRRGGBB.
        let ink: UInt32
    }

    case comic(Comic)
    case cover(Cover)

    /// Colori della testata: giallo, corallo, menta e bianco.
    static let inks: [UInt32] = [0xFFD23F, 0xFF6B6B, 0x7CF5C4, 0xFFFFFF]

    var kind: SouvenirPlan.Kind {
        switch self {
        case .comic: .comic
        case .cover: .cover
        }
    }

    var photoIDs: Set<String> {
        switch self {
        case let .comic(page): Set(page.panels.map(\.photoID))
        case let .cover(page): [page.photoID]
        }
    }
}

/// Fumetto o copertina di rivista della festa: uno alla volta, in memoria e mai su disco. La versione di
/// prima resta sullo schermo e sui telefoni finché la nuova non è pronta.
@MainActor
@Observable
final class PartySouvenir {
    enum Problem { case drawing, photoRemoved }

    struct Ready: @unchecked Sendable {
        let page: SouvenirPage
        let picture: CGImage
        let jpeg: Data
    }

    private(set) var ready: Ready?
    private(set) var working = false
    private(set) var problem: Problem?
    /// L'immagine per i telefoni, letta dalla coda del server.
    @ObservationIgnored let image = LockedData()
    @ObservationIgnored private var wanted: SouvenirPage?
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Cresce a ogni nuova versione o fine festa: il disegno di prima non conta più.
    @ObservationIgnored private var turn = 0

    /// Foto della copertina di adesso, per sceglierne un'altra.
    var coverPhoto: String? {
        if case let .cover(page)? = ready?.page { return page.photoID }
        return nil
    }

    /// `read`: byte di una foto della festa; nil se nel frattempo è stata tolta.
    func start(_ page: SouvenirPage, read: @escaping @Sendable (String) -> Data?) {
        turn += 1
        task?.cancel()
        wanted = page
        working = true
        problem = nil
        let mine = turn
        task = Task { [weak self] in
            let result = await Self.make(page, read: read)
            guard let self, self.turn == mine else { return }
            self.wanted = nil
            self.working = false
            if let result {
                self.ready = result
                self.image.value = result.jpeg
            } else {
                self.problem = .drawing
            }
        }
    }

    func clear() {
        turn += 1
        task?.cancel()
        task = nil
        wanted = nil
        ready = nil
        image.value = nil
        working = false
        problem = nil
    }

    /// Chi toglie una foto la toglie anche da qui: la pagina che la usa si cancella e va rifatta.
    func keepOnly(photos: [GuestPhoto]) {
        let used = (wanted?.photoIDs ?? []).union(ready?.page.photoIDs ?? [])
        if used.isSubset(of: photos.filter(\.approved).map(\.id)) { return }
        clear()
        problem = .photoRemoved
    }

    private nonisolated static func make(_ page: SouvenirPage, read: @escaping @Sendable (String) -> Data?) async -> Ready? {
        await Task.detached(priority: .userInitiated) {
            SouvenirArtist.draw(page, read: read).map { Ready(page: page, picture: $0.image, jpeg: $0.jpeg) }
        }.value
    }
}

/// Dati letti dalla coda del server e cambiati dal thread principale.
final class LockedData: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Data?

    var value: Data? {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}
