// Codable models for place-file.v1 (schemas/place-file.v1.schema.json).
// Wire strings are kept as strings except `generated_at`, which the freshness rules need as a Date.
import Foundation

public struct PlaceFile: Codable, Equatable {
    public struct City: Codable, Equatable {
        /// GeoNames id as a string of digits.
        public var id: String
        public var name: String
        public var country: String
        public var admin1: String?
        public var lat: Double
        public var lon: Double
        public var tz: String
    }

    public struct Current: Codable, Equatable {
        public var tempC: Double
        public var wmoCode: Int
        public var cloudCover: Int
        public var precipMm: Double?
        public var snowfallCm: Double?
        public var windGustKmh: Double?
        public var isDay: Bool
        public var summaryKey: String

        enum CodingKeys: String, CodingKey {
            case tempC = "temp_c", wmoCode = "wmo_code", cloudCover = "cloud_cover", precipMm = "precip_mm"
            case snowfallCm = "snowfall_cm", windGustKmh = "wind_gust_kmh", isDay = "is_day", summaryKey = "summary_key"
        }
    }

    public struct Hour: Codable, Equatable {
        /// ISO 8601 UTC.
        public var t: String
        public var tempC: Double
        public var wmoCode: Int
        public var cloudCover: Int
        public var precipMm: Double
        public var snowfallCm: Double?

        enum CodingKeys: String, CodingKey {
            case t, tempC = "temp_c", wmoCode = "wmo_code", cloudCover = "cloud_cover"
            case precipMm = "precip_mm", snowfallCm = "snowfall_cm"
        }
    }

    public struct SunDay: Codable, Equatable {
        /// Local date, yyyy-MM-dd.
        public var date: String
        public var sunrise: String?
        public var sunset: String?
        /// "day", "night" or nil.
        public var polar: String?

        enum CodingKeys: String, CodingKey { case date, sunrise, sunset, polar }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            date = try c.decode(String.self, forKey: .date)
            sunrise = try c.decodeIfPresent(String.self, forKey: .sunrise)
            sunset = try c.decodeIfPresent(String.self, forKey: .sunset)
            polar = try c.decodeIfPresent(String.self, forKey: .polar)
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(date, forKey: .date)
            try c.encode(sunrise, forKey: .sunrise) // explicit null during polar day or night
            try c.encode(sunset, forKey: .sunset)
            try c.encodeIfPresent(polar, forKey: .polar)
        }
    }

    public struct Day: Codable, Equatable {
        public var date: String
        /// "public_holiday" or "important_day".
        public var kind: String
        public var nameKey: String
        public var nameLocal: String?
        public var nameEn: String?

        enum CodingKeys: String, CodingKey {
            case date, kind, nameKey = "name_key", nameLocal = "name_local", nameEn = "name_en"
        }
    }

    public struct Moment: Codable, Equatable {
        public var id: String
        /// first_snow, heat_wave, cold_snap, storm, earthquake, hazard_alert, holiday_tomorrow.
        public var type: String
        /// "normal" or "severe".
        public var severity: String
        public var at: String
        public var data: [String: JSONValue]?
    }

    public var v: Int
    public var city: City
    public var generatedAt: Date
    public var source: String?
    public var now: Current
    public var hourly: [Hour]
    public var sun: [SunDay]
    public var days: [Day]
    public var moments: [Moment]
    public var attribution: [String]?

    enum CodingKeys: String, CodingKey {
        case v, city, generatedAt = "generated_at", source, now, hourly, sun, days, moments, attribution
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        v = try c.decode(Int.self, forKey: .v)
        guard v == 1 else {
            throw DecodingError.dataCorruptedError(forKey: .v, in: c, debugDescription: "unsupported place file version \(v)")
        }
        city = try c.decode(City.self, forKey: .city)
        let stamp = try c.decode(String.self, forKey: .generatedAt)
        guard let ms = parseISO8601Millis(stamp) else {
            throw DecodingError.dataCorruptedError(forKey: .generatedAt, in: c, debugDescription: "invalid date-time \(stamp)")
        }
        generatedAt = Date(timeIntervalSince1970: ms / 1000)
        source = try c.decodeIfPresent(String.self, forKey: .source)
        now = try c.decode(Current.self, forKey: .now)
        hourly = try c.decode([Hour].self, forKey: .hourly)
        sun = try c.decode([SunDay].self, forKey: .sun)
        days = try c.decode([Day].self, forKey: .days)
        moments = try c.decode([Moment].self, forKey: .moments)
        attribution = try c.decodeIfPresent([String].self, forKey: .attribution)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(v, forKey: .v)
        try c.encode(city, forKey: .city)
        try c.encode(formatISO8601Seconds((generatedAt.timeIntervalSince1970 * 1000).rounded()), forKey: .generatedAt)
        try c.encodeIfPresent(source, forKey: .source)
        try c.encode(now, forKey: .now)
        try c.encode(hourly, forKey: .hourly)
        try c.encode(sun, forKey: .sun)
        try c.encode(days, forKey: .days)
        try c.encode(moments, forKey: .moments)
        try c.encodeIfPresent(attribution, forKey: .attribution)
    }
}

/// Arbitrary JSON, for the open `moments[].data` object.
public enum JSONValue: Codable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let b): try c.encode(b)
        case .number(let n): try c.encode(n)
        case .string(let s): try c.encode(s)
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }
}
