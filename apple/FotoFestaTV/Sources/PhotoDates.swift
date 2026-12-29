import FotoFestaCore
import Foundation
import ImageIO

/// Quando sono state scattate le foto, per "Prima o dopo?". Google Foto e le cartelle di rete andrebbero
/// scaricate una a una solo per la data: quelle restano fuori.
enum PhotoDates {
    /// "foto=millisecondi" per ogni foto con una data credibile.
    static func read(_ photos: [Photo], now: Date = Date()) -> [String] {
        let library = PhotoLibrary.creationDates(photos.compactMap { photo -> String? in
            guard case let .library(id) = photo.source else { return nil }
            return id
        })
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        // Una macchina fotografica con l'orologio mai regolato scrive date impossibili.
        let first = Date(timeIntervalSince1970: -2_208_988_800)
        return photos.compactMap { photo in
            let taken: Date? = switch photo.source {
            case let .library(id): library[id]
            case let .bundled(fileName):
                Bundle.main.url(forResource: (fileName as NSString).deletingPathExtension, withExtension: (fileName as NSString).pathExtension)
                    .flatMap { CGImageSourceCreateWithURL($0 as CFURL, nil) }.flatMap { exif($0, formatter) }
            case let .local(file): CGImageSourceCreateWithURL(file as CFURL, nil).flatMap { exif($0, formatter) }
            case let .guest(id): GuestStorage.store.read(id).flatMap { CGImageSourceCreateWithData($0 as CFData, nil) }.flatMap { exif($0, formatter) }
            case .google, .network, .guestVideo: nil
            }
            guard let date = taken ?? photo.receivedAt, date > first, date <= now else { return nil }
            return "\(photo.id)=\(Int64(date.timeIntervalSince1970 * 1000))"
        }
    }

    /// Data dello scatto scritta nel file, senza aprire la foto.
    private static func exif(_ source: CGImageSource, _ formatter: DateFormatter) -> Date? {
        guard let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = facts[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let text = exif[kCGImagePropertyExifDateTimeOriginal] as? String else { return nil }
        return formatter.date(from: text)
    }
}
