import FotoFestaCore
import Foundation

/// Video ricordo della festa: lo monta in sottofondo, uno alla volta, e lo tiene su disco finché la
/// festa non finisce. Il server lo offre ai telefoni con lo stesso QR della festa.
@MainActor
@Observable
final class PartyRecap {
    enum Problem { case space, encoder, photoRemoved }

    enum State: Equatable {
        case none
        /// Parte fatta, da 0 a 100.
        case working(Int)
        case ready(url: URL, seconds: Int, bytes: Int)
        case failed(Problem)
    }

    private(set) var state: State = .none
    /// Il file pronto, letto dalla coda del server.
    @ObservationIgnored let file = LockedURL()
    @ObservationIgnored var onReady: (() -> Void)?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var request: RecapRequest?
    /// Cresce a ogni nuovo video o annullamento: quello di prima non conta più.
    @ObservationIgnored private var turn = 0

    private nonisolated static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("fotofesta-recap", isDirectory: true)
    private nonisolated static let freeMargin = 80 * 1024 * 1024

    init() {
        // Un video rimasto da un'app chiusa: lo stato della festa non lo conosce più.
        try? FileManager.default.removeItem(at: Self.folder)
    }

    func start(_ wanted: RecapRequest) {
        clear()
        request = wanted
        state = .working(0)
        let mine = turn
        task = Task { [weak self] in
            let result = await Self.make(wanted) { [weak self] part in
                Task { @MainActor [weak self] in self?.advance(Int(part * 100), turn: mine) }
            }
            guard let self, self.turn == mine else {
                if case let .ready(url, _, _) = result { try? FileManager.default.removeItem(at: url) }
                return
            }
            self.state = result
            if case let .ready(url, _, _) = result {
                self.file.value = url
                self.onReady?()
            }
        }
    }

    /// Annulla il montaggio in corso, o cancella il video pronto.
    func clear() {
        turn += 1
        task?.cancel()
        task = nil
        request = nil
        file.value = nil
        if case let .ready(url, _, _) = state { try? FileManager.default.removeItem(at: url) }
        state = .none
    }

    /// Chi toglie una foto o una dedica la toglie anche dal video: se ne usa una che non c'è più, il
    /// video si cancella e va rifatto.
    func keepOnly(photos: [GuestPhoto], messages: [PartyHub.Message]) {
        guard let request else { return }
        if request.photoIDs.isSubset(of: photos.filter(\.approved).map(\.id)), request.quoteIDs.isSubset(of: messages.map(\.id)) { return }
        clear()
        state = .failed(.photoRemoved)
    }

    private func advance(_ percent: Int, turn: Int) {
        guard self.turn == turn, case let .working(done) = state, percent > done else { return }
        state = .working(percent)
    }

    private nonisolated static func make(_ request: RecapRequest, progress: @escaping @Sendable (Double) -> Void) async -> State {
        // Sul Mac l'app in secondo piano rallenterebbe: il montaggio è un lavoro chiesto da chi organizza.
        let activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Video ricordo")
        defer { ProcessInfo.processInfo.endActivity(activity) }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let milliseconds = RecapPlan.milliseconds(request.scenes)
        if let free = (try? folder.resourceValues(forKeys: [.volumeAvailableCapacityKey]))?.volumeAvailableCapacity,
           free < RecapEncoder.expectedBytes(milliseconds) + freeMargin {
            return .failed(.space)
        }
        let url = folder.appendingPathComponent(UUID().uuidString + ".mp4")
        do {
            try await RecapEncoder.encode(request, to: url, progress: progress)
            let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            return .ready(url: url, seconds: (milliseconds + 500) / 1000, bytes: bytes)
        } catch {
            try? FileManager.default.removeItem(at: url)
            #if DEBUG
            print("Video ricordo non riuscito: \(error)")
            #endif
            return .failed(.encoder)
        }
    }
}

/// Indirizzo di un file letto dalla coda del server e cambiato dal thread principale.
final class LockedURL: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: URL?

    var value: URL? {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}
