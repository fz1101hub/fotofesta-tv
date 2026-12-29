import AVFoundation
import FotoFestaCore
import ImageIO
import UniformTypeIdentifiers

/// Riempie le caselle del calendario con foto e video della raccolta in uso, a caso o scelti. Quelle di
/// Google Foto, della libreria Foto e dell'app restano dove sono; delle altre (NAS, invitati, feste passate)
/// si fa una copia, perché il giorno in cui si apre la casella potrebbero non raggiungersi. Come
/// `CalendarKeeper.kt`.
@MainActor
final class CalendarKeeper {
    enum Outcome { case done, tooBig, failed }

    private struct TooBig: Error {}

    /// Quello che va in una casella.
    private enum Content {
        case file(URL, poster: URL?)
        case reference(PhotoSource)
    }

    /// Lato lungo delle copie.
    nonisolated static let maxSide = 2560
    /// Lato lungo a cui si guardano le caselle: quello di uno schermo 4K.
    nonisolated static let viewSide = 3840

    let store: CalendarStore
    /// Una casella alla volta: chi ne apre una vuota mentre si pescano le altre aspetta solo il suo turno.
    private var turn: Task<Void, Never>?

    init(store: CalendarStore) {
        self.store = store
    }

    /// Mette una sorpresa in ogni casella vuota, pescando da `photos`. False se non ci è riuscito.
    func fill(from photos: [Photo]) async -> Bool {
        guard let calendar = store.calendar else { return false }
        let surprises = self.draw(photos, for: calendar)
        for number in calendar.boxes.filter({ $0.media == nil }).map(\.number) {
            let filled = await inTurn { [self] in
                guard !Task.isCancelled, let box = store.calendar?.box(number) else { return false }
                // Riempita nel frattempo, dal telefono o perché l'hanno aperta.
                guard box.media == nil else { return true }
                guard let drawn = await surprises.draw() else { return false }
                // Non salvata (memoria piena): si riprova quando la casella si apre, non all'infinito.
                return put(number, drawn.photo, drawn.content, chosen: false) || store.calendar?.box(number)?.media != nil
            }
            guard filled else { return false }
        }
        return true
    }

    /// Mette `photo` nella casella per scelta di chi prepara il calendario.
    func choose(_ number: Int, _ photo: Photo) async -> Outcome {
        do {
            guard let loaded = try await Self.load(photo, for: store, videoLimit: store.room()) else { return .failed }
            return put(number, photo, loaded.content, chosen: true) ? .done : .failed
        } catch {
            return error is TooBig ? .tooBig : .failed
        }
    }

    /// La foto o il video della casella che si sta aprendo, o riguardando, pronti da mostrare. Se non c'è
    /// ancora, o non esiste più (file cancellato, selezione di Google Foto scaduta), ne pesca un'altra da
    /// `photos`. Nil se in questo momento non se ne può avere nessuna: la casella resta com'è.
    func open(_ number: Int, from photos: [Photo]) async -> Photo? {
        let media = store.calendar?.box(number)?.media
        if media.map({ isGone($0) }) ?? true {
            let ready = await inTurn { [self] in
                guard let calendar = store.calendar else { return false }
                // Riempita mentre si aspettava il turno?
                guard calendar.box(number)?.media == media else { return true }
                guard let drawn = await draw(photos, for: calendar).draw() else { return false }
                if media != nil { store.empty(number) }
                put(number, drawn.photo, drawn.content, chosen: false)
                return true
            }
            guard ready else { return nil }
        }
        // Senza internet una foto di Google Foto o di iCloud non si vede: meglio dirlo che aprire una casella vuota.
        guard let box = store.calendar?.box(number), let photo = self.photo(in: box), await Self.canShow(photo), !Task.isCancelled else { return nil }
        store.open(number)
        return photo
    }

    /// Il contenuto della casella da mostrare a tutto schermo.
    func photo(in box: SurpriseCalendar.Box) -> Photo? {
        guard let media = box.media, let source = store.file(media).map({ PhotoSource.local(file: $0) }) ?? media.reference else { return nil }
        return Photo(id: "calendar:\(media.file ?? media.origin ?? String(box.number))", title: box.note ?? "", source: source, isVideo: media.video)
    }

    /// Immagine della casella per la griglia; nil per un video senza fotogramma.
    func picture(of box: SurpriseCalendar.Box) -> Photo? {
        guard let media = box.media, let photo = self.photo(in: box) else { return nil }
        // Di un video in Google Foto o nella libreria il fotogramma si chiede come una foto.
        guard media.video, media.file != nil else { return photo }
        return store.picture(media).map { Photo(id: photo.id + ":poster", title: photo.title, source: .local(file: $0)) }
    }

    private func isGone(_ media: SurpriseCalendar.Media) -> Bool {
        switch media.reference {
        case nil: store.file(media) == nil
        case let .google(id): GoogleServices.shared.selections.current()?.items.contains { $0.id == id } != true
        case let .library(id): !PhotoLibrary.contains(localIdentifier: id)
        default: false
        }
    }

    private nonisolated static func canShow(_ photo: Photo) async -> Bool {
        // La foto resta in memoria: la schermata la trova già pronta.
        guard photo.isVideo else { return await ImageLoader.shared.image(for: photo, maxPixelSize: viewSide) != nil }
        switch photo.source {
        case let .google(id): return (try? await GoogleServices.shared.stream.access(mediaID: id)) != nil
        case let .library(id): return await PhotoLibrary.playerItem(localIdentifier: id) != nil
        default: return true
        }
    }

    /// Esegue `work` quando ha finito chi era arrivato prima.
    private func inTurn(_ work: @escaping @MainActor () async -> Bool) async -> Bool {
        let before = turn
        let task = Task { @MainActor in
            await before?.value
            return await work()
        }
        turn = Task { _ = await task.value }
        return await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }

