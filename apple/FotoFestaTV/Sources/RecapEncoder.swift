import AVFoundation
import CoreGraphics
import CoreText
import FotoFestaCore
import ImageIO

/// Tutto quello che serve a montare un video ricordo, senza toccare lo stato dell'app.
struct RecapRequest: Sendable {
    let scenes: [RecapPlan.Scene]
    let title: String
    let subtitle: String
    let thanks: String
    let numbers: String
    let music: Bool
    /// Con "Riduci movimento" le foto non si avvicinano.
    let still: Bool
    /// Byte di una foto della festa; nil se nel frattempo è stata tolta.
    let read: @Sendable (String) -> Data?

    var photoIDs: Set<String> {
        Set(scenes.compactMap { scene in if case let .picture(photo) = scene { return photo.id } else { return nil } })
    }

    var quoteIDs: Set<String> {
        Set(scenes.compactMap { scene in if case let .dedication(quote) = scene { return quote.id } else { return nil } })
    }
}

/// Montaggio del video ricordo in MP4 (H.264 e AAC): disegna un fotogramma alla volta con Core
/// Graphics e lo passa ad AVAssetWriter. Gira fuori dal thread principale; si ferma se il Task si annulla.
enum RecapEncoder {
    struct Failure: Error {}

    static let width = 1920
    static let height = 1080
    private static let fps = 25
    private static let fade = 0.6
    private static let zoom = 0.07
    private static let videoBitRate = 6_000_000
    private static let audioBitRate = 96_000

    /// Spazio per il file: video e audio al ritmo massimo, con un margine.
    static func expectedBytes(_ milliseconds: Int) -> Int {
        (videoBitRate + audioBitRate) / 8 * milliseconds / 1000 * 3 / 2
    }

