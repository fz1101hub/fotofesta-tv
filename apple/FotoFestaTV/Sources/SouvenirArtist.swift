import CoreGraphics
import CoreImage
import CoreText
import FotoFestaCore
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Disegna la pagina di fumetto e la copertina di rivista, con le stesse misure di `SouvenirArtist.kt`.
/// Core Graphics e Core Text, come il video ricordo: uguale su Apple TV e Mac e fuori dal thread principale.
struct SouvenirArtist {
    private let context: CGContext
    private let width: CGFloat
    private let height: CGFloat

    private static let effects = CIContext()
    private static let photoSide = 1600
    private static let quality = 0.9
    private static let paper = color(0xFFF8E7)
    private static let ink = color(0x16161A)
    private static let white = color(0xFFFFFF)
    private static let minText: CGFloat = 18
    private static let bars: [CGFloat] = [1, 2, 1, 1, 3, 1, 2, 2, 1, 3, 1]

    static func draw(_ page: SouvenirPage, read: (String) -> Data?) -> (image: CGImage, jpeg: Data)? {
        let size = page.kind == .comic ? SouvenirPlan.comicSize : SouvenirPlan.coverSize
        guard let context = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: RecapArtist.colors,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        context.interpolationQuality = .high
        let artist = SouvenirArtist(context: context, width: size.width, height: size.height)
        switch page {
        case let .comic(comic): artist.comic(comic, read: read)
        case let .cover(cover): artist.cover(cover, read: read)
        }
        guard let image = context.makeImage(), let jpeg = encode(image) else { return nil }
        return (image, jpeg)
    }

    // MARK: - Fumetto

    private func comic(_ page: SouvenirPage.Comic, read: (String) -> Data?) {
        fill(CGRect(x: 0, y: 0, width: width, height: height), Self.paper)

        // Testata: una striscia colorata con i puntini della stampa di una volta.
        let head = CGRect(x: 22, y: 22, width: width - 44, height: 118)
        fill(head, Self.color(page.paint))
        context.saveGState()
        context.clip(to: flipped(head))
        context.setFillColor(Self.color(page.dots))
        let start = head.minX + head.width * 0.45
        var column = 0
        var x = head.maxX
        while x > start {
            let radius = 7.5 * (x - start) / (head.width * 0.55)
            var y = head.minY + (column.isMultiple(of: 2) ? 0 : 9)
            while y < head.maxY + 9 {
                context.fillEllipse(in: flipped(CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)))
                y += 18
            }
            x -= 16
            column += 1
        }
        context.restoreGState()
        stroke(head, 7)
        let title = fitted(page.title.uppercased(), size: 78, maxWidth: head.width * 0.68, maxHeight: 104, color: Self.ink)
        draw(title, x: head.minX + 30, y: head.midY - title.size.height / 2)
        let issue = fitted(Self.twoLines(page.issue), size: 27, bold: false, maxWidth: 330, maxHeight: 76, color: Self.ink, alignment: .center)
        let label = CGRect(x: head.maxX - 24 - issue.size.width - 36, y: head.midY - issue.size.height / 2 - 10,
                           width: issue.size.width + 36, height: issue.size.height + 20)
        fill(label, Self.white)
        stroke(label, 4)
        draw(issue, x: label.midX - issue.size.width / 2, y: label.midY - issue.size.height / 2)

