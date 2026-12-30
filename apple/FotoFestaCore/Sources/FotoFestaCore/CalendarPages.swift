import Foundation

/// Pagina per preparare le caselle dal telefono (`shared/assets/guest/calendar.html`), aperta solo mentre
/// se ne vede il QR. Gli stessi percorsi di `CalendarPageServer.kt`:
/// - `GET /?k=KEY`: la pagina;
/// - `GET /state?k=KEY`: nome e caselle, con numero, giorno, dedica e se la foto è stata scelta. Delle
///   sorprese dice solo che sono sorprese;
/// - `GET /photo?k=KEY&n=3`: la foto scelta per una casella;
/// - `POST /media?k=KEY&n=3&kind=photo|video&id=…&at=…&total=…`: un pezzo del file, al massimo
///   `chunkBytes`; con l'ultimo il file va nella casella;
/// - `POST /note?k=KEY&n=3`: la dedica, come testo; vuota la toglie;
/// - `POST /clear?k=KEY&n=3`: la casella torna una sorpresa.
///
/// Le caselle già aperte non si cambiano più.
public final class CalendarPages: @unchecked Sendable {
    public static let chunkBytes = 1024 * 1024
    private static let maxUploads = 3
    private static let expiredPage = """
    <!doctype html><html><head><meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1"><meta name="color-scheme" content="light dark"><title>FotoFesta</title></head>
    <body style="font:17px/1.5 system-ui,-apple-system,sans-serif;margin:32px 20px;background:Canvas;color:CanvasText">
    <h1 style="font-size:1.4rem">FotoFesta</h1>
    <p>Questa pagina è chiusa: inquadra di nuovo il QR sulla TV.</p>
    <p>This page is closed: scan the QR code on the TV again.</p>
    </body></html>
    """

    private struct Upload {
        let id: String
        let number: Int
        let video: Bool
        let total: Int
        let file: URL
        var received = 0
    }

    private let key: String
    private let page: @Sendable () -> String
    private let title: @Sendable () -> String
    private let store: CalendarStore
    private let maxSide: Int
    private let poster: @Sendable (URL) -> URL?
    /// Usati solo sulla coda del server, una richiesta per volta.
    private var uploads: [Upload] = []
    private var server: PhonePageServer!

    /// - Parameters:
    ///   - maxSide: lato lungo a cui il telefono riduce le foto.
    ///   - poster: fotogramma di un video appena arrivato, per la griglia; nil se non si può.
    public init(
        key: String, store: CalendarStore, maxSide: Int,
        page: @escaping @Sendable () -> String, title: @escaping @Sendable () -> String,
        poster: @escaping @Sendable (URL) -> URL? = { _ in nil }
    ) {
        self.key = key
        self.store = store
        self.maxSide = maxSide
        self.page = page
        self.title = title
        self.poster = poster
        server = PhonePageServer(maxBodyBytes: Self.chunkBytes, expiredPage: Self.expiredPage) { [weak self] request, body in
            self?.respond(request, body) ?? .html(403, CalendarPages.expiredPage)
        }
    }

    /// Avvia la pagina su `host` e restituisce il suo indirizzo, da mettere nel QR.
    public func start(host: String) async throws -> String {
        let port = try await server.start(host: host)
        return "http://\(GuestUploadServer.hostHeader(host: host, port: port))/?k=\(key)"
    }

    /// Dopo il ritorno nessuna richiesta arriva più: i pezzi di file rimasti a metà si possono togliere.
    public func stop() {
        server.stop()
        for upload in uploads { try? FileManager.default.removeItem(at: upload.file) }
        uploads = []
    }

