import Foundation
import Testing
@testable import CodexBarCore

private func makeContext(
    sourceMode: ProviderSourceMode = .web,
    settings: ProviderSettingsSnapshot? = nil,
    env: [String: String] = [:]) -> ProviderFetchContext
{
    let browserDetection = BrowserDetection(cacheTTL: 0)
    return ProviderFetchContext(
        runtime: .app,
        sourceMode: sourceMode,
        includeCredits: false,
        webTimeout: 1,
        webDebugDumpHTML: false,
        verbose: false,
        env: env,
        settings: settings,
        fetcher: UsageFetcher(environment: env),
        claudeFetcher: ClaudeUsageFetcher(browserDetection: browserDetection),
        browserDetection: browserDetection)
}

// MARK: - Descriptor Tests

struct XiaomiDescriptorTests {
    @Test
    func descriptorHasCorrectIdentity() {
        let descriptor = XiaomiProviderDescriptor.descriptor
        #expect(descriptor.id == .xiaomi)
        #expect(descriptor.metadata.displayName == "Xiaomi MiMo")
        #expect(descriptor.metadata.cliName == "xiaomi-mimo")
    }

    @Test
    func descriptorIsNotPrimaryAndDisabledByDefault() {
        let meta = XiaomiProviderDescriptor.descriptor.metadata
        #expect(meta.isPrimaryProvider == false)
        #expect(meta.defaultEnabled == false)
        #expect(meta.supportsCredits == false)
        #expect(meta.supportsOpus == false)
    }

    @Test
    func descriptorSupportsAutoAndWebSourceModes() {
        let descriptor = XiaomiProviderDescriptor.descriptor
        #expect(descriptor.fetchPlan.sourceModes.contains(.auto))
        #expect(descriptor.fetchPlan.sourceModes.contains(.web))
        #expect(!descriptor.fetchPlan.sourceModes.contains(.api))
    }

    @Test
    func descriptorDashboardURLPointsToPlanPage() {
        let meta = XiaomiProviderDescriptor.descriptor.metadata
        #expect(meta.dashboardURL?.contains("plan-manage") == true)
        #expect(meta.dashboardURL?.contains("xiaomimimo.com") == true)
    }

    @Test
    func descriptorHasNoVersionDetector() {
        let descriptor = XiaomiProviderDescriptor.descriptor
        #expect(descriptor.cli.versionDetector == nil)
    }

    @Test
    func descriptorTokenCostNotSupported() {
        let descriptor = XiaomiProviderDescriptor.descriptor
        #expect(descriptor.tokenCost.supportsTokenCost == false)
    }
}

// MARK: - Parser Tests

struct XiaomiParserTests {
    private func loadFixture() throws -> String {
        guard let url = Bundle.module.url(forResource: "xiaomi-plan-manage", withExtension: "html") else {
            throw TestError.missingFixture
        }
        return try String(contentsOf: url, encoding: .utf8)
    }

    @Test
    func parsesFixtureSuccessfully() throws {
        let html = try self.loadFixture()
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let snapshot = try XiaomiParser.parse(html: html, now: now)

        #expect(snapshot.usedCredits == 1234)
        #expect(snapshot.totalCredits == 5000)
        #expect(snapshot.usedPercent > 0)
        #expect(snapshot.updatedAt == now)
    }

    @Test
    func extractsUsedAndTotalFromFractionText() throws {
        let html = "<html><body>1234 / 5000 credits used</body></html>"
        let snapshot = try XiaomiParser.parse(html: html)
        #expect(snapshot.usedCredits == 1234)
        #expect(snapshot.totalCredits == 5000)
        let expectedPct = 1234.0 / 5000.0 * 100
        #expect(abs(snapshot.usedPercent - expectedPct) < 0.01)
    }

    @Test
    func extractsUsedPercentFromJSON() throws {
        let html = #"<html><body><script>{"usedPercent":74.5}</script></body></html>"#
        let snapshot = try XiaomiParser.parse(html: html)
        #expect(abs(snapshot.usedPercent - 74.5) < 0.01)
    }

    @Test
    func parsesValidityTimestamp() throws {
        let html = "<html><body>Valid until 2026-05-17 23:59 (UTC)</body></html>"
        let snapshot = try XiaomiParser.parse(html: html)
        #expect(snapshot.validUntilDescription?.contains("2026-05-17") == true)
    }

    @Test
    func throwsWhenNoUsageDataPresent() {
        let html = "<html><body><p>Welcome to Xiaomi MiMo Platform</p></body></html>"
        #expect(throws: XiaomiUsageError.self) {
            try XiaomiParser.parse(html: html)
        }
    }

    @Test
    func doesNotFabricateZeroPercentWhenNoData() {
        let html = "<html><body><p>Dashboard loading...</p></body></html>"
        #expect(throws: (any Error).self) {
            try XiaomiParser.parse(html: html)
        }
    }
}

// MARK: - Snapshot Conversion Tests

struct XiaomiUsageSnapshotConversionTests {
    @Test
    func correctUsedPercent() {
        let snapshot = XiaomiUsageSnapshot(
            planName: "Standard",
            validUntil: nil,
            validUntilDescription: nil,
            usedCredits: 2500,
            totalCredits: 5000,
            usedPercent: 50.0,
            updatedAt: Date())

        let usage = snapshot.toUsageSnapshot()
        #expect(abs((usage.primary?.usedPercent ?? 0) - 50.0) < 0.01)
    }

