import AVFoundation
import UIKit

/// Plays the machine. A pool of always-running players so a keystroke sounds the instant it lands.
final class TypewriterAudio {
    static let shared = TypewriterAudio()

    /// `-sound NO` on the command line silences every run, whatever the setting says.
    static let forcedOff: Bool = UserDefaults.standard.object(forKey: "sound") != nil && !UserDefaults.standard.bool(forKey: "sound")

    var enabled = true {
        didSet { if enabled { start() } }
    }

    private var engine: AVAudioEngine?
    private var players: [AVAudioPlayerNode] = []
    private var buffers: [SoundID: [AVAudioPCMBuffer]] = [:]
    private var next = 0
    private var lastVariant: [SoundID: Int] = [:]
    private let format = AVAudioFormat(standardFormatWithSampleRate: Synth.rate, channels: 1)!

    private init() {
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] _ in
            self?.restart()
        }
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            if self?.engine?.isRunning == false { self?.restart() }
        }
    }

    /// Synthesizes the sound bank off the main thread, then starts the engine.
    func prepare() {
        guard !Self.forcedOff else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let bank = Synth.bank()
            DispatchQueue.main.async {
                self.buffers = bank.mapValues { $0.map(self.buffer) }
                if self.enabled { self.start() }
            }
        }
    }

    private func buffer(_ samples: [Float]) -> AVAudioPCMBuffer {
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
        b.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        return b
    }

    private func start() {
        guard !Self.forcedOff, enabled, !buffers.isEmpty, engine?.isRunning != true else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, options: [.mixWithOthers])
        try? session.setPreferredIOBufferDuration(0.005)
        try? session.setActive(true)

        let e = engine ?? AVAudioEngine()
        if engine == nil {
            let reverb = AVAudioUnitReverb()
            reverb.loadFactoryPreset(.smallRoom)
            reverb.wetDryMix = 9
            let bus = AVAudioMixerNode()
            e.attach(bus)
            e.attach(reverb)
            e.connect(bus, to: reverb, format: nil)
            e.connect(reverb, to: e.mainMixerNode, format: nil)
            // Headroom: a strike, a carriage return and the bell can all land at once.
            bus.outputVolume = 0.72
            players = (0..<12).map { _ in
                let p = AVAudioPlayerNode()
                e.attach(p)
                e.connect(p, to: bus, format: format)
                return p
            }
            engine = e
        }
        e.prepare()
        do {
            try e.start()
            players.forEach { $0.play() }
        } catch {
            print("audio: \(error)")
        }
    }

    private func restart() {
        engine?.stop()
        start()
    }

    /// Plays a sound now. Variants rotate so repeated keys never sound identical.
    func play(_ id: SoundID, volume: Float = 1, pan: Float = 0) {
        guard enabled, !Self.forcedOff, let e = engine, e.isRunning, let variants = buffers[id], !variants.isEmpty else { return }
        var v = Int.random(in: 0..<variants.count)
        if variants.count > 1 && v == lastVariant[id] { v = (v + 1) % variants.count }
        lastVariant[id] = v
        let p = players[next]
        next = (next + 1) % players.count
        p.volume = volume
        p.pan = pan
        p.scheduleBuffer(variants[v], at: nil, options: .interrupts)
        if !p.isPlaying { p.play() }
    }

    func playCarriage(columns: Int, volume: Float = 1) {
        let bucket = min(Synth.carriageBuckets - 1, Int((Double(columns) / 8).rounded()))
        play(.carriage(bucket), volume: volume, pan: -0.15)
    }
}

/// The feel of the keys in the hand.
final class Haptics {
    static let shared = Haptics()
    var enabled = true
    private let tap = UIImpactFeedbackGenerator(style: .rigid)
    private let thud = UIImpactFeedbackGenerator(style: .heavy)
    private let tick = UIImpactFeedbackGenerator(style: .light)

    func key() {
        guard enabled else { return }
        tap.impactOccurred(intensity: 0.75)
        tap.prepare()
    }

    func carriage() {
        guard enabled else { return }
        thud.impactOccurred(intensity: 0.9)
        thud.prepare()
    }

    func light() {
        guard enabled else { return }
        tick.impactOccurred(intensity: 0.5)
        tick.prepare()
    }
}
