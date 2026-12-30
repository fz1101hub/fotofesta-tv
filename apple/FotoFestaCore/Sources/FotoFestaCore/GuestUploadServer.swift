import Foundation
import Network

/// Richiesta HTTP letta dal server degli invitati.
public struct GuestHTTPRequest: Equatable, Sendable {
    public let method: String
    public let path: String
    public let query: [String: String]
    /// Nomi in minuscolo.
    public let headers: [String: String]
}

/// Errore HTTP con il codice da restituire al telefono.
public struct GuestHTTPError: Error, Equatable, Sendable {
    public let status: Int
    public let code: String
    public var retryAfter: Int?

    public init(status: Int, code: String, retryAfter: Int? = nil) {
        self.status = status
        self.code = code
        self.retryAfter = retryAfter
    }
}

/// Piccolo server HTTP sulla rete di casa: dà agli invitati la pagina per mandare le foto e le
/// riceve. Le foto non passano da internet: vanno dal telefono alla TV attraverso il router.
///
/// Solo chi ha inquadrato il QR conosce `key`, richiesta sia per aprire la pagina sia per inviare.
/// Ogni richiesta usa una connessione propria, con limiti su intestazioni, dimensione e tempi totali
/// (non solo tra un pacchetto e l'altro: una connessione lentissima non resta aperta), un massimo di
/// connessioni e di invii al minuto per telefono e un tetto ai byte in arrivo contemporaneamente.
/// Tutto avviene su una sola coda seriale. Se il server si ferma da solo (ad esempio quando la rete
/// cade) viene chiamato `onFailure`.
public final class GuestUploadServer: @unchecked Sendable {
    public enum UploadResult: Sendable {
        case shown, pending, full, tooManyPending, unsupported
        /// Il telefono ha finito i suoi scatti (una foto a testa, rullino usa e getta).
        case limit
        /// Tre minuti senza telefoni: la foto aspetta.
        case quiet
    }

    /// Esito di un invio con l'identificativo della foto o del video salvato (per la ricevuta).
    public struct Upload: Equatable, Sendable {
        public let result: UploadResult
        public let photoID: String?

        public init(_ result: UploadResult, photoID: String? = nil) {
            self.result = result
            self.photoID = photoID
        }
    }

    public static let maxUploadBytes = 12 * 1024 * 1024
    /// Video brevi degli invitati: al massimo 60 MB, due alla volta.
    public static let maxVideoBytes = 60 * 1024 * 1024
    /// Durata massima dei video, controllata dalla pagina.
    public static let videoSeconds = 30
    static let maxHeaderBytes = 16 * 1024
    static let maxConnections = 16
    static let maxConnectionsPerClient = 3
    static let maxInFlightBytes = 24 * 1024 * 1024

    private let key: String
    private let maxUploadBytes: Int
    private let headerDeadline: TimeInterval
    private let bodyDeadline: TimeInterval
    private let maxUploadsPerMinute: Int
    private let page: @Sendable () -> String
    /// Foto ricevuta, con il nome di chi la manda e l'identificativo del suo telefono.
    private let onPhoto: @Sendable (Data, String?, String?) -> UploadResult
    /// Come `onPhoto`, ma con l'identificativo della foto salvata: il telefono riceve la ricevuta.
    private let onUpload: (@Sendable (Data, String?, String?) -> Upload)?
    /// Pagine dell'ingresso e della parete, album, video, muro di telefoni, preparazione della festa.
    private let extras: PartyExtras?
    /// Chiamato sulla coda del server: non deve chiamare `start()` o `stop()` direttamente.
    private let onFailure: @Sendable () -> Void
    /// Gioco con i telefoni: domanda in corso (GET /game) e risposte (POST /game/answer).
    private let game: PhoneGame?
    /// Reazioni e dediche (GET /party con lo stato per la pagina, POST /party/action).
    private let hub: PartyHub?
    /// Regia dal telefono con il PIN (/party/host...).
    private let host: HostRemote?
    /// Foto in attesa di approvazione, per le miniature della pagina di regia.
    private let hostPhoto: @Sendable (String) -> Data?
    /// Giochi con i telefoni oltre ai quiz: disegni, frasi, missioni, caccia al QR, luci.
    private let play: PartyPlay?
    /// Risposte dei telefoni: poche decine di byte, con margine per nomi lunghi.
    static let maxAnswerBytes = 1_024
    /// Reazioni, dediche e disegni dei giochi: al massimo `PartyPlay.maxDrawingLength` caratteri, che nel
    /// modulo diventano fino a tre volte tanti (ogni virgola e punto e virgola è "%2C", "%3B").
    static let maxActionBytes = 64 * 1_024
    /// Dediche e canzoni al minuto dallo stesso indirizzo: cambiando nome non se ne mandano di più.
    static let maxTextsPerMinute = 60
    /// Video in arrivo insieme: stanno in memoria finché non arrivano interi.
    static let maxVideoUploads = 2
    static let videoDeadline: TimeInterval = 240
    static let maxActionsPerMinute = 150
    private let queue = DispatchQueue(label: "it.fotofesta.guest-upload")

    // Usati solo sulla coda `queue`.
    private var listener: NWListener?
    private var stopping = false
    private var connections: [ObjectIdentifier: GuestConnection] = [:]
    private var expectedHost = ""
    private var perClient: [String: Int] = [:]
    private var recentUploads: [String: [Date]] = [:]
    private var recentActions: [String: [Date]] = [:]
    private var recentTexts: [String: [Date]] = [:]
    private var inFlightBytes = 0
    private var videosInFlight = 0
    /// Album da scaricare, preparato una volta sola per i telefoni che lo chiedono insieme.
    private let albums = AlbumShare()
    /// Invii già ricevuti, per non salvare due volte una foto se il telefono ripete l'invio.
    private var handledUploads: [String: GuestHTTPResponse] = [:]
    private var handledOrder: [String] = []

    public init(
        key: String,
        maxUploadBytes: Int = GuestUploadServer.maxUploadBytes,
        headerDeadline: TimeInterval = 15,
        bodyDeadline: TimeInterval = 120,
        maxUploadsPerMinute: Int = 60,
        page: @escaping @Sendable () -> String,
        onPhoto: @escaping @Sendable (Data, String?, String?) -> UploadResult = { _, _, _ in .unsupported },
        onFailure: @escaping @Sendable () -> Void = {},
        game: PhoneGame? = nil,
        hub: PartyHub? = nil,
        host: HostRemote? = nil,
        hostPhoto: @escaping @Sendable (String) -> Data? = { _ in nil },
        play: PartyPlay? = nil,
        onUpload: (@Sendable (Data, String?, String?) -> Upload)? = nil,
        extras: PartyExtras? = nil
    ) {
        self.key = key
        self.maxUploadBytes = maxUploadBytes
        self.headerDeadline = headerDeadline
        self.bodyDeadline = bodyDeadline
        self.maxUploadsPerMinute = maxUploadsPerMinute
        self.page = page
        self.onPhoto = onPhoto
        self.onFailure = onFailure
        self.game = game
        self.hub = hub
        self.host = host
        self.hostPhoto = hostPhoto
        self.play = play
        self.onUpload = onUpload
        self.extras = extras
    }

