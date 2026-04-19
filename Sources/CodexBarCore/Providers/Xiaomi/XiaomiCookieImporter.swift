import Foundation

#if os(macOS)
import SweetCookieKit

private let xiaomiCookieImportOrder: BrowserCookieImportOrder =
    ProviderDefaults.metadata[.xiaomi]?.browserCookieOrder ?? Browser.defaultImportOrder

public enum XiaomiCookieImporter {
    private static let cookieClient = BrowserCookieClient()
    private static let cookieDomains = [
        "platform.xiaomimimo.com",
        "aistudio.xiaomimimo.com",
        "xiaomimimo.com",
    ]

    public struct SessionInfo: Sendable {
        public let cookies: [HTTPCookie]
        public let sourceLabel: String

        public init(cookies: [HTTPCookie], sourceLabel: String) {
            self.cookies = cookies
            self.sourceLabel = sourceLabel
        }

        public var cookieHeader: String {
            self.cookies.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
        }
    }

    nonisolated(unsafe) static var importSessionOverrideForTesting:
        ((BrowserDetection, ((String) -> Void)?) throws -> SessionInfo)?

    public static func importSessions(
        browserDetection: BrowserDetection,
        logger: ((String) -> Void)? = nil) throws -> [SessionInfo]
    {
        if let override = self.importSessionOverrideForTesting {
            return [try override(browserDetection, logger)]
        }

        var sessions: [SessionInfo] = []
        let installedBrowsers = xiaomiCookieImportOrder.cookieImportCandidates(using: browserDetection)
        for browserSource in installedBrowsers {
            do {
                let perSource = try self.importSessions(from: browserSource, logger: logger)
                sessions.append(contentsOf: perSource)
            } catch {
                BrowserCookieAccessGate.recordIfNeeded(error)
                logger?("[xiaomi-cookie] \(browserSource.displayName) cookie import failed: \(error.localizedDescription)")
            }
        }

        guard !sessions.isEmpty else {
            throw XiaomiSettingsError.missingCookie
        }
        return sessions
    }

    public static func importSessions(
        from browserSource: Browser,
        logger: ((String) -> Void)? = nil) throws -> [SessionInfo]
    {
        let query = BrowserCookieQuery(domains: self.cookieDomains)
        let sources = try Self.cookieClient.codexBarRecords(
            matching: query,
            in: browserSource,
            logger: { message in logger?("[xiaomi-cookie] \(message)") })

        var sessions: [SessionInfo] = []
        for source in sources where !source.records.isEmpty {
            let httpCookies = BrowserCookieClient.makeHTTPCookies(source.records, origin: query.origin)
            guard !httpCookies.isEmpty else { continue }
            sessions.append(SessionInfo(cookies: httpCookies, sourceLabel: source.label))
        }
        return sessions
    }

    public static func importSession(
        browserDetection: BrowserDetection,
        logger: ((String) -> Void)? = nil) throws -> SessionInfo
    {
        guard let session = try self.importSessions(browserDetection: browserDetection, logger: logger).first else {
            throw XiaomiSettingsError.missingCookie
        }
        return session
    }

    public static func hasSession(browserDetection: BrowserDetection, logger: ((String) -> Void)? = nil) -> Bool {
        do {
            return try !self.importSessions(browserDetection: browserDetection, logger: logger).isEmpty
        } catch {
            return false
        }
    }
}
#endif
