// Answers for Siri, Shortcuts and Spotlight (REQ-SYS-001), computed on the device from the local
// SwiftData store, the cached place files and the settings in the app group. Nothing here touches
// the network, so display names never leave the device (REQ-PLC-001, REQ-PLC-004).
import Foundation
import SwiftData

/// "What time is it at <place>?": local time, temperature and status line (as on the widget).
public struct TimeAnswer: Equatable, Sendable {
    public var time: String
    public var temperature: String?
    public var status: String?
    public var dialog: String
}

/// "Is it a good time to call <place>?": from the call badge (REQ-DAY-003).
public struct CallAnswer: Equatable, Sendable {
    public var badge: CallBadge
    public var isGoodTime: Bool
    public var time: String
    public var dialog: String
}

public struct PlaceIntentData {
    public var container: ModelContainer
    public var cache: PlaceFileCache
    public var settings: AppSettings
    public var clock: () -> Date

    public init(container: ModelContainer, cache: PlaceFileCache, settings: AppSettings, clock: @escaping () -> Date = Date.init) {
        self.container = container
        self.cache = cache
        self.settings = settings
        self.clock = clock
    }

    /// The app group store, cache and settings, as the app and the widget use them.
    @MainActor
    public static func shared() throws -> PlaceIntentData {
        PlaceIntentData(container: try PlaceStore.makeContainer(), cache: AppGroup.placeFileCache(), settings: .shared)
    }

    // Dialog keys proposed in S16 (owner approval pending); each has a fallback built from approved
    // copy and verbatim data, so Siri never reads out a raw key.
    public enum Keys {
        public static let timeAt = "siri.time_at"
        public static let timeAtWeather = "siri.time_at_weather"
        public static let callGood = "siri.call.good"
        public static let callEarly = "siri.call.early"
        public static let callLate = "siri.call.late"
        public static let callHomeAsleep = "siri.call.home_asleep"
        public static let showSky = "siri.show_sky"
    }

    private struct Found {
        var place: WidgetPlace
        var hours: WakingHours
        var file: PlaceFile?
    }

    private func find(_ id: String) throws -> Found? {
        let context = ModelContext(container)
        guard let place = try context.fetch(FetchDescriptor<Place>()).first(where: { $0.id.uuidString == id }) else { return nil }
        let widgetPlace = WidgetPlace(place)
        return Found(place: widgetPlace, hours: place.wakingWindow(default: settings.defaultWakingWindow).hours,
                     file: (try? cache.load(cityId: place.cityId))?.place)
    }

    private func text(_ key: String, _ args: [String: String]) -> String? {
        L10n.has(key) ? L10n.string(key, args) : nil
    }

    public func time(placeID: String) throws -> TimeAnswer? {
        guard let found = try find(placeID) else { return nil }
        let entry = WidgetTimeline.entry(place: found.place, file: found.file, at: clock(), premium: true)
        let content = WidgetContent(model: entry, unit: settings.temperatureUnit)
        let name = found.place.name, city = found.place.city.name
        let dialog: String
        if let temp = content.temperature, let status = content.statusLine {
            dialog = text(Keys.timeAtWeather, ["name": name, "city": city, "time": content.time, "temp": temp, "summary": status])
                ?? "\(name), \(city) \u{00B7} \(content.time) \u{00B7} \(status) \u{00B7} \(temp)"
        } else {
            dialog = text(Keys.timeAt, ["name": name, "city": city, "time": content.time])
                ?? "\(name), \(city) \u{00B7} \(content.time)"
        }
        return TimeAnswer(time: content.time, temperature: content.temperature, status: content.statusLine, dialog: dialog)
    }

    public func call(placeID: String) throws -> CallAnswer? {
        guard let found = try find(placeID) else { return nil }
        let now = clock()
        let home = settings.homeCity?.timeZone ?? .current
        let badge = CallWindow.badge(now: now, home: home, homeHours: settings.defaultWakingWindow.hours,
                                     place: found.place.city.timeZone, placeHours: found.hours)
        let time = WidgetTimeline.localTime(now, in: found.place.city.timeZone)
        let name = found.place.name
        let key: String
        switch badge {
        case .goodTime: key = Keys.callGood
        case .early: key = Keys.callEarly
        case .late: key = Keys.callLate
        case .none: key = Keys.callHomeAsleep
        }
        let fallback = ([name, time] + [badge.stringKey.map { L10n.string($0) }].compactMap { $0 }).joined(separator: " \u{00B7} ")
        return CallAnswer(badge: badge, isGoodTime: badge == .goodTime, time: time,
                          dialog: text(key, ["name": name, "time": time]) ?? fallback)
    }

    public func showSky(placeID: String) throws -> String? {
        guard let found = try find(placeID) else { return nil }
        return text(Keys.showSky, ["name": found.place.name, "city": found.place.city.name])
            ?? "\(found.place.name), \(found.place.city.name)"
    }
}

/// A request to open a place's sky (Siri, Shortcuts, the iOS 18 control). Kept in the app group as
/// well as posted, so a request made before the app's scene is up is not lost.
public enum PlaceOpenRequest {
    public static let key = "intent.openPlace"
    public static let notification = Notification.Name("app.meanwhile.openPlace")

    public static func post(id: String, defaults: UserDefaults = AppSettings.shared.defaults) {
        defaults.set(id, forKey: key)
        NotificationCenter.default.post(name: notification, object: id)
    }

    /// The pending request, cleared once read.
    public static func take(defaults: UserDefaults = AppSettings.shared.defaults) -> String? {
        guard let id = defaults.string(forKey: key) else { return nil }
        defaults.removeObject(forKey: key)
        return id
    }
}
