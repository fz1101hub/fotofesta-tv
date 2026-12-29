import Foundation

/// Scaletta del video ricordo: quali foto e quali dediche entrano nel filmato, in che ordine e per
/// quanto. Stesse regole di `RecapPlan.kt`: le due app montano lo stesso video.
public enum RecapPlan {
    public struct Photo: Equatable, Sendable {
        public let id: String
        public let sender: String?
        public let receivedAt: Date
        public let reactions: Int

        public init(id: String, sender: String?, receivedAt: Date, reactions: Int) {
            self.id = id
            self.sender = sender
            self.receivedAt = receivedAt
            self.reactions = reactions
        }

        var person: String? {
            guard let name = sender?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !name.isEmpty else { return nil }
            return name
        }
    }

    public struct Quote: Equatable, Sendable {
        public let id: String
        public let text: String
        public let name: String?

        public init(id: String, text: String, name: String?) {
            self.id = id
            self.text = text
            self.name = name
        }
    }

    public enum Scene: Equatable, Sendable {
        case title
        case picture(Photo)
        case dedication(Quote)
        case thanks([String])

        public var milliseconds: Int {
            switch self {
            case .title: return 3_500
            case .picture: return 2_900
            case .dedication: return 4_000
            case .thanks: return 5_500
            }
        }
    }

    /// Durata al massimo: con poche foto il video è più corto.
    public enum Length: CaseIterable, Sendable {
        case short, long

        public var seconds: Int { self == .short ? 60 : 120 }
        public var quotes: Int { self == .short ? 3 : 6 }
    }

    public static let minPhotos = 3
    /// Nomi nei ringraziamenti: di più non si leggerebbero.
    private static let maxNames = 40

    /// `skipped`: foto sfocate o doppie, usate solo per chi non ne ha mandate altre.
    public static func scenes(photos: [Photo], quotes: [Quote], names: [String], length: Length, skipped: Set<String> = []) -> [Scene] {
        let shownQuotes = spread(quotes, length.quotes)
        let fixed = Scene.title.milliseconds + Scene.thanks([]).milliseconds + shownQuotes.reduce(0) { $0 + Scene.dedication($1).milliseconds }
        let shownPhotos = choose(withoutSkipped(photos, skipped), room: max(1, (length.seconds * 1000 - fixed) / 2_900))
        var scenes: [Scene] = [.title]
        // Le dediche stanno fra le foto, a distanze uguali: mai due di fila, mai all'inizio.
        let every = Double(shownPhotos.count) / Double(shownQuotes.count + 1)
        var nextQuote = 0
        for (index, photo) in shownPhotos.enumerated() {
            scenes.append(.picture(photo))
            if nextQuote < shownQuotes.count, Double(index + 1) >= every * Double(nextQuote + 1), index < shownPhotos.count - 1 {
                scenes.append(.dedication(shownQuotes[nextQuote]))
                nextQuote += 1
            }
        }
        var seen = Set<String>()
        let thanked = names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        scenes.append(.thanks(Array(thanked.prefix(maxNames))))
        return scenes
    }

    public static func milliseconds(_ scenes: [Scene]) -> Int { scenes.reduce(0) { $0 + $1.milliseconds } }

    static func withoutSkipped(_ photos: [Photo], _ skipped: Set<String>) -> [Photo] {
        let good = photos.filter { !skipped.contains($0.id) }
        var present = Set(good.compactMap(\.person))
        let only = photos.filter { photo in
            skipped.contains(photo.id) && photo.person.map { present.insert($0).inserted } ?? false
        }
        return good.count + only.count >= minPhotos ? good + only : photos
    }

    /// Le foto del video, in ordine di arrivo: prima le più votate (al massimo due terzi dei posti), poi
    /// almeno una per ogni invitato che ancora non c'è, poi le altre a distanze uguali.
    static func choose(_ photos: [Photo], room: Int) -> [Photo] {
        let ordered = photos.sorted { ($0.receivedAt, $0.id) < ($1.receivedAt, $1.id) }
        guard ordered.count > room else { return ordered }
        // A pari voti resta l'ordine di arrivo: l'ordinamento di Swift non lo garantisce da solo.
        let voted = ordered.enumerated().filter { $0.element.reactions > 0 }
            .sorted { ($1.element.reactions, $0.offset) < ($0.element.reactions, $1.offset) }
            .map(\.element)
        var chosen = Array(voted.prefix(max(1, room * 2 / 3)))
        var present = Set(chosen.compactMap(\.person))
        let newcomers = ordered.filter { photo in photo.person.map { present.insert($0).inserted } ?? false }
        chosen += spread(newcomers, room - chosen.count)
        let ids = Set(chosen.map(\.id))
        chosen += spread(ordered.filter { !ids.contains($0.id) }, room - chosen.count)
        let all = Set(chosen.map(\.id))
        return ordered.filter { all.contains($0.id) }
    }

    /// `count` elementi a distanze uguali, dal primo all'ultimo.
    static func spread<T>(_ items: [T], _ count: Int) -> [T] {
        if count <= 0 { return [] }
        if items.count <= count { return items }
        if count == 1 { return [items[items.count / 2]] }
        return (0..<count).map { items[$0 * (items.count - 1) / (count - 1)] }
    }
}
