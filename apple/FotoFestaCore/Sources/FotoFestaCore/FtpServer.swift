import Foundation
import Network

/// Server FTP minimo per le fotocamere con il Wi‑Fi (Canon, Nikon, Sony, Fujifilm sanno mandare
/// ogni scatto a un server FTP): ogni file ricevuto va a `onFile`, che lo mette nella festa. Si
/// accettano solo caricamenti, in una cartella virtuale vuota; nessun file del dispositivo è
/// raggiungibile. Solo modalità passiva (PASV ed EPSV), che usano tutte le fotocamere recenti.
public final class FtpServer: @unchecked Sendable {
    public static let defaultPort: UInt16 = 2121
    public static let maxFileBytes = 25 * 1024 * 1024
    static let maxSessions = 3
    static let maxFailures = 3
    static let maxLine = 1_024
    /// Una fotocamera spenta o fuori portata non saluta: senza limiti terrebbe il posto per sempre. Tra uno
    /// scatto e l'altro però può passare parecchio, e non tutte si ricollegano da sole.
    static let idleTime: TimeInterval = 30 * 60
    static let dataTime: TimeInterval = 30

    let user: String
    let password: @Sendable () -> String
    let onFile: @Sendable (String, Data) -> Void
    /// Il server si è fermato da solo dopo l'avvio (di solito la rete è caduta). Chiamato sulla sua coda.
    private let onFailure: @Sendable () -> Void
    let maxFileBytes: Int
    /// Attesa dopo una password sbagliata: provarle tutte diventa lungo.
    let failureDelay: TimeInterval
    private let port: UInt16
    private let allowLoopback: Bool
    let queue = DispatchQueue(label: "it.fotofesta.ftp")
    private var listener: NWListener?
    private var sessions: [ObjectIdentifier: FtpSession] = [:]

    public init(
        user: String,
        password: @escaping @Sendable () -> String,
        port: UInt16 = FtpServer.defaultPort,
        maxFileBytes: Int = FtpServer.maxFileBytes,
        allowLoopback: Bool = false,
        failureDelay: TimeInterval = 1,
        onFailure: @escaping @Sendable () -> Void = {},
        onFile: @escaping @Sendable (String, Data) -> Void
    ) {
        self.failureDelay = failureDelay
        self.onFailure = onFailure
        self.user = user
        self.password = password
        self.port = port
        self.maxFileBytes = maxFileBytes
        self.allowLoopback = allowLoopback
        self.onFile = onFile
    }

    /// Avvia il server e restituisce la porta in ascolto.
    public func start() async throws -> UInt16 {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        let listener = try NWListener(using: parameters, on: port == 0 ? .any : NWEndpoint.Port(rawValue: port) ?? .any)
        listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<UInt16, Error>) in
            let once = PortOnce(continuation)
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                switch state {
                case .ready:
                    once.resume(listener?.port?.rawValue ?? 0)
                case let .failed(error), let .waiting(error):
                    // Senza rete il listener aspetterebbe all'infinito: meglio dirlo subito.
                    listener?.cancel()
                    if !once.fail(error) { self?.stoppedByItself(listener) }
                case .cancelled:
                    once.fail(CancellationError())
                default:
                    break
                }
            }
            queue.sync { self.listener = listener }
            listener.start(queue: queue)
        }
    }

    public func stop() {
        queue.async {
            self.listener?.cancel()
            self.listener = nil
            self.sessions.values.forEach { $0.close() }
            self.sessions = [:]
        }
    }

    /// Sulla coda del server: conta solo il listener attivo, non uno già sostituito o fermato apposta.
    private func stoppedByItself(_ stopped: NWListener?) {
        guard let stopped, stopped === listener else { return }
        listener = nil
        sessions.values.forEach { $0.close() }
        sessions = [:]
        onFailure()
    }

    func host(of endpoint: NWEndpoint) -> String? {
        if case let .hostPort(host, _) = endpoint {
            switch host {
            // Il sistema può aggiungere la scheda di rete ("192.168.1.5%en0"): non fa parte dell'indirizzo.
            case let .ipv4(address): return LANAddress.plain("\(address)")
            case let .ipv6(address): return "\(address)"
            case let .name(name, _): return name
            @unknown default: return nil
            }
        }
        return nil
    }

    private func accept(_ connection: NWConnection) {
        let host = host(of: connection.endpoint) ?? ""
        let loopback = host == "127.0.0.1" || host == "::1"
        guard LANAddress.isLocal(host) || (allowLoopback && loopback) else { return connection.cancel() }
        if sessions.count >= Self.maxSessions {
            // Posti finiti: la stessa fotocamera che si ricollega prende quello della sua connessione persa.
            guard let old = sessions.values.filter({ $0.peer == host && !$0.busy }).min(by: { $0.lastCommand < $1.lastCommand }) else {
                return connection.cancel()
            }
            old.close()
        }
        let session = FtpSession(connection: connection, peer: host, server: self)
        let key = ObjectIdentifier(session)
        sessions[key] = session
        session.onClose = { [weak self] in self?.sessions[key] = nil }
        session.start()
    }
}

