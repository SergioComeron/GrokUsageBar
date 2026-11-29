//
//  LanguageSettings.swift
//  GrokUsageBar
//
//  Observable wrapper so Settings and the menu refresh as soon as the
//  language changes. The choice itself lives in UserDefaults via AppLanguage.
//

import Foundation
import Combine

final class LanguageSettings: ObservableObject {
    static let shared = LanguageSettings()

    @Published var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: AppLanguage.defaultsKey)
        }
    }

    var locale: Locale { language.locale }

    private init() {
        language = AppLanguage.stored
    }
}
