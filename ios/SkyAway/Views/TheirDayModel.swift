import Foundation
import SkyAwayKit

/// Everything Their day shows (UI example 3; REQ-DAY-001, REQ-DAY-002, REQ-DAY-004), computed from a
/// place, its cached place file, the home settings and an injected clock. Pure: no I/O.
struct TheirDayModel {
    struct Tick: Equatable {
        var fraction: Double
        /// Place-local time ("00:00") above their bar.
        var placeLabel: String
        /// The same instant in home time ("17:00") below your bar.
        var homeLabel: String
    }

    struct Tile: Equatable, Identifiable {
        var id: Date { date }
        var date: Date
        var time: String
        var temperature: String?
        var sky: SkyExpected
        var accessibilityLabel: String
    }

    struct DayRow: Equatable, Identifiable {
        var id: String { date + name }
        var date: String
        var dayLabel: String
        var name: String
        var kind: String?
    }

    enum CallLine: Equatable {
        /// One sentence from the catalogue.
        case sentence(String)
        /// Catalogue sentence missing: the badge title and the day and range as two lines.
        case titled(title: String, detail: String)
        case none
    }

    var name: String
    var cityLine: String
    var time: String
    /// "Sunday · 27° · Rainy tonight".
    var bottomLine: String
    var sky: SkyExpected
    var headerAccessibilityLabel: String
    /// The place photo on the header's hill (REQ-PLC-006); set by the screen, nil without one.
    var photo: Data? = nil

    var band: DaylightBand
    var ticks: [Tick]
    var sunrise: String?
    var sunset: String?
    var theirTimeCaption: String?
    var yourTimeCaption: String?
    /// Call window position on the bars (0...1), nil when there is none in the next 24 h.
    var callWindowSpan: ClosedRange<Double>?
    var callLine: CallLine
    /// A time-difference change within 7 days (REQ-DAY-007), else nil.
    var offsetLine: String?
    var tiles: [Tile]
    var comingUpTitle: String
    var comingUp: [DayRow]
    /// Landscape and seed of the city's sky (header and tiles).
    var ground: SkyGround = .default
    /// Plan a call along the bars; set by `make`.
    var planner: CallPlanner? = nil

    /// A moment picked on the bars, in half-hour steps within the band, and its line:
    /// "Your 21:00 is 04:00 for Mila · Early there".
    struct CallPlanner {
        var name: String
        var placeTimeZone: TimeZone
        var homeTimeZone: TimeZone
        var homeHours: WakingHours
        var placeHours: WakingHours
        var band: DaylightBand

        static let step: TimeInterval = 30 * 60

        /// The half hour nearest a position on the bars (0...1).
        func date(at fraction: Double) -> Date {
            let raw = band.start.addingTimeInterval(fraction * band.end.timeIntervalSince(band.start))
            return clamp(CallWindow.snap(raw))
        }

        /// Keeps a half-hour step inside the band.
        func clamp(_ date: Date) -> Date {
            var d = date
            while d < band.start { d += Self.step }
            while d > band.end { d -= Self.step }
            return d
        }

        func fraction(of date: Date) -> Double { band.fraction(date) }

        func line(at date: Date) -> String {
            let key = CallWindow.planStatusKey(at: date, home: homeTimeZone, homeHours: homeHours,
                                               place: placeTimeZone, placeHours: placeHours)
            let line = Copy.text("plan.line", ["home": Formatting.clock(date, homeTimeZone),
                                               "their": Formatting.clock(date, placeTimeZone), "name": name])
            return "\(line) · \(Copy.text(key))"
        }
    }