    @Test
    func correctResetsAtFromSnapshot() {
        let resetDate = Date(timeIntervalSince1970: 1_780_000_000)
        let snapshot = XiaomiUsageSnapshot(
            planName: nil,
            validUntil: resetDate,
            validUntilDescription: "Valid until 2026-05-17",
            usedCredits: 100,
            totalCredits: 1000,
            usedPercent: 10.0,
            updatedAt: Date())

        let usage = snapshot.toUsageSnapshot()
        #expect(usage.primary?.resetsAt == resetDate)
    }

    @Test
    func gracefulFallbackToResetDescriptionWhenNoDate() {
        let snapshot = XiaomiUsageSnapshot(
            planName: nil,
            validUntil: nil,
            validUntilDescription: "Valid until 2026-05-17 23:59 (UTC)",
            usedCredits: 0,
            totalCredits: 0,
            usedPercent: 45.0,
            updatedAt: Date())

        let usage = snapshot.toUsageSnapshot()
        #expect(usage.primary?.resetsAt == nil)
        #expect(usage.primary?.resetDescription?.contains("2026-05-17") == true)
    }

    @Test
    func planNameSurfacedAsLoginMethod() {
        let snapshot = XiaomiUsageSnapshot(
            planName: "Standard",
            validUntil: nil,
            validUntilDescription: nil,
            usedCredits: 100,
            totalCredits: 1000,
            usedPercent: 10.0,
            updatedAt: Date())

        let usage = snapshot.toUsageSnapshot()
        #expect(usage.identity?.loginMethod == "Standard")
    }

    @Test
    func usedPercentClampedBetweenZeroAndHundred() {
        let tooHigh = XiaomiUsageSnapshot(
            planName: nil,
            validUntil: nil,
            validUntilDescription: nil,
            usedCredits: 0,
            totalCredits: 0,
            usedPercent: 120.0,
            updatedAt: Date())

        let tooLow = XiaomiUsageSnapshot(
            planName: nil,
            validUntil: nil,
            validUntilDescription: nil,
            usedCredits: 0,
            totalCredits: 0,
            usedPercent: -5.0,
            updatedAt: Date())

        #expect((tooHigh.toUsageSnapshot().primary?.usedPercent ?? 200) <= 100)
        #expect((tooLow.toUsageSnapshot().primary?.usedPercent ?? -1) >= 0)
    }
}

// MARK: - Cookie Header Tests

struct XiaomiCookieHeaderTests {
    @Test
    func normalizesPlainCookieString() {
        let result = XiaomiCookieHeader.normalized(from: "session=abc123; token=xyz")
        #expect(result == "session=abc123; token=xyz")
    }

    @Test
    func stripsCookiePrefix() {
        let result = XiaomiCookieHeader.normalized(from: "Cookie: session=abc123")
        #expect(result == "session=abc123")
    }

    @Test
    func stripsWrappingDoubleQuotes() {
        let result = XiaomiCookieHeader.normalized(from: "\"session=abc123\"")
        #expect(result == "session=abc123")
    }

    @Test
    func stripsWrappingSingleQuotes() {
        let result = XiaomiCookieHeader.normalized(from: "'session=abc123'")
        #expect(result == "session=abc123")
    }

    @Test
    func returnsNilForEmptyString() {
        #expect(XiaomiCookieHeader.normalized(from: "") == nil)
        #expect(XiaomiCookieHeader.normalized(from: nil) == nil)
    }

    @Test
    func manualmodeOverrideTakesPriority() {
        let settings = ProviderSettingsSnapshot.make(
            xiaomi: .init(cookieSource: .manual, manualCookieHeader: "session=manual"))
        let context = makeContext(settings: settings, env: ["XIAOMI_MIMO_COOKIE": "session=env"])
        let result = XiaomiCookieHeader.resolveCookieOverride(context: context)
        #expect(result == "session=manual")
    }

    @Test
    func envCookieFallsBackWhenNotManualMode() {
        let settings = ProviderSettingsSnapshot.make(
            xiaomi: .init(cookieSource: .auto, manualCookieHeader: nil))
        let context = makeContext(settings: settings, env: ["XIAOMI_MIMO_COOKIE": "session=env"])
        let result = XiaomiCookieHeader.resolveCookieOverride(context: context)
        #expect(result == "session=env")
    }
}

// MARK: - Settings Reader Tests

struct XiaomiSettingsReaderTests {
    @Test
    func readsCookieFromEnvironment() {
        let env = ["XIAOMI_MIMO_COOKIE": "session=test123"]
        let result = XiaomiSettingsReader.cookieHeader(environment: env)
        #expect(result == "session=test123")
    }

    @Test
    func fallsBackToShortKey() {
        let env = ["XIAOMI_COOKIE": "session=fallback"]
        let result = XiaomiSettingsReader.cookieHeader(environment: env)
        #expect(result == "session=fallback")
    }

    @Test
    func returnsNilWhenNoEnvVarSet() {
        let result = XiaomiSettingsReader.cookieHeader(environment: [:])
        #expect(result == nil)
    }
}

private enum TestError: Error {
    case missingFixture
}
