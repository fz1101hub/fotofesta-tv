import Foundation

/// Il calendario a sorpresa sul dispositivo: le caselle nelle preferenze dell'app e, nella cartella, una
/// copia delle foto e dei video che tra un mese potrebbero non raggiungersi più (NAS spento, telefono). Le
/// foto di Google Foto e della libreria Foto non si copiano: se ne tiene l'identificativo.
///
/// Su Apple TV la cartella sta nella cache, che tvOS può svuotare: le caselle restano, e a quelle rimaste
/// senza la loro foto ne tocca un'altra. Come `CalendarStore.kt`. Thread-safe.
public final class CalendarStore: @unchecked Sendable {
    public static let maxBytes = 1024 * 1024 * 1024
    public static let maxVideoBytes = 150 * 1024 * 1024
    public static let maxPhotoBytes = 12 * 1024 * 1024
    private static let key = "surpriseCalendar"
    private static let poster = ".poster.jpg"
    private static let temporary = "new-"
    private static let temporaryLife: TimeInterval = 6 * 3600

    private let directory: URL
    private let defaults: UserDefaults
    private let limit: Int
    private let freeSpace: @Sendable () -> Int
    private let lock = NSRecursiveLock()
    private var current: SurpriseCalendar?
    private var handler: (@Sendable () -> Void)?

