import Foundation

/// Small deterministic generator (SplitMix64), so the same keystroke always prints the same way.
struct Rand {
    private var state: UInt64

    init(_ seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    init(_ a: UInt32, _ b: Int) {
        self.init(UInt64(a) << 32 ^ UInt64(truncatingIfNeeded: b) &* 0x2545_F491_4F6C_DD1D)
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform in [0, 1).
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }

    /// Uniform in [-1, 1).
    mutating func signed() -> Double { unit() * 2 - 1 }

    /// Standard normal.
    mutating func gauss() -> Double {
        let u = max(unit(), 1e-12), v = unit()
        return (-2 * log(u)).squareRoot() * cos(2 * .pi * v)
    }
}

/// FNV-1a over a string's scalars; stable across launches, unlike `hashValue`.
func stableHash(_ s: String) -> UInt64 {
    var h: UInt64 = 0xCBF2_9CE4_8422_2325
    for u in s.unicodeScalars {
        h ^= UInt64(u.value)
        h = h &* 0x0000_0100_0000_01B3
    }
    return h
}