    /// Avvia il server, preferibilmente sulla porta `preferredPort` (così il QR resta uguale tra un
    /// avvio e l'altro), altrimenti su una porta libera. `host` è l'indirizzo scritto nel QR: le
    /// richieste con un'intestazione Host diversa vengono rifiutate. Restituisce la porta usata.
    public func start(host: String, preferredPort: UInt16) async throws -> UInt16 {
        stop()
        do {
            return try await listen(host: host, port: NWEndpoint.Port(rawValue: preferredPort) ?? .any)
        } catch {
            return try await listen(host: host, port: .any)
        }
    }

    /// Ferma il server. Tutto avviene sulla coda del server, quindi dopo il ritorno nessuna foto viene
    /// più consegnata a `onPhoto`.
    public func stop() {
        queue.sync {
            stopping = true
            listener?.cancel()
            listener = nil
            for connection in connections.values { connection.close() }
            connections = [:]
        }
    }

    private func listen(host: String, port: NWEndpoint.Port) async throws -> UInt16 {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        let listener = try NWListener(using: parameters, on: port)
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        // Lo stato cambia sempre sulla coda del server: basta un indicatore senza lock, e il
        // listener attivo si registra qui, prima che possa arrivare qualunque connessione.
        let resumed = OnceFlag()
        return try await withCheckedThrowingContinuation { continuation in
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                switch state {
                case .ready:
                    guard resumed.claim() else { return }
                    let port = listener?.port?.rawValue ?? 0
                    if let self, let listener {
                        self.stopping = false
                        self.listener = listener
                        self.expectedHost = GuestUploadServer.hostHeader(host: host, port: port)
                    }
                    continuation.resume(returning: port)
                case let .failed(error), let .waiting(error):
                    // Senza rete il listener aspetterebbe all'infinito: meglio un errore subito.
                    listener?.cancel()
                    if resumed.claim() {
                        continuation.resume(throwing: error)
                    } else {
                        // Fermato dopo l'avvio (ad esempio la rete è caduta): chi l'ha avviato lo riavvia.
                        self?.listenerStopped(listener)
                    }
                case .cancelled:
                    if resumed.claim() {
                        continuation.resume(throwing: CancellationError())
                    } else {
                        self?.listenerStopped(listener)
                    }
                default:
                    break
                }
            }
            listener.start(queue: queue)
        }
    }

    /// Chiamato sulla coda del server quando un listener si ferma da solo dopo l'avvio. Conta solo
    /// quello attivo: un tentativo precedente sulla porta preferita non deve fermare quello nuovo.
    private func listenerStopped(_ stopped: NWListener?) {
        guard !stopping, let stopped, stopped === listener else { return }
        listener = nil
        onFailure()
    }

    /// Chiamato sulla coda del server.
    private func accept(_ connection: NWConnection) {
        // Connessione arrivata mentre il server si fermava: dopo stop() nessuna foto deve arrivare.
        guard !stopping, listener != nil else {
            connection.cancel()
            return
        }
        let client = Self.clientKey(connection.endpoint)
        guard connections.count < Self.maxConnections, (perClient[client] ?? 0) < Self.maxConnectionsPerClient else {
            // Troppe richieste insieme: risposta breve senza leggere la richiesta, il telefono riproverà.
            let busy = GuestHTTPResponse.json(503, #"{"error":"busy"}"#, retryAfter: 5)
            connection.start(queue: queue)
            connection.send(content: busy.serialized, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in
                connection.cancel()
            })
            return
        }
        perClient[client, default: 0] += 1
        let handler = GuestConnection(connection: connection, server: self, client: client, headerDeadline: headerDeadline, bodyDeadline: bodyDeadline)
        let id = ObjectIdentifier(handler)
        connections[id] = handler
        handler.onClose = { [weak self] in
            guard let self else { return }
            self.connections[id] = nil
            let remaining = (self.perClient[client] ?? 1) - 1
            self.perClient[client] = remaining > 0 ? remaining : nil
        }
        handler.start(on: queue)
    }

    /// Controlli da fare appena arrivano le intestazioni: un upload rifiutato non viene letto.
    /// Restituisce quanti byte di corpo attendere, oppure una risposta già pronta (invio ripetuto).
    /// Chiamato sulla coda del server.
    func prepare(_ request: GuestHTTPRequest, client: String) throws -> (bodyLength: Int, cached: GuestHTTPResponse?) {
        try checkHost(request)
        if request.path == "/game/answer" { return (try answerLength(request), nil) }
        if request.path == "/party/host/login" || (request.path == "/party/host" && request.method == "POST") {
            return (try answerLength(request, limit: Self.maxActionBytes), nil)
        }
        if request.path == "/photos/delete" {
            let length = try answerLength(request, limit: Self.maxActionBytes)
            guard allow(&recentActions, client: client, limit: Self.maxActionsPerMinute) else {
                throw GuestHTTPError(status: 429, code: "rate", retryAfter: 5)
            }
            return (length, nil)
        }
        if request.path == "/party/host/upload" {
            guard request.method == "POST" else { throw GuestHTTPError(status: 405, code: "method") }
            guard keyMatches(request.headers["x-fotofesta-key"]) else { throw GuestHTTPError(status: 401, code: "key") }
            guard let host, host.isHost(request.headers["x-fotofesta-host"]) else { throw GuestHTTPError(status: 401, code: "host") }
            guard let text = request.headers["content-length"], let length = Int(text.trimmingCharacters(in: .whitespaces)) else {
                throw GuestHTTPError(status: 411, code: "length")
            }
            guard length > 0 else { throw GuestHTTPError(status: 400, code: "empty") }
            guard length <= Self.maxHostImageBytes else { throw GuestHTTPError(status: 413, code: "too_large") }
            return (length, nil)
        }
        if request.path == "/videos" {
            guard request.method == "POST" else { throw GuestHTTPError(status: 405, code: "method") }
            guard keyMatches(request.headers["x-fotofesta-key"]) else { throw GuestHTTPError(status: 401, code: "key") }
            guard extras != nil else { throw GuestHTTPError(status: 404, code: "not_found") }
            if request.headers["transfer-encoding"] != nil { throw GuestHTTPError(status: 411, code: "length") }
            guard let text = request.headers["content-length"], let length = Int(text.trimmingCharacters(in: .whitespaces)) else {
                throw GuestHTTPError(status: 411, code: "length")
            }
            guard length > 0 else { throw GuestHTTPError(status: 400, code: "empty") }
            guard length <= Self.maxVideoBytes else { throw GuestHTTPError(status: 413, code: "too_large") }
            if let id = Self.uploadID(request), let cached = handledUploads[id] { return (length, cached) }
            guard allowUpload(client) else { throw GuestHTTPError(status: 429, code: "rate", retryAfter: 10) }
            guard videosInFlight < Self.maxVideoUploads else { throw GuestHTTPError(status: 503, code: "busy", retryAfter: 10) }
            videosInFlight += 1
            return (length, nil)
        }
        if request.path == "/party/action" {
            let length = try answerLength(request, limit: Self.maxActionBytes)
            // Il limite per telefono di PartyHub si aggira cambiando identificativo: qui conta l'indirizzo.
            guard allow(&recentActions, client: client, limit: Self.maxActionsPerMinute) else {
                throw GuestHTTPError(status: 429, code: "rate", retryAfter: 5)
            }
            return (length, nil)
        }
        guard request.path == "/photos" else { return (0, nil) }
        guard request.method == "POST" else { throw GuestHTTPError(status: 405, code: "method") }
        guard keyMatches(request.headers["x-fotofesta-key"]) else { throw GuestHTTPError(status: 401, code: "key") }
        if request.headers["transfer-encoding"] != nil { throw GuestHTTPError(status: 411, code: "length") }
        guard let lengthText = request.headers["content-length"], let length = Int(lengthText.trimmingCharacters(in: .whitespaces)) else {
            throw GuestHTTPError(status: 411, code: "length")
        }
        guard length > 0 else { throw GuestHTTPError(status: 400, code: "empty") }
        guard length <= maxUploadBytes else { throw GuestHTTPError(status: 413, code: "too_large") }
        if let id = Self.uploadID(request), let cached = handledUploads[id] { return (length, cached) }
        guard allowUpload(client) else { throw GuestHTTPError(status: 429, code: "rate", retryAfter: 10) }
        guard inFlightBytes + length <= Self.maxInFlightBytes else { throw GuestHTTPError(status: 503, code: "busy", retryAfter: 5) }
        inFlightBytes += length
        return (length, nil)
    }

    /// Libera i byte riservati da `prepare` per un corpo che non arriverà (connessione chiusa).
    func releaseReserved(_ length: Int) {
        inFlightBytes = max(inFlightBytes - length, 0)
    }

    /// Il posto per il video riservato da `prepare` si libera (video arrivato o connessione chiusa).
    func releaseVideo() {
        videosInFlight = max(videosInFlight - 1, 0)
    }

    /// Risposta a una richiesta completa. `body` contiene il corpo già letto per intero; i byte
    /// riservati da `prepare` vengono liberati. Chiamato sulla coda del server.
    func respond(to request: GuestHTTPRequest, body: Data, client: String = "") -> GuestHTTPResponse {
        if request.path == "/photos" { releaseReserved(body.count) }
        if request.path == "/videos" { releaseVideo() }
        do {
            try checkHost(request)
            switch request.path {
            case "/":
                guard request.method == "GET" || request.method == "HEAD" else { throw GuestHTTPError(status: 405, code: "method") }
                guard keyMatches(request.query["k"]) else { return .html(403, Self.expiredPage) }
                return .html(200, page(), head: request.method == "HEAD")
            case "/videos":
                let response = try receiveVideo(request, body: body)
                if let id = Self.uploadID(request) { remember(id, response) }
                return response
            case "/photos/delete":
                // Chi ha mandato una foto la può togliere, con la ricevuta avuta all'invio.
                let form = try Self.parseForm(String(decoding: body, as: UTF8.self))
                guard let id = form["id"], (8...64).contains(id.count),
                      id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else {
                    throw GuestHTTPError(status: 400, code: "invalid")
                }
                guard GuestReceipt.matches(key: key, id: id, receipt: form["receipt"]) else { throw GuestHTTPError(status: 403, code: "receipt") }
                guard extras?.deleteByGuest(id) == true else { throw GuestHTTPError(status: 404, code: "not_found") }
                return .json(200, #"{"status":"deleted"}"#)
            case "/party/album.zip":
                // Le foto approvate della festa, da portare a casa: un archivio ZIP scritto al momento.
                guard request.method == "GET" || request.method == "HEAD" else { throw GuestHTTPError(status: 405, code: "method") }
                guard keyMatches(request.query["k"]) else { throw GuestHTTPError(status: 401, code: "key") }
                guard let entries = extras?.album() else { throw GuestHTTPError(status: 404, code: "not_found") }
                guard !entries.isEmpty else { throw GuestHTTPError(status: 404, code: "empty") }
                // Centinaia di foto si leggono in parecchi secondi: lo fa un'altra coda, e intanto la
                // festa continua a rispondere agli altri telefoni.
                return GuestHTTPResponse(status: 200, contentType: "application/zip", body: Data(),
                                         extraHeaders: [("Content-Disposition", #"attachment; filename="FotoFesta.zip""#)],
                                         head: request.method == "HEAD", album: entries)
            case "/recap":
                guard request.method == "GET" || request.method == "HEAD" else { throw GuestHTTPError(status: 405, code: "method") }
                guard let extras else { throw GuestHTTPError(status: 404, code: "not_found") }
                guard keyMatches(request.query["k"]) else { return .html(403, Self.expiredPage) }
                return .html(200, extras.recapPage(), head: request.method == "HEAD")
            case "/party/recap.mp4":
                // Il video ricordo: il lettore del telefono lo chiede a pezzi, "Scarica" tutto intero.
                return try sendFile(extras?.recapVideo(), type: "video/mp4", name: "FotoFesta.mp4", request: request)
            case "/book":
                guard request.method == "GET" || request.method == "HEAD" else { throw GuestHTTPError(status: 405, code: "method") }
                guard let extras else { throw GuestHTTPError(status: 404, code: "not_found") }
                guard keyMatches(request.query["k"]) else { return .html(403, Self.expiredPage) }
                return .html(200, extras.bookPage(), head: request.method == "HEAD")
            case "/party/book.pdf":
                return try sendFile(extras?.bookFile(), type: "application/pdf", name: "FotoFesta.pdf", request: request)
            case "/party/book.jpg":
                guard request.method == "GET" || request.method == "HEAD" else { throw GuestHTTPError(status: 405, code: "method") }
                guard keyMatches(request.query["k"]) else { throw GuestHTTPError(status: 401, code: "key") }
                guard let image = extras?.bookCover() else { throw GuestHTTPError(status: 404, code: "not_found") }
                return GuestHTTPResponse(status: 200, contentType: "image/jpeg", body: image, extraHeaders: [("Cache-Control", "no-store")], head: request.method == "HEAD")
            case "/souvenir":
                guard request.method == "GET" || request.method == "HEAD" else { throw GuestHTTPError(status: 405, code: "method") }
                guard let extras else { throw GuestHTTPError(status: 404, code: "not_found") }
                guard keyMatches(request.query["k"]) else { return .html(403, Self.expiredPage) }
                return .html(200, extras.souvenirPage(), head: request.method == "HEAD")
            case "/party/souvenir.jpg":
                // Il fumetto o la copertina che c'è adesso sullo schermo: ogni versione nuova prende il posto di quella di prima.
                guard request.method == "GET" || request.method == "HEAD" else { throw GuestHTTPError(status: 405, code: "method") }
                guard keyMatches(request.query["k"]) else { throw GuestHTTPError(status: 401, code: "key") }
                guard let image = extras?.souvenirImage() else { throw GuestHTTPError(status: 404, code: "not_found") }
                var headers = [("Cache-Control", "no-store")]
                if request.query["dl"] == "1" { headers.append(("Content-Disposition", #"attachment; filename="FotoFesta.jpg""#)) }
                return GuestHTTPResponse(status: 200, contentType: "image/jpeg", body: image, extraHeaders: headers, head: request.method == "HEAD")
            case "/door", "/wall":
                guard request.method == "GET" || request.method == "HEAD" else { throw GuestHTTPError(status: 405, code: "method") }
                guard let extras else { throw GuestHTTPError(status: 404, code: "not_found") }
                guard keyMatches(request.query["k"]) else { return .html(403, Self.expiredPage) }
                return .html(200, request.path == "/door" ? extras.doorPage() : extras.wallPage(),
                             head: request.method == "HEAD", policy: Self.mediaPagePolicy)
            case "/wall/state":
                // Per <img>, che non manda intestazioni: la chiave è nell'indirizzo, come nella pagina.
                guard request.method == "GET" else { throw GuestHTTPError(status: 405, code: "method") }
                guard let extras else { throw GuestHTTPError(status: 404, code: "not_found") }
                guard keyMatches(request.query["k"]) else { throw GuestHTTPError(status: 401, code: "key") }
                return .json(200, extras.wallState())
            case "/wall/photo":
                guard request.method == "GET" else { throw GuestHTTPError(status: 405, code: "method") }
                guard let extras else { throw GuestHTTPError(status: 404, code: "not_found") }
                guard keyMatches(request.query["k"]) else { throw GuestHTTPError(status: 401, code: "key") }
                guard let data = extras.wallPhoto(request.query["id"] ?? "") else { throw GuestHTTPError(status: 404, code: "not_found") }
                var response = GuestHTTPResponse(status: 200, contentType: Self.imageType(data), body: data)
                response.extraHeaders.append(("Cache-Control", "private, max-age=3600"))
                return response
            case "/party/qr.svg":
                guard request.method == "GET" else { throw GuestHTTPError(status: 405, code: "method") }
                guard keyMatches(request.query["k"]) else { throw GuestHTTPError(status: 401, code: "key") }
                let page = "http://\(expectedHost)/?k=\(key)"
                let target: String
                switch request.query["for"] {
                case "door": target = page + "&arrivo=1"
                case "wall": target = "http://\(expectedHost)/wall?k=\(key)"
                default: target = page
                }
                guard let svg = QRSVG.encode(target) else { throw GuestHTTPError(status: 404, code: "not_found") }
                return GuestHTTPResponse(status: 200, contentType: "image/svg+xml", body: Data(svg.utf8))
            case "/party/logo":
                guard request.method == "GET" else { throw GuestHTTPError(status: 405, code: "method") }
                guard keyMatches(request.query["k"]) else { throw GuestHTTPError(status: 401, code: "key") }
                guard let data = extras?.logo() else { throw GuestHTTPError(status: 404, code: "not_found") }
                var response = GuestHTTPResponse(status: 200, contentType: Self.imageType(data), body: data)
                response.extraHeaders.append(("Cache-Control", "private, max-age=60"))
                return response
            case "/party/host/upload":
                // Logo, sponsor e foto da piccoli scelti dalla regia sul telefono, già ridotti dalla pagina.
                let kind = request.query["kind"] ?? ""
                guard ["logo", "sponsor", "kid"].contains(kind) else { throw GuestHTTPError(status: 400, code: "invalid") }
                guard GuestImageFormat.sniff(body) != nil else { throw GuestHTTPError(status: 415, code: "unsupported") }
                guard extras?.hostUpload(kind: kind, data: body, name: request.query["name"]) == true else { throw GuestHTTPError(status: 507, code: "full") }
                return .json(200, #"{"status":"ok"}"#)
            case "/party/host/sponsor":
                guard request.method == "GET" else { throw GuestHTTPError(status: 405, code: "method") }
                guard keyMatches(request.headers["x-fotofesta-key"]) else { throw GuestHTTPError(status: 401, code: "key") }
                guard let host, host.isHost(request.headers["x-fotofesta-host"]) else { throw GuestHTTPError(status: 401, code: "host") }
                guard let data = extras?.sponsor(request.query["id"] ?? "") else { throw GuestHTTPError(status: 404, code: "not_found") }
                return GuestHTTPResponse(status: 200, contentType: Self.imageType(data), body: data)
            case "/game":
                guard request.method == "GET" else { throw GuestHTTPError(status: 405, code: "method") }
                guard keyMatches(request.headers["x-fotofesta-key"]) else { throw GuestHTTPError(status: 401, code: "key") }
                return .json(200, gameJSON(game?.current(), player: request.query["player"]))
            case "/game/answer":
                return try receiveAnswer(body)
            case "/party":
                guard request.method == "GET" else { throw GuestHTTPError(status: 405, code: "method") }
                guard keyMatches(request.headers["x-fotofesta-key"]) else { throw GuestHTTPError(status: 401, code: "key") }
                let features = hub?.featuresJSON() ?? #"{"reactions":false,"messages":false,"moderated":false}"#
                let player = request.query["player"]
                let party = hub?.partyJSON(player: player) ?? #"{"announcement":null,"director":null}"#
                let hostOn = host?.currentPIN() != nil
                let playJSON = play?.phoneJSON(player: player) ?? "null"
                let wall = extras?.phoneWallJSON(player: player) ?? "null"
                let setup = extras?.setupJSON() ?? "null"
                let theme = extras?.themeJSON() ?? "null"
                return .json(200, #"{"features":\#(features),"game":\#(gameJSON(game?.current(), player: player)),"party":\#(party),"host":\#(hostOn),"play":\#(playJSON),"disco":null,"phoneWall":\#(wall),"setup":\#(setup),"theme":\#(theme),"recap":\#(extras?.recapVideo() != nil),"souvenir":\#(extras?.souvenirImage() != nil),"book":\#(extras?.bookFile() != nil)}"#)
            case "/party/host/login":
                guard keyMatches(request.headers["x-fotofesta-key"]) else { throw GuestHTTPError(status: 401, code: "key") }
                guard let host else { throw GuestHTTPError(status: 404, code: "not_found") }
                let form = try Self.parseForm(String(decoding: body, as: UTF8.self))
                switch host.login(form["pin"], client: client) {
                case let .accepted(token): return .json(200, #"{"token":"\#(token)"}"#)
                case .wrong: throw GuestHTTPError(status: 403, code: "pin")
                case .rateLimited: throw GuestHTTPError(status: 429, code: "rate", retryAfter: 60)
                case .locked: throw GuestHTTPError(status: 423, code: "locked", retryAfter: 300)
                case .disabled: throw GuestHTTPError(status: 404, code: "not_found")
                }
            case "/party/host":
                guard keyMatches(request.headers["x-fotofesta-key"]) else { throw GuestHTTPError(status: 401, code: "key") }
                guard let host else { throw GuestHTTPError(status: 404, code: "not_found") }
                let token = request.headers["x-fotofesta-host"]
                switch request.method {
                case "GET":
                    guard host.isHost(token) else { throw GuestHTTPError(status: 401, code: "host") }
                    return .json(200, host.statusJSON(hub: hub ?? PartyHub(), setup: extras?.setupHostJSON() ?? "null"))
                case "POST":
                    let result = host.handle(token: token, form: try Self.parseForm(String(decoding: body, as: UTF8.self)))
                    return .json(result.status, result.json)
                default:
                    throw GuestHTTPError(status: 405, code: "method")
                }
            case "/party/host/photo":
                guard request.method == "GET" else { throw GuestHTTPError(status: 405, code: "method") }
                guard keyMatches(request.headers["x-fotofesta-key"]) else { throw GuestHTTPError(status: 401, code: "key") }
                guard let host else { throw GuestHTTPError(status: 404, code: "not_found") }
                guard host.isHost(request.headers["x-fotofesta-host"]) else { throw GuestHTTPError(status: 401, code: "host") }
                let id = request.query["id"] ?? ""
                guard host.canShow(id), let data = hostPhoto(id) else { throw GuestHTTPError(status: 404, code: "not_found") }
                let type: String
                switch GuestImageFormat.sniff(data) {
                case .png: type = "image/png"
                case .webp: type = "image/webp"
                default: type = "image/jpeg"
                }
                return GuestHTTPResponse(status: 200, contentType: type, body: data)
            case "/party/action":
                guard let hub else { throw GuestHTTPError(status: 404, code: "not_found") }
                let form = try Self.parseForm(String(decoding: body, as: UTF8.self))
                if ["message", "song"].contains(form["type"] ?? ""), !allow(&recentTexts, client: client, limit: Self.maxTextsPerMinute) {
                    throw GuestHTTPError(status: 429, code: "rate", retryAfter: 30)
                }
                let result: (status: Int, json: String)
                if form["type"] == "wall" {
                    result = hub.quietTimeLeft() > 0 ? (423, #"{"error":"quiet"}"#) : (extras?.phoneWallAction(form) ?? (404, #"{"error":"not_found"}"#))
                } else if form["type"] != "play" {
                    result = hub.handle(form)
                } else if let play {
                    // Nei tre minuti senza telefoni aspettano anche i giochi.
                    result = hub.quietTimeLeft() > 0 ? (423, #"{"error":"quiet"}"#) : play.handle(form)
                } else {
                    result = (404, #"{"error":"not_found"}"#)
                }
                return .json(result.status, result.json, retryAfter: result.status == 429 ? 3 : nil)
            case "/photos":
                let response = try receivePhoto(request, body: body)
                if let id = Self.uploadID(request) { remember(id, response) }
                return response
            default:
                return .json(404, #"{"error":"not_found"}"#)
            }
        } catch let error as GuestHTTPError {
            return .error(error)
        } catch {
            return .json(400, #"{"error":"request"}"#)
        }
    }

    /// Controlli su un piccolo modulo di un telefono (risposta, reazione, dedica) prima di leggerne il corpo.
    private func answerLength(_ request: GuestHTTPRequest, limit: Int = GuestUploadServer.maxAnswerBytes) throws -> Int {
        guard request.method == "POST" else { throw GuestHTTPError(status: 405, code: "method") }
        guard keyMatches(request.headers["x-fotofesta-key"]) else { throw GuestHTTPError(status: 401, code: "key") }
        if request.headers["transfer-encoding"] != nil { throw GuestHTTPError(status: 411, code: "length") }
        guard let text = request.headers["content-length"], let length = Int(text.trimmingCharacters(in: .whitespaces)) else {
            throw GuestHTTPError(status: 411, code: "length")
        }
        guard length > 0 else { throw GuestHTTPError(status: 400, code: "empty") }
        guard length <= limit else { throw GuestHTTPError(status: 413, code: "too_large") }
        return length
    }

    /// Risposta di un telefono, in un piccolo modulo: round, choice, player e name.
    private func receiveAnswer(_ body: Data) throws -> GuestHTTPResponse {
        guard let game else { throw GuestHTTPError(status: 404, code: "not_found") }
        let form = try Self.parseForm(String(decoding: body, as: UTF8.self))
        guard let round = form["round"], let choice = form["choice"].flatMap({ Int($0) }), let player = form["player"] else {
            throw GuestHTTPError(status: 400, code: "invalid")
        }
        switch game.answer(round: round, choice: choice, player: player, name: form["name"].flatMap(GuestSender.clean)) {
        case .accepted: return .json(200, #"{"status":"ok"}"#)
        case .closed: throw GuestHTTPError(status: 409, code: "closed")
        case .invalid: throw GuestHTTPError(status: 400, code: "invalid")
        }
    }

    /// Domanda in corso per la pagina dei telefoni, con i punti del telefono che la chiede.
    private func gameJSON(_ snapshot: PhoneGame.Snapshot?, player: String?) -> String {
        guard let snapshot else { return #"{"round":null}"# }
        let points = player.flatMap { PhoneGame.isValidPlayer($0) ? game?.points(of: $0) : nil } ?? 0
        let state = GameState(round: snapshot.round, question: snapshot.question, choices: snapshot.choices,
                              open: snapshot.open, answer: snapshot.answer, poll: snapshot.poll, tally: snapshot.tally, points: points)
        guard let data = try? JSONEncoder().encode(state) else { return #"{"round":null}"# }
        return String(decoding: data, as: UTF8.self)
    }

    private struct GameState: Encodable {
        let round: String
        let question: String
        let choices: [String]
        let open: Bool
        let answer: Int?
        let poll: Bool
        let tally: [Int]?
        let points: Int

        // Le chiavi nil restano nel JSON come null: la pagina distingue "nessuna risposta" da un campo mancante.
        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(round, forKey: .round)
            try container.encode(question, forKey: .question)
            try container.encode(choices, forKey: .choices)
            try container.encode(open, forKey: .open)
            try container.encode(answer, forKey: .answer)
            try container.encode(poll, forKey: .poll)
            try container.encode(tally, forKey: .tally)
            try container.encode(points, forKey: .points)
        }

        private enum CodingKeys: String, CodingKey {
            case round, question, choices, open, answer, poll, tally, points
        }
    }

    /// Campi di un modulo "a=1&b=2"; i valori malformati fanno rifiutare la richiesta.
    static func parseForm(_ body: String) throws -> [String: String] {
        func decode(_ value: Substring) throws -> String {
            guard let text = value.replacingOccurrences(of: "+", with: " ").removingPercentEncoding else {
                throw GuestHTTPError(status: 400, code: "invalid")
            }
            return text
        }
        var result: [String: String] = [:]
        for pair in body.split(separator: "&") where !pair.isEmpty {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let name = try decode(parts[0])
            let value = parts.count > 1 ? parts[1] : Substring("")
            result[name] = try decode(value)
        }
        return result
    }

    private func receivePhoto(_ request: GuestHTTPRequest, body: Data) throws -> GuestHTTPResponse {
        guard GuestImageFormat.sniff(body) != nil else { throw GuestHTTPError(status: 415, code: "unsupported") }
        let sender = request.headers["x-fotofesta-sender"].flatMap { $0.removingPercentEncoding }.flatMap(GuestSender.clean)
        let player = request.headers["x-fotofesta-player"].flatMap { PhoneGame.isValidPlayer($0) ? $0 : nil }
        return try uploadResponse(onUpload?(body, sender, player) ?? Upload(onPhoto(body, sender, player)))
    }

    /// Video breve di un invitato: arriva intero, poi va su disco.
    private func receiveVideo(_ request: GuestHTTPRequest, body: Data) throws -> GuestHTTPResponse {
        guard let extras else { throw GuestHTTPError(status: 404, code: "not_found") }
        let sender = request.headers["x-fotofesta-sender"].flatMap { $0.removingPercentEncoding }.flatMap(GuestSender.clean)
        let player = request.headers["x-fotofesta-player"].flatMap { PhoneGame.isValidPlayer($0) ? $0 : nil }
        return try uploadResponse(extras.receiveVideo(body, sender: sender, player: player))
    }

    /// Risposta a un invio, con la ricevuta per toglierlo.
    private func uploadResponse(_ upload: Upload) throws -> GuestHTTPResponse {
        let receipt = upload.photoID.map { #","id":\#(PartyHub.json($0)),"receipt":"\#(GuestReceipt.make(key: key, id: $0))""# } ?? ""
        switch upload.result {
        case .shown: return .json(200, #"{"status":"shown"\#(receipt)}"#)
        case .pending: return .json(200, #"{"status":"pending"\#(receipt)}"#)
        case .full: throw GuestHTTPError(status: 507, code: "full")
        case .tooManyPending: throw GuestHTTPError(status: 507, code: "pending_full")
        case .unsupported: throw GuestHTTPError(status: 415, code: "unsupported")
        case .limit: throw GuestHTTPError(status: 403, code: "limit")
        case .quiet: throw GuestHTTPError(status: 423, code: "quiet")
        }
    }

    private func remember(_ id: String, _ response: GuestHTTPResponse) {
        handledUploads[id] = response
        handledOrder.append(id)
        if handledOrder.count > 200 { handledUploads[handledOrder.removeFirst()] = nil }
    }

    /// Al massimo `limit` richieste al minuto dallo stesso indirizzo.
    private func allow(_ recent: inout [String: [Date]], client: String, limit: Int) -> Bool {
        let now = Date()
        var times = (recent[client] ?? []).filter { now.timeIntervalSince($0) <= 60 }
        guard times.count < limit else {
            recent[client] = times
            return false
        }
        times.append(now)
        recent[client] = times
        if recent.count > Self.maxTrackedClients { recent = recent.filter { now.timeIntervalSince($0.value.last ?? .distantPast) <= 60 } }
        return true
    }

    /// Al massimo `maxUploadsPerMinute` invii al minuto dallo stesso telefono.
    private func allowUpload(_ client: String) -> Bool {
        allow(&recentUploads, client: client, limit: maxUploadsPerMinute)
    }

    static let maxTrackedClients = 500

    /// Archivio con le foto della festa per una connessione: `done` arriva sulla coda del server.
    func album(_ entries: [ZipStream.Entry], done: @escaping (AlbumFile?) -> Void) {
        albums.file(for: entries, on: queue, done: done)
    }

    /// Video ricordo e fotolibro: interi, o a pezzi per chi li apre nel telefono; con `dl=1` si salvano come `name`.
    private func sendFile(_ url: URL?, type: String, name: String, request: GuestHTTPRequest) throws -> GuestHTTPResponse {
        guard request.method == "GET" || request.method == "HEAD" else { throw GuestHTTPError(status: 405, code: "method") }
        guard keyMatches(request.query["k"]) else { throw GuestHTTPError(status: 401, code: "key") }
        guard let url, let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize else {
            throw GuestHTTPError(status: 404, code: "not_found")
        }
        let header = request.headers["range"]
        guard let range = Self.byteRange(header, size: size, chunk: Self.videoChunk) else {
            var response = GuestHTTPResponse.json(416, #"{"error":"range"}"#)
            response.extraHeaders = [("Content-Range", "bytes */\(size)")]
            return response
        }
        let part = header != nil && range.count < size
        var headers = [("Accept-Ranges", "bytes")]
        if part { headers.append(("Content-Range", "bytes \(range.lowerBound)-\(range.upperBound - 1)/\(size)")) }
        if request.query["dl"] == "1" { headers.append(("Content-Disposition", #"attachment; filename="\#(name)""#)) }
        return GuestHTTPResponse(status: part ? 206 : 200, contentType: type, body: Data(), extraHeaders: headers,
                                 head: request.method == "HEAD", file: AlbumFile(url: url, size: size, temporary: false), range: range)
    }

    /// Byte chiesti con l'intestazione Range, al massimo `chunk`; il file intero senza intestazione o con
    /// una che non si capisce; nil se cominciano oltre la fine.
    static func byteRange(_ header: String?, size: Int, chunk: Int) -> Range<Int>? {
        guard let header, header.hasPrefix("bytes="), !header.contains(",") else { return 0..<size }
        let ends = header.dropFirst("bytes=".count).split(separator: "-", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard ends.count == 2 else { return 0..<size }
        let first: Int
        let last: Int
        if ends[0].isEmpty {
            guard let tail = Int(ends[1]), tail > 0 else { return nil }
            (first, last) = (max(0, size - tail), size - 1)
        } else {
            guard let start = Int(ends[0]), start >= 0 else { return 0..<size }
            (first, last) = (start, min(Int(ends[1]) ?? size - 1, size - 1))
        }
        guard first < size, first <= last else { return nil }
        return first..<min(last + 1, first + chunk)
    }

    static let videoChunk = 4 * 1024 * 1024

    private func checkHost(_ request: GuestHTTPRequest) throws {
        // Contro il DNS rebinding: solo l'indirizzo del QR; un client senza Host non è un browser.
        guard let host = request.headers["host"], host.lowercased() == expectedHost.lowercased() else {
            throw GuestHTTPError(status: 421, code: "host")
        }
    }

    /// Confronto a tempo costante: la durata non rivela quanti caratteri della chiave sono giusti.
    private func keyMatches(_ candidate: String?) -> Bool {
        guard let candidate else { return false }
        let a = Array(candidate.utf8)
        let b = Array(key.utf8)
        guard a.count == b.count else { return false }
        var difference: UInt8 = 0
        for index in a.indices { difference |= a[index] ^ b[index] }
        return difference == 0
    }

    // MARK: - Funzioni pure (testate)

    public static func hostHeader(host: String, port: UInt16) -> String {
        host.contains(":") ? "[\(host)]:\(port)" : "\(host):\(port)"
    }

    /// Identificativo dell'invio mandato dalla pagina, se valido.
    static func uploadID(_ request: GuestHTTPRequest) -> String? {
        guard let id = request.headers["x-fotofesta-upload"], (8...64).contains(id.count),
              id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else { return nil }
        return id
    }

    /// Telefono che si collega, per i limiti per telefono: l'indirizzo senza la porta.
    static func clientKey(_ endpoint: NWEndpoint) -> String {
        if case let .hostPort(host, _) = endpoint { return "\(host)" }
        return "\(endpoint)"
    }

    /// Legge riga di richiesta e intestazioni (senza la riga vuota finale).
    public static func parseHead(_ head: Data) throws -> GuestHTTPRequest {
        guard let text = String(data: head, encoding: .isoLatin1) else { throw GuestHTTPError(status: 400, code: "request") }
        var lines = text.networkLines
        while lines.last?.isEmpty == true { lines.removeLast() }
        guard let first = lines.first else { throw GuestHTTPError(status: 400, code: "request") }
        let parts = first.split(separator: " ", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[2].hasPrefix("HTTP/1."), parts[1].hasPrefix("/") else {
            throw GuestHTTPError(status: 400, code: "request")
        }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() where !line.isEmpty {
            guard let colon = line.firstIndex(of: ":"), colon != line.startIndex else { throw GuestHTTPError(status: 400, code: "header") }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            // Due Content-Length diversi renderebbero ambigua la fine del corpo.
            if name == "content-length", let existing = headers[name], existing != value { throw GuestHTTPError(status: 400, code: "header") }
            headers[name] = value
        }
        let target = String(parts[1])
        let path = target.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? target
        var query: [String: String] = [:]
        if let questionMark = target.firstIndex(of: "?") {
            for pair in target[target.index(after: questionMark)...].split(separator: "&") where !pair.isEmpty {
                let pieces = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                // I valori arrivano codificati ("Anna%20Maria"); uno malformato resta com'è.
                let value = pieces.count > 1 ? String(pieces[1]) : ""
                query[String(pieces[0])] = value.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? value
            }
        }
        return GuestHTTPRequest(method: String(parts[0]), path: path, query: query, headers: headers)
    }

    /// Fine delle intestazioni (CRLF CRLF oppure LF LF) e posizione del corpo, se già arrivata.
    static func headEnd(in buffer: Data) -> (head: Range<Data.Index>, bodyStart: Data.Index)? {
        let bytes = buffer
        var index = bytes.startIndex
        while index < bytes.endIndex {
            if bytes[index] == 0x0A {
                let next = bytes.index(after: index)
                if next < bytes.endIndex, bytes[next] == 0x0A {
                    return (bytes.startIndex..<index, bytes.index(after: next))
                }
                if next < bytes.endIndex, bytes[next] == 0x0D {
                    let afterCR = bytes.index(after: next)
                    if afterCR < bytes.endIndex, bytes[afterCR] == 0x0A {
                        return (bytes.startIndex..<index, bytes.index(after: afterCR))
                    }
                }
            }
            index = bytes.index(after: index)
        }
        return nil
    }

    static let pagePolicy = "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; " +
        "font-src data:; img-src 'self' blob: data:; media-src 'self' blob:; connect-src 'self'; form-action 'none'; base-uri 'none'; frame-ancestors 'none'"

    /// Ingresso e parete: le immagini (QR, foto) arrivano dal server con la chiave nell'indirizzo.
    static let mediaPagePolicy = "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; " +
        "font-src data:; img-src 'self' blob: data:; connect-src 'self'; form-action 'none'; base-uri 'none'; frame-ancestors 'none'"

    /// Logo e sponsor: al massimo 2 MB, già ridotti dalla pagina della regia.
    static let maxHostImageBytes = 2 * 1024 * 1024

    static func imageType(_ data: Data) -> String {
        switch GuestImageFormat.sniff(data) {
        case .png: "image/png"
        case .webp: "image/webp"
        default: "image/jpeg"
        }
    }

    static let expiredPage = """
    <!doctype html><html><head><meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1"><meta name="color-scheme" content="light dark"><title>FotoFesta</title></head>
    <body style="font:17px/1.5 system-ui,-apple-system,sans-serif;margin:32px 20px;background:Canvas;color:CanvasText">
    <h1 style="font-size:1.4rem">FotoFesta</h1>
    <p lang="it">Questo link non è più valido: inquadra di nuovo il QR sulla TV.</p>
    <p lang="en">This link is no longer valid: scan the QR code on the TV again.</p>
    <p lang="fr">Ce lien n’est plus valide : scannez à nouveau le QR code sur la TV.</p>
    <p lang="es">Este enlace ya no es válido: vuelve a escanear el QR de la TV.</p>
    <p lang="de">Dieser Link ist nicht mehr gültig: Scanne den QR-Code auf dem Fernseher erneut.</p>
    </body></html>
    """
}

/// Indicatore che vale una volta sola. Usato solo sulla coda del server, quindi senza lock.
final class OnceFlag: @unchecked Sendable {
    private var used = false

    func claim() -> Bool {
        if used { return false }
        used = true
        return true
    }
}

/// Risposta HTTP pronta da inviare.
struct GuestHTTPResponse {
    let status: Int
    let contentType: String
    let body: Data
    var extraHeaders: [(String, String)] = []
    var head = false
    /// Album ancora da preparare: lo fa `AlbumShare` prima dell'invio.
    var album: [ZipStream.Entry]?
    /// Corpo grande su un file temporaneo (l'album pronto), mandato a pezzi.
    var file: AlbumFile?
    /// Parte del file da mandare; nil per tutto.
    var range: Range<Int>?

    static func json(_ status: Int, _ body: String, retryAfter: Int? = nil) -> GuestHTTPResponse {
        GuestHTTPResponse(
            status: status,
            contentType: "application/json; charset=utf-8",
            body: Data(body.utf8),
            extraHeaders: retryAfter.map { [("Retry-After", String($0))] } ?? []
        )
    }

    static func error(_ error: GuestHTTPError) -> GuestHTTPResponse {
        json(error.status, #"{"error":"\#(error.code)"}"#, retryAfter: error.retryAfter)
    }

    static func html(_ status: Int, _ body: String, head: Bool = false, policy: String = GuestUploadServer.pagePolicy) -> GuestHTTPResponse {
        GuestHTTPResponse(
            status: status,
            contentType: "text/html; charset=utf-8",
            body: Data(body.utf8),
            extraHeaders: [("Content-Security-Policy", policy)],
            head: head
        )
    }

    /// Riga di stato e intestazioni; il corpo, in memoria o su file, si manda a pezzi dopo.
    var serializedHead: Data {
        var text = "HTTP/1.1 \(status) \(Self.reason(status))\r\n"
        text += "Content-Type: \(contentType)\r\n"
        // Di un album ancora da preparare la misura non si sa: si omette, come permette HTTP per HEAD.
        if album == nil { text += "Content-Length: \(range?.count ?? file?.size ?? body.count)\r\n" }
        if !extraHeaders.contains(where: { $0.0 == "Cache-Control" }) { text += "Cache-Control: no-store\r\n" }
        text += "Connection: close\r\nX-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\n"
        for (name, value) in extraHeaders { text += "\(name): \(value)\r\n" }
        text += "\r\n"
        return Data(text.utf8)
    }

    /// Tutto insieme, per le risposte brevi.
    var serialized: Data { head ? serializedHead : serializedHead + body }

    static func reason(_ status: Int) -> String {
        switch status {
        case 200: return "OK"
        case 206: return "Partial Content"
        case 303: return "See Other"
        case 400: return "Bad Request"
        case 401: return "Unauthorized"
        case 403: return "Forbidden"
        case 404: return "Not Found"
        case 405: return "Method Not Allowed"
        case 409: return "Conflict"
        case 411: return "Length Required"
        case 413: return "Payload Too Large"
        case 415: return "Unsupported Media Type"
        case 416: return "Range Not Satisfiable"
        case 421: return "Misdirected Request"
        case 423: return "Locked"
        case 429: return "Too Many Requests"
        case 431: return "Request Header Fields Too Large"
        case 503: return "Service Unavailable"
        case 507: return "Insufficient Storage"
        default: return "Error"
        }
    }
}

/// Una connessione del server: legge intestazioni e corpo entro tempi totali, risponde e chiude.
/// Usata solo sulla coda del server.
final class GuestConnection {
    private static let drainLimit = 256 * 1024
    private static let drainTime: TimeInterval = 1
    private static let writeTime: TimeInterval = 10
    /// Un album in partenza: l'iPhone lo tiene fermo finché non si risponde "Scarica" alla sua domanda.
    private static let downloadTime: TimeInterval = 180
    private static let chunkSize = 256 * 1024
    /// Tempo per preparare l'album, prima di cominciare a mandarlo.
    private static let albumTime: TimeInterval = 300

    private let connection: NWConnection
    private weak var server: GuestUploadServer?
    private let client: String
    private let headerDeadline: TimeInterval
    private let bodyDeadline: TimeInterval
    private var buffer = Data()
    private var request: GuestHTTPRequest?
    private var bodyStart: Data.Index = 0
    private var expectedBody = 0
    private var reserved = 0
    /// Posto per un video riservato da `prepare`, da liberare se la connessione si chiude prima.
    private var videoReserved = false
    /// Album in invio: il file si legge a pezzi e sparisce quando l'ultimo telefono ha finito.
    private var streaming: FileHandle?
    private var streamingFile: AlbumFile?
    private var streamingLeft = 0
    /// Corpo in memoria ancora da mandare.
    private var outgoing = Data()
    private var deadline: DispatchWorkItem?
    private var queue: DispatchQueue?
    private var draining = false
    private var drained = 0
    private var finished = false
    var onClose: (() -> Void)?

    init(connection: NWConnection, server: GuestUploadServer, client: String, headerDeadline: TimeInterval, bodyDeadline: TimeInterval) {
        self.connection = connection
        self.server = server
        self.client = client
        self.headerDeadline = headerDeadline
        self.bodyDeadline = bodyDeadline
    }

    func start(on queue: DispatchQueue) {
        self.queue = queue
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled: self?.finish()
            default: break
            }
        }
        connection.start(queue: queue)
        // Tempo totale per le intestazioni, anche se i byte arrivano uno alla volta.
        setDeadline(headerDeadline)
        receive()
    }

    func close() {
        finish()
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self, !self.finished else { return }
            if self.draining {
                self.drained += data?.count ?? 0
                if isComplete || error != nil || self.drained >= Self.drainLimit {
                    self.finish()
                } else {
                    self.receive()
                }
                return
            }
            if let data, !data.isEmpty { self.buffer.append(data) }
            if error != nil {
                self.finish()
                return
            }
            self.process(peerClosed: isComplete)
        }
    }

    private func process(peerClosed: Bool) {
        if request == nil {
            guard let end = GuestUploadServer.headEnd(in: buffer) else {
                if buffer.count > GuestUploadServer.maxHeaderBytes {
                    send(.json(431, #"{"error":"header"}"#), early: true)
                } else if peerClosed {
                    finish()
                } else {
                    receive()
                }
                return
            }
            if end.head.count > GuestUploadServer.maxHeaderBytes {
                send(.json(431, #"{"error":"header"}"#), early: true)
                return
            }
            guard let server else {
                finish()
                return
            }
            do {
                let parsed = try GuestUploadServer.parseHead(buffer.subdata(in: end.head))
                let prepared = try server.prepare(parsed, client: client)
                if let cached = prepared.cached {
                    // Invio già ricevuto: si risponde come la prima volta, senza leggere di nuovo la foto.
                    send(cached, early: true)
                    return
                }
                expectedBody = prepared.bodyLength
                reserved = parsed.path == "/photos" ? prepared.bodyLength : 0
                videoReserved = parsed.path == "/videos"
                request = parsed
                bodyStart = end.bodyStart
                if expectedBody > 0 { setDeadline(videoReserved ? max(bodyDeadline, GuestUploadServer.videoDeadline) : bodyDeadline) }
            } catch let error as GuestHTTPError {
                send(.error(error), early: true)
                return
            } catch {
                send(.json(400, #"{"error":"request"}"#), early: true)
                return
            }
        }
        guard let request, let server else {
            finish()
            return
        }
        let received = buffer.endIndex - bodyStart
        if received >= expectedBody {
            let body = expectedBody > 0 ? buffer.subdata(in: bodyStart..<(bodyStart + expectedBody)) : Data()
            buffer = Data()
            reserved = 0
            // Da qui il posto del video lo libera `respond`.
            videoReserved = false
            send(server.respond(to: request, body: body, client: client), early: false)
        } else if peerClosed {
            finish()
        } else {
            receive()
        }
    }

    /// Invia la risposta e chiude. `early`: il telefono potrebbe star ancora mandando la foto; chiudere
    /// subito farebbe arrivare un reset al posto della risposta, quindi si scarta il resto per un po'.
    private func send(_ response: GuestHTTPResponse, early: Bool) {
        if let entries = response.album, !response.head, let server {
            setDeadline(Self.albumTime)
            server.album(entries) { [weak self] file in
                guard let self, !self.finished else { return }
                guard let file else { return self.send(.error(GuestHTTPError(status: 507, code: "full")), early: false) }
                var ready = response
                ready.album = nil
                ready.file = file
                self.send(ready, early: false)
            }
            return
        }
        setDeadline(Self.writeTime)
        if let file = response.file, !response.head {
            guard let handle = try? FileHandle(forReadingFrom: file.url) else { return finish() }
            let range = response.range ?? 0..<file.size
            if range.lowerBound > 0, (try? handle.seek(toOffset: UInt64(range.lowerBound))) == nil { return finish() }
            streamingFile = file
            streaming = handle
            streamingLeft = range.count
        } else if !response.head {
            outgoing = response.body
        }
        connection.send(content: response.serializedHead, completion: .contentProcessed { [weak self] error in
            guard let self, !self.finished else { return }
            if error != nil { self.finish() } else { self.sendNextChunk(early: early) }
        })
    }

    /// Pezzo successivo del corpo; alla fine la connessione si chiude. Ogni pezzo rinnova il tempo: una
    /// foto o un album su una rete lenta hanno bisogno di più dei dieci secondi di una risposta breve.
    private func sendNextChunk(early: Bool) {
        let chunk: Data
        if let streaming {
            chunk = streamingLeft > 0 ? ((try? streaming.read(upToCount: min(Self.chunkSize, streamingLeft))) ?? nil) ?? Data() : Data()
            streamingLeft -= chunk.count
        } else {
            chunk = Data(outgoing.prefix(Self.chunkSize))
            outgoing = Data(outgoing.dropFirst(chunk.count))
        }
        guard !chunk.isEmpty else {
            connection.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { [weak self] _ in
                guard let self, !self.finished else { return }
                if early {
                    self.draining = true
                    self.setDeadline(Self.drainTime)
                    self.receive()
                } else {
                    self.finish()
                }
            })
            return
        }
        setDeadline(streaming == nil ? Self.writeTime : Self.downloadTime)
        connection.send(content: chunk, completion: .contentProcessed { [weak self] error in
            guard let self, !self.finished else { return }
            if error != nil { self.finish() } else { self.sendNextChunk(early: early) }
        })
    }

    private func setDeadline(_ seconds: TimeInterval) {
        deadline?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.finish() }
        deadline = item
        queue?.asyncAfter(deadline: .now() + seconds, execute: item)
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        deadline?.cancel()
        if reserved > 0 {
            server?.releaseReserved(reserved)
            reserved = 0
        }
        if videoReserved {
            server?.releaseVideo()
            videoReserved = false
        }
        try? streaming?.close()
        streaming = nil
        streamingFile = nil
        outgoing = Data()
        connection.cancel()
        onClose?()
        onClose = nil
    }
}
