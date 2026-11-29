//
//  MenuBarLabel.swift
//  GrokUsageBar
//

import SwiftUI

struct MenuBarLabel: View {
    @EnvironmentObject private var store: UsageStore
    @EnvironmentObject private var languageSettings: LanguageSettings

    var body: some View {
        // MenuBarExtra prefers a compact HStack of image + text.
        // GrokLogo is a template asset (black glyph) so it follows menu-bar tint.
        HStack(spacing: 4) {
            Image("GrokLogo")
                .resizable()
                .renderingMode(.template)
                .interpolation(.high)
                .frame(width: 14, height: 14)
                .accessibilityHidden(true)
            Text(labelText)
                .monospacedDigit()
                .foregroundStyle(labelColor)
            if store.isStale {
                Circle()
                    .fill(Color.orange)
                    .frame(width: 5, height: 5)
                    .accessibilityLabel(L("Stale data"))
            }
        }
        .opacity(store.isStale ? 0.55 : 1)
        .help(helpText)
        .environment(\.locale, languageSettings.locale)
    }

    private var labelText: String {
        store.state.menuBarLabelText
    }

    private var labelColor: Color {
        switch store.state.menuBarUsageLevel {
        case .ok, .unknown:
            return .primary
        case .warn:
            return .orange
        case .high:
            return .red
        }
    }

    private var helpText: String {
        switch store.state {
        case .loaded(let usage):
            return detail(for: usage, stale: nil)
        case .stale(let usage, let reason):
            return detail(for: usage, stale: reason ?? L("Refreshing…"))
        case .loading:
            return L("Refreshing Grok usage…")
        case .needsLogin:
            return L("Sign in with Grok")
        case .failed(let message):
            return message
        case .idle:
            return L("Grok usage")
        }
    }

    private func detail(for usage: BillingUsage, stale: String?) -> String {
        let mock = store.isMockData ? L(" [mock]") : ""
        var parts: [String] = []
        if let stale {
            parts.append(L("Out of date — \(stale)"))
        }
        if let plan = usage.subscription {
            parts.append(plan.displayName)
        }
        parts.append("\(usage.periodKind.titleLabel) \(usage.percentDisplay)\(mock)")
        if let summary = usage.periodSummaryDisplay {
            parts.append(summary)
        }
        return parts.joined(separator: " · ")
    }
}
