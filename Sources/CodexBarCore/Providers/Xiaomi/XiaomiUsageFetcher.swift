import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct XiaomiUsageFetcher: Sendable {
    private static let log = CodexBarLog.logger(LogCategories.xiaomiUsage)
    private static let planURL =
        URL(string: "https://platform.xiaomimimo.com/#/console/plan-manage")!

    public static func fetchUsage(cookieHeader: String, now: Date = Date()) async throws -> XiaomiUsageSnapshot {
        guard let normalized = XiaomiCookieHeader.normalized(from: cookieHeader) else {
            throw XiaomiUsageError.invalidSession
        }

        let html = try await self.fetchPlanHTML(cookieHeader: normalized)

        do {
            return try XiaomiParser.parse(html: html, now: now)
        } catch {
            Self.log.error("HTML parse failed, trying raw fetch: \(error.localizedDescription)")
            throw error
        }
    }

    private static func fetchPlanHTML(cookieHeader: String) async throws -> String {
        var request = URLRequest(url: self.planURL)
        request.httpMethod = "GET"
        request.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
        request.setValue(
            "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
            forHTTPHeaderField: "Accept")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) " +
            "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("https://platform.xiaomimimo.com", forHTTPHeaderField: "Referer")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw XiaomiUsageError.networkError("Invalid response type")
        }

        if httpResponse.statusCode == 401 || httpResponse.statusCode == 403 {
            throw XiaomiUsageError.invalidSession
        }

        guard httpResponse.statusCode == 200 else {
            throw XiaomiUsageError.networkError("HTTP \(httpResponse.statusCode)")
        }

        guard let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw XiaomiUsageError.parseFailed("Could not decode response as text")
        }

        return html
    }
}

public enum XiaomiUsageError: LocalizedError, Sendable, Equatable {
    case missingCookie
    case invalidSession
    case networkError(String)
    case parseFailed(String)

    public var errorDescription: String? {
        switch self {
        case .missingCookie:
            "Xiaomi MiMo session not found. Sign in to platform.xiaomimimo.com in your browser."
        case .invalidSession:
            "Xiaomi MiMo session is invalid or expired. Please sign in again."
        case let .networkError(msg):
            "Xiaomi MiMo network error: \(msg)"
        case let .parseFailed(msg):
            "Failed to parse Xiaomi MiMo usage: \(msg)"
        }
    }
}
