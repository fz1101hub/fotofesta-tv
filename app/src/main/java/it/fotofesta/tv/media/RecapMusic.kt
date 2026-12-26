package it.fotofesta.tv.media

import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

/**
 * Musica del video ricordo, generata dall'app: quattro accordi tenuti e un arpeggio di carillon. È
 * originale, quindi il video si può pubblicare ovunque. Stesse note di `RecapMusic.swift`.
 *
 * Si genera una battuta alla volta ([bar]), così due minuti di musica non occupano la RAM della TV.
 */
class RecapMusic(totalMillis: Int, private val rate: Int = RATE) {
    private val totalSamples = totalMillis.toLong() * rate / 1000
    private val barSamples = (BAR_SECONDS * rate).toInt()
    /** Code delle note che finiscono nella battuta dopo. */
    private var carry = FloatArray(barSamples)
    val bars = ((totalSamples + barSamples - 1) / barSamples).toInt()

    /** La battuta [index], da chiedere in ordine; l'ultima finisce con la musica. */
    fun bar(index: Int): ShortArray {
        val mix = FloatArray(barSamples * 2)
        carry.copyInto(mix)
        val chord = CHORDS[index % CHORDS.size]
        for (note in chord) add(mix, 0, barSamples + barSamples / 2, frequency(note), PAD_GAIN, pad = true)
        val step = barSamples / ARPEGGIO.size
        ARPEGGIO.forEachIndexed { beat, degree ->
            // Nella prima battuta entrano solo gli accordi, poi l'arpeggio.
            if (index > 0) add(mix, beat * step, barSamples - step, frequency(chord[degree % chord.size] + 12 * (1 + degree / chord.size)), BELL_GAIN, pad = false)
        }
        carry = mix.copyOfRange(barSamples, barSamples * 2)
        val start = index.toLong() * barSamples
        val count = min(barSamples.toLong(), totalSamples - start).toInt()
        return ShortArray(count) {
            (mix[it] * fade(start + it)).coerceIn(-1f, 1f).times(Short.MAX_VALUE).toInt().toShort()
        }
    }

    private fun fade(sample: Long): Float {
        val opening = sample / (FADE_IN_SECONDS * rate)
        val closing = (totalSamples - sample) / (FADE_OUT_SECONDS * rate)
        return min(1f, min(opening, closing))
    }

    private fun add(mix: FloatArray, from: Int, length: Int, frequency: Double, gain: Float, pad: Boolean) {
        val turn = 2 * PI * frequency / rate
        val attack = if (pad) barSamples / 4 else rate / 200
        for (i in 0 until min(length, mix.size - from)) {
            val rise = min(1.0, i.toDouble() / attack)
            // Accordi: salgono e scendono piano, uno dentro l'altro. Carillon: attacco netto e coda.
            val envelope = if (pad) rise * min(1.0, (length - i).toDouble() / (barSamples / 2)) else rise * exp(-4.5 * i / length)
            val phase = turn * i
            val tone = if (pad) sin(phase) + 0.25 * sin(2 * phase) else sin(phase) + 0.35 * sin(2 * phase) + 0.12 * sin(4 * phase)
            mix[from + i] += (tone * envelope * gain).toFloat()
        }
    }

    companion object {
        const val RATE = 44_100
        private const val BAR_SECONDS = 2.6f
        private const val FADE_IN_SECONDS = 1.2f
        private const val FADE_OUT_SECONDS = 3.5f
        private const val PAD_GAIN = 0.085f
        private const val BELL_GAIN = 0.15f

        /** Do, Sol, La minore, Fa (numeri MIDI): tre note vicine tra loro, così gli accordi si legano. */
        private val CHORDS = arrayOf(intArrayOf(60, 64, 67), intArrayOf(59, 62, 67), intArrayOf(57, 60, 64), intArrayOf(57, 60, 65))
        private val ARPEGGIO = intArrayOf(0, 1, 2, 3, 2, 1, 2, 4)

        internal fun frequency(midi: Int): Double = 440.0 * 2.0.pow((midi - 69) / 12.0)
    }
}
