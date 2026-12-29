import AVFoundation
import FotoFestaCore
import ImageIO
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// Decodifica le foto ridimensionate alla risoluzione dello schermo, fuori dal thread principale,
/// con una piccola cache in memoria per la foto corrente e le successive. Le foto di Google Foto
/// arrivano da Google già ridotte e non vengono mai salvate su disco (sessione di rete effimera);
/// quelle degli invitati arrivano dall'archivio della festa, quelle della libreria Foto da PhotoKit.
actor ImageLoader {
    static let shared = ImageLoader()
    /// Foto HDR con la luminosità piena: le impostazioni lo accendono, la decodifica lo legge.
    nonisolated(unsafe) static var hdr = false

    private let cache = NSCache<NSString, PlatformImage>()
    private let network: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()

    init() {
        cache.countLimit = 8
        cache.totalCostLimit = 160 * 1024 * 1024
    }

    /// - Parameter keep: falso per le foto solo di passaggio, che non devono togliere dalla memoria quelle
    ///   che servono allo schermo.
    func image(for photo: Photo, maxPixelSize: Int, keep: Bool = true) async -> PlatformImage? {
        let hdr = Self.hdr
        let key = "\(photo.id)#\(maxPixelSize)\(hdr ? "#hdr" : "")" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let decoded: CGImage?
        switch photo.source {
        case let .bundled(fileName):
            let name = (fileName as NSString).deletingPathExtension
            let ext = (fileName as NSString).pathExtension
            guard let url = Bundle.main.url(forResource: name, withExtension: ext),
                  let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            decoded = Self.thumbnail(source, maxPixelSize: maxPixelSize)
        case let .local(file):
            guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
            decoded = Self.thumbnail(source, maxPixelSize: maxPixelSize)
        case let .google(mediaID):
            guard let data = await googleData(mediaID: mediaID, maxPixelSize: maxPixelSize),
                  let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            decoded = Self.thumbnail(source, maxPixelSize: maxPixelSize)
        case let .guest(id):
            // Dall'archivio della festa: in RAM o nella cartella di riserva. I byte si leggono subito e
            // con il lock dell'archivio, così un'approvazione o una cancellazione a metà non rompe la foto.
            guard let data = GuestStorage.store.read(id),
                  let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            decoded = Self.thumbnail(source, maxPixelSize: maxPixelSize)
        case let .guestVideo(id):
            // Un fotogramma del video, per le miniature (lo slideshow lo riproduce con AVPlayer).
            guard let video = GuestStorage.videos.videos.first(where: { $0.id == id }) else { return nil }
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: video.url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: maxPixelSize, height: maxPixelSize)
            decoded = try? await generator.image(at: .zero).image
        case let .network(address):
            // Server multimediale della rete di casa: solo indirizzi locali, in chiaro come vuole DLNA.
            guard let url = URL(string: address), LANAddress.isLocal(url),
                  let data = await networkData(url),
                  let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            decoded = Self.thumbnail(source, maxPixelSize: maxPixelSize)
        case let .library(localIdentifier) where hdr && Self.canDecodeHDR:
            // In HDR servono i byte originali (con la mappa del guadagno), non l'immagine già ridotta.
            guard let data = await PhotoLibrary.imageData(localIdentifier: localIdentifier),
                  let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            decoded = Self.thumbnail(source, maxPixelSize: maxPixelSize)
        case let .library(localIdentifier):
            // PhotoKit la dà già ridotta (e la scarica da iCloud se serve). Si tiene la PlatformImage così
            // com'è: porta con sé l'orientamento della foto, che il solo CGImage perderebbe.
            guard let image = await PhotoLibrary.image(localIdentifier: localIdentifier, maxPixelSize: maxPixelSize) else { return nil }
            let cost = image.platformCGImage.map { $0.bytesPerRow * $0.height } ?? maxPixelSize * maxPixelSize * 4
            if keep { cache.setObject(image, forKey: key, cost: cost) }
            return image
        }
        guard let decoded else { return nil }
        let image = PlatformImage(cgImage: decoded)
        if keep { cache.setObject(image, forKey: key, cost: decoded.bytesPerRow * decoded.height) }
        return image
    }

    /// Foto intera dal server di casa, con un tetto e senza seguire un reindirizzamento fuori dalla
    /// rete di casa; la riduzione allo schermo la fa ImageIO.
    private func networkData(_ url: URL) async -> Data? {
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "GET"
        guard let result = try? await BoundedFetch.data(for: request, session: network, maxBytes: Self.maxNetworkPhotoBytes, allowRedirect: { LANAddress.isLocal($0) }),
              (200..<300).contains(result.1.statusCode), !result.0.isEmpty else { return nil }
        return result.0
    }

    /// Una foto di una fotocamera moderna pesa fino a qualche decina di MB.
    private static let maxNetworkPhotoBytes = 64 * 1024 * 1024

    /// Svuota la cache in memoria (ad esempio dopo "Disconnetti e cancella").
    func removeAll() {
        cache.removeAllObjects()
    }

    /// Byte della foto ridotta da Google al lato massimo richiesto. Dopo un 401/403 rinnova una volta
    /// indirizzo e token. Errori e selezione scaduta restituiscono nil (la scadenza la gestisce il modello).
    private func googleData(mediaID: String, maxPixelSize: Int) async -> Data? {
        let stream = GoogleServices.shared.stream
        do {
            let first = try await stream.access(mediaID: mediaID)
            var (data, status) = try await download(first, maxPixelSize: maxPixelSize)
            if status == 401 || status == 403 {
                // Rinnovo condiviso con le altre foto in caricamento che hanno ricevuto lo stesso errore.
                (data, status) = try await download(try await stream.access(mediaID: mediaID, failed: first), maxPixelSize: maxPixelSize)
            }
            return (200..<300).contains(status) && !data.isEmpty ? data : nil
        } catch {
            return nil
        }
    }

    private func download(_ access: GooglePhotosStream.Access, maxPixelSize: Int) async throws -> (Data, Int) {
        guard let url = PhotosPicker.sizedURL(base: access.baseURL, width: maxPixelSize, height: maxPixelSize, crop: false) else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(access.accessToken)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await network.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    /// La decodifica in HDR c'è da tvOS 18 e macOS 15.
    private static var canDecodeHDR: Bool {
        if #available(tvOS 18.0, macOS 15.0, *) { return true }
        return false
    }

    private static func thumbnail(_ source: CGImageSource, maxPixelSize: Int) -> CGImage? {
        var options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        // Le foto HDR (con mappa del guadagno o in HEIF a 10 bit) si decodificano a gamma estesa.
        if hdr, #available(tvOS 18.0, macOS 15.0, *) {
            options[kCGImageSourceDecodeRequest] = kCGImageSourceDecodeToHDR
        }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

/// Foto caricata in modo asincrono; mostra un segnaposto se il file non è leggibile.
struct PhotoImage: View {
    let photo: Photo
    var fitMode: FitMode = .contain
    var maxPixelSize = 3840
    var accessibilityLabel: String?
    /// Con false, durante il caricamento e in caso di errore non si mostra nulla (sfondi, miniature).
    var placeholder = true

    @State private var image: PlatformImage?
    @State private var failed = false

    var body: some View {
        // Lo spazio lo decide chi contiene la foto. Con .frame(maxWidth: .infinity) la foto ritagliata
        // (.fill) restava più grande dello spazio proposto e spingeva fuori ciò che le stava intorno,
        // per esempio la didascalia dello slideshow sopra lo sfondo sfocato di una foto verticale.
        Color.clear.overlay {
            if let image {
                Image(platformImage: image)
                    .resizable()
                    .aspectRatio(contentMode: fitMode == .crop ? .fill : .fit)
                    .allowedDynamicRange(ImageLoader.hdr ? .high : .standard)
                    .accessibilityLabel(Text(accessibilityLabel ?? photo.title))
            } else if !placeholder {
                Color.clear
            } else if failed {
                VStack(spacing: 16) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 64))
                    Text(L("photo.unavailable"))
                }
                .foregroundStyle(Theme.secondaryText)
            } else {
                ProgressView()
            }
        }
        .clipped()
        .task(id: "\(photo.id)#\(maxPixelSize)") {
            failed = false
            let loaded = await ImageLoader.shared.image(for: photo, maxPixelSize: maxPixelSize)
            // Foto già cambiata: il risultato vecchio non deve coprire quella nuova.
            guard !Task.isCancelled else { return }
            image = loaded
            failed = loaded == nil
        }
    }
}

/// Sfondo per le foto intere: la stessa foto, ingrandita, sfocata e scurita perché quella davanti
/// risalti. Si decodifica in miniatura, perché tanto viene sfocata.
struct BlurredBackdrop: View {
    let photo: Photo

    var body: some View {
        PhotoImage(photo: photo, fitMode: .crop, maxPixelSize: 160, accessibilityLabel: nil, placeholder: false)
            .scaleEffect(1.12)
            .blur(radius: 60)
            .overlay(Color.black.opacity(0.5))
            .clipped()
            .accessibilityHidden(true)
    }
}
