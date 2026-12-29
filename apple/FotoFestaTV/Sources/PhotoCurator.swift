import CoreGraphics
import Foundation
import FotoFestaCore
import ImageIO

/// Esamina in sottofondo le foto degli invitati e dice quali lo slideshow può saltare (sfocate o quasi
/// uguali). Non cancella niente: le foto restano nella festa, nell'album e nei giochi.
actor PhotoCurator {
    /// Il valore nil ricorda una foto che non si legge.
    private var looks: [String: BestPhotos.Look?] = [:]

    /// Foto da saltare, o nil se intanto è arrivata una richiesta più nuova: continua quella, da dove si
    /// è arrivati.
    func skipped(_ photos: [GuestPhoto], reactions: [String: Int], store: GuestPhotoStore) -> Set<String>? {
        let present = Set(photos.map(\.id))
        looks = looks.filter { present.contains($0.key) }
        for photo in photos where looks[photo.id] == nil {
            if Task.isCancelled { return nil }
            looks.updateValue(autoreleasepool { store.read(photo.id).flatMap(Self.look) }, forKey: photo.id)
        }
        return BestPhotos.skipped(photos.map {
            BestPhotos.Shot(id: $0.id, receivedAt: $0.receivedAt, reactions: reactions["guest:\($0.id)"] ?? 0, look: looks[$0.id] ?? nil)
        })
    }

    private static func look(_ data: Data) -> BestPhotos.Look? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: BestPhotos.side,
              ] as CFDictionary) else { return nil }
        return BestPhotos.look(at: image)
    }
}

extension BestPhotos {
    /// Esamina una foto di qualunque misura, riducendola a `side`.
    static func look(at image: CGImage) -> Look? {
        let scale = min(1, CGFloat(side) / CGFloat(max(image.width, image.height, 1)))
        let width = max(Int(CGFloat(image.width) * scale), 1), height = max(Int(CGFloat(image.height) * scale), 1)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? look(rgba: pixels, width: width, height: height) : nil
    }
}
