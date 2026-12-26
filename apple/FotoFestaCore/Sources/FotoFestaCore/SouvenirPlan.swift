import Foundation

/// Ricordi da portare a casa: il fumetto della festa e la copertina di rivista. Qui si decide quali foto
/// entrano, in che ordine, dove e con quali parole; a disegnarli pensa l'app. Come `SouvenirPlan.kt`.
public enum SouvenirPlan {
    public enum Kind: String, CaseIterable, Sendable { case comic, cover }

    public struct Photo: Equatable, Sendable {
        public let id: String
        public let sender: String?
        public let receivedAt: Date
        public let reactions: Int
        /// La didascalia vincente della foto, se ne ha una: va nel suo fumetto.
        public let caption: String?

        public init(id: String, sender: String?, receivedAt: Date, reactions: Int, caption: String? = nil) {
            self.id = id
            self.sender = sender
            self.receivedAt = receivedAt
            self.reactions = reactions
            self.caption = caption
        }
    }

    /// Una vignetta: il rettangolo nella pagina va da 0 a 1; il fumetto sta in basso, dove copre meno i
    /// visi, a sinistra o a destra.
    public struct Panel: Equatable, Sendable {
        public let photoID: String
        public let box: CGRect
        public let balloon: String?
        public let narration: String?
        public let onRight: Bool
    }

    public static let comicSize = CGSize(width: 1600, height: 1200)
    public static let coverSize = CGSize(width: 1350, height: 1800)
    public static let minComic = 3
    public static let maxComic = 6
    public static let coverLineCount = 3
    /// Segnaposto del nome di un invitato nei titoli della copertina.
    public static let name = "{name}"

    private static let header: CGFloat = 0.135
    private static let margin: CGFloat = 0.014
    private static let gutter: CGFloat = 0.01

    private static func rows(_ count: Int) -> [[CGFloat]] {
        switch count {
        case 3: [[1], [0.55, 0.45]]
        case 4: [[0.58, 0.42], [0.42, 0.58]]
        case 5: [[0.55, 0.45], [0.33, 0.34, 0.33]]
        default: [[0.38, 0.31, 0.31], [0.31, 0.31, 0.38]]
        }
    }

    public static func minimum(_ kind: Kind) -> Int { kind == .comic ? minComic : 1 }

    /// Vignette in ordine di arrivo, così il fumetto racconta la serata. Le foto con la didascalia
    /// vincente entrano per prime (al massimo tre), poi quelle con più reazioni e un po' di caso: ogni
    /// versione è diversa. `narrations`: la prima apre, l'ultima chiude, le altre stanno in mezzo.
    public static func comic(photos: [Photo], lines: [String], narrations: [String], skipped: Set<String> = [], using random: inout some RandomNumberGenerator) -> [Panel] {
        let pool = usable(photos, skipped: skipped, minimum: minComic)
        guard pool.count >= minComic else { return [] }
        let count = min(pool.count, Int.random(in: 4...maxComic, using: &random))
        let captioned = Array(pool.filter { !isBlank($0.caption) }.shuffled(using: &random).prefix(3))
        let taken = Set(captioned.map(\.id))
        var weighted: [(photo: Photo, weight: Double)] = []
        for photo in pool where !taken.contains(photo.id) {
            weighted.append((photo, Double(photo.reactions) + Double.random(in: 0..<4, using: &random)))
        }
        let others = weighted.sorted { $0.weight > $1.weight }.map(\.photo)
        let chosen = (captioned + others).prefix(count).sorted { $0.receivedAt < $1.receivedAt }
        var jokes = lines.filter { !isBlank($0) }.shuffled(using: &random).makeIterator()
        var middle = narrations.dropFirst().dropLast().shuffled(using: &random).makeIterator()
        let boxes = boxes(chosen.count)
        return chosen.enumerated().map { index, photo in
            let narration: String? = if index == 0 {
                narrations.first
            } else if index == chosen.count - 1 {
                narrations.last
            } else {
                index.isMultiple(of: 2) ? middle.next() : nil
            }
            return Panel(photoID: photo.id, box: boxes[index], balloon: isBlank(photo.caption) ? jokes.next() : photo.caption,
                         narration: narration, onRight: !index.isMultiple(of: 2))
        }
    }

    /// Foto della copertina: una delle cinque più amate, mai la stessa di prima se ce n'è un'altra.
    public static func cover(photos: [Photo], previous: String? = nil, skipped: Set<String> = [], using random: inout some RandomNumberGenerator) -> Photo? {
        let pool = usable(photos, skipped: skipped, minimum: 1)
        let fresh = pool.filter { $0.id != previous }
        return (fresh.isEmpty ? pool : fresh).shuffled(using: &random).sorted { $0.reactions > $1.reactions }.prefix(5).randomElement(using: &random)
    }

    /// Titoli a lato della copertina: due con un nome vero, se ci sono invitati, e gli altri senza.
    public static func coverLines(named: [String], plain: [String], names: [String], using random: inout some RandomNumberGenerator) -> [String] {
        var seen = Set<String>()
        let people = names.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && seen.insert($0).inserted }.shuffled(using: &random)
        let personal = zip(named.shuffled(using: &random), people).prefix(2).map { line, person in line.replacingOccurrences(of: name, with: person) }
        return Array((personal + plain.shuffled(using: &random)).prefix(coverLineCount))
    }

    private static func isBlank(_ text: String?) -> Bool { (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private static func usable(_ photos: [Photo], skipped: Set<String>, minimum: Int) -> [Photo] {
        let good = photos.filter { !skipped.contains($0.id) }
        return good.count >= minimum ? good : photos
    }

    private static func boxes(_ count: Int) -> [CGRect] {
        let layout = rows(count)
        // La pagina è più larga che alta: lo stesso spazio tra le vignette vale di più in altezza.
        let ratio = comicSize.width / comicSize.height
        let gutterY = gutter * ratio
        let height = (1 - margin * ratio - header - gutterY * CGFloat(layout.count - 1)) / CGFloat(layout.count)
        return layout.enumerated().flatMap { row, widths -> [CGRect] in
            let space = 1 - 2 * margin - gutter * CGFloat(widths.count - 1)
            var left = margin
            return widths.map { share in
                defer { left += space * share + gutter }
                return CGRect(x: left, y: header + CGFloat(row) * (height + gutterY), width: space * share, height: height)
            }
        }
    }
}
