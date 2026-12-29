import FotoFestaCore
import Foundation
import ImageIO

/// Che cosa va nel fotolibro, deciso quando si preme il pulsante.
struct BookRequest: Sendable {
    /// Le proporzioni si misurano dopo: quelle date non contano.
    let photos: [BookPlan.Photo]
    let quotes: [BookPlan.Quote]
    let words: BookArtist.Words
    /// Byte di una foto della festa; nil se nel frattempo è stata tolta.
    let read: @Sendable (String) -> Data?
}

/// Fotolibro della festa in PDF: lo impagina in sottofondo, uno alla volta, e lo tiene su disco finché la
/// festa non finisce. Il server lo offre ai telefoni con lo stesso QR della festa. Come `PartyBook.kt`.
@MainActor
@Observable
final class PartyBook {
    enum Problem { case space, drawing, photoRemoved }

    enum State: Equatable {
        case none
        /// Parte fatta, da 0 a 100.
        case working(Int)
        case ready(pages: Int, bytes: Int)
        case failed(Problem)
    }

    private(set) var state: State = .none
    /// Il libro pronto, letto anche dalla coda del server.
    @ObservationIgnored let shelf = BookShelf()
    @ObservationIgnored var onReady: (() -> Void)?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var request: BookRequest?
    /// Cresce a ogni nuovo libro o annullamento: quello di prima non conta più.
    @ObservationIgnored private var turn = 0

    private nonisolated static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("fotofesta-book", isDirectory: true)
    private nonisolated static let pageBytes = 1_500_000
    private nonisolated static let freeMargin = 60 * 1024 * 1024

    init() {
        // Un libro rimasto da un'app chiusa: lo stato della festa non lo conosce più.
        try? FileManager.default.removeItem(at: Self.folder)
    }

    func start(_ wanted: BookRequest) {
        clear()
        request = wanted
        state = .working(0)
        let mine = turn
        task = Task { [weak self] in
            let result = await Self.make(wanted) { [weak self] percent in
                Task { @MainActor [weak self] in self?.advance(percent, turn: mine) }
            }
            guard let self, self.turn == mine else {
                if case let .success(book) = result { try? FileManager.default.removeItem(at: book.url) }
                return
            }
            switch result {
            case let .success(book):
                self.shelf.value = book
                let bytes = (try? book.url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                self.state = .ready(pages: book.pages.count, bytes: bytes)
                self.onReady?()
            case let .failure(failure):
                self.state = .failed(failure.problem)
            }
        }
    }

    /// Annulla l'impaginazione in corso, o cancella il libro pronto.
    func clear() {
        turn += 1
        task?.cancel()
        task = nil
        request = nil
        if let book = shelf.value { try? FileManager.default.removeItem(at: book.url) }
        shelf.value = nil
        state = .none
    }

    /// Chi toglie una foto o una dedica la toglie anche dal libro: si cancella e va rifatto.
    func keepOnly(photos: [GuestPhoto], messages: [PartyHub.Message]) {
        guard let request else { return }
        if Set(request.photos.map(\.id)).isSubset(of: photos.filter(\.approved).map(\.id)),
           Set(request.quotes.map(\.id)).isSubset(of: messages.map(\.id)) { return }
        clear()
        state = .failed(.photoRemoved)
    }

    private func advance(_ percent: Int, turn: Int) {
        guard self.turn == turn, case let .working(done) = state, percent > done else { return }
        state = .working(percent)
    }

    private struct Failure: Error {
        let problem: Problem
    }

    private nonisolated static func make(_ request: BookRequest, progress: @escaping @Sendable (Int) -> Void) async -> Result<BookShelf.Book, Failure> {
        // Annullare il lavoro di fuori deve fermare anche quello staccato.
        let work = Task.detached(priority: .userInitiated) { write(request, progress: progress) }
        return await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
    }

    private nonisolated static func write(_ request: BookRequest, without spoiled: Set<String> = [], progress: @escaping @Sendable (Int) -> Void) -> Result<BookShelf.Book, Failure> {
        // Sul Mac l'app in secondo piano rallenterebbe: il libro è un lavoro chiesto da chi organizza.
        let activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Fotolibro")
        defer { ProcessInfo.processInfo.endActivity(activity) }
        let photos = request.photos.compactMap { photo -> BookPlan.Photo? in
            guard !spoiled.contains(photo.id), let ratio = request.read(photo.id).flatMap(measure) else { return nil }
            var photo = photo
            photo.ratio = ratio
            return photo
        }
        let pages = BookPlan.pages(photos: photos, quotes: request.quotes)
        guard !pages.isEmpty else { return .failure(Failure(problem: .drawing)) }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let free = (try? folder.resourceValues(forKeys: [.volumeAvailableCapacityKey]))?.volumeAvailableCapacity,
           free < pages.count * pageBytes + freeMargin {
            return .failure(Failure(problem: .space))
        }
        let url = folder.appendingPathComponent(UUID().uuidString + ".pdf")
        do {
            guard FileManager.default.createFile(atPath: url.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
            let file = try FileHandle(forWritingTo: url)
            defer { try? file.close() }
            let book = try PdfBook(title: request.words.title) { try file.write(contentsOf: $0) }
            for (index, page) in pages.enumerated() {
                try Task.checkCancellation()
                progress(index * 100 / pages.count)
                // In memoria c'è una pagina sola.
                try autoreleasepool {
                    guard let jpeg = try BookArtist.draw(page, number: index + 1, words: request.words, read: request.read) else { throw CocoaError(.fileWriteUnknown) }
                    try book.page(jpeg, width: Int(BookPlan.size.width), height: Int(BookPlan.size.height))
                }
            }
            try book.finish()
            return .success(BookShelf.Book(url: url, pages: book.pages))
        } catch let photo as BookArtist.Unreadable {
            try? FileManager.default.removeItem(at: url)
            return write(request, without: spoiled.union([photo.id]), progress: progress)
        } catch {
            try? FileManager.default.removeItem(at: url)
            #if DEBUG
            print("Fotolibro non riuscito: \(error)")
            #endif
            return .failure(Failure(problem: .drawing))
        }
    }

    /// Larghezza diviso altezza, a foto dritta, senza aprirla.
    private nonisolated static func measure(_ data: Data) -> CGFloat? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = facts[kCGImagePropertyPixelWidth] as? Double, let height = facts[kCGImagePropertyPixelHeight] as? Double,
              width > 0, height > 0 else { return nil }
        // Da 5 a 8 la foto va girata di un quarto.
        let turned = (facts[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
        return CGFloat(turned ? height / width : width / height)
    }
}

/// Il fotolibro pronto, cambiato dal thread principale e letto anche dalla coda del server.
final class BookShelf: @unchecked Sendable {
    struct Book: Sendable {
        let url: URL
        let pages: [PdfBook.Slice]
    }

    private let lock = NSLock()
    private var stored: Book?

    var value: Book? {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }

    /// La pagina `index` in JPEG, dalla copertina in poi. Legge dal disco: meglio fuori dal thread principale.
    func page(_ index: Int) -> Data? {
        guard let book = value, book.pages.indices.contains(index), let file = try? FileHandle(forReadingFrom: book.url) else { return nil }
        defer { try? file.close() }
        let slice = book.pages[index]
        guard (try? file.seek(toOffset: UInt64(slice.offset))) != nil, let data = try? file.read(upToCount: slice.length), data.count == slice.length else { return nil }
        return data
    }
}
