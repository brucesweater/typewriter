import Foundation

/// Every sound the machine makes, built from damped resonances and filtered noise.
/// No recordings: each keystroke variant is synthesized at launch.
enum SoundID: Hashable {
    /// A typebar striking the platen: the "咚".
    case key
    case space
    case backspace
    case shift
    /// A key pressed while composing pinyin: the key moves, nothing strikes yet.
    case soft
    /// The margin bell: the "叮".
    case bell
    /// Carriage return across `bucket * 8` columns.
    case carriage(Int)
    case feed
    case eject
    case lever
}

struct Synth {
    static let rate = 44_100.0
    static let carriageBuckets = 9

    /// All sounds with their variants, as mono float samples.
    static func bank() -> [SoundID: [[Float]]] {
        var bank: [SoundID: [[Float]]] = [:]
        bank[.key] = (0..<8).map { key(seed: $0) }
        bank[.space] = (0..<3).map { space(seed: $0) }
        bank[.backspace] = (0..<2).map { backspace(seed: $0) }
        bank[.shift] = (0..<2).map { shift(seed: $0) }
        bank[.soft] = (0..<4).map { soft(seed: $0) }
        bank[.bell] = [bell()]
        for b in 0..<carriageBuckets { bank[.carriage(b)] = [carriage(columns: b * 8, seed: b)] }
        bank[.feed] = [feed()]
        bank[.eject] = [eject()]
        bank[.lever] = [lever()]
        return bank
    }

    // MARK: Sounds

    static func key(seed: Int) -> [Float] {
        var r = Rand(0x4B45_5900 &+ UInt64(seed))
        let t = Track(seconds: 0.2, seed: seed)
        let p = 1 + 0.07 * r.signed()
        // The slug hits the platen through the ribbon.
        t.noise(amp: 0.85, decay: 0.0042, at: 0, filter: .bandpass(2500 * (1 + 0.15 * r.signed()), q: 0.8))
        t.noise(amp: 0.5, decay: 0.0011, at: 0, filter: .highpass(5200, q: 0.7))
        // The body of the machine answers: the low "dong".
        t.mode(175 * p, amp: 0.6, decay: 0.048, at: 0)
        t.mode(410 * p, amp: 0.36, decay: 0.026, at: 0)
        t.mode(985 * p, amp: 0.22, decay: 0.012, at: 0)
        t.mode(2160 * p, amp: 0.10, decay: 0.008, at: 0)
        t.noise(amp: 0.5, decay: 0.022, at: 0, filter: .lowpass(380, q: 0.7))
        // The escapement lets the carriage jump one space.
        let esc = 0.030 + 0.006 * r.signed()
        t.noise(amp: 0.26, decay: 0.0018, at: esc, filter: .highpass(4200, q: 0.7))
        t.mode(3300 * p, amp: 0.06, decay: 0.012, at: esc)
        t.mode(5150, amp: 0.03, decay: 0.006, at: esc)
        // The key comes back up.
        let up = 0.075 + 0.015 * r.unit()
        t.noise(amp: 0.12, decay: 0.004, at: up, filter: .bandpass(1800, q: 1))
        t.mode(265 * p, amp: 0.08, decay: 0.02, at: up)
        return t.normalized(peak: 0.85)
    }

    static func space(seed: Int) -> [Float] {
        var r = Rand(0x5350_0000 &+ UInt64(seed))
        let t = Track(seconds: 0.22, seed: seed + 100)
        let p = 1 + 0.05 * r.signed()
        t.mode(122 * p, amp: 0.55, decay: 0.06, at: 0)
        t.mode(330 * p, amp: 0.26, decay: 0.03, at: 0)
        t.noise(amp: 0.4, decay: 0.03, at: 0, filter: .lowpass(500, q: 0.7))
        t.noise(amp: 0.16, decay: 0.008, at: 0.002, filter: .bandpass(1500, q: 1.2))
        t.noise(amp: 0.22, decay: 0.0018, at: 0.022, filter: .highpass(4200, q: 0.7))
        t.mode(3200, amp: 0.05, decay: 0.01, at: 0.022)
        t.noise(amp: 0.1, decay: 0.006, at: 0.1, filter: .bandpass(1200, q: 1))
        return t.normalized(peak: 0.62)
    }

    static func backspace(seed: Int) -> [Float] {
        let t = Track(seconds: 0.12, seed: seed + 200)
        for (i, at) in [0.0, 0.024].enumerated() {
            t.noise(amp: 0.3 - 0.08 * Double(i), decay: 0.002, at: at, filter: .highpass(3600, q: 0.7))
            t.mode(2900 + 300 * Double(i), amp: 0.06, decay: 0.01, at: at)
        }
        t.mode(240, amp: 0.22, decay: 0.022, at: 0)
        t.noise(amp: 0.2, decay: 0.01, at: 0, filter: .lowpass(700, q: 0.7))
        return t.normalized(peak: 0.55)
    }

