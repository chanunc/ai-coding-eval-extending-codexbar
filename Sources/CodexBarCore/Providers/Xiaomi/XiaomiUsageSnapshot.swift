import Foundation

public struct XiaomiUsageSnapshot: Sendable {
    public let planName: String?
    public let validityText: String?
    public let usedCredits: Double?
    public let totalCredits: Double?
    public let usedPercent: Double?
    public let resetsAt: Date?
    public let updatedAt: Date

    public init(
        planName: String?,
        validityText: String?,
        usedCredits: Double?,
        totalCredits: Double?,
        usedPercent: Double?,
        resetsAt: Date?,
        updatedAt: Date)
    {
        self.planName = planName
        self.validityText = validityText
        self.usedCredits = usedCredits
        self.totalCredits = totalCredits
        self.usedPercent = usedPercent
        self.resetsAt = resetsAt
        self.updatedAt = updatedAt
    }
}

extension XiaomiUsageSnapshot {
    public func toUsageSnapshot() -> UsageSnapshot {
        let usedPercent = self.usedPercent ?? Self.computeUsedPercent(
            usedCredits: self.usedCredits,
            totalCredits: self.totalCredits)
        let primary = RateWindow(
            usedPercent: usedPercent,
            windowMinutes: nil,
            resetsAt: self.resetsAt,
            resetDescription: self.resetsAt == nil ? self.validityText : nil)

        let plan = self.planName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let loginMethod = (plan?.isEmpty ?? true) ? nil : plan
        let identity = ProviderIdentitySnapshot(
            providerID: .xiaomi,
            accountEmail: nil,
            accountOrganization: nil,
            loginMethod: loginMethod)

        return UsageSnapshot(
            primary: primary,
            secondary: nil,
            tertiary: nil,
            updatedAt: self.updatedAt,
            identity: identity)
    }

    private static func computeUsedPercent(usedCredits: Double?, totalCredits: Double?) -> Double {
        guard let usedCredits, let totalCredits, totalCredits > 0 else { return 0 }
        return max(0, min(100, usedCredits / totalCredits * 100))
    }
}
