package it.fotofesta.tv.network

import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.OutputStream
import java.net.Inet4Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.net.SocketException
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors

/**
 * Server FTP minimo per le fotocamere con il Wi‑Fi (Canon, Nikon, Sony, Fujifilm sanno mandare
 * ogni scatto a un server FTP): ogni file ricevuto va a [onFile], che lo mette nella festa. Si
 * accettano solo caricamenti, in una cartella virtuale vuota; nessun file della TV è raggiungibile.
 * Modalità passiva (PASV/EPSV) e attiva (PORT, solo verso lo stesso indirizzo della fotocamera).
 */
class FtpServer(
    private val user: String,
    private val password: () -> String,
    private val onFile: (name: String, bytes: ByteArray) -> Boolean,
    private val port: Int = DEFAULT_PORT,
    private val maxFileBytes: Int = MAX_FILE_BYTES,
    /** Solo per i test: accetta anche 127.0.0.1. */
    private val allowLoopback: Boolean = false,
) {
    @Volatile private var server: ServerSocket? = null
    private val sessions: MutableSet<Session> = ConcurrentHashMap.newKeySet()
    private val pool = Executors.newCachedThreadPool { runnable -> Thread(runnable, "ftp").apply { isDaemon = true } }

    val localPort: Int get() = server?.localPort ?: -1
    val running: Boolean get() = server?.isClosed == false

    @Synchronized
    fun start() {
        if (running) return
        val socket = ServerSocket()
        socket.reuseAddress = true
        socket.bind(InetSocketAddress(port))
        server = socket
        pool.execute { acceptLoop(socket) }
    }

    @Synchronized
    fun stop() {
        runCatching { server?.close() }
        server = null
    }

    private fun acceptLoop(socket: ServerSocket) {
        while (!socket.isClosed) {
            val client = try {
                socket.accept()
            } catch (_: IOException) {
                return
            }
            val address = client.inetAddress
            if (!(LanHttp.isLanAddress(address) || (allowLoopback && address.isLoopbackAddress)) || !makeRoom(address)) {
                runCatching { client.close() }
                continue
            }
            val session = runCatching { Session(client) }.getOrNull()
            if (session == null) {
                runCatching { client.close() }
                continue
            }
            sessions += session
            pool.execute {
                try {
                    client.use { session.run() }
                } catch (_: IOException) {
                } catch (_: Throwable) {
                    // Anche la memoria esaurita durante un file enorme non deve chiudere l'app.
                } finally {
                    sessions -= session
                }
            }
        }
    }

    /** Posti finiti: la stessa fotocamera che si ricollega prende quello della sua connessione persa. */
    private fun makeRoom(address: InetAddress): Boolean {
        if (sessions.size < MAX_SESSIONS) return true
        val lost = sessions.filter { it.waiting && it.control.inetAddress == address }.minByOrNull { it.lastCommandAt } ?: return false
        runCatching { lost.control.close() }
        sessions -= lost
        return true
    }

    private inner class Session(val control: Socket) {
        /** Fermo ad aspettare un comando, non a metà di un trasferimento. */
        @Volatile var waiting = true
        @Volatile var lastCommandAt = System.nanoTime()
        private val input = BufferedInputStream(control.getInputStream())
        private val writer: OutputStream = control.getOutputStream()
        private var userOk = false
        private var loggedIn = false
        private var failures = 0
        private var passive: ServerSocket? = null
        private var active: InetSocketAddress? = null
        private var directory = "/"

        fun run() {
            control.soTimeout = IDLE_TIMEOUT_MS
            reply(220, "FotoFesta")
            try {
                while (true) {
                    waiting = true
                    val line = readLine() ?: return
                    waiting = false
                    lastCommandAt = System.nanoTime()
                    val verb = line.substringBefore(' ').uppercase()
                    val argument = line.substringAfter(' ', "").trim()
                    if (!handle(verb, argument)) return
                }
            } finally {
                runCatching { passive?.close() }
            }
        }

        /** false per chiudere la connessione. */
        private fun handle(verb: String, argument: String): Boolean {
            when (verb) {
                "USER" -> {
                    userOk = argument == user
                    reply(331, "Password")
                    return true
                }
                "PASS" -> {
                    if (userOk && argument == password() && password().isNotEmpty()) {
                        loggedIn = true
                        reply(230, "OK")
                    } else {
                        failures++
                        Thread.sleep(FAILURE_DELAY_MS)
                        reply(530, "Login incorrect")
                        if (failures >= MAX_FAILURES) return false
                    }
                    return true
                }
                "QUIT" -> {
                    reply(221, "Bye")
                    return false
                }
                "SYST" -> return reply(215, "UNIX Type: L8")
                "FEAT" -> {
                    send("211-Features:\r\n PASV\r\n EPSV\r\n UTF8\r\n211 End\r\n")
                    return true
                }
                "OPTS", "NOOP", "MODE", "STRU", "TYPE" -> return reply(200, "OK")
                "AUTH", "PBSZ", "PROT" -> return reply(502, "Not implemented")
            }
            if (!loggedIn) return reply(530, "Please login")
            when (verb) {
                "PWD", "XPWD" -> return reply(257, "\"$directory\"")
                "CWD", "XCWD" -> {
                    directory = virtualPath(argument)
                    return reply(250, "OK")
                }
                "CDUP" -> {
                    directory = "/"
                    return reply(250, "OK")
                }
                "MKD", "XMKD" -> return reply(257, "\"${virtualPath(argument)}\" created")
                "ALLO" -> return reply(202, "OK")
                "DELE", "RMD" -> return reply(250, "OK")
                "SIZE", "MDTM", "RETR" -> return reply(550, "Not available")
                "PASV" -> return openPassive(extended = false)
                "EPSV" -> return openPassive(extended = true)
                "PORT" -> return openActive(argument)
                "LIST", "NLST", "MLSD" -> {
                    val data = dataConnection() ?: return reply(425, "No data connection")
                    reply(150, "Listing")
                    runCatching { data.close() }
                    return reply(226, "Done")
                }
                "STOR", "APPE", "STOU" -> {
                    val name = argument.substringAfterLast('/').ifEmpty { "foto.jpg" }
                    val data = dataConnection() ?: return reply(425, "No data connection")
                    reply(150, "Ready")
                    val bytes = data.use { receive(it) }
                    // Una foto che la TV non sa leggere si rifiuta: la fotocamera (e chi la usa) lo viene a sapere.
                    // RAW e video mandati insieme ai JPEG invece si ignorano: un errore fermerebbe la coda.
                    val photo = name.substringAfterLast('.').lowercase() in PHOTO_EXTENSIONS
                    if (bytes == null) return if (photo) reply(552, "File too large") else reply(226, "Ignored")
                    if (!runCatching { onFile(name, bytes) }.getOrDefault(false) && photo) return reply(550, "Not a photo")
                    return reply(226, "Received")
                }
            }
            return reply(502, "Not implemented")
        }

        private fun virtualPath(argument: String): String =
            if (argument.startsWith("/")) argument.take(200) else (directory.trimEnd('/') + "/" + argument).take(200)

        private fun openPassive(extended: Boolean): Boolean {
            runCatching { passive?.close() }
            active = null
            val local = control.localAddress
            val socket = ServerSocket(0, 1, local)
            socket.soTimeout = DATA_TIMEOUT_MS
            passive = socket
            return if (extended) {
                reply(229, "Entering Extended Passive Mode (|||${socket.localPort}|)")
            } else {
                val ipv4 = (local as? Inet4Address)?.address ?: return reply(522, "Use EPSV")
                val parts = ipv4.joinToString(",") { (it.toInt() and 0xFF).toString() }
                reply(227, "Entering Passive Mode ($parts,${socket.localPort shr 8},${socket.localPort and 0xFF})")
            }
        }

        private fun openActive(argument: String): Boolean {
            val numbers = argument.split(',').mapNotNull { it.trim().toIntOrNull() }
            if (numbers.size != 6 || numbers.any { it !in 0..255 }) return reply(501, "Bad PORT")
            val address = InetAddress.getByAddress(numbers.take(4).map { it.toByte() }.toByteArray())
            // Mai verso un altro computer: solo verso la fotocamera che ha aperto la connessione.
            if (address != control.inetAddress) return reply(504, "Only to yourself")
            runCatching { passive?.close() }
            passive = null
            active = InetSocketAddress(address, numbers[4] * 256 + numbers[5])
            return reply(200, "OK")
        }

        private fun dataConnection(): Socket? = try {
            passive?.let { listening ->
                passive = null
                listening.use { it.accept() }.also { accepted ->
                    if (accepted.inetAddress != control.inetAddress) {
                        accepted.close()
                        return null
                    }
                }
            } ?: active?.let { target ->
                active = null
                Socket().apply { connect(target, DATA_TIMEOUT_MS) }
            }
        } catch (_: IOException) {
            null
        }?.apply { soTimeout = DATA_TIMEOUT_MS }

        /** Il file intero, o null se supera [maxFileBytes] (il resto si legge e si butta). */
        private fun receive(data: Socket): ByteArray? {
            val input = data.getInputStream()
            val out = ByteArrayOutputStream()
            val buffer = ByteArray(64 * 1024)
            var tooLarge = false
            while (true) {
                val read = try {
                    input.read(buffer)
                } catch (_: SocketException) {
                    -1
                }
                if (read < 0) break
                if (!tooLarge && out.size() + read > maxFileBytes) {
                    tooLarge = true
                    out.reset()
                }
                if (!tooLarge) out.write(buffer, 0, read)
            }
            return if (tooLarge) null else out.toByteArray()
        }

        /** Una riga di comando; oltre [MAX_LINE] byte la connessione si chiude: non è una fotocamera. */
        private fun readLine(): String? {
            val out = ByteArrayOutputStream()
            while (true) {
                val byte = input.read()
                if (byte < 0) return null
                if (byte == '\n'.code) return out.toString(Charsets.UTF_8.name()).trimEnd('\r')
                if (out.size() >= MAX_LINE) return null
                out.write(byte)
            }
        }

        private fun reply(code: Int, text: String): Boolean {
            send("$code $text\r\n")
            return true
        }

        private fun send(text: String) {
            writer.write(text.toByteArray(Charsets.UTF_8))
            writer.flush()
        }
    }

    companion object {
        const val DEFAULT_PORT = 2121
        const val MAX_FILE_BYTES = 25 * 1024 * 1024
        private const val MAX_SESSIONS = 3
        private const val MAX_FAILURES = 3
        private const val FAILURE_DELAY_MS = 1_000L
        private const val MAX_LINE = 1_024
        /** Tra uno scatto e l'altro può passare parecchio, e non tutte le fotocamere si ricollegano da sole. */
        private const val IDLE_TIMEOUT_MS = 30 * 60_000
        private val PHOTO_EXTENSIONS = setOf("jpg", "jpeg")
        private const val DATA_TIMEOUT_MS = 30_000
    }
}
