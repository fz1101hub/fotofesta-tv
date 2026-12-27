import Foundation

/// Fotolibro della festa: quali foto entrano, come si dividono tra le pagine e dove stanno, con le
/// dediche in mezzo. A disegnarlo pensa `BookArtist`, a scrivere il PDF `PdfBook`. Le misure sono in punti
/// di una pagina A4 orizzontale a circa 212 per pollice. Come `BookPlan.kt`.
public enum BookPlan {
    public static let size = CGSize(width: 2480, height: 1754)
    public static let minPhotos = 4
    public static let maxPhotos = 150
    public static let maxQuotes = 36

    /// Quanto si può tagliare di una foto per riempire il suo spazio; oltre, resta del bianco intorno.
    public static let maxCrop: CGFloat = 0.18

    /// Spazio sotto le foto per la didascalia vincente e per chi le ha mandate.
    public static let captionStrip: CGFloat = 140
    public static let senderStrip: CGFloat = 58

    private static let side: CGFloat = 130
    private static let top: CGFloat = 110
    private static let bottom: CGFloat = 130
    private static let gutter: CGFloat = 44
    private static let quotesPerPage = 6
    private static let quotesTop: CGFloat = 330

    public struct Photo: Equatable, Sendable {
        public let id: String
        public let sender: String?
        public let receivedAt: Date
        public let reactions: Int
        /// Larghezza diviso altezza, a foto dritta.
        public var ratio: CGFloat
        public let caption: String?

