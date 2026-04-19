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
                sessionLabel: "Used",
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
                statusPageURL: nil,
                statusLinkURL: nil,
                statusWorkspaceProductID: nil),
            branding: ProviderBranding(
                iconStyle: .xiaomi,
                iconResourceName: "ProviderIcon-xiaomi",
                color: ProviderColor(red: 1.0, green: 105 / 255, blue: 0)),
            tokenCost: ProviderTokenCostConfig(
                supportsTokenCost: false,
                noDataMessage: { "Xiaomi MiMo cost summary is not supported." }),
            fetchPlan: ProviderFetchPlan(
                sourceModes: [.auto, .web],
                pipeline: ProviderFetchPipeline(resolveStrategies: self.resolveStrategies)),
            cli: ProviderCLIConfig(
                name: "xiaomi-mimo",
                aliases: [],
                versionDetector: nil))
    }

    private static func resolveStrategies(context: ProviderFetchContext) async -> [any ProviderFetchStrategy] {
        switch context.sourceMode {
        case .web, .auto:
            return [XiaomiWebFetchStrategy()]
        case .cli, .oauth, .api:
            return []
        }
    }
}

struct XiaomiWebFetchStrategy: ProviderFetchStrategy {
    let id: String = "xiaomi-mimo.web"
    let kind: ProviderFetchKind = .web

    func isAvailable(_ context: ProviderFetchContext) async -> Bool {
        if Self.resolveCookieHeader(context: context, allowCached: true) != nil {
            return true
        }
        #if os(macOS)
        return XiaomiCookieImporter.hasSession(browserDetection: context.browserDetection)
        #else
        return false
        #endif
    }

    func fetch(_ context: ProviderFetchContext) async throws -> ProviderFetchResult {
        let cookieSource = context.settings?.xiaomi?.cookieSource ?? .auto
        if cookieSource == .manual,
           let settings = context.settings?.xiaomi,
           CookieHeaderNormalizer.normalize(settings.manualCookieHeader) == nil
        {
            throw XiaomiSettingsError.invalidCookie
        }

        if let override = Self.resolveCookieHeader(context: context, allowCached: true) {
            let usage = try await XiaomiUsageFetcher.fetchUsage(cookieHeader: override, environment: context.env)
            return self.makeResult(usage: usage.toUsageSnapshot(), sourceLabel: "web")
        }

        #if os(macOS)
        if let cached = CookieHeaderCache.load(provider: .xiaomi),
           !cached.cookieHeader.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        {
            do {
                let usage = try await XiaomiUsageFetcher.fetchUsage(
                    cookieHeader: cached.cookieHeader,
                    environment: context.env)
                return self.storeAndReturn(
                    usage: usage,
                    cookieHeader: cached.cookieHeader,
                    sourceLabel: cached.sourceLabel)
            } catch let error as XiaomiUsageError where error == .invalidCredentials && cookieSource != .manual {
                CookieHeaderCache.clear(provider: .xiaomi)
                let session = try XiaomiCookieImporter.importSession(browserDetection: context.browserDetection)
                let usage = try await XiaomiUsageFetcher.fetchUsage(
                    cookieHeader: session.cookieHeader,
                    environment: context.env)
                return self.storeAndReturn(
                    usage: usage,
                    cookieHeader: session.cookieHeader,
                    sourceLabel: session.sourceLabel)
            }
        }

        let sessions = (try? XiaomiCookieImporter.importSessions(browserDetection: context.browserDetection)) ?? []
        guard !sessions.isEmpty else {
            throw XiaomiSettingsError.missingCookie
        }
        var lastError: Error?
        for session in sessions {
            do {
                let usage = try await XiaomiUsageFetcher.fetchUsage(
                    cookieHeader: session.cookieHeader,
                    environment: context.env)
                return self.storeAndReturn(
                    usage: usage,
                    cookieHeader: session.cookieHeader,
                    sourceLabel: session.sourceLabel)
            } catch let error as XiaomiUsageError where error == .invalidCredentials && cookieSource != .manual {
                lastError = error
                continue
            } catch {
                throw error
            }
        }
        if let lastError {
            throw lastError
        }
        #endif

        throw XiaomiSettingsError.missingCookie
    }

    func shouldFallback(on _: Error, context _: ProviderFetchContext) -> Bool {
        false
    }

    private func storeAndReturn(
        usage: XiaomiUsageSnapshot,
        cookieHeader: String,
        sourceLabel: String) -> ProviderFetchResult
    {
        CookieHeaderCache.store(provider: .xiaomi, cookieHeader: cookieHeader, sourceLabel: sourceLabel)
        return self.makeResult(usage: usage.toUsageSnapshot(), sourceLabel: "web")
    }

    static func resolveCookieHeader(context: ProviderFetchContext, allowCached: Bool) -> String? {
        if let settings = context.settings?.xiaomi,
           settings.cookieSource == .manual
        {
            return CookieHeaderNormalizer.normalize(settings.manualCookieHeader)
        }

        if let envCookie = XiaomiSettingsReader.cookieHeader(environment: context.env),
           let normalized = CookieHeaderNormalizer.normalize(envCookie)
        {
            return normalized
        }

        #if os(macOS)
        if allowCached,
           let cached = CookieHeaderCache.load(provider: .xiaomi),
           !cached.cookieHeader.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        {
            return cached.cookieHeader
        }
        #endif
        return nil
    }
}