        for panel in page.panels {
            // Una foto alla volta: più insieme peserebbero troppo.
            autoreleasepool {
                let box = CGRect(x: panel.box.minX * width, y: panel.box.minY * height, width: panel.box.width * width, height: panel.box.height * height)
                fill(box, Self.color(0x6FC7E8))
                if let photo = read(panel.photoID).flatMap(Self.decode) { draw(Self.vivid(photo), filling: box) }
                stroke(box, 7)
                if let text = panel.narration { narration(text, in: box, paint: Self.color(page.paint)) }
                if let text = panel.balloon { balloon(text, in: box, right: panel.onRight) }
            }
        }
    }

    private func narration(_ text: String, in box: CGRect, paint: CGColor) {
        let words = fitted(text, size: 30, bold: false, maxWidth: box.width * 0.72, maxHeight: min(box.height * 0.26, 80), color: Self.ink)
        let area = CGRect(x: box.minX, y: box.minY, width: words.size.width + 40, height: words.size.height + 22)
        fill(area, paint)
        stroke(area, 5)
        draw(words, x: area.minX + 20, y: area.minY + 11)
    }

    /// Fumetto in basso con la coda verso l'alto e il centro, dove di solito c'è chi parla.
    private func balloon(_ text: String, in box: CGRect, right: Bool) {
        let words = fitted(text, size: 38, maxWidth: box.width * 0.74, maxHeight: box.height * 0.32, color: Self.ink, alignment: .center, balanced: true)
        let size = CGSize(width: words.size.width + 64, height: words.size.height + 36)
        let area = CGRect(x: right ? box.maxX - 22 - size.width : box.minX + 22, y: box.maxY - 22 - size.height, width: size.width, height: size.height)
        let radius = min(size.height / 2, 46)
        let base = right ? area.minX + size.width * 0.3 : area.maxX - size.width * 0.3
        let tail = CGMutablePath()
        tail.addLines(between: [
            point(base - 20, area.minY + 8),
            point(base + (right ? -34 : 34), area.minY - 46),
            point(base + 20, area.minY + 8),
        ])
        tail.closeSubpath()
        let shape = CGPath(roundedRect: flipped(area), cornerWidth: radius, cornerHeight: radius, transform: nil).union(tail)
        context.setFillColor(Self.white)
        context.addPath(shape)
        context.fillPath()
        context.setStrokeColor(Self.ink)
        context.setLineWidth(6)
        context.setLineJoin(.round)
        context.addPath(shape)
        context.strokePath()
        draw(words, x: area.midX - words.size.width / 2, y: area.midY - words.size.height / 2)
    }

    // MARK: - Copertina

    private func cover(_ page: SouvenirPage.Cover, read: (String) -> Data?) {
        let whole = CGRect(x: 0, y: 0, width: width, height: height)
        fill(whole, Self.color(0x7A2450))
        if let photo = read(page.photoID).flatMap(Self.decode) { draw(photo, filling: whole) }
        shade(CGRect(x: 0, y: 0, width: width, height: 460), from: 0.8, to: 0, vertical: true)
        shade(CGRect(x: 0, y: height * 0.5, width: width, height: height * 0.5), from: 0, to: 0.9, vertical: true)
        // Su tutta l'altezza: se partisse a metà si vedrebbe il bordo.
        shade(CGRect(x: 0, y: 0, width: width * 0.6, height: height), from: 0.55, to: 0, vertical: false)

        let ink = Self.color(page.ink)
        let margin: CGFloat = 60
        let inner = width - margin * 2
        // Testata larga quanto la pagina.
        let trial = Block(page.masthead, size: 100, bold: true, color: ink, alignment: .left, maxWidth: .greatestFiniteMagnitude)
        let masthead = Block(page.masthead, size: min(250, 100 * inner / trial.size.width), bold: true, color: ink, alignment: .left, maxWidth: inner + 20)
        draw(masthead, x: margin, y: 40)
        let under = 40 + masthead.size.height + 6
        let name = fitted(page.title, size: 32, bold: false, maxWidth: inner * 0.55, maxHeight: 90, color: Self.white)
        draw(name, x: margin, y: under)
        let issue = fitted(Self.twoLines(page.issue), size: 32, bold: false, maxWidth: inner * 0.42, maxHeight: 90, color: Self.white, alignment: .right)
        draw(issue, x: width - margin - issue.size.width, y: under)

        // Dal basso: codice a barre e crediti, titolo grande, titoli a lato.
        let code = CGRect(x: width - margin - 250, y: height - 60 - 170, width: 250, height: 170)
        barcode(code, price: page.price)
        var bottom = height - 60
        if let text = page.credit {
            let credit = fitted(text, size: 28, bold: false, maxWidth: inner - code.width - 40, maxHeight: 40, color: Self.color(0xE3E6EC))
            draw(credit, x: margin, y: bottom - credit.size.height)
            bottom -= credit.size.height + 22
        }
        let headline = fitted(page.headline, size: 104, maxWidth: inner - code.width - 40, maxHeight: 440, color: Self.white)
        draw(headline, x: margin, y: bottom - headline.size.height)
        bottom -= headline.size.height + 60
        for text in page.lines.reversed() {
            let line = fitted(text, size: 40, maxWidth: width * 0.43, maxHeight: 156, color: Self.white)
            draw(line, x: margin, y: bottom - line.size.height)
            bottom -= line.size.height + 14
            fill(CGRect(x: margin, y: bottom - 7, width: 70, height: 7), ink)
            bottom -= 7 + 34
        }
    }

    private func barcode(_ box: CGRect, price: String) {
        fill(box, Self.white)
        var x = box.minX + 18
        var index = 0
        while true {
            let bar = Self.bars[index % Self.bars.count] * 3
            if x + bar > box.maxX - 18 { break }
            fill(CGRect(x: x, y: box.minY + 16, width: bar, height: box.height - 64), Self.ink)
            x += bar + Self.bars[(index + 5) % Self.bars.count] * 3
            index += 1
        }
        let label = fitted(price, size: 25, bold: false, maxWidth: box.width - 24, maxHeight: 36, color: Self.ink, alignment: .center)
        draw(label, x: box.midX - label.size.width / 2, y: box.maxY - 26 - label.size.height / 2)
    }

    /// Ombra nera sfumata tra due opacità.
    private func shade(_ box: CGRect, from: CGFloat, to: CGFloat, vertical: Bool) {
        let stops = [CGColor(srgbRed: 0, green: 0, blue: 0, alpha: from), CGColor(srgbRed: 0, green: 0, blue: 0, alpha: to)]
        guard let gradient = CGGradient(colorsSpace: RecapArtist.colors, colors: stops as CFArray, locations: [0, 1]) else { return }
        context.saveGState()
        context.clip(to: flipped(box))
        context.drawLinearGradient(gradient, start: point(box.minX, box.minY), end: vertical ? point(box.minX, box.maxY) : point(box.maxX, box.minY), options: [])
        context.restoreGState()
    }

    // MARK: - Attrezzi

    // Le misure partono dall'alto, come su Android; Core Graphics conta dal basso.
    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: height - y) }

    private func flipped(_ box: CGRect) -> CGRect { CGRect(x: box.minX, y: height - box.maxY, width: box.width, height: box.height) }

    private func fill(_ box: CGRect, _ color: CGColor) {
        context.setFillColor(color)
        context.fill(flipped(box))
    }

    private func stroke(_ box: CGRect, _ lineWidth: CGFloat) {
        context.setStrokeColor(Self.ink)
        context.setLineJoin(.round)
        context.stroke(flipped(box), width: lineWidth)
    }

    private func draw(_ block: Block, x: CGFloat, y: CGFloat) {
        block.draw(in: context, origin: CGPoint(x: x, y: height - y - block.size.height))
    }

    /// La foto riempie il riquadro; se avanza in altezza si tiene la parte alta, dove stanno i visi.
    private func draw(_ photo: CGImage, filling box: CGRect) {
        let scale = max(box.width / CGFloat(photo.width), box.height / CGFloat(photo.height))
        let size = CGSize(width: CGFloat(photo.width) * scale, height: CGFloat(photo.height) * scale)
        let shown = CGRect(x: box.midX - size.width / 2, y: box.minY - (size.height - box.height) * 0.35, width: size.width, height: size.height)
        context.saveGState()
        context.clip(to: flipped(box))
        context.draw(photo, in: flipped(shown))
        context.restoreGState()
    }

    /// Testo nella misura più grande che sta nello spazio, senza spezzare le parole.
    private func fitted(
        _ text: String, size: CGFloat, bold: Bool = true, maxWidth: CGFloat, maxHeight: CGFloat, color: CGColor,
        alignment: CTTextAlignment = .left, balanced: Bool = false
    ) -> Block {
        var current = size
        while true {
            let block = Block(text, size: current, bold: bold, color: color, alignment: alignment, maxWidth: maxWidth, maxHeight: maxHeight)
            if (block.fits && block.longestWord <= maxWidth) || current <= Self.minText {
                return balanced && block.fits ? narrowed(block, maxHeight: maxHeight) : block
            }
            current *= 0.93
        }
    }

    /// Lo stesso testo nello spazio più stretto con le stesse righe: niente parola sola in fondo al fumetto.
    private func narrowed(_ block: Block, maxHeight: CGFloat) -> Block {
        var best = block
        while true {
            let next = best.resized(maxWidth: best.size.width * 0.95, maxHeight: maxHeight)
            if next.size.height > block.size.height || next.longestWord > next.maxWidth { return best }
            best = next
        }
    }

    /// "Numero unico · 26 dicembre 2026": la data sta intera sulla sua riga.
    private static func twoLines(_ text: String) -> String { text.replacingOccurrences(of: " · ", with: "\n") }

    private static func color(_ rgb: UInt32) -> CGColor {
        CGColor(srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }

    /// La foto dritta e ridotta.
    private static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: photoSide,
        ] as CFDictionary)
    }

    /// Colori accesi e contrasto, come in una stampa a fumetti.
    private static func vivid(_ photo: CGImage) -> CGImage {
        let image = CIImage(cgImage: photo)
        let strong = image.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.4, kCIInputContrastKey: 1.15, kCIInputBrightnessKey: 0.02])
        return effects.createCGImage(strong, from: image.extent, format: .RGBA8, colorSpace: RecapArtist.colors) ?? photo
    }

    private static func encode(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// Testo già misurato: `size` è lo spazio che occupa davvero.
    private struct Block {
        let size: CGSize
        let fits: Bool
        let maxWidth: CGFloat
        /// La parola più larga: se non sta nella riga Core Text la spezzerebbe a metà.
        let longestWord: CGFloat
        private let framesetter: CTFramesetter

        init(_ text: String, size fontSize: CGFloat, bold: Bool, color: CGColor, alignment: CTTextAlignment, maxWidth: CGFloat,
             maxHeight: CGFloat = .greatestFiniteMagnitude) {
            let font = CTFontCreateUIFontForLanguage(bold ? .emphasizedSystem : .system, fontSize, nil)
                ?? CTFontCreateWithName("Helvetica-Bold" as CFString, fontSize, nil)
            var alignment = alignment
            let paragraph = withUnsafePointer(to: &alignment) { pointer in
                CTParagraphStyleCreate([CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: pointer)], 1)
            }
            let attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
                NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraph,
            ]
            // Cinese e giapponese vanno a capo ovunque: lì le "parole" non contano.
            let words = text.split(whereSeparator: \.isWhitespace).filter { word in word.unicodeScalars.allSatisfy { $0.value < 0x2E80 } }
            let longest = words.map { word -> CGFloat in
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: String(word), attributes: attributes) as CFAttributedString)
                return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
            }.max() ?? 0
            self.init(CTFramesetterCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes) as CFAttributedString),
                      longestWord: longest, maxWidth: maxWidth, maxHeight: maxHeight)
        }

        private init(_ framesetter: CTFramesetter, longestWord: CGFloat, maxWidth: CGFloat, maxHeight: CGFloat) {
            self.framesetter = framesetter
            self.longestWord = longestWord
            self.maxWidth = maxWidth
            let wanted = CTFramesetterSuggestFrameSizeWithConstraints(
                framesetter, CFRange(location: 0, length: 0), nil, CGSize(width: maxWidth, height: .greatestFiniteMagnitude), nil
            )
            fits = wanted.height <= maxHeight
            // Un punto in più: con la misura esatta Core Text a volte va a capo lo stesso.
            size = CGSize(width: min(maxWidth, wanted.width.rounded(.up) + 2), height: min(maxHeight, wanted.height.rounded(.up) + 2))
        }

        func resized(maxWidth: CGFloat, maxHeight: CGFloat) -> Block {
            Block(framesetter, longestWord: longestWord, maxWidth: maxWidth, maxHeight: maxHeight)
        }

        func draw(in context: CGContext, origin: CGPoint) {
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: 0), CGPath(rect: CGRect(origin: origin, size: size), transform: nil), nil)
            context.saveGState()
            context.textMatrix = .identity
            CTFrameDraw(frame, context)
            context.restoreGState()
        }
    }
}