    private func draw(_ photos: [Photo], for calendar: SurpriseCalendar) -> SurpriseDraw<Content> {
        let store = self.store
        return SurpriseDraw(
            photos, used: Set(calendar.boxes.compactMap { $0.media?.origin }), boxes: calendar.boxes.count,
            // I video pescati non devono finire lo spazio: ne resta sempre per le altre caselle.
            load: { try? await Self.load($0, for: store, videoLimit: store.room() / 4) },
            discard: { content in
                guard case let .file(file, poster) = content else { return }
                try? FileManager.default.removeItem(at: file)
                if let poster { try? FileManager.default.removeItem(at: poster) }
            }
        )
    }

    @discardableResult
    private func put(_ number: Int, _ photo: Photo, _ content: Content, chosen: Bool) -> Bool {
        switch content {
        case let .file(file, poster): store.put(number, file: file, video: photo.isVideo, origin: photo.id, chosen: chosen, poster: poster)
        case let .reference(source): store.put(number, reference: source, video: photo.isVideo, origin: photo.id, chosen: chosen)
        }
    }

    private nonisolated static func load(_ photo: Photo, for store: CalendarStore, videoLimit: Int) async throws -> SurpriseDraw<Content>.Loaded? {
        switch photo.source {
        case .google, .library, .bundled:
            // Un'occhiata in piccolo, per scartare le foto mosse.
            guard !photo.isVideo else { return .init(photo: photo, look: nil, content: .reference(photo.source)) }
            guard let image = await ImageLoader.shared.image(for: photo, maxPixelSize: BestPhotos.side, keep: false)?.platformCGImage else { return nil }
            return .init(photo: photo, look: BestPhotos.look(at: image), content: .reference(photo.source))
        case .network, .guest, .guestVideo, .local:
            if photo.isVideo {
                guard let file = try await copyVideo(photo.source, into: store, limit: min(videoLimit, CalendarStore.maxVideoBytes)) else { return nil }
                return .init(photo: photo, look: nil, content: .file(file, poster: poster(of: file, in: store)))
            }
            guard let image = await ImageLoader.shared.image(for: photo, maxPixelSize: maxSide, keep: false)?.platformCGImage else { return nil }
            let file = store.newFile(video: false)
            guard write(image, to: file, quality: 0.9) else { return nil }
            guard size(of: file) <= store.room() else {
                try? FileManager.default.removeItem(at: file)
                throw TooBig()
            }
            return .init(photo: photo, look: BestPhotos.look(at: image), content: .file(file, poster: nil))
        }
    }

    private nonisolated static func copyVideo(_ source: PhotoSource, into store: CalendarStore, limit: Int) async throws -> URL? {
        let copy = store.newFile(video: true)
        var original: URL?
        switch source {
        case let .local(file): original = file
        case let .guestVideo(id): original = GuestStorage.videos.videos.first { $0.id == id }?.url
        case let .network(address):
            guard let url = URL(string: address), LANAddress.isLocal(url) else { return nil }
            do {
                try await LANDownload.save(url, to: copy, limit: limit)
            } catch {
                try? FileManager.default.removeItem(at: copy)
                if error is LANDownload.TooBig { throw TooBig() }
                throw error
            }
            return copy
        default: break
        }
        guard let original else { return nil }
        guard size(of: original) <= limit else { throw TooBig() }
        try FileManager.default.copyItem(at: original, to: copy)
        return copy
    }

    /// Un fotogramma di `video`, salvato accanto; nil se il dispositivo non lo sa leggere. Lo chiama anche il
    /// server della pagina per il telefono.
    nonisolated static func poster(of video: URL, in store: CalendarStore) -> URL? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: video))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 960, height: 960)
        guard let frame = (try? generator.copyCGImage(at: CMTime(seconds: 1, preferredTimescale: 600), actualTime: nil))
            ?? (try? generator.copyCGImage(at: .zero, actualTime: nil)) else { return nil }
        let file = store.newFile(video: false)
        return write(frame, to: file, quality: 0.85) ? file : nil
    }

    private nonisolated static func write(_ image: CGImage, to file: URL, quality: Double) -> Bool {
        guard let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(destination)
    }

    private nonisolated static func size(of file: URL) -> Int {
        (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
    }
}

/// Scarica su disco un video della rete di casa, con un tetto e senza seguire un reindirizzamento fuori dalla
/// rete di casa.
private final class LANDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    struct TooBig: Error {}

    private let destination: URL
    private let limit: Int64
    // Dopo la partenza si usano solo sulla coda della sessione.
    private var continuation: CheckedContinuation<Void, Error>?
    private var failure: Error?

    private init(destination: URL, limit: Int) {
        self.destination = destination
        self.limit = Int64(limit)
    }

    static func save(_ url: URL, to destination: URL, limit: Int) async throws {
        let download = LANDownload(destination: destination, limit: limit)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        let session = URLSession(configuration: configuration, delegate: download, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let task = session.downloadTask(with: url)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                download.continuation = continuation
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(request.url.map(LANAddress.isLocal) == true ? request : nil)
    }

    func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
    ) {
        guard max(totalBytesWritten, totalBytesExpectedToWrite) > limit else { return }
        failure = TooBig()
        downloadTask.cancel()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let status = (downloadTask.response as? HTTPURLResponse)?.statusCode, (200..<300).contains(status) else {
            failure = URLError(.badServerResponse)
            return
        }
        do {
            try FileManager.default.moveItem(at: location, to: destination)
        } catch {
            failure = error
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let problem = failure ?? error { continuation?.resume(throwing: problem) } else { continuation?.resume() }
        continuation = nil
    }
}
