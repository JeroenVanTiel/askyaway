import Foundation

/// The city a place points at. Kept with the place so the sky and local time render offline before
/// the first place file arrives. Only `id` is ever sent to the network (REQ-PLC-001).
public struct PlaceCity: Codable, Equatable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var admin1: String?
    public var country: String
    public var lat: Double
    public var lon: Double
    /// IANA time zone.
    public var tz: String
    /// Landscape under the sky, from the city index; nil (places saved before it existed) draws hills.
    public var land: SkyLand?

    public init(id: String, name: String, admin1: String?, country: String, lat: Double, lon: Double, tz: String,
                land: SkyLand? = nil) {
        self.id = id
        self.name = name
        self.admin1 = admin1
        self.country = country
        self.lat = lat
        self.lon = lon
        self.tz = tz
        self.land = land
    }

    public init(_ result: CityResult) {
        self.init(id: String(result.id), name: result.name, admin1: result.admin1, country: result.country,
                  lat: result.lat, lon: result.lon, tz: result.tz, land: result.land)
    }

    /// The landscape to draw.
    public var skyLand: SkyLand { land ?? .hills }

    public var timeZone: TimeZone { TimeZone(identifier: tz) ?? .gmt }

    /// Landscape and seed for this city's sky, as the web draws it (seed = the numeric city id).
    public var skyGround: SkyGround { SkyGround(land: skyLand, seed: Int(id) ?? 1) }
}

/// What lies under a sky and how its stars, clouds and rain are scattered: the same city always draws
/// the same sky, on the web and on iOS.
public struct SkyGround: Equatable, Hashable, Sendable {
    public var land: SkyLand
    public var seed: Int

    public init(land: SkyLand = .hills, seed: Int = 1) {
        self.land = land
        self.seed = seed
    }

    public static let `default` = SkyGround()
}
