import Foundation

/// Un turno della foto misteriosa: la foto nascosta e le risposte tra cui scegliere, tutte diverse.
/// Come `MysteryRound.kt` su Android.
public struct MysteryRound: Equatable, Sendable {
    public struct Choice: Equatable, Sendable, Identifiable {
        public let photo: Photo
        public let label: String
        public var id: String { photo.id }
    }

    public static let choiceCount = 3

    public let answer: Choice
    public let choices: [Choice]

    /// Le foto degli invitati si chiamano tutte "Foto di Anna": se i titoli diversi non bastano, la risposta
    /// porta anche l'ora di arrivo (`time`). Nil se restano comunque tutte uguali.
    public init?(photos: [Photo], lastAnswer: String?, time: (Date) -> String) {
        let titles = Set(photos.map { $0.title.trimmingCharacters(in: .whitespaces).lowercased() })
        func choice(_ photo: Photo) -> Choice {
            let title = photo.title.trimmingCharacters(in: .whitespaces)
            guard titles.count < Self.choiceCount, let received = photo.receivedAt else { return Choice(photo: photo, label: title) }
            return Choice(photo: photo, label: "\(title) · \(time(received))")
        }
        let fresh = photos.filter { $0.id != lastAnswer }
        guard let hidden = (fresh.isEmpty ? photos : fresh).randomElement() else { return nil }
        let right = choice(hidden)
        var used: Set<String> = [right.label.lowercased()]
        let others = photos.shuffled().map(choice).filter { used.insert($0.label.lowercased()).inserted }.prefix(Self.choiceCount - 1)
        guard !others.isEmpty else { return nil }
        answer = right
        choices = (others + [right]).shuffled()
    }
}
