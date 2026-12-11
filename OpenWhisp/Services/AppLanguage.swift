import Foundation

/// The language the user picks in onboarding (and the UI half of it in
/// Settings > General): the app's UI language plus the matching dictation setup.
public enum AppLanguage: String, CaseIterable, Sendable {
    case russian = "ru"
    case english = "en"

    /// Shown in its own language, so the choice reads right whatever the UI is in.
    public var nativeName: String {
        switch self {
        case .russian: return "Русский"
        case .english: return "English"
        }
    }

    /// Russian when the first preferred language is Russian, else English.
    /// Pass `Locale.preferredLanguages` ("ru-RU", "ru", "en-US", ...).
    public static func preselected(preferredLanguages: [String]) -> AppLanguage {
        guard let first = preferredLanguages.first else { return .english }
        return languageCode(first) == "ru" ? .russian : .english
    }

    /// The language the running UI actually uses, from
    /// `Bundle.main.preferredLocalizations`.
    public static func current(localizations: [String]) -> AppLanguage {
        preselected(preferredLanguages: localizations)
    }

    /// Value for the app's `AppleLanguages` default; read by the system at launch.
    public var appleLanguages: [String] { [rawValue] }

    /// Value for the `language` (spoken language) setting.
    public var dictationLanguage: String { rawValue }

    /// Engine to switch to when the choice is made in onboarding. Russian gets
    /// GigaAM (best Russian accuracy). GigaAM can't do English, so English only
    /// moves off it, back to the build's default engine.
    public func transcriptionEngine(current: String, defaultEngine: String) -> String {
        switch self {
        case .russian: return "gigaam"
        case .english: return current == "gigaam" ? defaultEngine : current
        }
    }

    private static func languageCode(_ tag: String) -> String {
        String(tag.lowercased().prefix { $0 != "-" && $0 != "_" })
    }
}
