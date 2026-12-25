import Foundation

// Writes every synthesized sound to Tools/out/sounds/*.wav and prints its length, peak, loudness and brightness.
let out = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func wav(_ s: [Float], _ url: URL) {
    var d = Data()
    func u32(_ v: UInt32) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 4)) }
    func u16(_ v: UInt16) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 2)) }
    let rate = UInt32(Synth.rate)
    d.append("RIFF".data(using: .ascii)!); u32(36 + UInt32(s.count * 2)); d.append("WAVE".data(using: .ascii)!)
    d.append("fmt ".data(using: .ascii)!); u32(16); u16(1); u16(1); u32(rate); u32(rate * 2); u16(2); u16(16)
    d.append("data".data(using: .ascii)!); u32(UInt32(s.count * 2))
    for v in s { u16(UInt16(bitPattern: Int16(max(-1, min(1, v)) * 32767))) }
    try? d.write(to: url)
}

/// Zero crossings per second: a rough brightness (low "dong" vs bright "ding").
func zcr(_ s: [Float]) -> Double {
    var n = 0
    for i in 1..<s.count where (s[i - 1] < 0) != (s[i] < 0) { n += 1 }
    return Double(n) / (Double(s.count) / Synth.rate)
}

let bank = Synth.bank()
let order: [(String, SoundID)] = [("key", .key), ("space", .space), ("backspace", .backspace), ("shift", .shift), ("soft", .soft),
                                  ("bell", .bell), ("carriage0", .carriage(0)), ("carriage32", .carriage(4)), ("carriage64", .carriage(8)),
                                  ("feed", .feed), ("eject", .eject), ("lever", .lever)]
for (name, id) in order {
    for (i, s) in (bank[id] ?? []).enumerated() {
        let peak = s.map { abs($0) }.max() ?? 0
        let rms = (s.reduce(0) { $0 + Double($1 * $1) } / Double(max(1, s.count))).squareRoot()
        // Energy in the first 30 ms vs the whole sound: how "punchy" the attack is.
        let head = s.prefix(Int(0.03 * Synth.rate)).reduce(0) { $0 + Double($1 * $1) }
        let all = s.reduce(0) { $0 + Double($1 * $1) }
        if i == 0 {
            print(String(format: "%-11@ %d var  %4.0f ms  peak %.2f  rms %.3f  attack %3.0f%%  zcr %5.0f/s",
                         name as NSString, bank[id]!.count, Double(s.count) / Synth.rate * 1000, peak, rms, head / max(all, 1e-9) * 100, zcr(s)))
        }
        wav(s, out.appendingPathComponent("\(name)\(bank[id]!.count > 1 ? "-\(i)" : "").wav"))
    }
}
