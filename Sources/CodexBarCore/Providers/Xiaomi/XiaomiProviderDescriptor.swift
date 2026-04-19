import CodexBarMacroSupport
import Foundation

@ProviderDescriptorRegistration
@ProviderDescriptorDefinition
public enum XiaomiProviderDescriptor {
    static func makeDescriptor() -> ProviderDescriptor {
        ProviderDescriptor(
            id: .xiaomi,
            metadata: ProviderMetadata(
                id: .xiaomi,
                displayName: "Xiaomi MiMo",
                sessionLabel: "Credits",
                weeklyLabel: "Plan",
                opusLabel: nil,
                supportsOpus: false,
                supportsCredits: false,
                creditsHint: "",
                toggleTitle: "Show Xiaomi MiMo usage",
                cliName: "xiaomi-mimo",
                defaultEnabled: false,
                isPrimaryProvider: false,
                usesAccountFallback: false,
                browserCookieOrder: ProviderBrowserCookieDefaults.defaultImportOrder,
                dashboardURL: "https://platform.xiaomimimo.com/#/console/plan-manage",
                subscriptionDashboardURL: "https://platform.xiaomimimo.com/#/console/plan-manage",
                statusPageURL: nil),
            branding: ProviderBranding(
                iconStyle: .xiaomi,
                iconResourceName: "ProviderIcon-xiaomi",
                color: ProviderColor(red: 255 / 255, green: 105 / 255, blue: 0 / 255)),
            tokenCost: ProviderTokenCostConfig(
                supportsTokenCost: false,
                noDataMessage: { "Xiaomi MiMo cost summary is not supported." }),
            fetchPlan: ProviderFetchPlan(
                sourceModes: [.auto, .web],
                pipeline: ProviderFetchPipeline(resolveStrategies: { _ in [XiaomiWebFetchStrategy()] })),
            cli: ProviderCLIConfig(
                name: "xiaomi-mimo",
                aliases: ["xiaomi"],
                versionDetector: nil))
    }
}

struct XiaomiWebFetchStrategy: ProviderFetchStrategy {
    let id: String = "xiaomi.web"
    let kind: ProviderFetchKind = .web
    private static let log = CodexBarLog.logger(LogCategories.xiaomiWeb)

    func isAvailable(_ context: ProviderFetchContext) async -> Bool {
        if XiaomiCookieHeader.resolveCookieOverride(context: context) != nil {
            return true
        }

        #if os(macOS)
        if context.settings?.xiaomi?.cookieSource != .off {
            return XiaomiCookieImporter.hasSession()
        }
        #endif

        return false
    }

    func fetch(_ context: ProviderFetchContext) async throws -> ProviderFetchResult {
        guard let cookieHeader = self.resolveCookieHeader(context: context) else {
            throw XiaomiUsageError.missingCookie
        }

        let snapshot = try await XiaomiUsageFetcher.fetchUsage(cookieHeader: cookieHeader)
        return self.makeResult(
            usage: snapshot.toUsageSnapshot(),
            sourceLabel: "web")
    }

    func shouldFallback(on error: Error, context: ProviderFetchContext) -> Bool {
        if case XiaomiUsageError.missingCookie = error { return false }
        if case XiaomiUsageError.invalidSession = error { return false }
        return true
    }

    private func resolveCookieHeader(context: ProviderFetchContext) -> String? {
        if let override = XiaomiCookieHeader.resolveCookieOverride(context: context) {
            return override
        }

        #if os(macOS)
        if context.settings?.xiaomi?.cookieSource != .off {
            if let session = try? XiaomiCookieImporter.importSession() {
                return session.cookieHeader
            }
        }
        #endif

        return nil
    }
}
