import Foundation
import Observation
import MeanwhileKit

/// App state: the places (SwiftData), their cached place files and the settings the screens read.
/// Every screen renders from the app-group cache first (NFR-006, NFR-001); the network only
/// refreshes it (REQ-SKY-004).
@MainActor
@Observable
final class AppModel {
    let store: PlaceStore
    @ObservationIgnored let settings: AppSettings
    @ObservationIgnored let cache: PlaceFileCache
    @ObservationIgnored private let service: PlaceFileService?

    private(set) var places: [Place] = []
    private(set) var files: [String: PlaceFile] = [:]
    /// Shown once after the first place is added (REQ-ONB-002).
    var showWidgetPrompt = false

    // Mirrors of AppSettings so SwiftUI observes changes; every write persists.
    var temperatureUnit: TemperatureUnit { didSet { settings.temperatureUnit = temperatureUnit } }
    var defaultWakingWindow: WakingWindow { didSet { settings.defaultWakingWindow = defaultWakingWindow } }
    var homeCity: PlaceCity? { didSet { settings.homeCity = homeCity } }
    var notifications: NotificationPreferences

    init(store: PlaceStore, settings: AppSettings, cache: PlaceFileCache, http: HTTPClient?) {
        self.store = store
        self.settings = settings
        self.cache = cache
        self.service = http.map { PlaceFileService(baseURL: AppConfig.dataBaseURL, http: $0, cache: cache) }
        temperatureUnit = settings.temperatureUnit
        defaultWakingWindow = settings.defaultWakingWindow
        homeCity = settings.homeCity
        notifications = NotificationPreferences(defaults: settings.defaults)
        reload()
    }

    /// The device zone until a home city is chosen (REQ-ONB-001).
    var homeTimeZone: TimeZone { homeCity?.timeZone ?? .current }
    var homeHours: WakingHours { defaultWakingWindow.hours }

    func hours(for place: Place) -> WakingHours {
        place.wakingWindow(default: defaultWakingWindow).hours
    }

    func place(id: UUID) -> Place? { places.first { $0.id == id } }

    func file(for place: Place) -> PlaceFile? { files[place.cityId] }

    /// Places from the store and their place files from the cache (synchronous, cheap).
    func reload() {
        places = (try? store.places()) ?? []
        for id in Set(places.map(\.cityId)) where files[id] == nil {
            if let cached = try? cache.load(cityId: id) { files[id] = cached.place }
        }
    }

    /// Refreshes every place file the policy says is due. Failures keep the cached copy.
    func refresh(trigger: FetchTrigger) async {
        guard let service else { return }
        var wrote = false
        for id in Set(places.map(\.cityId)) {
            if let result = try? await service.place(cityId: id, trigger: trigger) {
                files[id] = result.place
                if result.origin == .network { wrote = true }
            }
        }
        if wrote { WidgetReloader.placesOrDataChanged() }
    }

    func panelModel(for place: Place, now: Date) -> SkyPanelModel {
        SkyPanelModel.make(id: place.id, name: place.name, city: place.city, file: file(for: place), now: now,
                           unit: temperatureUnit, homeTimeZone: homeTimeZone, homeHours: homeHours,
                           placeHours: hours(for: place))
    }

    @discardableResult
    func addPlace(name: String, city: PlaceCity) throws -> Place {
        let isFirst = places.isEmpty
        let place = try store.add(name: name.trimmingCharacters(in: .whitespacesAndNewlines), city: city)
        reload()
        WidgetReloader.placesOrDataChanged()
        if isFirst { showWidgetPrompt = true }
        Task { await refresh(trigger: .foreground) }
        return place
    }

    func delete(_ place: Place) throws {
        try store.delete(place)
        reload()
        WidgetReloader.placesOrDataChanged()
    }

    func setWakingWindow(_ window: WakingWindow?, for place: Place) throws {
        place.wakingWindowOverride = window
        try store.save()
        reload()
    }

    func rename(_ place: Place, to name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        place.name = trimmed
        try store.save()
        reload()
        WidgetReloader.placesOrDataChanged()
    }

    func move(fromOffsets source: IndexSet, toOffset destination: Int) throws {
        try store.move(fromOffsets: source, toOffset: destination)
        reload()
        WidgetReloader.placesOrDataChanged()
    }

    /// Home city from the device time zone: the most populous city in that zone (REQ-ONB-001).
    func deriveHomeCityIfNeeded(using search: CitySearch, timeZone: TimeZone = .current) {
        guard homeCity == nil, let city = search.largestCity(inTimeZone: timeZone.identifier) else { return }
        homeCity = PlaceCity(city)
    }
}
