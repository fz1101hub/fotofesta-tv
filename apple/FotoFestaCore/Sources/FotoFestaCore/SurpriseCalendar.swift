import Foundation

/// Un giorno, senza ora né fuso: giorni dal 1° gennaio 1970, nel calendario gregoriano.
public struct CalendarDay: Hashable, Comparable, Codable, Sendable {
    public let number: Int

    public init(number: Int) {
        self.number = number
    }

    public init(year: Int, month: Int, day: Int) {
        let date = Self.utc.date(from: DateComponents(year: year, month: month, day: day)) ?? Date(timeIntervalSince1970: 0)
        number = Int((date.timeIntervalSince1970 / 86_400).rounded(.down))
    }

    /// Il giorno di `date` dove si trova il dispositivo.
    public init(_ date: Date, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    public static var today: CalendarDay { CalendarDay(Date()) }

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    private var parts: DateComponents {
        Self.utc.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: TimeInterval(number) * 86_400))
    }

    public var year: Int { parts.year ?? 1970 }

    /// Mezzogiorno di quel giorno dove si trova il dispositivo, per scriverlo e per i selettori di data.
    public var date: Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        var noon = parts
        noon.hour = 12
        return calendar.date(from: noon) ?? Date(timeIntervalSince1970: TimeInterval(number) * 86_400)
    }

    /// "2026-12-24".
    public var iso: String {
        let parts = parts
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    public static func < (a: CalendarDay, b: CalendarDay) -> Bool { a.number < b.number }
    public static func + (day: CalendarDay, days: Int) -> CalendarDay { CalendarDay(number: day.number + days) }
    public static func - (day: CalendarDay, days: Int) -> CalendarDay { CalendarDay(number: day.number - days) }
}

/// Aspetto del calendario: colori delle caselle, simboli e coriandoli. `classic` è quello dell'app, senza
/// un'occasione. Su Android TV e Fire TV cambiano anche lo sfondo e il disegno delle caselle.
public enum CalendarTheme: String, CaseIterable, Sendable {
    case advent, birthday, wedding, trip, birth, holiday, halloween, graduation, classic

    /// Colori delle caselle e disegni dei coriandoli.
    public var party: PartyTheme {
        switch self {
        case .advent: PartyTemplate.christmas.theme
        case .birthday: PartyTemplate.birthday.theme
        case .wedding: PartyTemplate.wedding.theme
        case .trip: PartyTheme(key: "trip", colors: [0x7FC4FF, 0xFFD487, 0xFF9C7A], symbols: ["✈️", "🌍", "📷", "⭐"])
        case .birth: PartyTheme(key: "birth", colors: [0xFFB3C7, 0xA8E6D9, 0xFFD98A], symbols: ["🍼", "👣", "⭐", "🎀"])
        case .holiday: PartyTheme(key: "holiday", colors: [0xFF8F78, 0xFFE08A, 0x59D0C4], symbols: ["☀️", "🐚", "🍉", "🌴"])
        case .halloween: PartyTemplate.halloween.theme
        case .graduation: PartyTemplate.graduation.theme
        case .classic: PartyTemplate.none.theme
        }
    }

    /// Simbolo di sistema sulle caselle chiuse; nil per lasciarle com'erano.
    public var symbol: String? {
        switch self {
        case .advent: "snowflake"
        case .birthday: "gift.fill"
        case .wedding: "heart.fill"
        case .trip: "airplane"
        case .birth: "teddybear.fill"
        case .holiday: "beach.umbrella.fill"
        case .halloween: "moon.stars.fill"
        case .graduation: "graduationcap.fill"
        case .classic: nil
        }
    }
}

/// Per cosa si contano i giorni: dà il nome al calendario, l'aspetto e le prime scelte di data e caselle.
public enum CalendarOccasion: String, Codable, CaseIterable, Sendable {
    case advent, birthday, wedding, trip, birth, holiday, halloween, graduation, other

    public var theme: CalendarTheme { CalendarTheme(rawValue: rawValue) ?? .classic }

    public var boxes: Int {
        switch self {
        case .advent, .other: 24
        case .birthday: 7
        case .wedding: 30
        case .trip, .halloween, .graduation: 10
        case .birth: 21
        case .holiday: 14
        }
    }

