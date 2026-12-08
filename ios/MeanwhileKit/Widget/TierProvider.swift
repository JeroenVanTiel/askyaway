import Foundation

/// Whether the user has premium (REQ-PLC-003). Lock-screen widget families are premium-only.
public protocol TierProvider {
    var isPremium: Bool { get }
}

/// The tier the app's store last verified, read from the app group so the widget extension sees it
/// without StoreKit. The app is the only writer.
public struct AppGroupTierProvider: TierProvider {
    public static let key = "tier.premium"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = AppSettings.shared.defaults) {
        self.defaults = defaults
    }

    public var isPremium: Bool { defaults.bool(forKey: Self.key) }

    public static func write(_ premium: Bool, to defaults: UserDefaults = AppSettings.shared.defaults) {
        defaults.set(premium, forKey: key)
    }
}
