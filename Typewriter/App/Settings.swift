import Foundation

enum KeyboardMode: String, Codable {
    /// The round keys drawn on the machine.
    case vintage
    /// The phone's own keyboard, for Chinese and every other language.
    case system
}

enum BackspaceMode: String, Codable, CaseIterable, Identifiable {
    /// Like correction tape: the last character comes off the page.
    case erase
    /// Like the real thing: the carriage steps back and the next key strikes over.
    case overstrike
    var id: String { rawValue }
}

enum MachineColor: String, Codable, CaseIterable, Identifiable {
    case seafoam, black, cherry, ivory, navy
    var id: String { rawValue }

    var name: String {
        switch self {
        case .seafoam: return L.t("薄荷绿", "Seafoam")
        case .black: return L.t("经典黑", "Classic Black")
        case .cherry: return L.t("樱桃红", "Cherry")
        case .ivory: return L.t("象牙白", "Ivory")
        case .navy: return L.t("海军蓝", "Navy")
        }
    }
}

struct AppSettings: Codable, Equatable {
    var sound = true
    var haptics = true
    var keyboard: KeyboardMode = .vintage
    var machine: MachineColor = .seafoam
    var paper: PaperTone = .cream
    var backspace: BackspaceMode = .erase
    var autoCapitalize = true
    var redRibbon = false
    var zoom: Double = 1.3
    var pageNumbers = true

    private static let key = "settings.v1"

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        sound = try c.decodeIfPresent(Bool.self, forKey: .sound) ?? d.sound
        haptics = try c.decodeIfPresent(Bool.self, forKey: .haptics) ?? d.haptics
        keyboard = try c.decodeIfPresent(KeyboardMode.self, forKey: .keyboard) ?? d.keyboard
        machine = try c.decodeIfPresent(MachineColor.self, forKey: .machine) ?? d.machine
        paper = try c.decodeIfPresent(PaperTone.self, forKey: .paper) ?? d.paper
        backspace = try c.decodeIfPresent(BackspaceMode.self, forKey: .backspace) ?? d.backspace
        autoCapitalize = try c.decodeIfPresent(Bool.self, forKey: .autoCapitalize) ?? d.autoCapitalize
        redRibbon = try c.decodeIfPresent(Bool.self, forKey: .redRibbon) ?? d.redRibbon
        zoom = try c.decodeIfPresent(Double.self, forKey: .zoom) ?? d.zoom
        pageNumbers = try c.decodeIfPresent(Bool.self, forKey: .pageNumbers) ?? d.pageNumbers
    }

    static func load() -> AppSettings {
        var s = AppSettings()
        if let data = UserDefaults.standard.data(forKey: key), let saved = try? JSONDecoder().decode(AppSettings.self, from: data) {
            s = saved
        }
        // Launch arguments for testing.
        let args = UserDefaults.standard
        if let k = args.string(forKey: "keyboard"), let mode = KeyboardMode(rawValue: k) { s.keyboard = mode }
        if let m = args.string(forKey: "machine"), let color = MachineColor(rawValue: m) { s.machine = color }
        if let p = args.string(forKey: "paper"), let tone = PaperTone(rawValue: p) { s.paper = tone }
        if let b = args.string(forKey: "backspace"), let mode = BackspaceMode(rawValue: b) { s.backspace = mode }
        if args.double(forKey: "zoom") > 0 { s.zoom = args.double(forKey: "zoom") }
        return s
    }

    static func reset() {
        UserDefaults.standard.removeObject(forKey: key)
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}
