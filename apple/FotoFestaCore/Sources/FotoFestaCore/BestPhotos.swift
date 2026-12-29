import Foundation

/// Scelta delle foto migliori degli invitati: riconosce quelle sfocate o mosse e gli scatti quasi
/// uguali, così lo slideshow le salta. Stesse regole di `BestPhotos.kt`.
///
/// Le soglie sono prudenti: nel dubbio una foto resta. Provate su foto vere, nitide e poi sfocate.
public enum BestPhotos {
    /// Quello che serve ricordare di una foto: `sharpness` è nil se non si può dire.
    public struct Look: Sendable {
        public let sharpness: Float?
        let print: UInt64
        let colors: [Int]
    }

    public struct Shot: Sendable {
        let id: String
        let receivedAt: Date
        let reactions: Int
        let look: Look?

        public init(id: String, receivedAt: Date, reactions: Int, look: Look?) {
            self.id = id
            self.receivedAt = receivedAt
            self.reactions = reactions
            self.look = look
        }
    }

    /// Lato lungo a cui ridurre la foto prima di `look`: la nitidezza dipende dalla misura.
    public static let side = 640

    /// Sotto questo valore la foto è sfocata: le foto nitide stanno sopra 0,8, quelle sfocate sotto 0,3.
    private static let sharp: Float = 0.34
    private static let tiles = 8
    private static let minTexture: Float = 2
    private static let printBits = 10
    private static let colorSteps = 12
    /// Scatti quasi uguali solo se arrivano vicini: la stessa posa a due ore di distanza è un'altra foto.
    private static let burst: TimeInterval = 5 * 60
    /// Se di buone ne restano meno, si mostrano tutte: con poche foto una sfocata è meglio di niente.
    private static let minLeft = 5

    /// Foto da saltare. Quelle con almeno una reazione restano sempre: a qualcuno sono piaciute. Di un
    /// gruppo di scatti quasi uguali resta la più votata, poi la più nitida.
    public static func skipped(_ shots: [Shot]) -> Set<String> {
        var skipped = Set<String>()
        var groups: [[Shot]] = []
        for shot in shots.sorted(by: { $0.receivedAt < $1.receivedAt }) {
            guard let look = shot.look else { continue }
            let group = groups.lastIndex { members in
                guard let first = members.first?.look, let last = members.last else { return false }
                return shot.receivedAt.timeIntervalSince(last.receivedAt) <= burst && alike(first, look)
            }
            if let group { groups[group].append(shot) } else { groups.append([shot]) }
        }
        for group in groups {
            let best = group.max { ($0.reactions, $0.look?.sharpness ?? sharp) < ($1.reactions, $1.look?.sharpness ?? sharp) }
            for shot in group where shot.reactions == 0 {
                if shot.id != best?.id || shot.look.map(isBlurred) == true { skipped.insert(shot.id) }
            }
        }
        return shots.count - skipped.count < minLeft ? [] : skipped
    }

    /// Foto sfocata o mossa.
    public static func isBlurred(_ look: Look) -> Bool { (look.sharpness ?? sharp) < sharp }

    /// Due foto quasi uguali.
    public static func alike(_ a: Look, _ b: Look) -> Bool {
        (a.print ^ b.print).nonzeroBitCount <= printBits &&
            zip(a.colors, b.colors).reduce(0) { $0 + abs($1.0 - $1.1) } <= colorSteps * a.colors.count
    }

    /// Esamina una foto già ridotta a `side`: `rgba` ha quattro byte per punto, riga per riga.
    public static func look(rgba: [UInt8], width: Int, height: Int) -> Look? {
        guard width > 0, height > 0, rgba.count >= width * height * 4 else { return nil }
        return rgba.withUnsafeBufferPointer { bytes in
            let luma = [Float](unsafeUninitializedCapacity: width * height) { buffer, count in
                for at in 0..<(width * height) {
                    buffer[at] = 0.299 * Float(bytes[at * 4]) + 0.587 * Float(bytes[at * 4 + 1]) + 0.114 * Float(bytes[at * 4 + 2])
                }
                count = width * height
            }
            return luma.withUnsafeBufferPointer { luma in
                Look(
                    sharpness: sharpness(luma, width, height),
                    print: fingerprint(luma, width, height),
                    colors: (0..<3).flatMap { channel in
                        grid(4, 4, width, height) { Double(bytes[$0 * 4 + channel]) }.map { Int($0) }
                    }
                )
            }
        }
    }

    /// Quanto in fretta cambia la luce ai bordi, riquadro per riquadro: energia della derivata seconda su
    /// quella della prima, che non dipende da contrasto e luminosità. Conta la direzione peggiore (una foto
    /// mossa è nitida solo lungo il movimento) e uno dei riquadri migliori: uno sfondo sfocato apposta non
    /// basta a scartarla.
    private static func sharpness(_ luma: UnsafeBufferPointer<Float>, _ width: Int, _ height: Int) -> Float? {
        guard width >= tiles * 4, height >= tiles * 4 else { return nil }
        var scores: [Float] = []
        for tileY in 0..<tiles {
            for tileX in 0..<tiles {
                let rows = (tileY * (height - 2) / tiles)..<((tileY + 1) * (height - 2) / tiles)
                let columns = (tileX * (width - 2) / tiles)..<((tileX + 1) * (width - 2) / tiles)
                var firstX: Float = 0, firstY: Float = 0, secondX: Float = 0, secondY: Float = 0
                for y in rows {
                    for x in columns {
                        let at = y * width + x
                        let dx = luma[at + 1] - luma[at]
                        let dy = luma[at + width] - luma[at]
                        let ddx = luma[at + 2] - luma[at + 1] - dx
                        let ddy = luma[at + 2 * width] - luma[at + width] - dy
                        firstX += dx * dx
                        firstY += dy * dy
                        secondX += ddx * ddx
                        secondY += ddy * ddy
                    }
                }
                // Un riquadro liscio (cielo, parete) non dice niente.
                if min(firstX, firstY) >= minTexture * Float(rows.count * columns.count) {
                    scores.append(min(secondX / firstX, secondY / firstY))
                }
            }
        }
        guard scores.count >= 3 else { return nil }
        scores.sort()
        return scores[Int(Double(scores.count) * 0.85)]
    }

    /// Impronta di 64 bit: in una griglia di 9×8 medie, se ogni casella è più chiara di quella a sinistra.
    private static func fingerprint(_ luma: UnsafeBufferPointer<Float>, _ width: Int, _ height: Int) -> UInt64 {
        let cells = grid(9, 8, width, height) { Double(luma[$0]) }
        var bits: UInt64 = 0
        for y in 0..<8 {
            for x in 0..<8 { bits = bits << 1 | (cells[y * 9 + x + 1] > cells[y * 9 + x] ? 1 : 0) }
        }
        return bits
    }

    private static func grid(_ columns: Int, _ rows: Int, _ width: Int, _ height: Int, _ value: (Int) -> Double) -> [Double] {
        (0..<(columns * rows)).map { cell in
            let left = cell % columns * width / columns
            let right = min(max((cell % columns + 1) * width / columns, left + 1), width)
            let top = cell / columns * height / rows
            let bottom = min(max((cell / columns + 1) * height / rows, top + 1), height)
            var sum = 0.0
            for y in top..<bottom {
                for x in left..<right { sum += value(y * width + x) }
            }
            return sum / Double((bottom - top) * (right - left))
        }
    }
}
