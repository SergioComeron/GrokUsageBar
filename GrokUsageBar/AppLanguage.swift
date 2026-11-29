//
//  AppLanguage.swift
//  GrokUsageBar
//
//  Language choice for the UI. "system" follows the macOS preferred language
//  when it is Spanish or English, and falls back to English otherwise.
//

import Foundation

enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case spanish = "es"
    case english = "en"

    static let defaultsKey = "appLanguage"

    /// Tests can pin a locale so assertions stay stable on any Mac.
    static var overrideLocale: Locale?

    /// Tests can stub the macOS preferred-language list.
    static var preferredLanguagesProvider: () -> [String] = { Locale.preferredLanguages }

    var id: String { rawValue }

    static var stored: AppLanguage {
        let raw = UserDefaults.standard.string(forKey: defaultsKey) ?? AppLanguage.system.rawValue
        return AppLanguage(rawValue: raw) ?? .system
    }

    var locale: Locale {
        switch self {
        case .spanish:
            return Locale(identifier: "es")
        case .english:
            return Locale(identifier: "en")
        case .system:
            return Self.resolvedSystemLocale()
        }
    }

    /// Preferred language if it is Spanish or English; otherwise English.
    static func resolvedSystemLocale(preferredLanguages: [String]? = nil) -> Locale {
        let preferred = (preferredLanguages ?? preferredLanguagesProvider()).first ?? "en"
        if languageCode(from: preferred) == "es" {
            return Locale(identifier: "es")
        }
        return Locale(identifier: "en")
    }

    /// "es-ES", "es_MX", "es" → "es". Avoids Locale.language (macOS 13+).
    static func languageCode(from identifier: String) -> String {
        let normalized = identifier.replacingOccurrences(of: "_", with: "-").lowercased()
        return normalized.split(separator: "-").first.map(String.init) ?? "en"
    }

    static var currentLocale: Locale {
        if let overrideLocale { return overrideLocale }
        return stored.locale
    }
}

#if SWIFT_PACKAGE
private let rootL10nBundle: Bundle = .module
#else
private let rootL10nBundle: Bundle = .main
#endif

/// The compiled .lproj for `locale`, so the language choice is honoured even
/// when the process still follows the system preferred language.
private func l10nBundle(for locale: Locale) -> Bundle {
    let code = AppLanguage.languageCode(from: locale.identifier)
    for language in [code, "en"] {
        if let path = rootL10nBundle.path(forResource: language, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle
        }
    }
    return rootL10nBundle
}

/// Localized string using the current language choice (or a test override).
func L(_ key: String.LocalizationValue, locale: Locale = AppLanguage.currentLocale) -> String {
    String(localized: key, bundle: l10nBundle(for: locale), locale: locale)
}

/// Substitute `%@` placeholders after lookup. Safer than `String(format:)` when
/// the template also contains a literal percent sign ("100%").
func LFormat(_ key: String.LocalizationValue, locale: Locale = AppLanguage.currentLocale, _ args: String...) -> String {
    var result = L(key, locale: locale)
    for arg in args {
        guard let range = result.range(of: "%@") else { break }
        result.replaceSubrange(range, with: arg)
    }
    return result
}
