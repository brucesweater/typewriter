import Foundation

/// The app speaks Chinese or English, following the phone (or `-lang zh` / `-lang en`).
enum L {
    static let zh: Bool = {
        if let lang = UserDefaults.standard.string(forKey: "lang") { return lang.hasPrefix("zh") }
        return Locale.preferredLanguages.first?.hasPrefix("zh") ?? false
    }()

    static func t(_ zh: String, _ en: String) -> String { Self.zh ? zh : en }
}
