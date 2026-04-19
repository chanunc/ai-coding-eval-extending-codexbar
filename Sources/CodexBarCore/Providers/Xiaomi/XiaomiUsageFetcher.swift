import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

#if os(macOS)
import AppKit
import WebKit
#endif

public struct XiaomiUsageFetcher: Sendable {
    private static let log = CodexBarLog.logger("xiaomi-mimo")
    private static let usageURL = URL(string: "https://platform.xiaomimimo.com/#/console/plan-manage")!
    private static let webViewTimeout: TimeInterval = 60

    public static func fetchUsage(
        cookieHeader: String,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        now: Date = Date()) async throws -> XiaomiUsageSnapshot
    {
        guard let normalized = CookieHeaderNormalizer.normalize(cookieHeader) else {
            throw XiaomiSettingsError.invalidCookie
        }

        #if os(macOS)
        do {
            return try await self.fetchUsingWebView(cookieHeader: normalized, environment: environment, now: now)
        } catch let error as XiaomiUsageError {
            if case .parseFailed = error {
                Self.log.debug("Xiaomi webview parse failed, falling back to raw HTML")
                return try await self.fetchUsingHTML(cookieHeader: normalized, environment: environment, now: now)
            }
            throw error
        }
        #else
        return try await self.fetchUsingHTML(cookieHeader: normalized, environment: environment, now: now)
        #endif
    }

    private static func fetchUsingHTML(
        cookieHeader: String,
        environment: [String: String],
        now: Date) async throws -> XiaomiUsageSnapshot
    {
        let url = XiaomiSettingsReader.dashboardURL(environment: environment) ?? Self.usageURL
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36",
            forHTTPHeaderField: "User-Agent")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw XiaomiUsageError.networkError("Invalid response")
        }
        guard httpResponse.statusCode == 200 else {
            if httpResponse.statusCode == 401 || httpResponse.statusCode == 403 {
                throw XiaomiUsageError.invalidCredentials
            }
            let body = String(data: data, encoding: .utf8) ?? ""
            Self.log.error("Xiaomi returned \(httpResponse.statusCode): \(body)")
            throw XiaomiUsageError.networkError("HTTP \(httpResponse.statusCode)")
        }

        let html = String(data: data, encoding: .utf8) ?? ""
        if Self.looksSignedOut(bodyText: html) {
            throw XiaomiUsageError.invalidCredentials
        }
        do {
            return try XiaomiParser.parse(html: html, now: now)
        } catch {
            throw XiaomiUsageError.parseFailed(body: String(html.prefix(500)))
        }
    }
}

public enum XiaomiUsageError: LocalizedError, Sendable, Equatable {
    case invalidCredentials
    case networkError(String)
    case parseFailed(body: String)

    public var errorDescription: String? {
        switch self {
        case .invalidCredentials:
            return "Xiaomi MiMo session expired or is not signed in."
        case let .networkError(message):
            return "Xiaomi MiMo request failed: \(message)"
        case let .parseFailed(body):
            return "Xiaomi MiMo usage data not found. Body sample: \(body.prefix(200))"
        }
    }
}

extension XiaomiUsageFetcher {
    #if os(macOS)
    private struct ScrapeResult {
        let href: String?
        let bodyText: String?
        let bodyHTML: String?
        let title: String?
    }

    @MainActor
    private final class OffscreenWebViewHost {
        private let window: NSWindow

        init(webView: WKWebView) {
            let visibleFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 900, height: 700)
            let frame = CGRect(
                x: visibleFrame.maxX - 1,
                y: visibleFrame.maxY - 1,
                width: min(1200, visibleFrame.width),
                height: min(1600, visibleFrame.height))
            let window = NSWindow(
                contentRect: frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false)
            window.isReleasedWhenClosed = false
            window.backgroundColor = .clear
            window.isOpaque = false
            window.alphaValue = 0.001
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.level = .floating
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.isExcludedFromWindowsMenu = true
            window.contentView = webView
            self.window = window
        }

        func show() {
            self.window.alphaValue = 0.001
            self.window.orderFrontRegardless()
        }