        public init(id: String, sender: String?, receivedAt: Date, reactions: Int, ratio: CGFloat = 1, caption: String? = nil) {
            self.id = id
            self.sender = sender
            self.receivedAt = receivedAt
            self.reactions = reactions
            self.ratio = ratio
            self.caption = caption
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

    public struct Print: Equatable, Sendable {
        public let photo: Photo
        public let box: CGRect
    }

    public enum Page: Equatable, Sendable {
        case cover(Photo)
        case photos([Print])
        case quotes([Quote])
        /// Righe vuote per le firme: c'è solo se serve a rendere pari le pagine, per la stampa fronte e retro.
        case signatures
        case thanks
    }

    /// Disposizioni di una pagina: gli spazi, da 0 a 1, dentro i margini.
    private static let templates: [[CGRect]] = [
        [slot(0, 0, 1, 1)],
        [slot(0, 0, 0.5, 1), slot(0.5, 0, 0.5, 1)],
        [slot(0, 0, 0.6, 1), slot(0.6, 0, 0.4, 1)],
        [slot(0, 0, 0.4, 1), slot(0.4, 0, 0.6, 1)],
        [slot(0, 0, 0.6, 1), slot(0.6, 0, 0.4, 0.5), slot(0.6, 0.5, 0.4, 0.5)],
        [slot(0, 0, 0.4, 0.5), slot(0, 0.5, 0.4, 0.5), slot(0.4, 0, 0.6, 1)],
        [slot(0, 0, 1 / 3, 1), slot(1 / 3, 0, 1 / 3, 1), slot(2 / 3, 0, 1 / 3, 1)],
        [slot(0, 0, 0.5, 0.5), slot(0.5, 0, 0.5, 0.5), slot(0, 0.5, 0.5, 0.5), slot(0.5, 0.5, 0.5, 0.5)],
        [slot(0, 0, 0.64, 1), slot(0.64, 0, 0.36, 1 / 3), slot(0.64, 1 / 3, 0.36, 1 / 3), slot(0.64, 2 / 3, 0.36, 1 / 3)],
    ]

    private static let area = CGRect(x: side, y: top, width: size.width - side * 2, height: size.height - top - bottom)

    /// Lo spazio in punti, con mezza canalina dai lati interni.
    private static func slot(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
        let left = x * area.width + (x > 0.001 ? gutter / 2 : 0)
        let right = (x + width) * area.width - (x + width < 0.999 ? gutter / 2 : 0)
        let upper = y * area.height + (y > 0.001 ? gutter / 2 : 0)
        let lower = (y + height) * area.height - (y + height < 0.999 ? gutter / 2 : 0)
        return CGRect(x: area.minX + left, y: area.minY + upper, width: right - left, height: lower - upper)
    }

    /// Le pagine del libro, sempre in numero pari: copertina, foto in ordine di arrivo con le pagine delle
    /// dediche in mezzo, ringraziamenti. Vuoto se le foto sono meno di `minPhotos`.
    public static func pages(photos: [Photo], quotes: [Quote]) -> [Page] {
        let chosen = choose(photos)
        guard chosen.count >= minPhotos else { return [] }
        var inside = layOut(chosen).map(Page.photos)
        let groups = chunks(Array(quotes.suffix(maxQuotes)))
        let gaps = groups.count + 1
        // Dall'ultima alla prima, così i posti di prima non si spostano.
        let pictures = inside.count
        for index in groups.indices.reversed() {
            inside.insert(.quotes(groups[index]), at: ((index + 1) * pictures + gaps - 1) / gaps)
        }
        if !inside.count.isMultiple(of: 2) { inside.append(.signatures) }
        return [.cover(cover(chosen))] + inside + [.thanks]
    }

    /// Se sono troppe restano le più amate e quelle con una didascalia; le altre a distanze regolari.
    private static func choose(_ photos: [Photo]) -> [Photo] {
        let sorted = photos.sorted { ($0.receivedAt, $0.id) < ($1.receivedAt, $1.id) }
        guard sorted.count > maxPhotos else { return sorted }
        func weight(_ photo: Photo) -> Int { photo.reactions + (captioned(photo) ? 1000 : 0) }
        var kept = Set(sorted.filter { weight($0) > 0 }.sorted { weight($0) > weight($1) }.prefix(maxPhotos).map(\.id))
        let others = sorted.filter { !kept.contains($0.id) }
        let room = maxPhotos - kept.count
        for index in 0..<room { kept.insert(others[index * others.count / room].id) }
        return sorted.filter { kept.contains($0.id) }
    }

    private static func captioned(_ photo: Photo) -> Bool { !(photo.caption ?? "").trimmingCharacters(in: .whitespaces).isEmpty }

    private static func signed(_ photo: Photo) -> Bool { !(photo.sender ?? "").trimmingCharacters(in: .whitespaces).isEmpty }

    /// La più amata; a pari merito quella che si taglia meno nel riquadro quasi quadrato della copertina.
    private static func cover(_ photos: [Photo]) -> Photo {
        func waste(_ photo: Photo) -> CGFloat { max(photo.ratio / 0.85, 0.85 / photo.ratio) }
        return photos.dropFirst().reduce(photos[0]) { best, photo in
            photo.reactions > best.reactions || (photo.reactions == best.reactions && waste(photo) < waste(best)) ? photo : best
        }
    }

    private struct Laid {
        let prints: [Print]
        let cost: CGFloat
    }

    /// Divide le foto in pagine da una a quattro: il meno bianco e il meno taglio, senza ripetere la stessa disposizione.
    private static func layOut(_ photos: [Photo]) -> [[Print]] {
        let stars = Set(photos.filter { $0.reactions >= 2 }.sorted { $0.reactions > $1.reactions }.prefix(max(1, photos.count / 8)).map(\.id))
        // Con poche foto ne va meno per pagina, così il libro non è troppo sottile.
        let pageCost: CGFloat = photos.count <= 12 ? 0.12 : photos.count <= 40 ? 0.35 : 0.6
        var best = Array(repeating: [CGFloat](repeating: .greatestFiniteMagnitude, count: templates.count), count: photos.count + 1)
        var from = Array(repeating: [(previous: Int, laid: Laid)?](repeating: nil, count: templates.count), count: photos.count + 1)
        for end in 1...photos.count {
            for (index, template) in templates.enumerated() {
                let start = end - template.count
                guard start >= 0 else { continue }
                var before: CGFloat = 0
                var previous = -1
                if start > 0 {
                    before = .greatestFiniteMagnitude
                    for other in templates.indices where from[start][other] != nil {
                        let cost = best[start][other] + (other == index ? 0.14 : 0)
                        if cost < before { (before, previous) = (cost, other) }
                    }
                    guard previous >= 0 else { continue }
                }
                let laid = arrange(Array(photos[start..<end]), template, stars: stars, alone: pageCost + 0.4)
                best[end][index] = before + laid.cost + pageCost
                from[end][index] = (previous, laid)
            }
        }
        var pages: [[Print]] = []
        var end = photos.count
        var index = templates.indices.min { best[end][$0] < best[end][$1] } ?? 0
        while end > 0, let step = from[end][index] {
            pages.append(step.laid.prints)
            end -= templates[index].count
            index = step.previous
        }
        return pages.reversed()
    }

    /// Il modo migliore di mettere le foto negli spazi: a parità restano nell'ordine di arrivo.
    private static func arrange(_ photos: [Photo], _ template: [CGRect], stars: Set<String>, alone: CGFloat) -> Laid {
        let strip = photos.contains(where: captioned) ? captionStrip : photos.contains(where: signed) ? senderStrip : 0
        let biggest = template.indices.reduce(0) { template[$1].width * template[$1].height > template[$0].width * template[$0].height ? $1 : $0 }
        var best: Laid?
        for order in orders[photos.count] {
            var used: CGFloat = 0
            var crop: CGFloat = 0
            var bonus: CGFloat = 0
            let prints = order.enumerated().map { place, index -> Print in
                let photo = photos[index]
                let box = fit(photo.ratio, in: template[place], strip: strip)
                used += box.width * box.height
                let shown = box.width / box.height
                crop += 1 - min(shown / photo.ratio, photo.ratio / shown)
                // Le più amate meritano una pagina tutta loro, o almeno lo spazio più grande.
                if place == biggest, stars.contains(photo.id) { bonus += photos.count == 1 ? alone : 0.08 }
                return Print(photo: photo, box: box)
            }
            let cost = 1 - used / (area.width * area.height) + crop / CGFloat(photos.count) * 0.7 - bonus
            if best.map({ cost < $0.cost - 0.0001 }) ?? true { best = Laid(prints: prints, cost: cost) }
        }
        return best ?? Laid(prints: [], cost: 1)
    }

    /// Tutti gli ordini possibili di zero, una, due, tre e quattro foto.
    private static let orders: [[[Int]]] = (0...4).map { permutations(Array(0..<$0)) }

    private static func permutations(_ items: [Int]) -> [[Int]] {
        items.count <= 1 ? [items] : items.flatMap { first in permutations(items.filter { $0 != first }).map { [first] + $0 } }
    }

    /// La foto nello spazio, al centro con la sua didascalia: tagliata al più di `maxCrop`.
    private static func fit(_ ratio: CGFloat, in slot: CGRect, strip: CGFloat) -> CGRect {
        let room = slot.height - strip
        let space = slot.width / room
        let shown = ratio > space ? max(space, ratio * (1 - maxCrop)) : min(space, ratio / (1 - maxCrop))
        let width = shown >= space ? slot.width : room * shown
        let height = shown >= space ? slot.width / shown : room
        return CGRect(x: slot.midX - width / 2, y: slot.minY + (room - height) / 2, width: width, height: height)
    }

    /// Al più sei dediche per pagina, divise bene: sette fanno tre e quattro, non sei e una.
    private static func chunks(_ quotes: [Quote]) -> [[Quote]] {
        let pages = (quotes.count + quotesPerPage - 1) / quotesPerPage
        return (0..<pages).map { Array(quotes[($0 * quotes.count / pages)..<(($0 + 1) * quotes.count / pages)]) }
    }

    /// Dove stanno `count` dediche nella loro pagina, sotto il titolo.
    public static func quoteBoxes(_ count: Int) -> [CGRect] {
        guard count > 0 else { return [] }
        let columns = count <= 2 ? 1 : 2
        let rows = (count + columns - 1) / columns
        let width = (area.width - gutter * CGFloat(columns - 1)) / CGFloat(columns)
        let height = (size.height - quotesTop - bottom - gutter * CGFloat(rows - 1)) / CGFloat(rows)
        return (0..<count).map { index in
            // L'ultima, se è sola nella sua riga, la occupa tutta.
            let alone = columns == 2 && index == count - 1 && !count.isMultiple(of: 2)
            return CGRect(x: side + CGFloat(index % columns) * (width + gutter), y: quotesTop + CGFloat(index / columns) * (height + gutter),
                          width: alone ? area.width : width, height: height)
        }
    }
}
