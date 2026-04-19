import CodexBarCore
import Foundation

extension SettingsStore {
    var xiaomiManualCookieHeader: String {
        get { self.configSnapshot.providerConfig(for: .xiaomi)?.sanitizedCookieHeader ?? "" }
        set {
            self.updateProviderConfig(provider: .xiaomi) { entry in
                entry.cookieHeader = self.normalizedConfigValue(newValue)
            }
            self.logSecretUpdate(provider: .xiaomi, field: "cookieHeader", value: newValue)
        }
    }

    var xiaomiCookieSource: ProviderCookieSource {
        get { self.resolvedCookieSource(provider: .xiaomi, fallback: .auto) }
        set {
            self.updateProviderConfig(provider: .xiaomi) { entry in
                entry.cookieSource = newValue
            }
            self.logProviderModeChange(provider: .xiaomi, field: "cookieSource", value: newValue.rawValue)
        }
    }

    func ensureXiaomiCookieLoaded() {}
}

extension SettingsStore {
    func xiaomiSettingsSnapshot(tokenOverride: TokenAccountOverride?)
        -> ProviderSettingsSnapshot.XiaomiProviderSettings
    {
        _ = tokenOverride
        self.ensureXiaomiCookieLoaded()
        return ProviderSettingsSnapshot.XiaomiProviderSettings(
            cookieSource: self.xiaomiCookieSource,
            manualCookieHeader: self.xiaomiManualCookieHeader)
    }
}
