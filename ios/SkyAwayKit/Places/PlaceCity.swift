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
}
