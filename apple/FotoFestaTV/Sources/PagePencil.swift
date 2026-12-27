import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Attrezzi per disegnare le pagine da portare a casa: fumetto, copertina e fotolibro. Come `PagePencil.kt`.
/// Core Graphics e Core Text: uguali su Apple TV e Mac e fuori dal thread principale.
protocol PagePencil {
    var context: CGContext { get }
    var height: CGFloat { get }
}

extension PagePencil {
    static var ink: CGColor { color(0x16161A) }
    static var white: CGColor { color(0xFFFFFF) }

    static func canvas(_ size: CGSize) -> CGContext? {
        let context = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: RecapArtist.colors,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        )
        context?.interpolationQuality = .high
        return context
    }

    // Le misure partono dall'alto, come su Android; Core Graphics conta dal basso.
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: height - y) }

    func flipped(_ box: CGRect) -> CGRect { CGRect(x: box.minX, y: height - box.maxY, width: box.width, height: box.height) }

    func fill(_ box: CGRect, _ color: CGColor) {
        context.setFillColor(color)
        context.fill(flipped(box))
    }

    func stroke(_ box: CGRect, _ lineWidth: CGFloat, _ color: CGColor? = nil) {
        context.setStrokeColor(color ?? Self.ink)
        context.setLineJoin(.round)
        context.stroke(flipped(box), width: lineWidth)
    }

    func draw(_ block: PageText, x: CGFloat, y: CGFloat) {
        block.draw(in: context, origin: CGPoint(x: x, y: height - y - block.size.height))
    }

    /// La foto riempie il riquadro; se avanza in altezza si tiene la parte alta, dove stanno i visi.
    func draw(_ photo: CGImage, filling box: CGRect) {
        let scale = max(box.width / CGFloat(photo.width), box.height / CGFloat(photo.height))
        let size = CGSize(width: CGFloat(photo.width) * scale, height: CGFloat(photo.height) * scale)
        let shown = CGRect(x: box.midX - size.width / 2, y: box.minY - (size.height - box.height) * 0.35, width: size.width, height: size.height)
        context.saveGState()
        context.clip(to: flipped(box))
        context.draw(photo, in: flipped(shown))
        context.restoreGState()
    }

    /// Testo nella misura più grande che sta nello spazio, senza spezzare le parole.
    func fitted(
        _ text: String, size: CGFloat, bold: Bool = true, maxWidth: CGFloat, maxHeight: CGFloat, color: CGColor,
        alignment: CTTextAlignment = .left, balanced: Bool = false
    ) -> PageText {
        var current = size
        while true {
            let block = PageText(text, size: current, bold: bold, color: color, alignment: alignment, maxWidth: maxWidth, maxHeight: maxHeight)
            if (block.fits && block.longestWord <= maxWidth) || current <= 18 {
                return balanced && block.fits ? narrowed(block, maxHeight: maxHeight) : block
            }
            current *= 0.93
        }
    }

    /// Lo stesso testo nello spazio più stretto con le stesse righe: niente parola sola in fondo al fumetto.
    private func narrowed(_ block: PageText, maxHeight: CGFloat) -> PageText {
        var best = block
        while true {
            let next = best.resized(maxWidth: best.size.width * 0.95, maxHeight: maxHeight)
            if next.size.height > block.size.height || next.longestWord > next.maxWidth { return best }
            best = next
        }
    }

    static func color(_ rgb: UInt32) -> CGColor {
        CGColor(srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }

    /// La foto dritta e ridotta.
    static func decode(_ data: Data, side: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
        ] as CFDictionary)
    }

    static func encode(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}

/// Testo già misurato: `size` è lo spazio che occupa davvero.
struct PageText {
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

    func resized(maxWidth: CGFloat, maxHeight: CGFloat) -> PageText {
        PageText(framesetter, longestWord: longestWord, maxWidth: maxWidth, maxHeight: maxHeight)
    }

    func draw(in context: CGContext, origin: CGPoint) {
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: 0), CGPath(rect: CGRect(origin: origin, size: size), transform: nil), nil)
        context.saveGState()
        context.textMatrix = .identity
        CTFrameDraw(frame, context)
        context.restoreGState()
    }
}
