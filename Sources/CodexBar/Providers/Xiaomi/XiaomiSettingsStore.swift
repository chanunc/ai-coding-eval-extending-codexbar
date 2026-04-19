import CodexBarCore
import Foundation

extension SettingsStore {
    var xiaomiSettingsSnapshot: ProviderSettingsSnapshot.XiaomiProviderSettings {
        ProviderSettingsSnapshot.XiaomiProviderSettings(
            cookieSource: self.xiaomiCookieSource,
            manualCookieHeader: self.xiaomiCookieHeader)
    }

    func ensureXiaomiCookieLoaded() {}
}
