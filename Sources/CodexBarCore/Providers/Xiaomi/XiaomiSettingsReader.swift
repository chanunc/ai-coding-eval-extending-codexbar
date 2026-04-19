import Foundation

public enum XiaomiSettingsReader {
    public static func cookieHeader(
        environment: [String: String] = ProcessInfo.processInfo.environment) -> String?
    {
        let keys = ["XIAOMI_MIMO_COOKIE", "XIAOMI_COOKIE"]
        for key in keys {
            if let normalized = XiaomiCookieHeader.normalized(from: environment[key]) {
                return normalized
            }
        }
        return nil
    }
}