    public init(directory: URL, defaults: UserDefaults = .standard, maxBytes: Int = CalendarStore.maxBytes, freeSpace: (@Sendable () -> Int)? = nil) {
        self.directory = directory
        self.defaults = defaults
        limit = maxBytes
        self.freeSpace = freeSpace ?? { Int(clamping: GuestVideoStore.availableSpace(directory)) }
        current = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(SurpriseCalendar.self, from: $0) }
        if current?.boxes.isEmpty == true { current = nil }
        sweep()
    }

    public var calendar: SurpriseCalendar? { lock.withLock { current } }

    /// Chiamato a ogni cambiamento, anche dal server della pagina per il telefono.
    public func onChange(_ handler: (@Sendable () -> Void)?) {
        lock.withLock { self.handler = handler }
    }

    /// Crea il calendario, o cambia nome, data, numero di caselle e aspetto a quello che c'è.
    public func plan(occasion: CalendarOccasion, title: String, lastDay: CalendarDay, boxes: Int, theme: CalendarTheme? = nil) {
        let title = GuestSender.clean(title, maxLength: SurpriseCalendar.maxTitle) ?? ""
        lock.withLock {
            store(current?.replanned(occasion: occasion, title: title, lastDay: lastDay, boxes: boxes, theme: theme)
                ?? SurpriseCalendar(occasion: occasion, title: title, lastDay: lastDay, boxes: boxes, theme: theme))
            sweep()
        }
    }

    /// File nuovo in cui scrivere una foto o un video, da dare poi a `put`.
    public func newFile(video: Bool) -> URL {
        prepareDirectory()
        return directory.appendingPathComponent(Self.temporary + UUID().uuidString.lowercased() + (video ? ".mp4" : ".jpg"))
    }

    /// Spazio che resta per foto e video: mai più di un terzo di quello libero, il dispositivo deve continuare a funzionare.
    public func room() -> Int {
        prepareDirectory()
        let used = contents().reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        return max(min(limit - used, freeSpace() / 3), 0)
    }

    /// Mette nella casella il file scritto in `file` (da `newFile`), con l'eventuale fotogramma `poster` di un
    /// video. Una sorpresa non prende il posto di una foto scelta a mano nel frattempo.
    @discardableResult
    public func put(_ number: Int, file: URL, video: Bool, origin: String?, chosen: Bool, poster: URL? = nil) -> Bool {
        lock.withLock {
            let name = String(file.lastPathComponent.dropFirst(Self.temporary.count))
            guard accepts(number, chosen: chosen),
                  (try? FileManager.default.moveItem(at: file, to: directory.appendingPathComponent(name))) != nil else {
                try? FileManager.default.removeItem(at: file)
                if let poster { try? FileManager.default.removeItem(at: poster) }
                return false
            }
            if let poster { try? FileManager.default.moveItem(at: poster, to: directory.appendingPathComponent(name + Self.poster)) }
            fill(number, .init(file: name, reference: nil, video: video, origin: origin), chosen: chosen)
            return true
        }
    }

    /// Mette nella casella una foto o un video che resta dov'è, senza copiarlo.
    @discardableResult
    public func put(_ number: Int, reference: PhotoSource, video: Bool, origin: String?, chosen: Bool) -> Bool {
        lock.withLock {
            guard accepts(number, chosen: chosen) else { return false }
            fill(number, .init(file: nil, reference: reference, video: video, origin: origin), chosen: chosen)
            return true
        }
    }

    public func setNote(_ number: Int, _ note: String?) {
        change(number) { $0.note = GuestSender.clean(note, maxLength: SurpriseCalendar.maxNote) }
    }

    /// La casella torna una sorpresa: quello che c'era se ne va.
    public func empty(_ number: Int) {
        lock.withLock {
            change(number) {
                $0.media = nil
                $0.chosen = false
            }
            sweep()
        }
    }

    public func open(_ number: Int) {
        change(number) { $0.opened = true }
    }

    /// Svuota le caselle a sorpresa ancora chiuse, per pescare di nuovo.
    public func emptySurprises() {
        lock.withLock {
            guard var calendar = current else { return }
            for index in calendar.boxes.indices where !calendar.boxes[index].opened && !calendar.boxes[index].chosen {
                calendar.boxes[index].media = nil
            }
            store(calendar)
            sweep()
        }
    }

    public func delete() {
        lock.withLock {
            try? FileManager.default.removeItem(at: directory)
            store(nil)
        }
    }

    /// Il file di una casella; nil se resta altrove o se non c'è più.
    public func file(_ media: SurpriseCalendar.Media) -> URL? {
        existing(media.file)
    }

    /// Un'immagine del file della casella per la griglia: la foto, o un fotogramma del video.
    public func picture(_ media: SurpriseCalendar.Media) -> URL? {
        media.video ? existing(media.file.map { $0 + Self.poster }) : file(media)
    }

    private func existing(_ name: String?) -> URL? {
        // Solo il nome del file: niente percorsi che escono dalla cartella.
        guard let name else { return nil }
        let url = directory.appendingPathComponent((name as NSString).lastPathComponent)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private func accepts(_ number: Int, chosen: Bool) -> Bool {
        guard let box = current?.box(number) else { return false }
        return chosen || !box.chosen
    }

    private func fill(_ number: Int, _ media: SurpriseCalendar.Media, chosen: Bool) {
        change(number) {
            $0.media = media
            $0.chosen = chosen
        }
        sweep()
    }

    private func change(_ number: Int, _ edit: (inout SurpriseCalendar.Box) -> Void) {
        lock.withLock {
            guard var calendar = current, calendar.box(number) != nil else { return }
            edit(&calendar.boxes[number - 1])
            store(calendar)
        }
    }

    private func store(_ calendar: SurpriseCalendar?) {
        current = calendar
        if let calendar, let data = try? JSONEncoder().encode(calendar) {
            defaults.set(data, forKey: Self.key)
        } else {
            defaults.removeObject(forKey: Self.key)
        }
        handler?()
    }

    private func contents() -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey])) ?? []
    }

    /// Le copie restano qui: non vanno nei backup del Mac.
    private func prepareDirectory() {
        guard !FileManager.default.fileExists(atPath: directory.path) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var folder = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
    }

    /// Cancella i file che nessuna casella usa più; quelli in scrittura solo se sono rimasti lì da tempo.
    private func sweep() {
        let used = Set((current?.boxes ?? []).compactMap { $0.media?.file }.flatMap { [$0, $0 + Self.poster] })
        let old = Date().addingTimeInterval(-Self.temporaryLife)
        for file in contents() where !used.contains(file.lastPathComponent) {
            let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if !file.lastPathComponent.hasPrefix(Self.temporary) || modified < old { try? FileManager.default.removeItem(at: file) }
        }
    }
}
