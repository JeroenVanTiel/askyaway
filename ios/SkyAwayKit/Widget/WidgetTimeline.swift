// The widget timeline (REQ-SKY-003, NFR-006) as pure code with an injected clock, so it can be
// tested; ios/SkyAwayWidget/Provider.swift only adapts it to WidgetKit.
//
// - 96 sky frames at 15-minute steps from one cached place file: the sky (sun, moon, weather from
//   the nearest hour) is computed per frame with `computeSky`, so it stays correct offline for 24 h.
// - Entries at 1-minute steps over the same 24 h, each pointing at the latest frame, so the big
//   HH:mm clock is never stale (a 15-minute entry would show a time up to 14 minutes old). The lock
//   screen families step by the minute for 6 h and then once per frame (WidgetSurface): WidgetKit
//   refuses their 24 h of minutes as a too large timeline archive.
// - Reload requested no earlier than 1 hour (WidgetKit budget, about 40-70 a day).
import Foundation

/// The place a widget shows: from the on-device store (the name never leaves the device).
public struct WidgetPlace: Equatable, Hashable, Sendable {
    /// `Place.id` as a string.
    public var id: String
    public var name: String
    public var city: PlaceCity
    /// The downscaled place photo for the small and medium widgets (REQ-PLC-006); only loaded when a
    /// widget resolves its place, never for the pickers.
    public var photo: Data?

    public init(id: String, name: String, city: PlaceCity, photo: Data? = nil) {
        self.id = id
        self.name = name
        self.city = city
        self.photo = photo
    }

    public init(_ place: Place, includePhoto: Bool = false) {
        self.init(id: place.id.uuidString, name: place.name, city: place.city,
                  photo: includePhoto ? place.photo : nil)
    }
}

/// A moment shown as the status line (`moment.<type>.title`).
public struct WidgetMoment: Equatable {
    public var key: String
    public var args: [String: String]

    public init(key: String, args: [String: String]) {
        self.key = key
        self.args = args
    }
}

/// One precomputed sky frame.
public struct WidgetFrame: Equatable {
    public var date: Date
    public var sky: SkyExpected
    /// From the nearest hour; nil without a cached place file.
    public var tempC: Double?
    /// `wx.*` key; nil without a cached place file.
    public var summaryKey: String?
    /// A recent moment (medium widget status line); nil when none.
    public var moment: WidgetMoment?

    public init(date: Date, sky: SkyExpected, tempC: Double?, summaryKey: String?, moment: WidgetMoment?) {
        self.date = date
        self.sky = sky
        self.tempC = tempC
        self.summaryKey = summaryKey
        self.moment = moment
    }
}

/// What one widget entry renders. `place == nil` is the empty state (no place chosen).
public struct WidgetEntryModel: Equatable {
    public var date: Date
    public var place: WidgetPlace?
    public var frame: WidgetFrame?
    /// HH:mm at `date` in the place's time zone (tabular digits in the view).
    public var localTime: String
    public var premium: Bool

    public init(date: Date, place: WidgetPlace?, frame: WidgetFrame?, localTime: String, premium: Bool) {
        self.date = date
        self.place = place
        self.frame = frame
        self.localTime = localTime
        self.premium = premium
    }
}

/// Where a widget sits, which sets how far ahead its timeline steps by the minute. WidgetKit archives
/// every entry as its own rendering and refuses a timeline over about 10 MB ("too large timeline
/// archive"). On the iOS 27.2 simulator the home screen families fit 1,440 minute entries, but the
/// lock screen ones take about 11-16 KB an entry and were refused at 1,440 (15.4 and 22.7 MB) and,
/// for the rectangular one, at 768 (12.1 MB). So the lock screen steps by the minute for 6 h, then
/// by frame: with a reload asked for every hour its clock stays exact, and only after 6 h without
/// one does it show 15-minute steps.
public enum WidgetSurface: CaseIterable, Sendable {
    case homeScreen, lockScreen

    public var minuteHorizon: TimeInterval {
        switch self {
        case .homeScreen: 24 * 3600
        case .lockScreen: 6 * 3600
        }
    }

    /// The most entries a plan may hold here: 432 lock screen entries are about 6.8 MB.
    public var entryBudget: Int {
        switch self {
        case .homeScreen: 1440
        case .lockScreen: 500
        }
    }
}

public struct WidgetTimelinePlan {
    public var frames: [WidgetFrame]
    public var entries: [WidgetEntryModel]
    /// Ask WidgetKit for a new timeline after this date (never earlier than 1 hour).
    public var reloadAfter: Date
}

public enum WidgetTimeline {
    public static let frameCount = 96
    public static let frameStep: TimeInterval = 15 * 60
    public static let entryStep: TimeInterval = 60
    public static let minimumReload: TimeInterval = 3600
    /// How long a moment stays the status line after it happened.
    public static let momentWindow: TimeInterval = 24 * 3600
    /// Within this distance of `generated_at` the file's own `now.summary_key` applies.
    static let nowWindow: TimeInterval = WeatherSummary.nowWindow

    /// Floors to the whole minute.
    public static func minute(_ date: Date) -> Date {
        Date(timeIntervalSince1970: (date.timeIntervalSince1970 / 60).rounded(.down) * 60)
    }

