import Foundation

public enum XiaomiCookieHeader {
    public static func resolveCookieOverride(context: ProviderFetchContext) -> String? {
        if let settings = context.settings?.xiaomi, settings.cookieSource == .manual {
            if let manual = settings.manualCookieHeader, !manual.isEmpty {
                return self.normalized(from: manual)
            }
        }

        if let envCookie = self.normalized(from: context.env["XIAOMI_MIMO_COOKIE"]) {
            return envCookie
        }
        if let envCookie = self.normalized(from: context.env["XIAOMI_COOKIE"]) {
            return envCookie
        }

        return nil
    }

    public static func normalized(from raw: String?) -> String? {
        guard var value = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        value = self.stripCookiePrefix(value)
        value = self.stripWrappingQuotes(value)
        value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private static func stripCookiePrefix(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("cookie:") else { return trimmed }
        let idx = trimmed.index(trimmed.startIndex, offsetBy: "cookie:".count)
        return String(trimmed[idx...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func stripWrappingQuotes(_ raw: String) -> String {
        guard raw.count >= 2 else { return raw }
        if (raw.hasPrefix("\"") && raw.hasSuffix("\"")) ||
            (raw.hasPrefix("'") && raw.hasSuffix("'"))
        {
            return String(raw.dropFirst().dropLast())
        }
        return raw
    }
}
