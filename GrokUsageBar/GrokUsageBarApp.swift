//
//  GrokUsageBarApp.swift
//  GrokUsageBar
//
//  Menu bar utility that mirrors Grok Build's /usage credit percentage.
//

import SwiftUI

@main
struct GrokUsageBarApp: App {
    @StateObject private var usageStore = UsageStore()
    @ObservedObject private var languageSettings = LanguageSettings.shared

    init() {
        // Pin login to /Applications even if this process is a Debug/Xcode build.
        LaunchAtLogin.reconcileOnLaunch()
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarPanel()
                .environmentObject(usageStore)
                .environmentObject(languageSettings)
                .environment(\.locale, languageSettings.locale)
                .id(languageSettings.language)
        } label: {
            MenuBarLabel()
                .environmentObject(usageStore)
                .environmentObject(languageSettings)
                .environment(\.locale, languageSettings.locale)
                .id(languageSettings.language)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environmentObject(usageStore)
                .environmentObject(languageSettings)
                .environment(\.locale, languageSettings.locale)
                .id(languageSettings.language)
        }
    }
}