    /// `progress` riceve la parte fatta, da 0 a 1.
    static func encode(_ request: RecapRequest, to url: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        // L'indice all'inizio: il telefono comincia a guardare senza scaricare tutto.
        writer.shouldOptimizeForNetworkUse = true
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: videoBitRate,
                AVVideoMaxKeyFrameIntervalKey: fps * 2,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            ] as [String: Any],
        ])
        video.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
        ])
        guard writer.canAdd(video) else { throw Failure() }
        writer.add(video)
        let total = RecapPlan.milliseconds(request.scenes)
        var sound: Soundtrack?
        if request.music, let track = Soundtrack(milliseconds: total), writer.canAdd(track.input) {
            writer.add(track.input)
            sound = track
        }
        guard writer.startWriting() else { throw writer.error ?? Failure() }
        writer.startSession(atSourceTime: .zero)
        var completed = false
        defer { if !completed { writer.cancelWriting() } }

        let frames = total * fps / 1000
        var film = Film(request: request)
        var frame = 0
        while frame < frames || sound?.finished == false {
            try Task.checkCancellation()
            guard writer.status == .writing else { throw writer.error ?? Failure() }
            var moved = false
            if frame < frames, video.isReadyForMoreMediaData {
                try autoreleasepool {
                    guard let pool = adaptor.pixelBufferPool else { throw Failure() }
                    var buffer: CVPixelBuffer?
                    CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
                    guard let buffer else { throw Failure() }
                    try film.draw(at: Double(frame) / Double(fps), in: buffer)
                    guard adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps))) else {
                        throw writer.error ?? Failure()
                    }
                }
                frame += 1
                if frame == frames { video.markAsFinished() }
                if frame % fps == 0 { progress(Double(frame) / Double(frames)) }
                moved = true
            }
            // L'audio resta poco più avanti del video, così nel file stanno vicini.
            if let sound, !sound.finished, sound.input.isReadyForMoreMediaData, frame == frames || sound.seconds < Double(frame) / Double(fps) + 5 {
                guard sound.appendNext() else { throw writer.error ?? Failure() }
                moved = true
            }
            if !moved { try await Task.sleep(for: .milliseconds(5)) }
        }
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? Failure() }
        completed = true
    }

    /// La musica del video, una battuta alla volta.
    private final class Soundtrack {
        let input: AVAssetWriterInput
        private let format: CMAudioFormatDescription
        private var music: RecapMusic
        private var samples = 0
        private(set) var finished = false

        var seconds: Double { Double(samples) / Double(RecapMusic.rate) }

        init?(milliseconds: Int) {
            var description = AudioStreamBasicDescription(
                mSampleRate: Float64(RecapMusic.rate), mFormatID: kAudioFormatLinearPCM,
                mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
                mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0
            )
            var created: CMAudioFormatDescription?
            CMAudioFormatDescriptionCreate(
                allocator: nil, asbd: &description, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil,
                extensions: nil, formatDescriptionOut: &created
            )
            guard let created else { return nil }
            format = created
            music = RecapMusic(milliseconds: milliseconds)
            input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: RecapMusic.rate,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: RecapEncoder.audioBitRate,
            ])
            input.expectsMediaDataInRealTime = false
        }

        func appendNext() -> Bool {
            guard let bar = music.next() else {
                input.markAsFinished()
                finished = true
                return true
            }
            guard let buffer = buffer(bar) else { return false }
            samples += bar.count
            return input.append(buffer)
        }

        private func buffer(_ bar: [Int16]) -> CMSampleBuffer? {
            let bytes = bar.count * MemoryLayout<Int16>.size
            var block: CMBlockBuffer?
            guard CMBlockBufferCreateWithMemoryBlock(
                allocator: nil, memoryBlock: nil, blockLength: bytes, blockAllocator: nil, customBlockSource: nil,
                offsetToData: 0, dataLength: bytes, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block
            ) == noErr, let block else { return nil }
            let copied = bar.withUnsafeBytes { source -> OSStatus in
                guard let address = source.baseAddress else { return -1 }
                return CMBlockBufferReplaceDataBytes(with: address, blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes)
            }
            guard copied == noErr else { return nil }
            var result: CMSampleBuffer?
            CMAudioSampleBufferCreateReadyWithPacketDescriptions(
                allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: bar.count,
                presentationTimeStamp: CMTime(value: CMTimeValue(samples), timescale: CMTimeScale(RecapMusic.rate)),
                packetDescriptions: nil, sampleBufferOut: &result
            )
            return result
        }
    }

    /// Scene del video nel tempo: tiene in memoria solo quella sullo schermo e quella che se ne va.
    private struct Film {
        let request: RecapRequest
        private let artist = RecapArtist(width: RecapEncoder.width, height: RecapEncoder.height)
        private var index = -1
        private var start = 0.0
        private var next = 0.0
        private var current: RecapArtist.Layers?
        private var previous: RecapArtist.Layers?

        init(request: RecapRequest) { self.request = request }

        mutating func draw(at time: Double, in buffer: CVPixelBuffer) throws {
            while index < request.scenes.count - 1, time >= next {
                index += 1
                start = next
                next = start + Double(request.scenes[index].milliseconds) / 1000
                previous = current
                current = layers(request.scenes[index])
            }
            CVPixelBufferLockBaseAddress(buffer, [])
            defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
            guard let context = CGContext(
                data: CVPixelBufferGetBaseAddress(buffer), width: RecapEncoder.width, height: RecapEncoder.height, bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: RecapArtist.colors,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            ), let current else { throw Failure() }
            let elapsed = time - start
            let alpha = index == 0 ? 1 : min(1, elapsed / RecapEncoder.fade)
            if alpha < 1, let previous {
                let duration = Double(request.scenes[index - 1].milliseconds) / 1000
                paint(previous, in: context, elapsed: duration + elapsed, duration: duration, zoomIn: index % 2 == 1, alpha: 1)
            } else {
                self.previous = nil
            }
            paint(current, in: context, elapsed: elapsed, duration: next - start, zoomIn: index % 2 == 0, alpha: alpha)
        }

        private func paint(_ layers: RecapArtist.Layers, in context: CGContext, elapsed: Double, duration: Double, zoomIn: Bool, alpha: Double) {
            let full = CGRect(x: 0, y: 0, width: RecapEncoder.width, height: RecapEncoder.height)
            context.saveGState()
            context.setAlpha(alpha)
            context.interpolationQuality = .low
            context.draw(layers.base, in: full)
            if let photo = layers.photo {
                let part = min(1, elapsed / (duration + RecapEncoder.fade))
                let scale = request.still ? 1 : 1 + RecapEncoder.zoom * (zoomIn ? part : 1 - part)
                let fit = min(full.width / CGFloat(photo.width), full.height / CGFloat(photo.height)) * scale
                let size = CGSize(width: CGFloat(photo.width) * fit, height: CGFloat(photo.height) * fit)
                context.draw(photo, in: CGRect(x: full.midX - size.width / 2, y: full.midY - size.height / 2, width: size.width, height: size.height))
            }
            if let overlay = layers.overlay { context.draw(overlay.image, in: overlay.frame) }
            context.restoreGState()
        }

        private func photo(_ id: String) -> CGImage? { request.read(id).flatMap(RecapArtist.decode) }

        private func layers(_ scene: RecapPlan.Scene) -> RecapArtist.Layers? {
            switch scene {
            case .title:
                let first = request.scenes.lazy.compactMap { scene -> String? in
                    if case let .picture(photo) = scene { return photo.id } else { return nil }
                }.first
                return artist.title(photo: first.flatMap(photo), title: request.title, subtitle: request.subtitle)
            case let .picture(shot):
                // Foto rovinata: al suo posto il titolo, il video va avanti.
                guard let image = photo(shot.id) else { return artist.title(photo: nil, title: request.title, subtitle: request.subtitle) }
                return artist.picture(image, sender: shot.sender, votes: shot.reactions)
            case let .dedication(quote):
                return artist.dedication(quote.text, name: quote.name)
            case let .thanks(names):
                return artist.thanks(request.thanks, names: names, numbers: request.numbers)
            }
        }
    }
}