    /// Ultima casella proposta: la vigilia di Natale, Halloween, o tanti giorni da domani quante sono le caselle.
    public func suggestedLastDay(from today: CalendarDay) -> CalendarDay {
        let feast: (Int) -> CalendarDay
        switch self {
        case .advent: feast = { CalendarDay(year: $0, month: 12, day: 24) }
        case .halloween: feast = { CalendarDay(year: $0, month: 10, day: 31) }
        default: return today + boxes
        }
        return today > feast(today.year) ? feast(today.year + 1) : feast(today.year)
    }
}

/// Calendario a sorpresa: una casella al giorno fino a `lastDay`, ognuna con una foto o un video.
/// Stesse regole di `SurpriseCalendar.kt`.
public struct SurpriseCalendar: Codable, Equatable, Sendable {
    public struct Box: Codable, Equatable, Identifiable, Sendable {
        public let number: Int
        /// Nil finché non si è scelto niente: lo pesca l'app, al più tardi quando la casella si apre.
        public var media: Media?
        public var note: String?
        /// La foto l'ha scelta chi prepara il calendario; altrimenti è una sorpresa anche per lui.
        public var chosen = false
        public var opened = false

        public var id: Int { number }

        public init(number: Int) {
            self.number = number
        }
    }

    /// Un file nella cartella del calendario, o una foto che resta dov'è (`reference`): quelle di Google
    /// Foto, che non si copiano, e quelle della libreria Foto.
    public struct Media: Codable, Equatable, Sendable {
        public let file: String?
        public let reference: PhotoSource?
        public let video: Bool
        /// Da quale foto della raccolta viene.
        public let origin: String?
    }

    public static let maxBoxes = 31
    public static let maxTitle = 40
    public static let maxNote = 160
    /// Fin quando si può programmare l'ultima casella.
    public static let maxDaysAhead = 400

    public private(set) var occasion: CalendarOccasion
    /// Nome scritto da chi lo prepara; vuoto per usare quello dell'occasione.
    public private(set) var title: String
    public private(set) var lastDay: CalendarDay
    public internal(set) var boxes: [Box]
    /// Come testo: un aspetto che questa versione non conosce vale come automatico, e il calendario si apre lo stesso.
    private var themeKey: String?

    /// L'aspetto scelto a mano; nil per avere quello dell'occasione, anche se poi l'occasione cambia.
    public var theme: CalendarTheme? { themeKey.flatMap(CalendarTheme.init) }

    /// L'aspetto con cui si mostra.
    public var look: CalendarTheme { theme ?? occasion.theme }

    public init(occasion: CalendarOccasion, title: String, lastDay: CalendarDay, boxes count: Int, theme: CalendarTheme? = nil) {
        themeKey = theme?.rawValue
        self.occasion = occasion
        self.title = title
        self.lastDay = lastDay
        boxes = (1...min(max(count, 1), Self.maxBoxes)).map { Box(number: $0) }
    }

    public var firstDay: CalendarDay { day(of: 1) }

    public func box(_ number: Int) -> Box? {
        boxes.indices.contains(number - 1) ? boxes[number - 1] : nil
    }

    public func day(of number: Int) -> CalendarDay { lastDay - (boxes.count - number) }

    /// Le caselle dei giorni passati restano da aprire: chi salta un giorno non perde niente.
    public func canOpen(_ number: Int, on today: CalendarDay) -> Bool { day(of: number) <= today }

    /// Caselle che si possono aprire e sono ancora chiuse, dalla prima.
    public func waiting(on today: CalendarDay) -> [Int] {
        boxes.filter { !$0.opened && canOpen($0.number, on: today) }.map(\.number)
    }

    /// Prossima casella che si aprirà, dopo `today`.
    public func upcoming(after today: CalendarDay) -> Int? {
        boxes.first { !$0.opened && !canOpen($0.number, on: today) }?.number
    }

    public var opened: [Box] { boxes.filter(\.opened) }
    public var isFinished: Bool { boxes.allSatisfy(\.opened) }

    /// Dove mettere il fuoco: la casella di oggi se è da aprire, poi la prima rimasta indietro, poi la prossima.
    public func focus(on today: CalendarDay) -> Int {
        let waiting = waiting(on: today)
        return waiting.first { day(of: $0) == today } ?? waiting.first ?? upcoming(after: today) ?? boxes.count
    }

