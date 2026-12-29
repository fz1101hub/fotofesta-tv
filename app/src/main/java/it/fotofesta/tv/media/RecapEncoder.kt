package it.fotofesta.tv.media

import android.graphics.Bitmap
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLExt
import android.opengl.EGLSurface
import android.opengl.GLES20
import android.opengl.GLUtils
import android.util.Log
import android.view.Surface
import java.io.File
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.min

/**
 * Montaggio del video ricordo in MP4 (H.264 e AAC) con i codificatori della TV. Ogni scena è fatta di
 * immagini già pronte (sfondo, foto, scritte): qui si muovono e si dissolvono con OpenGL, un
 * fotogramma alla volta, senza passare dallo schermo. Si usa da un solo thread.
 */
class RecapEncoder(
    private val output: File,
    /** Durata di ogni scena, in millisecondi. */
    private val scenes: List<Int>,
    private val music: Boolean,
    /** Con "Riduci movimento" le foto non si avvicinano. */
    private val still: Boolean,
    private val load: (scene: Int, width: Int, height: Int) -> Layers,
) {
    /** Immagini di una scena: [base] riempie il fotogramma, [photo] si adatta e si avvicina piano, [overlay] sta sopra. */
    class Layers(val base: Bitmap, val photo: Bitmap? = null, val overlay: Bitmap? = null)

    class Cancelled : IOException("annullato")

    private val totalMillis = scenes.sum()
    private val starts = scenes.runningFold(0) { sum, millis -> sum + millis }

    /** [progress] riceve la parte fatta, da 0 a 1; se restituisce false il montaggio si ferma con [Cancelled]. */
    fun encode(progress: (Float) -> Boolean) {
        val soundtrack = if (music) {
            // Senza un codificatore audio il video resta muto, ma si fa.
            runCatching { encodeMusic(progress) }
                .onFailure { if (it is Cancelled) throw it else Log.w(TAG, "Musica del video non codificata", it) }
                .getOrNull()
        } else {
            null
        }
        var failure: Exception? = null
        for ((width, height) in SIZES) {
            try {
                Session(width, height, soundtrack).use { it.run(progress) }
                return
            } catch (error: Cancelled) {
                throw error
            } catch (error: Exception) {
                // Un codificatore che non accetta questa misura: si riprova più piccolo.
                Log.w(TAG, "Montaggio a ${width}x$height non riuscito", error)
                failure = error
            }
        }
        throw IOException("codificatore", failure)
    }

    private class Sample(val data: ByteArray, val timeUs: Long, val flags: Int)

    private class Soundtrack(val format: MediaFormat, val samples: List<Sample>)

    private fun encodeMusic(progress: (Float) -> Boolean): Soundtrack {
        val source = RecapMusic(totalMillis)
        val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, RecapMusic.RATE, 1).apply {
            setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            setInteger(MediaFormat.KEY_BIT_RATE, AUDIO_BIT_RATE)
            setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, AUDIO_INPUT_BYTES)
        }
        val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
        try {
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()
            val samples = ArrayList<Sample>()
            val info = MediaCodec.BufferInfo()
            var outputFormat: MediaFormat? = null
            var bar = 0
            var pcm = ShortArray(0)
            var used = 0
            var written = 0L
            var inputDone = false
            var idle = 0
            while (true) {
                if (!inputDone) {
                    val index = codec.dequeueInputBuffer(TIMEOUT_US)
                    if (index >= 0) {
                        if (used == pcm.size && bar < source.bars) {
                            if (!progress(0f)) throw Cancelled()
                            pcm = source.bar(bar++)
                            used = 0
                        }
                        val timeUs = written * 1_000_000 / RecapMusic.RATE
                        val buffer = codec.getInputBuffer(index) ?: throw IOException("buffer")
                        buffer.clear()
                        val count = min(pcm.size - used, buffer.remaining() / 2)
                        if (count == 0) {
                            codec.queueInputBuffer(index, 0, 0, timeUs, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            buffer.order(ByteOrder.nativeOrder()).asShortBuffer().put(pcm, used, count)
                            codec.queueInputBuffer(index, 0, count * 2, timeUs, 0)
                            used += count
                            written += count
                        }
                    }
                }
                when (val index = codec.dequeueOutputBuffer(info, TIMEOUT_US)) {
                    MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> outputFormat = codec.outputFormat
                    MediaCodec.INFO_TRY_AGAIN_LATER -> if (inputDone && ++idle > MAX_IDLE) throw IOException("audio fermo")
                    else -> if (index >= 0) {
                        idle = 0
                        if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                            val data = ByteArray(info.size)
                            codec.getOutputBuffer(index)?.apply { position(info.offset) }?.get(data)
                            samples += Sample(data, info.presentationTimeUs.coerceAtLeast(0), info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM.inv())
                        }
                        codec.releaseOutputBuffer(index, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                    }
                }
            }
            return Soundtrack(outputFormat ?: throw IOException("formato audio"), samples)
        } finally {
            runCatching { codec.stop() }
            codec.release()
        }
    }

    /** Un tentativo di montaggio a una misura: codificatore, superficie OpenGL e file. */
    private inner class Session(private val width: Int, private val height: Int, private val soundtrack: Soundtrack?) : AutoCloseable {
        private val codec: MediaCodec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        private var surface: Surface? = null
        private var canvas: GlCanvas? = null
        private var muxer: MediaMuxer? = null
        private var muxing = false
        private var videoTrack = -1
        private var audioTrack = -1
        private var nextAudio = 0
        private val info = MediaCodec.BufferInfo()

        fun run(progress: (Float) -> Boolean) {
            val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height).apply {
                setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
                setInteger(MediaFormat.KEY_BIT_RATE, if (height >= 720) VIDEO_BIT_RATE else VIDEO_BIT_RATE / 2)
                setInteger(MediaFormat.KEY_FRAME_RATE, FPS)
                setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 2)
            }
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            val input = codec.createInputSurface().also { surface = it }
            codec.start()
            val gl = GlCanvas(input, width, height).also { canvas = it }
            output.delete()
            muxer = MediaMuxer(output.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)

            val frames = (totalMillis.toLong() * FPS / 1000).toInt()
            var scene = -1
            var current: GlScene? = null
            var previous: GlScene? = null
            for (frame in 0 until frames) {
                if (!progress(frame.toFloat() / frames)) throw Cancelled()
                val millis = frame * 1000L / FPS
                while (scene < scenes.lastIndex && millis >= starts[scene + 1]) {
                    scene++
                    previous?.release()
                    previous = current
                    current = GlScene(load(scene, width, height), zoomIn = scene % 2 == 0)
                }
                val elapsed = (millis - starts[scene]).toFloat()
                val fade = if (scene == 0) 1f else min(1f, elapsed / FADE_MS)
                if (fade < 1f) previous?.draw(gl, scenes[scene - 1] + elapsed, scenes[scene - 1], 1f)
                current?.draw(gl, elapsed, scenes[scene], fade)
                gl.present(frame * 1_000_000_000L / FPS)
                drain(last = false)
            }
            codec.signalEndOfInputStream()
            drain(last = true)
            writeAudio(Long.MAX_VALUE)
            muxing = false
            muxer?.stop()
        }

        private fun drain(last: Boolean) {
            var idle = 0
            while (true) {
                when (val index = codec.dequeueOutputBuffer(info, if (last) TIMEOUT_US else 0)) {
                    MediaCodec.INFO_TRY_AGAIN_LATER -> {
                        if (!last) return
                        if (++idle > MAX_IDLE) throw IOException("video fermo")
                    }
                    MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        val target = muxer ?: throw IOException("file")
                        videoTrack = target.addTrack(codec.outputFormat)
                        soundtrack?.let { audioTrack = target.addTrack(it.format) }
                        target.start()
                        muxing = true
                    }
                    else -> if (index >= 0) {
                        idle = 0
                        val data = codec.getOutputBuffer(index) ?: throw IOException("buffer")
                        // Parametri del codec: il file li ha già dal formato.
                        if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                            if (!muxing) throw IOException("formato video")
                            data.position(info.offset)
                            data.limit(info.offset + info.size)
                            muxer?.writeSampleData(videoTrack, data, info)
                            writeAudio(info.presentationTimeUs)
                        }
                        codec.releaseOutputBuffer(index, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
                    }
                }
            }
        }

        /** L'audio va nel file insieme al video, un pezzo alla volta: così il telefono lo legge senza saltare. */
        private fun writeAudio(untilUs: Long) {
            val samples = soundtrack?.samples ?: return
            val audio = MediaCodec.BufferInfo()
            while (nextAudio < samples.size && samples[nextAudio].timeUs <= untilUs) {
                val sample = samples[nextAudio++]
                audio.set(0, sample.data.size, sample.timeUs, sample.flags)
                muxer?.writeSampleData(audioTrack, ByteBuffer.wrap(sample.data), audio)
            }
        }

        override fun close() {
            canvas?.release()
            runCatching { codec.stop() }
            codec.release()
            surface?.release()
            if (muxing) runCatching { muxer?.stop() }
            runCatching { muxer?.release() }
        }
    }

    /** Le immagini di una scena come texture. Le bitmap si liberano subito. */
    private inner class GlScene(layers: Layers, private val zoomIn: Boolean) {
        private val base = texture(layers.base)
        private val photo = layers.photo?.let { Triple(texture(it), it.width, it.height) }
        private val overlay = layers.overlay?.let(::texture)

        init {
            layers.base.recycle()
            layers.photo?.recycle()
            layers.overlay?.recycle()
        }

        fun draw(gl: GlCanvas, elapsed: Float, duration: Int, alpha: Float) {
            gl.quad(base, 1f, 1f, alpha)
            photo?.let { (texture, width, height) ->
                val part = (elapsed / (duration + FADE_MS)).coerceIn(0f, 1f)
                val zoom = if (still) 1f else 1f + ZOOM * (if (zoomIn) part else 1f - part)
                val scale = min(gl.width.toFloat() / width, gl.height.toFloat() / height) * zoom
                gl.quad(texture, width * scale / gl.width, height * scale / gl.height, alpha)
            }
            overlay?.let { gl.quad(it, 1f, 1f, alpha) }
        }

        fun release() {
            val all = listOfNotNull(base, photo?.first, overlay).toIntArray()
            GLES20.glDeleteTextures(all.size, all, 0)
        }

        private fun texture(bitmap: Bitmap): Int {
            val id = IntArray(1)
            GLES20.glGenTextures(1, id, 0)
            GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, id[0])
            GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
            GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
            GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
            GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
            GLUtils.texImage2D(GLES20.GL_TEXTURE_2D, 0, bitmap, 0)
            return id[0]
        }
    }

    /** OpenGL sulla superficie del codificatore: rettangoli con un'immagine, centrati. */
    private class GlCanvas(surface: Surface, val width: Int, val height: Int) {
        private var display: EGLDisplay = EGL14.EGL_NO_DISPLAY
        private var context: EGLContext = EGL14.EGL_NO_CONTEXT
        private var window: EGLSurface = EGL14.EGL_NO_SURFACE
        private val program: Int
        private val size: Int
        private val alpha: Int
        private val corners = ByteBuffer.allocateDirect(8 * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()
            .apply { put(floatArrayOf(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f)).position(0) }

        init {
            try {
                connect(surface)
            } catch (error: RuntimeException) {
                release()
                throw error
            }
            program = GLES20.glCreateProgram()
            GLES20.glAttachShader(program, shader(GLES20.GL_VERTEX_SHADER, VERTEX))
            GLES20.glAttachShader(program, shader(GLES20.GL_FRAGMENT_SHADER, FRAGMENT))
            GLES20.glLinkProgram(program)
            val linked = IntArray(1)
            GLES20.glGetProgramiv(program, GLES20.GL_LINK_STATUS, linked, 0)
            check(linked[0] == GLES20.GL_TRUE) { GLES20.glGetProgramInfoLog(program) }
            GLES20.glUseProgram(program)
            size = GLES20.glGetUniformLocation(program, "size")
            alpha = GLES20.glGetUniformLocation(program, "alpha")
            val corner = GLES20.glGetAttribLocation(program, "corner")
            GLES20.glEnableVertexAttribArray(corner)
            GLES20.glVertexAttribPointer(corner, 2, GLES20.GL_FLOAT, false, 0, corners)
            GLES20.glViewport(0, 0, width, height)
            GLES20.glEnable(GLES20.GL_BLEND)
            // Le bitmap di Android hanno i colori già moltiplicati per la trasparenza.
            GLES20.glBlendFunc(GLES20.GL_ONE, GLES20.GL_ONE_MINUS_SRC_ALPHA)
        }

        private fun connect(surface: Surface) {
            display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
            val version = IntArray(2)
            check(EGL14.eglInitialize(display, version, 0, version, 1)) { "EGL" }
            val configs = arrayOfNulls<EGLConfig>(1)
            val count = IntArray(1)
            val wanted = intArrayOf(
                EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8, EGL14.EGL_BLUE_SIZE, 8,
                EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
                EGLExt.EGL_RECORDABLE_ANDROID, 1, EGL14.EGL_NONE,
            )
            check(EGL14.eglChooseConfig(display, wanted, 0, configs, 0, 1, count, 0) && count[0] > 0) { "EGL config" }
            context = EGL14.eglCreateContext(display, configs[0], EGL14.EGL_NO_CONTEXT, intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE), 0)
            check(context != EGL14.EGL_NO_CONTEXT) { "EGL context" }
            window = EGL14.eglCreateWindowSurface(display, configs[0], surface, intArrayOf(EGL14.EGL_NONE), 0)
            check(window != EGL14.EGL_NO_SURFACE) { "EGL surface" }
            check(EGL14.eglMakeCurrent(display, window, window, context)) { "EGL current" }
        }

        private fun shader(type: Int, source: String): Int {
            val id = GLES20.glCreateShader(type)
            GLES20.glShaderSource(id, source)
            GLES20.glCompileShader(id)
            val compiled = IntArray(1)
            GLES20.glGetShaderiv(id, GLES20.GL_COMPILE_STATUS, compiled, 0)
            check(compiled[0] == GLES20.GL_TRUE) { GLES20.glGetShaderInfoLog(id) }
            return id
        }

        /** Larghezza e altezza in parti del fotogramma: 1 lo riempie. */
        fun quad(texture: Int, width: Float, height: Float, opacity: Float) {
            GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, texture)
            GLES20.glUniform2f(size, width, height)
            GLES20.glUniform1f(alpha, opacity)
            GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
        }

        fun present(timeNanos: Long) {
            EGLExt.eglPresentationTimeANDROID(display, window, timeNanos)
            if (!EGL14.eglSwapBuffers(display, window)) throw IOException("fotogramma")
        }

        fun release() {
            if (display == EGL14.EGL_NO_DISPLAY) return
            EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
            if (window != EGL14.EGL_NO_SURFACE) EGL14.eglDestroySurface(display, window)
            if (context != EGL14.EGL_NO_CONTEXT) EGL14.eglDestroyContext(display, context)
            // Il display è quello di tutta l'app (Compose lo sta usando): non si chiude, si lascia il thread.
            EGL14.eglReleaseThread()
            display = EGL14.EGL_NO_DISPLAY
        }
    }

    companion object {
        private const val TAG = "RecapEncoder"
        const val FPS = 25
        private const val VIDEO_BIT_RATE = 3_500_000
        private const val AUDIO_BIT_RATE = 96_000
        private const val AUDIO_INPUT_BYTES = 16 * 1024
        private const val TIMEOUT_US = 10_000L

        /** Dieci secondi senza niente dal codificatore: si è bloccato. */
        private const val MAX_IDLE = 1_000
        private const val FADE_MS = 600f
        private const val ZOOM = 0.07f
        private val SIZES = listOf(1280 to 720, 848 to 480)

        /** Spazio per il file: video e audio al ritmo massimo, con un margine. */
        fun expectedBytes(millis: Int): Long = (VIDEO_BIT_RATE + AUDIO_BIT_RATE).toLong() / 8 * millis / 1000 * 3 / 2

        private const val VERTEX = """
            attribute vec2 corner;
            uniform vec2 size;
            varying vec2 point;
            void main() {
                gl_Position = vec4(corner * size, 0.0, 1.0);
                point = vec2(corner.x + 1.0, 1.0 - corner.y) * 0.5;
            }
        """
        private const val FRAGMENT = """
            precision mediump float;
            varying vec2 point;
            uniform sampler2D image;
            uniform float alpha;
            void main() { gl_FragColor = texture2D(image, point) * alpha; }
        """
    }
}