    static func shift(seed: Int) -> [Float] {
        let t = Track(seconds: 0.25, seed: seed + 300)
        t.mode(96, amp: 0.6, decay: 0.08, at: 0)
        t.mode(262, amp: 0.3, decay: 0.05, at: 0)
        t.noise(amp: 0.5, decay: 0.05, at: 0, filter: .lowpass(300, q: 0.7))
        t.noise(amp: 0.22, decay: 0.01, at: 0.012, filter: .bandpass(1250, q: 1.2))
        t.mode(1460, amp: 0.05, decay: 0.05, at: 0.012)
        return t.normalized(peak: 0.62)
    }

    static func soft(seed: Int) -> [Float] {
        var r = Rand(0x5346_0000 &+ UInt64(seed))
        let t = Track(seconds: 0.1, seed: seed + 400)
        let p = 1 + 0.08 * r.signed()
        t.mode(300 * p, amp: 0.3, decay: 0.016, at: 0)
        t.noise(amp: 0.3, decay: 0.006, at: 0, filter: .bandpass(1400 * p, q: 1))
        t.noise(amp: 0.08, decay: 0.002, at: 0.002, filter: .highpass(4000, q: 0.7))
        return t.normalized(peak: 0.4)
    }

    static func bell() -> [Float] {
        let t = Track(seconds: 1.9, seed: 500)
        let f = 2280.0
        t.noise(amp: 0.3, decay: 0.002, at: 0, filter: .highpass(3000, q: 0.7))
        t.mode(f, amp: 0.62, decay: 1.3, at: 0)
        t.mode(f * 1.0036, amp: 0.4, decay: 1.1, at: 0)
        t.mode(f * 2.74, amp: 0.22, decay: 0.45, at: 0)
        t.mode(f * 5.18, amp: 0.08, decay: 0.18, at: 0)
        t.mode(640, amp: 0.05, decay: 0.03, at: 0)
        return t.normalized(peak: 0.5)
    }

    /// The return lever: one ratchet notch of line space, the carriage racing home over its rack
    /// (one tick per column it passes), then the slam against the margin stop.
    /// How long the carriage takes to race home across `n` columns.
    static func travelTime(columns n: Int) -> Double {
        n <= 0 ? 0 : 0.07 + 0.30 * (Double(n) / 64).squareRoot()
    }

    static func carriage(columns n: Int, seed: Int) -> [Float] {
        var r = Rand(0xCA22 &+ UInt64(seed))
        let travel = travelTime(columns: n)
        let start = 0.05
        let end = start + travel
        let t = Track(seconds: end + 0.32, seed: seed + 600)
        // Line space.
        t.noise(amp: 0.4, decay: 0.006, at: 0, filter: .bandpass(1600, q: 1))
        t.mode(180, amp: 0.3, decay: 0.04, at: 0)
        for at in [0.012, 0.03] {
            t.noise(amp: 0.18, decay: 0.0015, at: at, filter: .highpass(3000, q: 0.7))
        }
        if n > 0 {
            // Constant acceleration: the k-th tooth passes at sqrt(k/n) of the way.
            for k in 1...n {
                let at = start + travel * (Double(k) / Double(n)).squareRoot()
                t.noise(amp: 0.08 + 0.05 * r.unit(), decay: 0.0012, at: at, filter: .highpass(3500, q: 0.7))
                t.mode(2900 + 200 * r.signed(), amp: 0.025, decay: 0.004, at: at)
            }
            t.swell(amp: 0.09, from: start, to: end, filter: .bandpass(700, q: 0.7))
        }
        // Margin stop.
        let slam = n == 0 ? 0.06 : end
        let hard = n == 0 ? 0.45 : 1.0
        t.mode(110, amp: 0.7 * hard, decay: 0.07, at: slam)
        t.mode(310, amp: 0.35 * hard, decay: 0.05, at: slam)
        t.mode(820, amp: 0.25 * hard, decay: 0.04, at: slam)
        t.noise(amp: 0.6 * hard, decay: 0.012, at: slam, filter: .bandpass(900, q: 0.9))
        t.noise(amp: 0.4 * hard, decay: 0.03, at: slam, filter: .lowpass(300, q: 0.7))
        t.mode(1630, amp: 0.06 * hard, decay: 0.15, at: slam)
        return t.normalized(peak: 0.85)
    }

    /// A fresh sheet wound in by the platen knob.
    static func feed() -> [Float] {
        var r = Rand(0xFEED)
        let t = Track(seconds: 1.05, seed: 700)
        let clicks = 22
        for k in 0..<clicks {
            let u = Double(k) / Double(clicks - 1)
            let at = 0.05 + 0.8 * (u - 0.12 * sin(u * .pi * 2))
            t.noise(amp: 0.16 + 0.05 * r.unit(), decay: 0.0015, at: at, filter: .highpass(2500, q: 0.7))
            t.mode(1900 + 150 * r.signed(), amp: 0.04, decay: 0.006, at: at)
        }
        t.swell(amp: 0.06, from: 0.02, to: 0.9, filter: .bandpass(4500, q: 0.5))
        t.swell(amp: 0.05, from: 0.02, to: 0.9, filter: .lowpass(220, q: 0.7))
        return t.normalized(peak: 0.55)
    }

