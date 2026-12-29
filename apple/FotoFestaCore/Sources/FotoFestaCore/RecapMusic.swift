import Foundation

/// Musica del video ricordo, generata dall'app: quattro accordi tenuti e un arpeggio di carillon. È
/// originale, quindi il video si può pubblicare ovunque. Stesse note di `RecapMusic.kt`.
///
/// Si genera una battuta alla volta con `next()`, così due minuti di musica non occupano la memoria.
public struct RecapMusic {
    public static let rate = 44_100

    private static let barSeconds = 2.6
    private static let fadeIn = 1.2
    private static let fadeOut = 3.5
    private static let padGain = 0.085
    private static let bellGain = 0.15
    /// Do, Sol, La minore, Fa (numeri MIDI): tre note vicine tra loro, così gli accordi si legano.
    private static let chords = [[60, 64, 67], [59, 62, 67], [57, 60, 64], [57, 60, 65]]
    private static let arpeggio = [0, 1, 2, 3, 2, 1, 2, 4]

    private let rate: Int
    private let totalSamples: Int
    private let barSamples: Int
    private var index = 0
    /// Code delle note che finiscono nella battuta dopo.
    private var carry: [Float]

    public init(milliseconds: Int, rate: Int = RecapMusic.rate) {
        self.rate = rate
        totalSamples = milliseconds * rate / 1000
        barSamples = Int(Self.barSeconds * Double(rate))
        carry = [Float](repeating: 0, count: barSamples)
    }

    /// La battuta seguente; nil quando la musica è finita. L'ultima finisce con la musica.
    public mutating func next() -> [Int16]? {
        let start = index * barSamples
        guard start < totalSamples else { return nil }
        var mix = carry + [Float](repeating: 0, count: barSamples)
        let chord = Self.chords[index % Self.chords.count]
        for note in chord {
            add(to: &mix, from: 0, length: barSamples + barSamples / 2, frequency: Self.frequency(note), gain: Self.padGain, pad: true)
        }
        // Nella prima battuta entrano solo gli accordi, poi l'arpeggio.
        if index > 0 {
            let step = barSamples / Self.arpeggio.count
            for (beat, degree) in Self.arpeggio.enumerated() {
                let note = chord[degree % chord.count] + 12 * (1 + degree / chord.count)
                add(to: &mix, from: beat * step, length: barSamples - step, frequency: Self.frequency(note), gain: Self.bellGain, pad: false)
            }
        }
        carry = Array(mix[barSamples...])
        index += 1
        let count = min(barSamples, totalSamples - start)
        return (0..<count).map { offset in
            let value = Double(mix[offset]) * fade(start + offset)
            return Int16(max(-1, min(1, value)) * Double(Int16.max))
        }
    }

    private func fade(_ sample: Int) -> Double {
        min(1, Double(sample) / (Self.fadeIn * Double(rate)), Double(totalSamples - sample) / (Self.fadeOut * Double(rate)))
    }

    private func add(to mix: inout [Float], from: Int, length: Int, frequency: Double, gain: Double, pad: Bool) {
        let turn = 2 * Double.pi * frequency / Double(rate)
        let attack = Double(pad ? barSamples / 4 : rate / 200)
        let half = Double(barSamples / 2)
        for i in 0..<min(length, mix.count - from) {
            let rise = min(1, Double(i) / attack)
            let phase = turn * Double(i)
            let value: Double
            if pad {
                // Accordi: salgono e scendono piano, uno dentro l'altro.
                let envelope = rise * min(1, Double(length - i) / half)
                value = (sin(phase) + 0.25 * sin(2 * phase)) * envelope
            } else {
                // Carillon: attacco netto e coda.
                let envelope = rise * exp(-4.5 * Double(i) / Double(length))
                value = (sin(phase) + 0.35 * sin(2 * phase) + 0.12 * sin(4 * phase)) * envelope
            }
            mix[from + i] += Float(value * gain)
        }
    }

    static func frequency(_ midi: Int) -> Double { 440 * pow(2, Double(midi - 69) / 12) }
}
