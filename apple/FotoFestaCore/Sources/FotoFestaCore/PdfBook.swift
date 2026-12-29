import Foundation

/// Un PDF con una immagine JPEG per pagina, scritto man mano: in memoria c'è una pagina sola. Come
/// `PdfBook.kt`.
public final class PdfBook {
    /// Dov'è il JPEG di una pagina dentro il file: per rivederla senza un lettore di PDF.
    public struct Slice: Equatable, Sendable {
        public let offset: Int
        public let length: Int
    }

    public private(set) var pages: [Slice] = []

    private let write: (Data) throws -> Void
    private let title: String
    private var written = 0
    private var offsets: [Int: Int] = [:]

    private static let pageWidth = "841.89"
    private static let pageHeight = "595.28"
    private static let catalog = 1
    private static let pageList = 2
    private static let info = 3
    private static let first = 4

    /// `write`: aggiunge i byte in fondo al file.
    public init(title: String, write: @escaping (Data) throws -> Void) throws {
        self.title = title
        self.write = write
        try text("%PDF-1.4\n")
        // Quattro byte oltre l'ASCII: chi copia il file capisce che non è testo.
        try raw(Data([0x25, 0xE2, 0xE3, 0xCF, 0xD3, 0x0A]))
    }

    /// Aggiunge una pagina A4 orizzontale riempita da `jpeg`, largo `width` e alto `height` punti.
    public func page(_ jpeg: Data, width: Int, height: Int) throws {
        let number = Self.first + pages.count * 3
        let drawing = "q \(Self.pageWidth) 0 0 \(Self.pageHeight) 0 0 cm /P Do Q"
        try item(number, "<</Type/Page/Parent \(Self.pageList) 0 R/MediaBox[0 0 \(Self.pageWidth) \(Self.pageHeight)]/Resources<</XObject<</P \(number + 2) 0 R>>>>/Contents \(number + 1) 0 R>>")
        try item(number + 1, "<</Length \(drawing.utf8.count)>>\nstream\n\(drawing)\nendstream")
        offsets[number + 2] = written
        try text("\(number + 2) 0 obj\n<</Type/XObject/Subtype/Image/Width \(width)/Height \(height)/ColorSpace/DeviceRGB/BitsPerComponent 8/Filter/DCTDecode/Length \(jpeg.count)>>\nstream\n")
        pages.append(Slice(offset: written, length: jpeg.count))
        try raw(jpeg)
        try text("\nendstream\nendobj\n")
    }

    /// Scrive l'indice: senza, il file non si apre.
    public func finish() throws {
        try item(Self.catalog, "<</Type/Catalog/Pages \(Self.pageList) 0 R/ViewerPreferences<</DisplayDocTitle true>>>>")
        try item(Self.pageList, "<</Type/Pages/Count \(pages.count)/Kids[\(pages.indices.map { "\(Self.first + $0 * 3) 0 R" }.joined(separator: " "))]>>")
        try item(Self.info, "<</Title<FEFF\(title.utf16.map { String(format: "%04X", Int($0)) }.joined())>/Producer(FotoFesta)>>")
        let start = written
        let count = Self.first + pages.count * 3
        var index = "xref\n0 \(count)\n0000000000 65535 f \n"
        for number in 1..<count { index += String(format: "%010ld 00000 n \n", offsets[number] ?? 0) }
        try text(index + "trailer\n<</Size \(count)/Root \(Self.catalog) 0 R/Info \(Self.info) 0 R>>\nstartxref\n\(start)\n%%EOF\n")
    }

    private func item(_ number: Int, _ body: String) throws {
        offsets[number] = written
        try text("\(number) 0 obj\n\(body)\nendobj\n")
    }

    private func text(_ value: String) throws { try raw(Data(value.utf8)) }

    private func raw(_ data: Data) throws {
        try write(data)
        written += data.count
    }
}
