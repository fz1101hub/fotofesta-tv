package it.fotofesta.tv.guests

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import androidx.exifinterface.media.ExifInterface
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.RandomAccessFile

/**
 * Toglie da un video MP4/MOV i metadati che i telefoni aggiungono (posizione GPS, modello, commenti):
 * la pagina degli invitati promette che la posizione non arriva agli altri, e l'album della festa si
 * scarica. I riquadri ("box") con i metadati diventano spazio vuoto della stessa misura, così gli
 * indirizzi interni del video restano validi e non serve riscriverlo.
 */
object VideoPrivacy {
    fun scrub(file: File) = RandomAccessFile(file, "rw").use { walk(it, 0L, it.length()) }

    private fun walk(file: RandomAccessFile, start: Long, end: Long) {
        var at = start
        var boxes = 0
        while (at + 8 <= end && boxes++ < MAX_BOXES) {
            file.seek(at)
            val shortSize = file.readInt().toLong() and 0xFFFFFFFFL
            val type = ByteArray(4).also(file::readFully).toString(Charsets.ISO_8859_1)
            var header = 8L
            val size = when (shortSize) {
                0L -> end - at // fino alla fine del file
                1L -> {
                    if (at + 16 > end) return
                    header = 16L
                    file.readLong()
                }
                else -> shortSize
            }
            // Misure impossibili: il file è danneggiato, si lascia com'è.
            if (size < header || size > end - at) return
            when (type) {
                "moov", "trak" -> walk(file, at + header, at + size)
                "udta", "meta", "uuid" -> blank(file, at, header, size)
            }
            at += size
        }
    }

    private fun blank(file: RandomAccessFile, at: Long, header: Long, size: Long) {
        file.seek(at + 4)
        file.write("free".toByteArray(Charsets.ISO_8859_1))
        file.seek(at + header)
        val zeros = ByteArray(16 * 1024)
        var left = size - header
        while (left > 0) {
            val count = minOf(left, zeros.size.toLong()).toInt()
            file.write(zeros, 0, count)
            left -= count
        }
    }

    private const val MAX_BOXES = 10_000
}

/**
 * Foto arrivata da una fotocamera (FTP, USB) o da uno schermo DLNA: file originali, anche da decine di
 * megapixel e con la posizione GPS. Si riducono alla misura dello schermo, si raddrizzano e si
 * riscrivono in JPEG senza metadati, come fa la pagina dei telefoni.
 */
object CameraPhoto {
    /**
     * La foto pronta per la festa, con il lato lungo entro [maxSide] pixel, o null se non si legge.
     * Da chiamare fuori dal thread principale; una alla volta, perché una foto aperta pesa molto.
     */
    @Synchronized
    fun prepare(bytes: ByteArray, maxSide: Int): ByteArray? = try {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) {
            null
        } else {
            val sample = sampleFor(maxOf(bounds.outWidth, bounds.outHeight), maxSide)
            val turn = orientation(bytes)
            try {
                render(bytes, sample, maxSide, turn)
            } catch (_: OutOfMemoryError) {
                // Poca memoria: meglio una foto un po' meno nitida che nessuna.
                render(bytes, sample * 2, maxSide, turn)
            }
        }
    } catch (_: OutOfMemoryError) {
        null
    } catch (_: RuntimeException) {
        null
    }

    /** La foto dritta e ridotta entro [maxSide] pixel, per il video ricordo; null se non si legge. */
    fun decode(bytes: ByteArray, maxSide: Int): Bitmap? = try {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) {
            null
        } else {
            val sample = sampleFor(maxOf(bounds.outWidth, bounds.outHeight), maxSide)
            val turn = orientation(bytes)
            try {
                decode(bytes, sample, maxSide, turn)
            } catch (_: OutOfMemoryError) {
                // Poca memoria: meglio una foto un po' meno nitida che nessuna.
                decode(bytes, sample * 2, maxSide, turn)
            }
        }
    } catch (_: OutOfMemoryError) {
        null
    } catch (_: RuntimeException) {
        null
    }

    private fun decode(bytes: ByteArray, sample: Int, maxSide: Int, orientation: Int): Bitmap? {
        val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
            ?: return null
        val scale = minOf(1f, maxSide / maxOf(decoded.width, decoded.height).toFloat())
        val matrix = Matrix().apply {
            setScale(scale, scale)
            turn(this, orientation)
        }
        return if (matrix.isIdentity) decoded else Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, matrix, true)
    }

    private fun render(bytes: ByteArray, sample: Int, maxSide: Int, orientation: Int): ByteArray? {
        val ready = decode(bytes, sample, maxSide, orientation) ?: return null
        return ByteArrayOutputStream().also { ready.compress(Bitmap.CompressFormat.JPEG, JPEG_QUALITY, it) }.toByteArray()
    }

    /** Il divisore più grande (potenza di due) che lascia il lato lungo almeno di [maxSide] pixel. */
    internal fun sampleFor(longSide: Int, maxSide: Int): Int {
        var sample = 1
        while (longSide / (sample * 2) >= maxSide) sample *= 2
        return sample
    }

    /** La foto va girata di un quarto per vederla dritta: larghezza e altezza si scambiano. */
    fun isSideways(bytes: ByteArray): Boolean = orientation(bytes) in ExifInterface.ORIENTATION_TRANSPOSE..ExifInterface.ORIENTATION_ROTATE_270

    private fun orientation(bytes: ByteArray): Int = runCatching {
        ExifInterface(ByteArrayInputStream(bytes)).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
    }.getOrDefault(ExifInterface.ORIENTATION_NORMAL)

    private fun turn(matrix: Matrix, orientation: Int) {
        when (orientation) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.postScale(-1f, 1f)
            ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.postScale(1f, -1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> {
                matrix.postRotate(90f)
                matrix.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
            ExifInterface.ORIENTATION_TRANSVERSE -> {
                matrix.postRotate(-90f)
                matrix.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(-90f)
        }
    }

    private const val JPEG_QUALITY = 90
}
