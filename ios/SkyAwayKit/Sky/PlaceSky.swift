import Foundation

/// Sky-model inputs from a cached place file at any moment: weather from the nearest hourly entry,
/// gusts from `now` (hourly carries no gusts in v1, spec 8.1), temperature from the same entry as the weather, sun and moon from the clock, so the sky stays correct offline (NFR-006).
public enum PlaceSky {
    /// The hourly entry closest to `date`; nil when the file has no hourly data.
    public static func nearestHour(in place: PlaceFile, to date: Date) -> PlaceFile.Hour? {
        let target = date.timeIntervalSince1970 * 1000
        return place.hourly.min { a, b in
            abs((parseISO8601Millis(a.t) ?? .infinity) - target) < abs((parseISO8601Millis(b.t) ?? .infinity) - target)
        }
    }

    public static func inputs(for place: PlaceFile, at date: Date) -> SkyInputs {
        let time = isoString(date)
        if let hour = nearestHour(in: place, to: date) {
            return SkyInputs(lat: place.city.lat, lon: place.city.lon, timeUtc: time,
                             cloudCover: Double(hour.cloudCover), precipMm: hour.precipMm,
                             snowfallCm: hour.snowfallCm ?? 0, wmoCode: hour.wmoCode,
                             windGustKmh: place.now.windGustKmh, tempC: hour.tempC)
        }
        let now = place.now
        return SkyInputs(lat: place.city.lat, lon: place.city.lon, timeUtc: time,
                         cloudCover: Double(now.cloudCover), precipMm: now.precipMm ?? 0,
                         snowfallCm: now.snowfallCm ?? 0, wmoCode: now.wmoCode,
                         windGustKmh: now.windGustKmh, tempC: now.tempC)
    }

    public static func sky(for place: PlaceFile, at date: Date) throws -> SkyExpected {
        try computeSky(inputs(for: place, at: date))
    }

    /// A clear sky for a city with no place file yet (e.g. the onboarding preview before data).
    public static func clearSky(for city: PlaceCity, at date: Date) throws -> SkyExpected {
        try computeSky(SkyInputs(lat: city.lat, lon: city.lon, timeUtc: isoString(date),
                                 cloudCover: 0, precipMm: 0, snowfallCm: 0, wmoCode: 0))
    }

    public static func isoString(_ date: Date) -> String {
        formatISO8601Seconds((date.timeIntervalSince1970 * 1000).rounded(.down))
    }
}