/// Una connessione di controllo FTP. Tutto avviene sulla coda del server.
final class FtpSession {
    private let control: NWConnection
    let peer: String
    private(set) var lastCommand = Date()
    /// Trasferimento in corso, o attesa dopo una password sbagliata.
    var busy: Bool { paused }
    /// Forte di proposito: un trasferimento può finire dopo che la festa ha spento il server. Il server
    /// lascia le sue sessioni quando si chiudono.
    private let server: FtpServer
    var onClose: (() -> Void)?
    private var buffer = Data()
    private var userOK = false
    private var loggedIn = false
    private var failures = 0
    private var directory = "/"
    private var passive: NWListener?
    private var dataConnection: NWConnection?
    /// Caricamento chiesto prima che la fotocamera abbia aperto la connessione dei dati.
    private var pendingTransfer: ((NWConnection?) -> Void)?
    private var closed = false
    /// I comandi aspettano la fine di un trasferimento o l'attesa dopo una password sbagliata.
    private var paused = false
    private var idle: DispatchWorkItem?
    /// Tempo massimo senza byte (o senza connessione) del trasferimento in corso.
    private var transferTimer: DispatchWorkItem?

    init(connection: NWConnection, peer: String, server: FtpServer) {
        control = connection
        self.peer = peer
        self.server = server
    }

