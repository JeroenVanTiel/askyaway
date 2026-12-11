/// Landscapes drawn under the sky (sky art v3), by the land code in column 9 of the city index.
public enum SkyLand: String, CaseIterable, Equatable, Codable, Sendable {
    // Declaration order is the land code of city-index.v1.
    case hills, mountains, coast, dunes, city

    /// Land code to landscape; unknown or missing codes are hills.
    public init(code: Int?) {
        let all = SkyLand.allCases
        self = code.flatMap { $0 >= 0 && $0 < all.count ? all[$0] : nil } ?? .hills
    }
}