    /// Lo stesso calendario con altri nome, data, numero di caselle o aspetto: ogni casella tiene quello che ha.
    public func replanned(occasion: CalendarOccasion, title: String, lastDay: CalendarDay, boxes count: Int, theme: CalendarTheme? = nil) -> SurpriseCalendar {
        var new = SurpriseCalendar(occasion: occasion, title: title, lastDay: lastDay, boxes: count, theme: theme)
        new.boxes = new.boxes.map { box($0.number) ?? $0 }
        return new
    }

    /// Colonne della griglia: righe piene quanto si può e caselle poco più larghe che alte.
    public static func columns(_ count: Int) -> Int {
        switch count {
        case ...4: max(count, 1)
        case ...8: 4
        case ...10: 5
        case ...18: 6
        case ...21: 7
        default: 8
        }
    }
}

/// Pesca a caso dalla raccolta le foto e i video per le caselle, uno alla volta con `draw()`. Salta le foto
/// mosse e quelle quasi uguali a una già pescata, e non mette troppi video; se così non bastano, le
/// riprende, e se la raccolta è più piccola del calendario ricomincia da capo. Come `SurpriseDraw.kt`.
public final class SurpriseDraw<Content> {
    public struct Loaded {
        public let photo: Photo
        /// Nil per i video e quando non si può dire.
        public let look: BestPhotos.Look?
        public let content: Content

        public init(photo: Photo, look: BestPhotos.Look?, content: Content) {
            self.photo = photo
            self.look = look
            self.content = content
        }
    }

    /// Letture fallite di seguito prima di arrendersi: con il NAS spento o senza rete non si prova tutta la raccolta.
    private static var maxFailures: Int { 12 }

    private let photos: [Photo]
    private let shuffle: ([Photo]) -> [Photo]
    private let load: (Photo) async -> Loaded?
    private let discard: (Content) -> Void
    private var queue: [Photo]
    private var spare: [Photo] = []
    private var looks: [BestPhotos.Look] = []
    private var videosLeft: Int
    /// Una raccolta di foto tutte mosse o enorme non deve tenere occupato il dispositivo: dopo un po' va bene tutto.
    private var patience: Int
    private var failures = 0

    /// - Parameters:
    ///   - used: elementi già nel calendario, che si riusano solo quando sono finiti gli altri.
    ///   - load: legge un elemento; nil se non si può.
    ///   - discard: butta quello che era stato letto e non serve.
    public init(
        _ photos: [Photo], used: Set<String>, boxes: Int,
        shuffle: @escaping ([Photo]) -> [Photo] = { $0.shuffled() },
        load: @escaping (Photo) async -> Loaded?,
        discard: @escaping (Content) -> Void = { _ in }
    ) {
        self.photos = photos
        self.shuffle = shuffle
        self.load = load
        self.discard = discard
        // Si prende dal fondo: togliere il primo di un elenco lungo costa.
        queue = shuffle(photos.filter { !used.contains($0.id) }).reversed()
        videosLeft = max(boxes / 3, 1)
        patience = boxes * 2 + 10
    }

    public func draw() async -> Loaded? {
        if let found = await next() { return found }
        // Le scartate, poi di nuovo tutta la raccolta.
        patience = 0
        videosLeft = .max
        queue = shuffle(spare)
        spare = []
        if let found = await next() { return found }
        queue = shuffle(photos)
        return await next()
    }

    private func next() async -> Loaded? {
        while failures < Self.maxFailures, !Task.isCancelled, let photo = queue.popLast() {
            if photo.isVideo, videosLeft == 0 {
                spare.append(photo)
                continue
            }
            guard let loaded = await load(photo) else {
                failures += 1
                continue
            }
            failures = 0
            if let look = loaded.look {
                if patience > 0, BestPhotos.isBlurred(look) || looks.contains(where: { BestPhotos.alike($0, look) }) {
                    patience -= 1
                    spare.append(photo)
                    discard(loaded.content)
                    continue
                }
                looks.append(look)
            }
            if photo.isVideo { videosLeft -= 1 }
            return loaded
        }
        return nil
    }
}