    func start() {
        control.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled: self?.close()
            default: break
            }
        }
        control.start(queue: server.queue)
        reply(220, "FotoFesta")
        resume()
    }

    /// Chiude dopo aver mandato le risposte già in coda (l'ultimo "221" o "530").
    func close() {
        guard !closed else { return }
        closed = true
        idle?.cancel()
        transferTimer?.cancel()
        pendingTransfer = nil
        passive?.cancel()
        dataConnection?.cancel()
        let control = control
        control.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in control.cancel() })
        server.queue.asyncAfter(deadline: .now() + 2) { control.cancel() }
        onClose?()
        onClose = nil
    }

    /// Riprende i comandi: prima quelli già arrivati, poi i prossimi dalla rete.
    private func resume() {
        paused = false
        guard !closed else { return }
        while !paused, let newline = buffer.firstIndex(of: 0x0A) {
            let line = String(decoding: buffer[buffer.startIndex..<newline].prefix(FtpServer.maxLine), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            buffer = Data(buffer[buffer.index(after: newline)...])
            lastCommand = Date()
            guard handle(line) else { return close() }
        }
        guard !paused else { return }
        guard buffer.count <= FtpServer.maxLine * 4 else { return close() }
        readLine()
    }

    /// Una sola lettura alla volta: un trasferimento che finisce subito riprende i comandi da solo.
    private var reading = false

    private func readLine() {
        guard !reading else { return }
        reading = true
        idle?.cancel()
        let timeout = DispatchWorkItem { [weak self] in self?.close() }
        idle = timeout
        server.queue.asyncAfter(deadline: .now() + FtpServer.idleTime, execute: timeout)
        control.receive(minimumIncompleteLength: 1, maximumLength: 4_096) { [weak self] data, _, complete, error in
            guard let self, !self.closed else { return }
            self.reading = false
            self.idle?.cancel()
            if let data { self.buffer.append(data) }
            if (complete || error != nil) && !self.buffer.contains(0x0A) { return self.close() }
            self.resume()
        }
    }

    /// false per chiudere la connessione.
    private func handle(_ line: String) -> Bool {
        let verb = line.split(separator: " ", maxSplits: 1).first.map { $0.uppercased() } ?? ""
        let argument = line.split(separator: " ", maxSplits: 1).dropFirst().first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        switch verb {
        case "USER":
            userOK = argument == server.user
            return reply(331, "Password")
        case "PASS":
            let expected = server.password()
            if userOK, !expected.isEmpty, argument == expected {
                loggedIn = true
                return reply(230, "OK")
            }
            failures += 1
            paused = true
            server.queue.asyncAfter(deadline: .now() + server.failureDelay) { [weak self] in
                guard let self, !self.closed else { return }
                self.reply(530, "Login incorrect")
                if self.failures < FtpServer.maxFailures { self.resume() } else { self.close() }
            }
            return true
        case "QUIT":
            reply(221, "Bye")
            return false
        case "SYST": return reply(215, "UNIX Type: L8")
        case "FEAT":
            send("211-Features:\r\n PASV\r\n EPSV\r\n UTF8\r\n211 End\r\n")
            return true
        case "OPTS", "NOOP", "MODE", "STRU", "TYPE": return reply(200, "OK")
        case "AUTH", "PBSZ", "PROT": return reply(502, "Not implemented")
        default: break
        }
        guard loggedIn else { return reply(530, "Please login") }
        switch verb {
        case "PWD", "XPWD": return reply(257, "\"\(directory)\"")
        case "CWD", "XCWD":
            directory = virtualPath(argument)
            return reply(250, "OK")
        case "CDUP":
            directory = "/"
            return reply(250, "OK")
        case "MKD", "XMKD": return reply(257, "\"\(virtualPath(argument))\" created")
        case "ALLO": return reply(202, "OK")
        case "DELE", "RMD": return reply(250, "OK")
        case "SIZE", "MDTM", "RETR": return reply(550, "Not available")
        case "PORT", "EPRT": return reply(502, "Use PASV")
        case "PASV": return openPassive(extended: false)
        case "EPSV": return openPassive(extended: true)
        case "LIST", "NLST", "MLSD":
            withData { [weak self] data in
                guard let self else { return }
                guard let data else { return self.finishTransfer(425, "No data connection") }
                self.reply(150, "Listing")
                data.cancel()
                self.finishTransfer(226, "Done")
            }
            return true
        case "STOR", "APPE", "STOU":
            let last = argument.split(separator: "/").last.map(String.init) ?? ""
            let name = last.isEmpty ? "foto.jpg" : last
            withData { [weak self] data in
                guard let self else { return }
                guard let data else { return self.finishTransfer(425, "No data connection") }
                self.reply(150, "Ready")
                self.receive(data, into: Data(), tooLarge: false) { [weak self] result in
                    guard let self, !self.closed else { return }
                    switch result {
                    case let .file(bytes):
                        self.server.onFile(name, bytes)
                        self.finishTransfer(226, "Received")
                    case .tooLarge:
                        // RAW e video mandati insieme ai JPEG si ignorano: un errore fermerebbe la coda.
                        let photo = ["jpg", "jpeg"].contains((name as NSString).pathExtension.lowercased())
                        self.finishTransfer(photo ? 552 : 226, photo ? "File too large" : "Ignored")
                    case .aborted:
                        // Rete caduta a metà: la fotocamera riproverà.
                        self.finishTransfer(426, "Transfer aborted")
                    }
                }
            }
            return true
        default:
            return reply(502, "Not implemented")
        }
    }

    private func virtualPath(_ argument: String) -> String {
        let path = argument.hasPrefix("/") ? argument : (directory.hasSuffix("/") ? directory : directory + "/") + argument
        return String(path.prefix(200))
    }

    private func openPassive(extended: Bool) -> Bool {
        passive?.cancel()
        dataConnection?.cancel()
        dataConnection = nil
        guard let listener = try? NWListener(using: .tcp, on: .any) else { return reply(425, "Cannot open data port") }
        passive = listener
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else { return connection.cancel() }
            // Solo la fotocamera che ha aperto la connessione di controllo.
            guard self.server.host(of: connection.endpoint) == self.peer, self.dataConnection == nil else { return connection.cancel() }
            connection.start(queue: self.server.queue)
            self.dataConnection = connection
            listener.cancel()
            if let pending = self.pendingTransfer {
                self.pendingTransfer = nil
                pending(connection)
            }
        }
        let localHost = control.currentPath?.localEndpoint.flatMap { server.host(of: $0) }
        listener.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                let port = listener.port?.rawValue ?? 0
                let parts = localHost?.split(separator: ".") ?? []
                if extended {
                    self.reply(229, "Entering Extended Passive Mode (|||\(port)|)")
                } else if parts.count == 4 {
                    self.reply(227, "Entering Passive Mode (\(parts.joined(separator: ",")),\(port >> 8),\(port & 0xFF))")
                } else {
                    self.reply(522, "Use EPSV")
                }
            case .failed:
                self.reply(425, "Cannot open data port")
            default:
                break
            }
        }
        listener.start(queue: server.queue)
        return true
    }

    /// La connessione dei dati già aperta, o la prossima entro `dataTime` secondi.
    private func withData(_ use: @escaping (NWConnection?) -> Void) {
        paused = true
        if let connection = dataConnection {
            return use(connection)
        }
        guard passive != nil else { return use(nil) }
        pendingTransfer = use
        startTransferTimer { [weak self] in
            guard let self, let pending = self.pendingTransfer else { return }
            self.pendingTransfer = nil
            pending(nil)
        }
    }

    private func startTransferTimer(_ action: @escaping () -> Void) {
        transferTimer?.cancel()
        let item = DispatchWorkItem(block: action)
        transferTimer = item
        server.queue.asyncAfter(deadline: .now() + FtpServer.dataTime, execute: item)
    }

    private func finishTransfer(_ code: Int, _ text: String) {
        guard !closed else { return }
        transferTimer?.cancel()
        dataConnection = nil
        passive?.cancel()
        passive = nil
        reply(code, text)
        resume()
    }

    private enum Received {
        case file(Data), tooLarge, aborted
    }

    /// Il file intero; se supera il limite il resto si legge e si butta. Ogni pezzo rinnova il tempo.
    private func receive(_ connection: NWConnection, into data: Data, tooLarge: Bool, done: @escaping (Received) -> Void) {
        // Scaduto il tempo la connessione si chiude, e la lettura qui sotto finisce con un errore.
        startTransferTimer { connection.cancel() }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 256 * 1024) { [weak self] chunk, _, complete, error in
            guard let self, !self.closed else { return connection.cancel() }
            var data = data
            var tooLarge = tooLarge
            if let chunk, !tooLarge {
                if data.count + chunk.count > self.server.maxFileBytes {
                    tooLarge = true
                    data = Data()
                } else {
                    data.append(chunk)
                }
            }
            if complete || error != nil {
                connection.cancel()
                done(tooLarge ? .tooLarge : (complete ? .file(data) : .aborted))
            } else {
                self.receive(connection, into: data, tooLarge: tooLarge, done: done)
            }
        }
    }

    @discardableResult
    private func reply(_ code: Int, _ text: String) -> Bool {
        send("\(code) \(text)\r\n")
        return true
    }

    private func send(_ text: String) {
        control.send(content: Data(text.utf8), completion: .contentProcessed { _ in })
    }
}

/// Continuazione che riprende una volta sola con la porta del server o con l'errore.
private final class PortOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<UInt16, Error>?

    init(_ continuation: CheckedContinuation<UInt16, Error>) {
        self.continuation = continuation
    }

    private func take() -> CheckedContinuation<UInt16, Error>? {
        lock.lock()
        defer { lock.unlock() }
        let pending = continuation
        continuation = nil
        return pending
    }

    func resume(_ port: UInt16) { take()?.resume(returning: port) }

    /// False se il server era già partito.
    @discardableResult
    func fail(_ error: Error) -> Bool {
        guard let continuation = take() else { return false }
        continuation.resume(throwing: error)
        return true
    }
}