    private func respond(_ request: GuestHTTPRequest, _ body: Data) -> GuestHTTPResponse {
        guard let candidate = request.query["k"], candidate.utf8.count == key.utf8.count,
              zip(candidate.utf8, key.utf8).reduce(0, { $0 | ($1.0 ^ $1.1) }) == 0 else {
            return request.path == "/" ? .html(403, Self.expiredPage) : failure(403, "key")
        }
        if request.path == "/", request.method == "GET" { return .html(200, page()) }
        guard let calendar = store.calendar else { return failure(410, "gone") }
        if request.path == "/state", request.method == "GET" { return state(calendar) }
        guard let number = request.query["n"].flatMap({ Int($0) }), let box = calendar.box(number) else { return failure(404, "box") }
        if request.path == "/photo", request.method == "GET" {
            guard box.chosen, let media = box.media, let file = store.picture(media), let data = try? Data(contentsOf: file) else { return failure(404, "photo") }
            return GuestHTTPResponse(status: 200, contentType: "image/jpeg", body: data)
        }
        guard request.method == "POST" else { return failure(405, "method") }
        // Una casella già aperta non cambia più: quello che c'era si è già visto.
        guard !box.opened else { return failure(409, "opened") }
        switch request.path {
        case "/media":
            return media(number, request.query, body)
        case "/note":
            store.setNote(number, String(decoding: body, as: UTF8.self))
            return .json(200, #"{"status":"ok"}"#)
        case "/clear":
            store.empty(number)
            return .json(200, #"{"status":"ok"}"#)
        default:
            return failure(404, "path")
        }
    }

    private func state(_ calendar: SurpriseCalendar) -> GuestHTTPResponse {
        let boxes: [[String: Any]] = calendar.boxes.map { box in
            // Le sorprese restano tali anche per chi prepara: qui non si dice se c'è una foto o un video.
            let kind = !box.chosen || box.media == nil ? "surprise" : box.media?.video == true ? "video" : "photo"
            return [
                "n": box.number, "day": calendar.day(of: box.number).iso, "kind": kind, "note": box.note ?? "", "opened": box.opened,
                "picture": box.chosen && box.media.flatMap(store.picture) != nil,
            ]
        }
        let object: [String: Any] = [
            "title": title(), "maxSide": maxSide, "maxVideoBytes": CalendarStore.maxVideoBytes, "chunk": Self.chunkBytes, "boxes": boxes,
        ]
        let data = (try? JSONSerialization.data(withJSONObject: object)) ?? Data("{}".utf8)
        return .json(200, String(decoding: data, as: UTF8.self))
    }

    private func media(_ number: Int, _ query: [String: String], _ bytes: Data) -> GuestHTTPResponse {
        let video = query["kind"] == "video"
        guard let total = query["total"].flatMap({ Int($0) }), let at = query["at"].flatMap({ Int($0) }),
              let id = query["id"], (8...64).contains(id.count), id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return failure(400, "query") }
        guard total > 0, total <= (video ? CalendarStore.maxVideoBytes : CalendarStore.maxPhotoBytes) else { return failure(413, "size") }
        if at == 0 {
            forget(id)
            guard total <= store.room() else { return failure(507, "full") }
            guard video ? GuestVideoStore.looksLikeVideo(bytes) : GuestImageFormat.sniff(bytes) != nil else { return failure(415, "format") }
            // Un telefono che si ferma a metà lascia il suo pezzo: resta solo per qualche altro invio.
            while uploads.count >= Self.maxUploads { forget(uploads[0].id) }
            let file = store.newFile(video: video)
            guard FileManager.default.createFile(atPath: file.path, contents: nil) else { return failure(507, "full") }
            uploads.append(Upload(id: id, number: number, video: video, total: total, file: file))
        }
        guard let index = uploads.firstIndex(where: { $0.id == id }),
              uploads[index].number == number, uploads[index].video == video, uploads[index].total == total else { return failure(409, "restart") }
        let received = uploads[index].received
        // Un pezzo ripetuto (risposta persa) non si scrive due volte.
        if at > 0, at + bytes.count <= received { return progress(received) }
        guard at == received, received + bytes.count <= total else { return failure(409, "restart") }
        do {
            let handle = try FileHandle(forWritingTo: uploads[index].file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: bytes)
        } catch {
            forget(id)
            return failure(507, "full")
        }
        uploads[index].received += bytes.count
        guard uploads[index].received == total else { return progress(uploads[index].received) }
        let done = uploads.remove(at: index)
        guard store.put(number, file: done.file, video: video, origin: nil, chosen: true, poster: video ? poster(done.file) : nil) else { return failure(507, "full") }
        return .json(200, #"{"status":"ok"}"#)
    }

    private func forget(_ id: String) {
        guard let index = uploads.firstIndex(where: { $0.id == id }) else { return }
        try? FileManager.default.removeItem(at: uploads.remove(at: index).file)
    }

    private func progress(_ received: Int) -> GuestHTTPResponse { .json(200, #"{"status":"more","at":\#(received)}"#) }
    private func failure(_ status: Int, _ error: String) -> GuestHTTPResponse { .json(status, #"{"error":"\#(error)"}"#) }
}