        func close() {
            self.window.close()
        }
    }

    @MainActor
    private static func fetchUsingWebView(
        cookieHeader: String,
        environment: [String: String],
        now: Date) async throws -> XiaomiUsageSnapshot
    {
        let cookies = self.cookies(from: cookieHeader, host: "platform.xiaomimimo.com")
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        if #available(macOS 14.0, *) {
            configuration.preferences.inactiveSchedulingPolicy = .suspend
        }

        let webView = WKWebView(frame: .zero, configuration: configuration)
        let host = OffscreenWebViewHost(webView: webView)
        host.show()
        defer { host.close() }

        try await self.setCookies(cookies, in: configuration.websiteDataStore)
        try await self.load(webView: webView, url: XiaomiSettingsReader.dashboardURL(environment: environment) ?? Self.usageURL)

        let deadline = Date().addingTimeInterval(Self.webViewTimeout)
        var lastHTML: String?
        var lastText: String?
        while Date() < deadline {
            let scrape = try await self.scrape(webView: webView)
            lastHTML = scrape.bodyHTML ?? lastHTML
            lastText = scrape.bodyText ?? lastText
            if let text = scrape.bodyText,
               let parsed = try? XiaomiParser.parse(bodyText: text, html: scrape.bodyHTML, now: now)
            {
                return parsed
            }
            if let html = scrape.bodyHTML,
               let parsed = try? XiaomiParser.parse(html: html, now: now)
            {
                return parsed
            }
            if Self.looksSignedOut(bodyText: scrape.bodyText ?? "", title: scrape.title) {
                throw XiaomiUsageError.invalidCredentials
            }
            try? await Task.sleep(for: .milliseconds(500))
        }

        if let html = lastHTML {
            do {
                return try XiaomiParser.parse(html: html, now: now)
            } catch {
                throw XiaomiUsageError.parseFailed(body: String(html.prefix(500)))
            }
        }
        if let text = lastText {
            do {
                return try XiaomiParser.parse(bodyText: text, now: now)
            } catch {
                throw XiaomiUsageError.parseFailed(body: String(text.prefix(500)))
            }
        }
        throw XiaomiUsageError.parseFailed(body: "no scrape output")
    }

    @MainActor
    private static func load(webView: WKWebView, url: URL) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            let delegate = NavigationDelegate { result in
                cont.resume(with: result)
            }
            webView.codexNavigationDelegate = delegate
            delegate.armTimeout(seconds: Self.webViewTimeout)
            _ = webView.load(URLRequest(url: url))
        }
    }

    @MainActor
    private static func scrape(webView: WKWebView) async throws -> ScrapeResult {
        let script = """
        (() => ({
          href: window.location.href,
          title: document.title || '',
          bodyText: document.body ? String(document.body.innerText || '') : '',
          bodyHTML: document.body ? String(document.body.outerHTML || '') : ''
        }))()
        """
        let value = try await webView.evaluateJavaScript(script)
        guard let dict = value as? [String: Any] else {
            throw XiaomiUsageError.networkError("Could not scrape web view")
        }
        return ScrapeResult(
            href: dict["href"] as? String,
            bodyText: dict["bodyText"] as? String,
            bodyHTML: dict["bodyHTML"] as? String,
            title: dict["title"] as? String)
    }

    @MainActor
    private static func setCookies(_ cookies: [HTTPCookie], in store: WKWebsiteDataStore) async throws {
        for cookie in cookies {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                store.httpCookieStore.setCookie(cookie) {
                    cont.resume()
                }
            }
        }
    }

    private static func cookies(from header: String, host: String) -> [HTTPCookie] {
        let origin = URL(string: "https://\(host)/")!
        return CookieHeaderNormalizer.pairs(from: header).compactMap { pair in
            let properties: [HTTPCookiePropertyKey: Any] = [
                .domain: host,
                .path: "/",
                .name: pair.name,
                .value: pair.value,
                .originURL: origin,
            ]
            return HTTPCookie(properties: properties)
        }
    }
    #endif

    private static func looksSignedOut(bodyText: String, title: String? = nil) -> Bool {
        let text = (bodyText + " " + (title ?? "")).lowercased()
        return text.contains("login") || text.contains("sign in") || text.contains("sign-in") || text.contains("登录")
    }
}