    /// The finished sheet pulled out over the platen.
    static func eject() -> [Float] {
        var r = Rand(0xE7EC)
        let t = Track(seconds: 0.7, seed: 800)
        t.mode(400, amp: 0.25, decay: 0.03, at: 0)
        t.noise(amp: 0.3, decay: 0.006, at: 0, filter: .bandpass(1400, q: 1))
        for k in 0..<30 {
            let at = 0.06 + 0.36 * Double(k) / 29
            t.noise(amp: 0.08 + 0.05 * r.unit(), decay: 0.0012, at: at, filter: .highpass(2600, q: 0.7))
        }
        t.swell(amp: 0.16, from: 0.05, to: 0.5, filter: .bandpass(3000, q: 0.6))
        return t.normalized(peak: 0.55)
    }

    static func lever() -> [Float] {
        let t = Track(seconds: 0.08, seed: 900)
        t.noise(amp: 0.3, decay: 0.002, at: 0, filter: .bandpass(3000, q: 1))
        t.mode(1200, amp: 0.1, decay: 0.01, at: 0)
        t.mode(420, amp: 0.12, decay: 0.012, at: 0.004)
        return t.normalized(peak: 0.45)
    }
}

/// A buffer that sound events are mixed into.
final class Track {
    private(set) var s: [Double]
    private var noiseRand: Rand

    init(seconds: Double, seed: Int) {
        s = [Double](repeating: 0, count: Int(seconds * Synth.rate))
        noiseRand = Rand(0x0015_E000 &+ UInt64(seed))
    }

    /// A damped resonance, with a short attack so it doesn't click.
    func mode(_ freq: Double, amp: Double, decay: Double, at: Double) {
        let start = Int(at * Synth.rate)
        let len = min(s.count - start, Int(decay * 7 * Synth.rate))
        guard len > 0 else { return }
        let w = 2 * .pi * freq / Synth.rate
        let k = exp(-1 / (decay * Synth.rate))
        let attack = 0.0004 * Synth.rate
        var env = 1.0
        for i in 0..<len {
            let a = Double(i) < attack ? Double(i) / attack : 1
            s[start + i] += amp * env * a * sin(w * Double(i))
            env *= k
        }
    }

    /// A burst of filtered noise with an exponential tail.
    func noise(amp: Double, decay: Double, at: Double, filter: Biquad) {
        var f = filter
        let start = Int(at * Synth.rate)
        let len = min(s.count - start, Int(decay * 8 * Synth.rate) + 64)
        guard len > 0 else { return }
        let k = exp(-1 / (decay * Synth.rate))
        var env = 1.0
        for i in 0..<len {
            s[start + i] += amp * env * f.process(noiseRand.signed())
            env *= k
        }
    }

    /// Filtered noise that rises and falls smoothly between two times.
    func swell(amp: Double, from: Double, to: Double, filter: Biquad) {
        var f = filter
        let a = Int(from * Synth.rate), b = min(s.count, Int(to * Synth.rate))
        guard b > a else { return }
        for i in a..<b {
            let u = Double(i - a) / Double(b - a)
            s[i] += amp * sin(u * .pi) * f.process(noiseRand.signed())
        }
    }

    func normalized(peak: Double) -> [Float] {
        let m = s.reduce(0) { max($0, abs($1)) }
        let g = m > 0 ? peak / m : 0
        let fadeOut = min(s.count, Int(0.01 * Synth.rate))
        return s.enumerated().map { i, v in
            let tail = s.count - i
            let f = tail < fadeOut ? Double(tail) / Double(fadeOut) : 1
            return Float(v * g * f)
        }
    }
}

/// RBJ cookbook biquad.
struct Biquad {
    var b0, b1, b2, a1, a2: Double
    var z1 = 0.0, z2 = 0.0

    mutating func process(_ x: Double) -> Double {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }

    private static func make(_ f: Double, _ q: Double, _ kind: Int) -> Biquad {
        let w = 2 * .pi * min(f, Synth.rate * 0.45) / Synth.rate
        let alpha = sin(w) / (2 * q)
        let c = cos(w)
        let a0 = 1 + alpha
        switch kind {
        case 0: return Biquad(b0: (1 - c) / 2 / a0, b1: (1 - c) / a0, b2: (1 - c) / 2 / a0, a1: -2 * c / a0, a2: (1 - alpha) / a0)
        case 1: return Biquad(b0: (1 + c) / 2 / a0, b1: -(1 + c) / a0, b2: (1 + c) / 2 / a0, a1: -2 * c / a0, a2: (1 - alpha) / a0)
        default: return Biquad(b0: alpha / a0, b1: 0, b2: -alpha / a0, a1: -2 * c / a0, a2: (1 - alpha) / a0)
        }
    }

    static func lowpass(_ f: Double, q: Double) -> Biquad { make(f, q, 0) }
    static func highpass(_ f: Double, q: Double) -> Biquad { make(f, q, 1) }
    static func bandpass(_ f: Double, q: Double) -> Biquad { make(f, q, 2) }
}
