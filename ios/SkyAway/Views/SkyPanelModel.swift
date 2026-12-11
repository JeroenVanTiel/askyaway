import Foundation
import SkyAwayKit

/// Everything one sky panel shows (REQ-SKY-001, REQ-SKY-002, REQ-DAY-003, REQ-SKY-004, NFR-005),
/// computed from a place, its cached place file and an injected clock. Pure: no I/O.
struct SkyPanelModel: Identifiable, Equatable {
    var id: UUID
    var name: String
    var city: String
    /// HH:mm in the place's zone.
    var time: String
    /// "27°", nil before the first place file.
    var temperature: String?
    /// Status line from `now.summary_key`, empty when unknown.
    var summary: String
    var badge: CallBadge
    /// The stale label when generated_at is older than 12 h and the catalogue has the key.
    var staleLabel: String?
    var isStale: Bool
    var sky: SkyExpected
    /// "Name, City, HH:mm, N degrees, summary".
    var accessibilityLabel: String
    /// The place photo, drawn on the hill (REQ-PLC-006); nil draws the sky as before.
    var photo: Data? = nil
    /// Landscape and seed of the city's sky.
    var ground: SkyGround = .default

    static func make(id: UUID = UUID(), name: String, city: PlaceCity, file: PlaceFile?, now: Date,
                     unit: TemperatureUnit, homeTimeZone: TimeZone, homeHours: WakingHours,
                     placeHours: WakingHours, policy: FetchPolicy = FetchPolicy(), photo: Data? = nil) -> SkyPanelModel {
        let sky = (file.flatMap { try? PlaceSky.sky(for: $0, at: now) }) ?? clearSky(city, now)
        let tempC = file.map { currentTemperature($0, now: now) }
        let badge = CallWindow.badge(now: now, home: homeTimeZone, homeHours: homeHours,
                                     place: city.timeZone, placeHours: placeHours)
        return make(id: id, name: name, city: city, now: now, sky: sky, tempC: tempC,
                    summaryKey: file.map { WeatherSummary.key(for: $0, at: now, sky: sky) }, generatedAt: file?.generatedAt, unit: unit, badge: badge,
                    policy: policy, photo: photo)
    }

    static func make(id: UUID = UUID(), name: String, city: PlaceCity, now: Date, sky: SkyExpected,
                     tempC: Double?, summaryKey: String?, generatedAt: Date?, unit: TemperatureUnit,
                     badge: CallBadge, policy: FetchPolicy = FetchPolicy(),
                     locale: Locale = .current, photo: Data? = nil) -> SkyPanelModel {
        let time = Formatting.clock(now, city.timeZone)
        let summary = summaryKey.flatMap { Copy.optional($0) } ?? ""
        let stale = generatedAt.map { policy.isStale(generatedAt: $0, now: now) } ?? false
        let staleLabel = stale ? generatedAt.flatMap { generated in
            Copy.optional(Copy.Keys.staleLabel, ["hours": String(Int(now.timeIntervalSince(generated) / 3600))])
        } : nil
        let spoken = [name, city.name, time,
                      tempC.map { Formatting.spokenTemperature(celsius: $0, unit: unit, locale: locale) },
                      summary.isEmpty ? nil : summary]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        return SkyPanelModel(id: id, name: name, city: city.name, time: time,
                             temperature: tempC.map { TemperatureFormat.string(celsius: $0, unit: unit) },
                             summary: summary, badge: badge, staleLabel: staleLabel, isStale: stale, sky: sky,
                             accessibilityLabel: spoken, photo: photo, ground: city.skyGround)
    }

    /// The sky model only throws for an unparseable time, which `PlaceSky.isoString` never produces.
    static func clearSky(_ city: PlaceCity, _ now: Date) -> SkyExpected {
        try! PlaceSky.clearSky(for: city, at: now)
    }

    /// The nearest hourly temperature when the file covers now (within 90 min), else `now.temp_c`.
    static func currentTemperature(_ file: PlaceFile, now: Date) -> Double {
        if let hour = PlaceSky.nearestHour(in: file, to: now), let t = parseISO8601Millis(hour.t),
           abs(t / 1000 - now.timeIntervalSince1970) <= 90 * 60 {
            return hour.tempC
        }
        return file.now.tempC
    }
}
