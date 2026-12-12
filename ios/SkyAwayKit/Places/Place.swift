import Foundation
import SwiftData

/// A person's place (REQ-PLC-004): display name, optional photo, city, waking window, order.
/// Stored only on the device (SwiftData, no CloudKit) and in the OS's own backup.
@Model
public final class Place {
    public var id: UUID
    public var name: String
    @Attribute(.externalStorage) public var photo: Data?
    public var cityId: String
    public var cityName: String
    public var cityAdmin1: String?
    public var cityCountry: String
    public var cityLat: Double
    public var cityLon: Double
    public var cityTimeZone: String
    /// `SkyLand` raw value; nil for places saved before landscapes existed (drawn as hills).
    public var cityLand: String?
    /// Per-place waking window in minutes since local midnight; nil means "use the default".
    public var wakeStartMinutes: Int?
    public var wakeEndMinutes: Int?
    public var order: Int
    public var createdAt: Date
    /// One local notification when the call window opens (REQ-DAY-006). Off by default.
    public var awakeReminder: Bool = false
    /// The one phone number picked from Contacts for Call, FaceTime and WhatsApp. Nothing else from the
    /// contact is kept. Nil means no contact is linked.
    public var callNumber: String? = nil

    public init(name: String, city: PlaceCity, photo: Data? = nil, wakingWindow: WakingWindow? = nil,
                order: Int, createdAt: Date) {
        self.id = UUID()
        self.name = name
        self.photo = photo
        self.cityId = city.id
        self.cityName = city.name
        self.cityAdmin1 = city.admin1
        self.cityCountry = city.country
        self.cityLat = city.lat
        self.cityLon = city.lon
        self.cityTimeZone = city.tz
        self.cityLand = city.land?.rawValue
        self.wakeStartMinutes = wakingWindow?.start
        self.wakeEndMinutes = wakingWindow?.end
        self.order = order
        self.createdAt = createdAt
    }

    public var city: PlaceCity {
        get {
            PlaceCity(id: cityId, name: cityName, admin1: cityAdmin1, country: cityCountry,
                      lat: cityLat, lon: cityLon, tz: cityTimeZone, land: cityLand.flatMap(SkyLand.init(rawValue:)))
        }
        set {
            cityId = newValue.id
            cityName = newValue.name
            cityAdmin1 = newValue.admin1
            cityCountry = newValue.country
            cityLat = newValue.lat
            cityLon = newValue.lon
            cityTimeZone = newValue.tz
            cityLand = newValue.land?.rawValue
        }
    }

    public var wakingWindowOverride: WakingWindow? {
        get {
            guard let s = wakeStartMinutes, let e = wakeEndMinutes else { return nil }
            return WakingWindow(start: s, end: e)
        }
        set {
            wakeStartMinutes = newValue?.start
            wakeEndMinutes = newValue?.end
        }
    }

    public func wakingWindow(default fallback: WakingWindow) -> WakingWindow {
        wakingWindowOverride ?? fallback
    }
}
