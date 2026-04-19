import Foundation

public struct XiaomiUsageSnapshot: Sendable {
    public let planName: String?
    public let validUntil: Date?
    public let validUntilDescription: String?
    public let usedCredits: Int
    public let totalCredits: Int
    public let usedPercent: Double
    public let updatedAt: Date

    public init(
        planName: String?,
        validUntil: Date?,
        validUntilDescription: String?,
        usedCredits: Int,
        totalCredits: Int,
        usedPercent: Double,
        updatedAt: Date)
    {
        self.planName = planName
        self.validUntil = validUntil
        self.validUntilDescription = validUntilDescription
        self.usedCredits = usedCredits
        self.totalCredits = totalCredits
        self.usedPercent = usedPercent
        self.updatedAt = updatedAt
    }
}

extension XiaomiUsageSnapshot {
    public func toUsageSnapshot() -> UsageSnapshot {
        let percent = min(100, max(0, self.usedPercent))
        let resetDescription = self.validUntilDescription
            ?? (self.totalCredits > 0 ? "\(self.usedCredits)/\(self.totalCredits) credits used" : nil)

        let primary = RateWindow(
            usedPercent: percent,
            windowMinutes: nil,
            resetsAt: self.validUntil,
            resetDescription: resetDescription)

        let identity = ProviderIdentitySnapshot(
            providerID: .xiaomi,
            accountEmail: nil,
            accountOrganization: nil,
            loginMethod: self.planName)

        return UsageSnapshot(
            primary: primary,
            secondary: nil,
            tertiary: nil,
            providerCost: nil,
            updatedAt: self.updatedAt,
            identity: identity)
    }
}
