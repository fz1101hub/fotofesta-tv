import CoreGraphics
import FotoFestaCore
import Foundation

/// Disegna le pagine del fotolibro, una alla volta. Le stesse misure di `BookArtist.kt`.
struct BookArtist: PagePencil {
    /// Tutto quello che c'è scritto, oltre a dediche e didascalie.
    struct Words: Sendable {
        let title: String
        let headline: String
        let date: String
        let kicker: String
        let quotes: String
        let signatures: String
        let thanks: String
        let names: [String]
        let numbers: String
        /// I tre colori della festa, come 0xRRGGBB: il primo è quello scelto dalla regia, se c'è.
        let colors: [UInt32]
        let symbols: [String]
    }

    /// Una foto che non si apre: il libro si rifà senza, invece di lasciare un riquadro vuoto.
    struct Unreadable: Error {
        let id: String
    }

    let context: CGContext
    let words: Words
    let width = BookPlan.size.width
    let height = BookPlan.size.height

    private static let side: CGFloat = 130
    private static let photoSide = 2000
    private static let quality = 0.88
    private static let grey = color(0x666B76)

    /// Una pagina in JPEG. `read`: byte di una foto della festa; nil se nel frattempo è stata tolta.
    static func draw(_ page: BookPlan.Page, number: Int, words: Words, read: (String) -> Data?) throws -> Data? {
        guard let context = canvas(BookPlan.size) else { return nil }
        try BookArtist(context: context, words: words).draw(page, number: number) { id in
            guard let image = read(id).flatMap({ decode($0, side: photoSide) }) else { throw Unreadable(id: id) }
            return image
        }
        return context.makeImage().flatMap { encode($0, quality: quality) }
    }

    private func draw(_ page: BookPlan.Page, number: Int, open: (String) throws -> CGImage) throws {
        fill(CGRect(x: 0, y: 0, width: width, height: height), Self.white)
        switch page {
        case let .cover(photo): try cover(photo, open: open)
        case let .photos(prints):
            try photos(prints, open: open)
            footer(number)
        case let .quotes(quotes):
            self.quotes(quotes)
            footer(number)
        case .signatures:
            signatures()
            footer(number)
        case .thanks: thanks()
        }
    }

    private func cover(_ photo: BookPlan.Photo, open: (String) throws -> CGImage) throws {
        let edge = width * 0.6
        party(CGRect(x: edge, y: 0, width: width - edge, height: height))
        let picture = CGRect(x: 0, y: 0, width: edge, height: height)
        draw(try open(photo.id), filling: picture)
        fill(CGRect(x: edge - 7, y: 0, width: 14, height: height), Self.white)

        let left = edge + 96
        let inner = width - left - 96
        let kicker = fitted(words.kicker, size: 40, bold: false, maxWidth: inner, maxHeight: 110, color: Self.ink)
        let title = fitted(words.title, size: 150, maxWidth: inner, maxHeight: 660, color: Self.ink)
        let headline = fitted(words.headline, size: 54, bold: false, maxWidth: inner, maxHeight: 260, color: Self.ink)
        // Sopra e sotto i simboli e la data; il titolo sta al centro di quello che resta.
        symbols(left: left, baseline: 190, size: 96)
        let free = height - 300 - 220 - kicker.size.height - 34 - title.size.height - 100 - headline.size.height
        var y = 300 + free / 2
        draw(kicker, x: left, y: y)
        y += kicker.size.height + 34
        draw(title, x: left, y: y)
        y += title.size.height + 46
        fill(CGRect(x: left, y: y, width: 150, height: 10), Self.ink)
        draw(headline, x: left, y: y + 54)
        let date = fitted(words.date, size: 42, bold: false, maxWidth: inner, maxHeight: 60, color: Self.ink)
        draw(date, x: left, y: height - 130 - date.size.height)
    }

    private func photos(_ prints: [BookPlan.Print], open: (String) throws -> CGImage) throws {
        for print in prints {
            // Una foto alla volta: più insieme peserebbero troppo.
            try autoreleasepool {
                let box = print.box
                draw(try open(print.photo.id), filling: box)
                // Un filo intorno: una foto chiara non si perde nel bianco della carta.
                stroke(box, 2, Self.ink.copy(alpha: 0.19) ?? Self.grey)
                var y = box.maxY + 12
                if let text = Self.clean(print.photo.caption) {
                    let caption = fitted(text, size: 38, maxWidth: box.width, maxHeight: 94, color: Self.ink)
                    draw(caption, x: box.minX, y: y)
                    y += caption.size.height + 2
                }
                if let sender = Self.clean(print.photo.sender) {
                    draw(fitted(sender, size: 28, bold: false, maxWidth: box.width, maxHeight: 38, color: Self.grey), x: box.minX, y: y)
                }
            }
        }
    }

