import Foundation

/// Whether the user has premium (REQ-PLC-003). Lock-screen widget families are premium-only; S11
/// implements the real tier from StoreKit and replaces `StubTierProvider`.
public protocol TierProvider {
    var isPremium: Bool { get }
}

/// Until S11: everyone is premium.
public struct StubTierProvider: TierProvider {
    public init() {}
    public var isPremium: Bool { true }
}