    public static func localTime(_ date: Date, in timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    public static func frame(for place: WidgetPlace, file: PlaceFile?, at date: Date) -> WidgetFrame? {
        guard let file else {
            guard let sky = try? PlaceSky.clearSky(for: place.city, at: date) else { return nil }
            return WidgetFrame(date: date, sky: sky, tempC: nil, summaryKey: nil, moment: nil)
        }
        guard let sky = try? PlaceSky.sky(for: file, at: date) else { return nil }
        let hour = PlaceSky.nearestHour(in: file, to: date)
        let summary = WeatherSummary.key(for: file, at: date, sky: sky)
        return WidgetFrame(date: date, sky: sky, tempC: hour?.tempC ?? file.now.tempC, summaryKey: summary,
                           moment: moment(in: file, city: place.city.name, at: date))
    }

    /// The latest moment that happened within `momentWindow` before `date` and whose title the
    /// widget can fill (holiday_tomorrow needs a holiday name the moment data does not promise).
    static func moment(in file: PlaceFile, city: String, at date: Date) -> WidgetMoment? {
        let now = date.timeIntervalSince1970 * 1000
        let active = file.moments.compactMap { m -> (Double, PlaceFile.Moment)? in
            guard m.type != "holiday_tomorrow", let at = parseISO8601Millis(m.at),
                  at <= now, now - at < momentWindow * 1000 else { return nil }
            return (at, m)
        }
        guard let latest = active.max(by: { $0.0 < $1.0 })?.1 else { return nil }
        let key = "moment.\(latest.type).title"
        guard L10n.has(key) else { return nil }
        return WidgetMoment(key: key, args: ["city": city])
    }

    public static func plan(place: WidgetPlace?, file: PlaceFile?, now: Date, premium: Bool,
                            surface: WidgetSurface = .homeScreen) -> WidgetTimelinePlan {
        let start = minute(now)
        let reload = now.addingTimeInterval(minimumReload)
        guard let place else {
            let empty = WidgetEntryModel(date: start, place: nil, frame: nil, localTime: "", premium: premium)
            return WidgetTimelinePlan(frames: [], entries: [empty], reloadAfter: reload)
        }
        let frames = (0..<frameCount).compactMap { i in
            frame(for: place, file: file, at: start.addingTimeInterval(Double(i) * frameStep))
        }
        let tz = place.city.timeZone
        let perFrame = Int(frameStep / entryStep)
        var entries: [WidgetEntryModel] = []
        entries.reserveCapacity(frames.count * perFrame)
        let minutesEnd = start.addingTimeInterval(surface.minuteHorizon)
        for f in frames {
            for k in 0..<(f.date < minutesEnd ? perFrame : 1) {
                let date = f.date.addingTimeInterval(Double(k) * entryStep)
                entries.append(WidgetEntryModel(date: date, place: place, frame: f,
                                                localTime: localTime(date, in: tz), premium: premium))
            }
        }
        return WidgetTimelinePlan(frames: frames, entries: entries, reloadAfter: reload)
    }

    /// The empty-state sky (no place chosen): a clear sky over the user's home city, or over the
    /// equator at the device time zone's longitude when no home city is set.
    public static func backdropSky(at date: Date, home: PlaceCity?, timeZone: TimeZone = .current) -> SkyExpected? {
        let city = home ?? PlaceCity(id: "", name: "", admin1: nil, country: "", lat: 0,
                                     lon: Double(timeZone.secondsFromGMT(for: date)) / 240, tz: timeZone.identifier)
        return try? PlaceSky.clearSky(for: city, at: date)
    }

    /// A single entry for previews, the widget gallery and snapshots.
    public static func entry(place: WidgetPlace?, file: PlaceFile?, at date: Date, premium: Bool) -> WidgetEntryModel {
        guard let place else {
            return WidgetEntryModel(date: date, place: nil, frame: nil, localTime: "", premium: premium)
        }
        return WidgetEntryModel(date: date, place: place, frame: frame(for: place, file: file, at: date),
                                localTime: localTime(date, in: place.city.timeZone), premium: premium)
    }
}

/// Reads the cached place file from the app group and builds the plan. No network access: the
/// widget only ever reads what the app cached (NFR-006).
public struct WidgetTimelineSource {
    public var cache: PlaceFileCache
    public var tier: TierProvider
    public var clock: () -> Date

    public init(cache: PlaceFileCache = AppGroup.placeFileCache(), tier: TierProvider = AppGroupTierProvider(),
                clock: @escaping () -> Date = Date.init) {
        self.cache = cache
        self.tier = tier
        self.clock = clock
    }

    public func file(for place: WidgetPlace) -> PlaceFile? {
        (try? cache.load(cityId: place.city.id))?.place
    }

    public func plan(for place: WidgetPlace?, surface: WidgetSurface = .homeScreen) -> WidgetTimelinePlan {
        WidgetTimeline.plan(place: place, file: place.flatMap(file(for:)), now: clock(), premium: tier.isPremium,
                            surface: surface)
    }

    public func entry(for place: WidgetPlace?) -> WidgetEntryModel {
        WidgetTimeline.entry(place: place, file: place.flatMap(file(for:)), at: clock(), premium: tier.isPremium)
    }
}
