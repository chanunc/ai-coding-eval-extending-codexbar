import Foundation

public struct XiaomiSettingsReader: Sendable {
    public static let cookieHeaderKeys = [
        "XIAOMI_MIMO_COOKIE",
        "XIAOMI_MIMO_COOKIE_HEADER",
    ]
    public static let dashboardURLKey = "XIAOMI_MIMO_DASHBOARD_URL"

    public static func cookieHeader(
        environment: [String: String] = ProcessInfo.processInfo.environment) -> String?
    {
        for key in self.cookieHeaderKeys {
            guard let raw = environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty
            else {
                continue
            }
            if CookieHeaderNormalizer.normalize(raw) != nil {
                return raw
            }
        }
        return nil
    }

    public static func dashboardURL(
        environment: [String: String] = ProcessInfo.processInfo.environment) -> URL?
    {
        guard let raw = self.cleaned(environment[self.dashboardURLKey]) else { return nil }
        if let url = URL(string: raw), url.scheme != nil {
            return url
        }
        return URL(string: "https://\(raw)")
    }

    static func cleaned(_ raw: String?) -> String? {
        guard var value = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        if (value.hasPrefix("\"") && value.hasSuffix("\"")) ||
            (value.hasPrefix("'") && value.hasSuffix("'"))
        {
            value.removeFirst()
            value.removeLast()
        }
        value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

public enum XiaomiSettingsError: LocalizedError, Sendable {
    case missingCookie
    case invalidCookie

    public var errorDescription: String? {
        switch self {
        case .missingCookie:
            return "Xiaomi MiMo session not found. Sign in to platform.xiaomimimo.com in your browser or paste a manual Cookie header."
        case .invalidCookie:
            return "Xiaomi MiMo cookie header is invalid."
        }
    }
}
