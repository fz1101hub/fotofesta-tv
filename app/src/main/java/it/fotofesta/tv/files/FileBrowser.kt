package it.fotofesta.tv.files

import it.fotofesta.tv.data.NaturalOrder
import it.fotofesta.tv.model.BrowserKind
import it.fotofesta.tv.model.PhotoItem
import it.fotofesta.tv.model.PhotoRef
import it.fotofesta.tv.model.SourceType
import java.io.File
import java.io.IOException

/** Foto o video di un disco letto dal suo percorso, come elemento dello slideshow. */
fun File.toUsbPhotoItem(): PhotoItem = PhotoItem(
    id = "usb:file:$path",
    title = nameWithoutExtension.ifBlank { name },
    ref = PhotoRef.LocalFile(path),
    source = SourceType.USB,
    video = extension.lowercase() in FileBrowser.VIDEO_EXTENSIONS,
)

/**
 * Lettura di cartelle e file per il browser interno dell'app, che sostituisce il selettore di
 * documenti di Android: molte TV non lo hanno. Funziona con i percorsi dei dischi montati dal
 * sistema (ad esempio `/storage/1234-ABCD`) e i permessi di lettura delle foto e della musica.
 */
class FileBrowser(
    private val imageExtensions: Set<String>,
    private val audioExtensions: Set<String> = AUDIO_EXTENSIONS,
    private val videoExtensions: Set<String> = VIDEO_EXTENSIONS,
) {
    /** Contenuto di una cartella: sottocartelle e file del tipo cercato, in ordine naturale. */
    data class Listing(val folders: List<File>, val files: List<File>)

    fun list(directory: File, kind: BrowserKind): Listing {
        val folders = mutableListOf<File>()
        val files = mutableListOf<File>()
        for (entry in directory.listFiles().orEmpty()) {
            when {
                entry.name.startsWith(".") -> Unit
                // L'estensione si guarda prima: su un disco USB lento ogni controllo sul file costa.
                matches(entry, kind) && entry.isFile -> files += entry
                entry.isDirectory -> folders += entry
            }
        }
        return Listing(folders.sortedWith(compareBy(NaturalOrder) { it.name }), files.sortedWith(compareBy(NaturalOrder) { it.name }))
    }

    /**
     * Foto e video della cartella e delle sottocartelle, al massimo [limit], ordinati per nome come prima.
     * [checkCancelled] viene chiamato a ogni cartella e può lanciare un'eccezione per interrompere.
     * I collegamenti simbolici che riportano a una cartella già vista vengono ignorati.
     */
    fun scanPhotos(directory: File, limit: Int = 10_000, checkCancelled: () -> Unit = {}): List<File> {
        val queue = ArrayDeque<File>().apply { add(directory) }
        val visited = HashSet<String>()
        val found = mutableListOf<File>()
        while (queue.isNotEmpty() && found.size < limit) {
            checkCancelled()
            val current = queue.removeFirst()
            val key = try {
                current.canonicalPath
            } catch (_: IOException) {
                current.absolutePath
            }
            if (!visited.add(key)) continue
            for (entry in current.listFiles().orEmpty()) {
                if (found.size >= limit) break
                when {
                    // Esclude file nascosti, come i "._IMG.jpg" creati da macOS sui dischi esterni.
                    entry.name.startsWith(".") -> Unit
                    (matches(entry, BrowserKind.PHOTOS) || entry.extension.lowercase() in videoExtensions) && entry.isFile -> found += entry
                    // Le copie delle feste passate non rientrano da sole nello slideshow (e nelle stampe):
                    // per rivederle si sceglie proprio la loro cartella.
                    entry.isDirectory && current != directory && isPartyCopy(entry) -> Unit
                    entry.isDirectory -> queue.addLast(entry)
                }
            }
        }
        return found.sortedWith(compareBy(NaturalOrder) { it.name })
    }

    /** Cartella di un giorno ("2026-12-31") dentro quella delle copie sulla chiavetta. */
    private fun isPartyCopy(folder: File): Boolean = folder.parentFile?.name == PARTY_COPIES && DAY.matches(folder.name)

    private fun matches(file: File, kind: BrowserKind): Boolean {
        val extension = file.extension.lowercase()
        return when (kind) {
            BrowserKind.PHOTOS -> extension in imageExtensions
            BrowserKind.MUSIC -> extension in audioExtensions
        }
    }

    companion object {
        /** Cartella creata sulla chiavetta per le copie delle foto della festa. */
        const val PARTY_COPIES = "FotoFesta"
        private val DAY = Regex("""\d{4}-\d{2}-\d{2}""")

        /** Formati audio che il lettore di Android riproduce su tutte le versioni supportate. */
        val AUDIO_EXTENSIONS = setOf("mp3", "m4a", "aac", "ogg", "oga", "opus", "flac", "wav", "mid", "midi", "amr", "3gp")

        /**
         * Contenitori video che il lettore dell'app (Media3) sa aprire; i codec dipendono dalla TV, e un
         * video che la TV non sa decodificare viene saltato.
         */
        val VIDEO_EXTENSIONS = setOf(
            "mp4", "m4v", "mov", "3gp", "3g2", "mkv", "webm", "ts", "mts", "m2ts", "mpg", "mpeg", "avi", "flv", "ogv",
        )

        /**
         * Formati di immagine decodificabili dalla versione di Android indicata: RAW, TIFF e PSD
         * apparirebbero come foto vuote. HEIC/HEIF si decodificano da Android 9, AVIF da Android 12.
         */
        fun imageExtensions(sdk: Int): Set<String> = buildSet {
            addAll(listOf("jpg", "jpeg", "jpe", "png", "webp", "gif", "bmp"))
            if (sdk >= 28) addAll(listOf("heic", "heif"))
            if (sdk >= 31) add("avif")
        }
    }
}