    static func make(name: String, city: PlaceCity, file: PlaceFile?, now: Date, unit: TemperatureUnit,
                     homeTimeZone: TimeZone, homeHours: WakingHours, placeHours: WakingHours,
                     locale: Locale = .current) -> TheirDayModel {
        let tz = city.timeZone
        let panel = SkyPanelModel.make(name: name, city: city, file: file, now: now, unit: unit,
                                       homeTimeZone: homeTimeZone, homeHours: homeHours, placeHours: placeHours)
        let bottom = [Formatting.weekday(now, tz, locale: locale), panel.temperature, panel.summary.isEmpty ? nil : panel.summary]
            .compactMap { $0 }
            .joined(separator: " \u{00B7} ")

        // Daylight band and ticks at place-local hours 00, 06, 12, 18.
        let band = DaylightBand.make(from: now, lat: city.lat, lon: city.lon)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        var ticks: [Tick] = []
        var t = cal.dateInterval(of: .hour, for: now)?.end ?? now
        while t < band.end {
            if cal.component(.hour, from: t) % 6 == 0 && cal.component(.minute, from: t) == 0 {
                ticks.append(Tick(fraction: band.fraction(t), placeLabel: Formatting.clock(t, tz),
                                  homeLabel: Formatting.clock(t, homeTimeZone)))
            }
            t = t.addingTimeInterval(3600)
        }
        let sunrise = band.firstSunrise.map { Formatting.clock($0, tz) }
        let sunset = band.firstSunset.map { Formatting.clock($0, tz) }
        let theirCaption = (sunrise != nil && sunset != nil)
            ? Copy.optional(Copy.Keys.theirTime, ["sunrise": sunrise!, "sunset": sunset!]) : nil

        // Call window (REQ-DAY-002), shown in home time.
        let window = CallWindow.compute(now: now, home: homeTimeZone, homeHours: homeHours, place: tz, placeHours: placeHours)
        var span: ClosedRange<Double>?
        let callLine: CallLine
        switch window {
        case .window(let w):
            span = band.fraction(w.start)...band.fraction(w.end)
            let day = Formatting.relativeDay(w.start, now: now, homeTimeZone, locale: locale)
            let range = Formatting.range(w, homeTimeZone)
            if let sentence = Copy.optional(Copy.Keys.callWindow, ["day": day, "range": range]) {
                callLine = .sentence(sentence)
            } else {
                callLine = .titled(title: Copy.text("badge.good_time"), detail: "\(day) \(range)")
            }
        case .noOverlap(let next):
            let none = Copy.optional(Copy.Keys.noOverlap)
            let nextText = next.flatMap { n in
                Copy.optional(Copy.Keys.nextOverlap, ["day": Formatting.relativeDay(n.start, now: now, homeTimeZone, locale: locale),
                                                         "range": Formatting.range(n, homeTimeZone)])
            }
            let parts = [none, nextText].compactMap { $0 }
            callLine = parts.isEmpty ? .none : .sentence(parts.joined(separator: " "))
        }

        let offsetLine = OffsetChangePlanner.upcoming(home: homeTimeZone, place: tz, now: now)
            .map { OffsetText.line($0, name: name, homeTimeZone: homeTimeZone, locale: locale) }

        // Forecast tiles (REQ-DAY-001): 4 at 6-hour steps, sky from PlaceSky.
        let tiles: [Tile] = ForecastTiles.times(now: now, timeZone: tz).map { date in
            let sky = (file.flatMap { try? PlaceSky.sky(for: $0, at: date) }) ?? SkyPanelModel.clearSky(city, date)
            let tempC = file.flatMap { tileTemperature($0, at: date) }
            let time = Formatting.clock(date, tz)
            let label = [time, tempC.map { Formatting.spokenTemperature(celsius: $0, unit: unit, locale: locale) }]
                .compactMap { $0 }.joined(separator: ", ")
            return Tile(date: date, time: time, temperature: tempC.map { TemperatureFormat.string(celsius: $0, unit: unit) },
                        sky: sky, accessibilityLabel: label)
        }

        // Coming up there (REQ-DAY-004).
        let rows = ComingUp.next(file?.days ?? [], now: now, timeZone: tz).map { day in
            DayRow(date: day.date, dayLabel: Formatting.shortDay(day.date, locale: locale),
                   name: Copy.optional(day.nameKey) ?? day.nameLocal ?? day.nameEn ?? "",
                   kind: Copy.optional(day.kind == "public_holiday" ? Copy.Keys.kindPublicHoliday : Copy.Keys.kindImportantDay))
        }

        var model = TheirDayModel(
            name: name, cityLine: Formatting.cityAndCountry(city, locale: locale), time: panel.time, bottomLine: bottom,
            sky: panel.sky, headerAccessibilityLabel: panel.accessibilityLabel,
            band: band, ticks: ticks, sunrise: sunrise, sunset: sunset, theirTimeCaption: theirCaption,
            yourTimeCaption: Copy.optional(Copy.Keys.yourTime), callWindowSpan: span, callLine: callLine, offsetLine: offsetLine,
            tiles: tiles, comingUpTitle: Copy.text("day.coming_up"), comingUp: rows,
            ground: city.skyGround)
        model.planner = CallPlanner(name: name, placeTimeZone: tz, homeTimeZone: homeTimeZone,
                                    homeHours: homeHours, placeHours: placeHours, band: band)
        return model
    }

    /// The hourly temperature at a tile time; nil when the file does not cover it (within 90 min).
    static func tileTemperature(_ file: PlaceFile, at date: Date) -> Double? {
        guard let hour = PlaceSky.nearestHour(in: file, to: date), let t = parseISO8601Millis(hour.t),
              abs(t / 1000 - date.timeIntervalSince1970) <= 90 * 60 else { return nil }
        return hour.tempC
    }
}

extension TheirDayModel {
    func with(photo: Data?) -> TheirDayModel {
        var copy = self
        copy.photo = photo
        return copy
    }
}