/// Disegna le immagini delle scene del video ricordo: titolo, foto con il nome, dediche e
/// ringraziamenti. Testo con Core Text, che funziona uguale su Apple TV e Mac e fuori dal thread principale.
struct RecapArtist {
    /// `base` riempie il fotogramma, `photo` si adatta e si avvicina piano, `overlay` sta sopra.
    struct Layers {
        let base: CGImage
        var photo: CGImage?
        var overlay: (image: CGImage, frame: CGRect)?
    }

    static let colors = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    let width: CGFloat
    let height: CGFloat
    /// Le misure sono pensate per 720 righe.
    private let unit: CGFloat
    private static let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    private static let soft = CGColor(srgbRed: 0.89, green: 0.9, blue: 0.93, alpha: 1)
    private static let minText: CGFloat = 22

    init(width: Int, height: Int) {
        self.width = CGFloat(width)
        self.height = CGFloat(height)
        unit = CGFloat(height) / 720
    }

    /// La foto dritta e ridotta alla misura del video.
    static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: RecapEncoder.width,
        ] as CFDictionary)
    }

    /// Titolo della festa e data, su una foto sfocata.
    func title(photo: CGImage?, title: String, subtitle: String) -> Layers? {
        canvas { context in
            backdrop(photo, dim: 0.55, in: context)
            let heading = fitted(title, size: 84, maxWidth: width * 0.84, maxHeight: height * 0.5)
            let small = Block(subtitle, size: 34 * unit, bold: false, color: Self.soft, maxWidth: width * 0.84)
            stack([heading, small], gap: 26 * unit, in: context)
        }
    }

    /// Foto intera sulla stessa foto sfocata; in basso chi l'ha mandata e i cuori ricevuti.
    func picture(_ photo: CGImage, sender: String?, votes: Int) -> Layers? {
        guard var layers = canvas({ backdrop(photo, dim: 0.45, in: $0) }) else { return nil }
        layers.photo = photo
        let name = sender?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let label = [name.isEmpty ? nil : name, votes > 0 ? "❤️ \(votes)" : nil].compactMap { $0 }.joined(separator: "   ")
        guard !label.isEmpty else { return layers }
        let text = Block(label, size: 32 * unit, bold: false, color: Self.white, maxWidth: width * 0.7)
        let size = CGSize(width: (text.size.width + 48 * unit).rounded(.up), height: (text.size.height + 24 * unit).rounded(.up))
        guard let context = Self.context(size) else { return layers }
        let box = CGRect(origin: .zero, size: size)
        context.setFillColor(CGColor(srgbRed: 0.05, green: 0.06, blue: 0.07, alpha: 0.7))
        context.addPath(CGPath(roundedRect: box, cornerWidth: size.height / 2, cornerHeight: size.height / 2, transform: nil))
        context.fillPath()
        text.draw(in: context, origin: CGPoint(x: 24 * unit, y: 12 * unit))
        if let image = context.makeImage() {
            layers.overlay = (image, CGRect(origin: CGPoint(x: 40 * unit, y: 40 * unit), size: size))
        }
        return layers
    }

    func dedication(_ text: String, name: String?) -> Layers? {
        canvas { context in
            gradient(in: context)
            var blocks = [fitted("“\(text)”", size: 60, maxWidth: width * 0.8, maxHeight: height * 0.6)]
            if let name = name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                blocks.append(Block(name, size: 36 * unit, bold: false, color: Self.white, maxWidth: width * 0.8))
            }
            stack(blocks, gap: 30 * unit, in: context)
        }
    }

    func thanks(_ title: String, names: [String], numbers: String) -> Layers? {
        canvas { context in
            gradient(in: context)
            var blocks = [fitted(title, size: 72, maxWidth: width * 0.84, maxHeight: height * 0.25)]
            if !names.isEmpty {
                blocks.append(fitted(names.joined(separator: "  ·  "), size: 38, bold: false, maxWidth: width * 0.8, maxHeight: height * 0.42))
            }
            blocks.append(Block(numbers, size: 30 * unit, bold: false, color: Self.soft, maxWidth: width * 0.84))
            stack(blocks, gap: 30 * unit, in: context)
        }
    }

    // MARK: - Disegno

    private static func context(_ size: CGSize) -> CGContext? {
        CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: colors,
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    }

    private func canvas(_ draw: (CGContext) -> Void) -> Layers? {
        guard let context = Self.context(CGSize(width: width, height: height)) else { return nil }
        draw(context)
        return context.makeImage().map { Layers(base: $0) }
    }

    /// La foto ingrandita a tutto fotogramma e molto sfocata (rimpicciolita e riallargata), scurita di `dim`.
    private func backdrop(_ photo: CGImage?, dim: CGFloat, in context: CGContext) {
        let small = CGSize(width: 48, height: (48 * height / width).rounded())
        guard let photo, let tiny = Self.context(small) else { return gradient(in: context) }
        let scale = max(small.width / CGFloat(photo.width), small.height / CGFloat(photo.height))
        let size = CGSize(width: CGFloat(photo.width) * scale, height: CGFloat(photo.height) * scale)
        tiny.interpolationQuality = .high
        tiny.draw(photo, in: CGRect(x: (small.width - size.width) / 2, y: (small.height - size.height) / 2, width: size.width, height: size.height))
        guard var blurred = tiny.makeImage() else { return gradient(in: context) }
        // Un raddoppio alla volta: in un colpo solo si vedrebbero i quadretti dell'immagine piccola.
        for step in [2, 4, 8] {
            let larger = CGSize(width: small.width * CGFloat(step), height: small.height * CGFloat(step))
            guard let canvas = Self.context(larger) else { break }
            canvas.interpolationQuality = .medium
            canvas.draw(blurred, in: CGRect(origin: .zero, size: larger))
            blurred = canvas.makeImage() ?? blurred
        }
        let full = CGRect(x: 0, y: 0, width: width, height: height)
        context.interpolationQuality = .high
        context.draw(blurred, in: full)
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: dim))
        context.fill(full)
    }

    /// Sfondo con i colori dell'app, scuro abbastanza per il testo bianco.
    private func gradient(in context: CGContext) {
        let stops = [
            CGColor(srgbRed: 0.54, green: 0.21, blue: 0.14, alpha: 1),
            CGColor(srgbRed: 0.48, green: 0.14, blue: 0.31, alpha: 1),
            CGColor(srgbRed: 0.24, green: 0.17, blue: 0.47, alpha: 1),
        ]
        guard let gradient = CGGradient(colorsSpace: Self.colors, colors: stops as CFArray, locations: [0, 0.5, 1]) else { return }
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: height), end: CGPoint(x: width, y: 0), options: [])
    }

    /// Blocchi di testo uno sotto l'altro, al centro del fotogramma.
    private func stack(_ blocks: [Block], gap: CGFloat, in context: CGContext) {
        let total = blocks.reduce(0) { $0 + $1.size.height } + gap * CGFloat(blocks.count - 1)
        var top = (height + total) / 2
        for block in blocks {
            block.draw(in: context, origin: CGPoint(x: (width - block.size.width) / 2, y: top - block.size.height))
            top -= block.size.height + gap
        }
    }

    /// Testo nella misura più grande che sta nello spazio.
    private func fitted(_ text: String, size: CGFloat, bold: Bool = true, maxWidth: CGFloat, maxHeight: CGFloat) -> Block {
        var current = size
        while true {
            let block = Block(text, size: current * unit, bold: bold, color: Self.white, maxWidth: maxWidth, maxHeight: maxHeight)
            if block.fits || current <= Self.minText { return block }
            current *= 0.9
        }
    }

    /// Testo centrato, già misurato.
    private struct Block {
        let size: CGSize
        let fits: Bool
        private let framesetter: CTFramesetter

        init(_ text: String, size fontSize: CGFloat, bold: Bool, color: CGColor, maxWidth: CGFloat, maxHeight: CGFloat = .greatestFiniteMagnitude) {
            let font = CTFontCreateUIFontForLanguage(bold ? .emphasizedSystem : .system, fontSize, nil)
                ?? CTFontCreateWithName("Helvetica-Bold" as CFString, fontSize, nil)
            var alignment = CTTextAlignment.center
            let paragraph = withUnsafePointer(to: &alignment) { pointer in
                CTParagraphStyleCreate([CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: pointer)], 1)
            }
            let attributed = NSAttributedString(string: text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
                NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraph,
            ])
            framesetter = CTFramesetterCreateWithAttributedString(attributed as CFAttributedString)
            let wanted = CTFramesetterSuggestFrameSizeWithConstraints(
                framesetter, CFRange(location: 0, length: 0), nil, CGSize(width: maxWidth, height: .greatestFiniteMagnitude), nil
            )
            fits = wanted.height <= maxHeight
            // Un punto in più: con la misura esatta Core Text a volte va a capo lo stesso.
            size = CGSize(width: min(maxWidth, wanted.width.rounded(.up) + 2), height: min(maxHeight, wanted.height.rounded(.up) + 2))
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