    private func quotes(_ quotes: [BookPlan.Quote]) {
        fill(CGRect(x: 0, y: 0, width: width, height: height), tint(2, white: 0.82))
        heading(words.quotes)
        for (index, box) in BookPlan.quoteBoxes(quotes.count).enumerated() {
            let quote = quotes[index]
            round(box.offsetBy(dx: 5, dy: 9), 30, CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.08))
            round(box, 30, Self.white)
            round(CGRect(x: box.minX + 34, y: box.minY + 40, width: 14, height: box.height - 80), 7, Self.color(words.colors[index % words.colors.count]))
            let inner = box.width - 86 - 48
            let name = Self.clean(quote.name).map { fitted("— \($0)", size: 36, bold: false, maxWidth: inner, maxHeight: 50, color: Self.grey) }
            let below = name.map { $0.size.height + 18 } ?? 0
            let text = fitted(quote.text, size: 60, maxWidth: inner, maxHeight: box.height - 76 - below, color: Self.ink)
            let y = box.midY - (text.size.height + below) / 2
            draw(text, x: box.minX + 86, y: y)
            if let name { draw(name, x: box.minX + 86, y: y + text.size.height + 18) }
        }
    }

    private func signatures() {
        heading(words.signatures)
        let column = (width - Self.side * 2 - 80 * 2) / 3
        for index in 0..<3 {
            let left = Self.side + CGFloat(index) * (column + 80)
            for y in stride(from: CGFloat(520), to: height - 180, by: 158) {
                fill(CGRect(x: left, y: y, width: column, height: 3), Self.color(0xC9CCD4))
            }
        }
    }

    private func thanks() {
        party(CGRect(x: 0, y: 0, width: width, height: height))
        let inner = width - 300
        let thanks = fitted(words.thanks, size: 170, maxWidth: inner, maxHeight: 420, color: Self.ink, alignment: .center)
        // Un nome non si spezza, e il puntino resta in fondo alla riga.
        let list = words.names.map { $0.replacingOccurrences(of: " ", with: "\u{00A0}") }.joined(separator: "\u{00A0}· ")
        let names = words.names.isEmpty ? nil
            : fitted(list, size: 58, bold: false, maxWidth: inner - 200, maxHeight: 720, color: Self.ink, alignment: .center)
        let numbers = fitted(words.numbers, size: 44, bold: false, maxWidth: inner, maxHeight: 70, color: Self.ink, alignment: .center)
        let size: CGFloat = 110
        let middle = names.map { $0.size.height + 70 } ?? 0
        var y = (height - size - 60 - thanks.size.height - middle - 80 - numbers.size.height) / 2
        symbols(left: width / 2 - CGFloat(words.symbols.count) * size * 0.7, baseline: y + size, size: size)
        y += size + 60
        draw(thanks, x: (width - thanks.size.width) / 2, y: y)
        y += thanks.size.height
        if let names { draw(names, x: (width - names.size.width) / 2, y: y + 70) }
        y += middle
        draw(numbers, x: (width - numbers.size.width) / 2, y: y + 80)
    }

    private func heading(_ text: String) {
        let title = fitted(text, size: 96, maxWidth: width - Self.side * 2 - 400, maxHeight: 130, color: Self.ink)
        draw(title, x: Self.side, y: 210 - title.size.height / 2)
        fill(CGRect(x: Self.side, y: 282, width: 150, height: 10), Self.color(words.colors[0]))
        symbols(left: width - Self.side - 2 * 72 * 1.4, baseline: 238, size: 72, count: 2)
    }

    /// Titolo della festa e numero di pagina, con tre puntini nei colori della festa.
    private func footer(_ number: Int) {
        let y = height - 74
        let title = fitted(words.title, size: 28, bold: false, maxWidth: width * 0.4, maxHeight: 40, color: Self.grey)
        draw(title, x: Self.side, y: y - title.size.height / 2)
        let page = fitted("\(number)", size: 30, maxWidth: 200, maxHeight: 44, color: Self.grey)
        draw(page, x: width - Self.side - page.size.width, y: y - page.size.height / 2)
        for (index, color) in words.colors.enumerated() {
            context.setFillColor(Self.color(color))
            context.fillEllipse(in: flipped(CGRect(x: width / 2 + CGFloat(index - 1) * 36 - 9, y: y - 9, width: 18, height: 18)))
        }
    }

    /// Sfumatura nei colori della festa.
    private func party(_ box: CGRect) {
        let colors = words.colors.prefix(3).map(Self.color)
        guard let gradient = CGGradient(colorsSpace: RecapArtist.colors, colors: colors as CFArray, locations: [0, 0.55, 1]) else { return }
        context.saveGState()
        context.clip(to: flipped(box))
        context.drawLinearGradient(gradient, start: point(box.minX, box.minY), end: point(box.maxX, box.maxY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        context.restoreGState()
    }

    private func symbols(left: CGFloat, baseline: CGFloat, size: CGFloat, count: Int = .max) {
        for (index, symbol) in words.symbols.prefix(count).enumerated() {
            let text = PageText(symbol, size: size, bold: false, color: Self.ink, alignment: .left, maxWidth: size * 2)
            draw(text, x: left + CGFloat(index) * size * 1.4, y: baseline - size)
        }
    }

    private func round(_ box: CGRect, _ radius: CGFloat, _ color: CGColor) {
        context.setFillColor(color)
        context.addPath(CGPath(roundedRect: flipped(box), cornerWidth: min(radius, box.width / 2), cornerHeight: min(radius, box.height / 2), transform: nil))
        context.fillPath()
    }

    /// Un colore della festa schiarito verso il bianco.
    private func tint(_ index: Int, white: CGFloat) -> CGColor {
        let color = words.colors[index]
        func mix(_ shift: UInt32) -> CGFloat {
            let part = CGFloat((color >> shift) & 0xFF) / 255
            return part + (1 - part) * white
        }
        return CGColor(srgbRed: mix(16), green: mix(8), blue: mix(0), alpha: 1)
    }

    private static func clean(_ text: String?) -> String? {
        let text = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}
