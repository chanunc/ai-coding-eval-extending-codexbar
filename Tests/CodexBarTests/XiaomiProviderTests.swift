import Foundation
import Testing
@testable import CodexBarCore

struct XiaomiSettingsReaderTests {
    @Test
    func `cookie header reads from environment`() {
        let header = XiaomiSettingsReader.cookieHeader(environment: [
            "XIAOMI_MIMO_COOKIE": "foo=bar; baz=qux",
        ])

        #expect(header == "foo=bar; baz=qux")
    }

    @Test
    func `cookie header strips quotes`() {
        let header = XiaomiSettingsReader.cookieHeader(environment: [
            "XIAOMI_MIMO_COOKIE_HEADER": "\"foo=bar\"",
        ])

        #expect(header == "foo=bar")
    }
}

struct XiaomiParserTests {
    @Test
    func `parses usage fixture`() throws {
        let fixtureURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures", isDirectory: true)
            .appendingPathComponent("xiaomi-plan-manage.html")
        let html = try String(contentsOf: fixtureURL, encoding: .utf8)

        let snapshot = try XiaomiParser.parse(html: html, now: Date(timeIntervalSince1970: 1_700_000_000))

        #expect(snapshot.planName == "MiMo Pro")
        #expect(snapshot.validityText == "Valid until 2026-08-01 12:30:00 (UTC)")
        #expect(snapshot.usedCredits == 50)
        #expect(snapshot.totalCredits == 100)
        #expect(snapshot.usedPercent == 50)
        #expect(snapshot.resetsAt != nil)

        let usage = snapshot.toUsageSnapshot()
        #expect(usage.primary?.usedPercent == 50)
        #expect(usage.loginMethod(for: .xiaomi) == "MiMo Pro")
    }

    @Test
    func `rejects pages with no usage data`() {
        #expect(throws: XiaomiParser.ParseError.noUsageData) {
            _ = try XiaomiParser.parse(html: "<html><body><h1>Plan</h1></body></html>")
        }
    }
}

struct XiaomiWebFetchStrategyTests {
    private func makeContext(settings: ProviderSettingsSnapshot, env: [String: String] = [:]) -> ProviderFetchContext {
        ProviderFetchContext(
            runtime: .app,
            sourceMode: .auto,
            includeCredits: false,
            webTimeout: 1,
            webDebugDumpHTML: false,
            verbose: false,
            env: env,
            settings: settings,
            fetcher: UsageFetcher(environment: env),
            claudeFetcher: StubClaudeFetcher(),
            browserDetection: BrowserDetection(cacheTTL: 0))
    }

    @Test
    func `manual cookie header wins over environment`() {
        let settings = ProviderSettingsSnapshot.make(
            xiaomi: .init(cookieSource: .manual, manualCookieHeader: "foo=bar"))
        let context = self.makeContext(settings: settings, env: ["XIAOMI_MIMO_COOKIE": "baz=qux"])

        let resolved = XiaomiWebFetchStrategy.resolveCookieHeader(context: context, allowCached: false)

        #expect(resolved == "foo=bar")
    }

    @Test
    func `environment cookie is used when manual cookie is absent`() {
        let settings = ProviderSettingsSnapshot.make(
            xiaomi: .init(cookieSource: .auto, manualCookieHeader: nil))
        let context = self.makeContext(settings: settings, env: ["XIAOMI_MIMO_COOKIE_HEADER": "foo=bar"])

        let resolved = XiaomiWebFetchStrategy.resolveCookieHeader(context: context, allowCached: false)

        #expect(resolved == "foo=bar")
    }

    private struct StubClaudeFetcher: ClaudeUsageFetching {
        func loadLatestUsage(model _: String) async throws -> ClaudeUsageSnapshot {
            throw ClaudeUsageError.parseFailed("stub")
        }

        func debugRawProbe(model _: String) async -> String {
            "stub"
        }

        func detectVersion() -> String? {
            nil
        }
    }
}
