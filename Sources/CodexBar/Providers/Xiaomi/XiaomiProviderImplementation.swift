import AppKit
import CodexBarCore
import CodexBarMacroSupport
import Foundation
import SwiftUI

@ProviderImplementationRegistration
struct XiaomiProviderImplementation: ProviderImplementation {
    let id: UsageProvider = .xiaomi

    @MainActor
    func presentation(context _: ProviderPresentationContext) -> ProviderPresentation {
        ProviderPresentation { context in
            context.store.sourceLabel(for: context.provider)
        }
    }

    @MainActor
    func observeSettings(_ settings: SettingsStore) {
        _ = settings.xiaomiCookieSource
        _ = settings.xiaomiCookieHeader
    }

    @MainActor
    func settingsSnapshot(context: ProviderSettingsSnapshotContext) -> ProviderSettingsSnapshotContribution? {
        .xiaomi(context.settings.xiaomiSettingsSnapshot)
    }

    @MainActor
    func settingsPickers(context: ProviderSettingsContext) -> [ProviderSettingsPickerDescriptor] {
        let cookieBinding = Binding(
            get: { context.settings.xiaomiCookieSource.rawValue },
            set: { raw in
                context.settings.xiaomiCookieSource = ProviderCookieSource(rawValue: raw) ?? .auto
            })
        let cookieOptions = ProviderCookieSourceUI.options(
            allowsOff: false,
            keychainDisabled: context.settings.debugDisableKeychainAccess)

        let cookieSubtitle: () -> String? = {
            ProviderCookieSourceUI.subtitle(
                source: context.settings.xiaomiCookieSource,
                keychainDisabled: context.settings.debugDisableKeychainAccess,
                auto: "Automatic imports browser cookies.",
                manual: "Paste a Cookie header from platform.xiaomimimo.com.",
                off: "Xiaomi MiMo cookies are disabled.")
        }

        return [
            ProviderSettingsPickerDescriptor(
                id: "xiaomi-cookie-source",
                title: "Cookie source",
                subtitle: "Automatic imports browser cookies.",
                dynamicSubtitle: cookieSubtitle,
                binding: cookieBinding,
                options: cookieOptions,
                isVisible: nil,
                onChange: nil,
                trailingText: {
                    guard let entry = CookieHeaderCache.load(provider: .xiaomi) else { return nil }
                    let when = entry.storedAt.relativeDescription()
                    return "Cached: \(entry.sourceLabel) • \(when)"
                }),
        ]
    }

    @MainActor
    func settingsFields(context: ProviderSettingsContext) -> [ProviderSettingsFieldDescriptor] {
        [
            ProviderSettingsFieldDescriptor(
                id: "xiaomi-cookie",
                title: "Cookie header",
                subtitle: "",
                kind: .secure,
                placeholder: "Cookie: …",
                binding: context.stringBinding(\.xiaomiCookieHeader),
                actions: [
                    ProviderSettingsActionDescriptor(
                        id: "xiaomi-open-dashboard",
                        title: "Open MiMo Plan",
                        style: .link,
                        isVisible: nil,
                        perform: {
                            if let url = URL(string: "https://platform.xiaomimimo.com/#/console/plan-manage") {
                                NSWorkspace.shared.open(url)
                            }
                        }),
                ],
                isVisible: {
                    context.settings.xiaomiCookieSource == .manual
                },
                onActivate: { context.settings.ensureXiaomiCookieLoaded() }),
        ]
    }
}
