import Foundation
import Observation
import SkyAwayKit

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
    var defaultWakingWindow: WakingWindow {
        didSet { settings.defaultWakingWindow = defaultWakingWindow; notificationInputsChanged() }
    }
    var homeCity: PlaceCity? { didSet { settings.homeCity = homeCity; notificationInputsChanged() } }
    var notifications: NotificationPreferences
    #if DEBUG
    /// Notification status before a `-deliverTestMoment` delivery (UI tests).
    var debugNotificationStatus = ""
    #endif
    /// The sky card on screen (REQ-MOM-005).
    var presentedCard: CardRef?
    /// Where a tapped notification should take the user; the main screen consumes it.
    var pendingNavigation: PendingNavigation?
    /// Set by the store from verified transactions (REQ-PAY-001).
    var isPremium = false
    /// The M3 check-in (T085); the app replaces it at launch, previews and tests keep it inactive.
    var checkIn = CheckIn.inactive()
    /// The user turned notifications off for the app (REQ-SET-001): Settings says so and links to
    /// the system Settings. Re-read when the app comes to the foreground and when Settings opens.
    private(set) var notificationsDenied = false

    /// Injected in tests; the notification logic reads the time from here.
    @ObservationIgnored var clock: () -> Date = { Date() }
    @ObservationIgnored let moments: MomentCenter
    @ObservationIgnored let topics: TopicSync
    /// The latest background refresh/notification pass, so tests can wait for it.
    @ObservationIgnored private(set) var backgroundWork: Task<Void, Never>?

    init(store: PlaceStore, settings: AppSettings, cache: PlaceFileCache, http: HTTPClient?,
         push: PushTransport = LoggingPushTransport(),
         notificationCenter: NotificationCenterClient? = nil,
         onNotificationsAuthorized: (@MainActor () -> Void)? = nil) {
        self.store = store
        self.settings = settings
        self.cache = cache
        self.service = http.map { PlaceFileService(baseURL: AppConfig.dataBaseURL, http: $0, cache: cache) }
        temperatureUnit = settings.temperatureUnit
        defaultWakingWindow = settings.defaultWakingWindow
        homeCity = settings.homeCity
        notifications = NotificationPreferences(defaults: settings.defaults)
        moments = MomentCenter(defaults: settings.defaults, notifications: notificationCenter ?? InMemoryNotificationCenter())
        topics = TopicSync(defaults: settings.defaults, transport: push)
        moments.permission.onAuthorized = onNotificationsAuthorized
        reload()
    }

    /// The device zone until a home city is chosen (REQ-ONB-001).
    var homeTimeZone: TimeZone { homeCity?.timeZone ?? .current }
    var homeHours: WakingHours { defaultWakingWindow.hours }

    func hours(for place: Place) -> WakingHours {
        place.wakingWindow(default: defaultWakingWindow).hours
    }

    func place(id: UUID) -> Place? { places.first { $0.id == id } }

    // MARK: Tier (REQ-PLC-003)

    /// Free allows two places; premium is unlimited.
    static let freePlaceLimit = 2
    var canAddPlace: Bool { isPremium || places.count < Self.freePlaceLimit }

    /// The places that stay live on free: the first ones created (not the first in the list).
    var liveOnFreePlaceIDs: Set<UUID> {
        Set(places.sorted { ($0.createdAt, $0.order) < ($1.createdAt, $1.order) }.prefix(Self.freePlaceLimit).map(\.id))
    }

    /// On free, every place after the first two created shows a lock state; nothing is deleted.
    func isLocked(_ place: Place) -> Bool {
        !isPremium && !liveOnFreePlaceIDs.contains(place.id)
    }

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
        guard let service else {
            await syncNotifications()
            return
        }
        var wrote = false
        for id in Set(places.map(\.cityId)) {
            if let result = try? await service.place(cityId: id, trigger: trigger) {
                files[id] = result.place
                if result.origin == .network { wrote = true }
            }
        }
        if wrote { WidgetReloader.placesOrDataChanged() }
        await syncNotifications()
    }

    // MARK: Moments, push topics and reminders (S11)

    private func momentContext() -> MomentCenter.Context {
        let now = clock()
        let prefs = notifications
        let fallback = defaultWakingWindow
        return MomentCenter.Context(places: places, files: files, premium: isPremium,
                                    isEnabled: { prefs.isEnabled($0) }, homeTimeZone: homeTimeZone, now: now,
                                    homeHours: homeHours, placeHours: { $0.wakingWindow(default: fallback).hours })
    }

    /// Waking windows, the home city and the awake toggles feed the local notices (REQ-DAY-006/007).
    private func notificationInputsChanged() {
        startBackgroundWork { [weak self] in await self?.syncNotifications() }
    }

    /// Topics follow the places' cities; moments in the cached files and reminders are brought up
    /// to date. Runs after every place change and refresh.
    func syncNotifications() async {
        await topics.sync(cityIds: places.map(\.cityId))
        await moments.processPlaceFiles(context: momentContext())
        await moments.rescheduleReminders(context: momentContext())
    }

    /// The FCM registration token arrived: topic calls that failed before it (TopicSync keeps only
    /// the ones that succeeded) are made again.
    func pushTokenDidArrive() async {
        await topics.sync(cityIds: places.map(\.cityId))
    }

    /// A remote notification (push-payload.v1). Invalid payloads are dropped. A valid one refetches
    /// that city's place file, then notifies per the policy.
    @discardableResult
    func handlePush(userInfo: [AnyHashable: Any]) async -> Bool {
        guard let payload = try? PushPayload(userInfo: userInfo),
              places.contains(where: { $0.cityId == payload.cityId }) else { return false }
        if let service, let result = try? await service.place(cityId: payload.cityId, trigger: .push(cityId: payload.cityId)) {
            files[payload.cityId] = result.place
            if result.origin == .network { WidgetReloader.placesOrDataChanged() }
        }
        await moments.process(push: payload, context: momentContext())
        return true
    }

    /// A tapped notification: a moment opens its sky card, a reminder opens Their day.
    func open(placeId: UUID, momentId: String?) {
        guard place(id: placeId) != nil else { return }
        if let momentId {
            presentedCard = CardRef(placeId: placeId, momentId: momentId)
        } else {
            pendingNavigation = PendingNavigation(placeId: placeId, momentId: nil)
        }
    }

    /// The moment type for a card: from the place file, else from the ledger (push-only moments).
    func momentType(placeId: UUID, momentId: String) -> String? {
        if let place = place(id: placeId), let m = file(for: place)?.moments.first(where: { $0.id == momentId }) {
            return m.type
        }
        return moments.ledger.records.first { $0.placeId == placeId.uuidString && $0.momentId == momentId }?.type
    }

    func cardModel(for ref: CardRef, now: Date) -> SkyCardModel? {
        guard let place = place(id: ref.placeId) else { return nil }
        guard let momentId = ref.momentId else {
            return SkyCardModel.now(place: place, file: file(for: place), now: now, unit: temperatureUnit)
        }
        guard let type = momentType(placeId: ref.placeId, momentId: momentId) else { return nil }
        return SkyCardModel.make(type: type, place: place, file: file(for: place), now: now, unit: temperatureUnit)
    }

    /// Lines for moments that did not notify, newest first (REQ-MOM-003).
    func quietMoments(for place: Place, now: Date) -> [QuietMoment] {
        moments.suppressed(placeId: place.id, now: now).reversed().compactMap { record in
            let candidate = MomentCandidate(placeId: record.placeId, cityId: record.cityId, momentId: record.momentId,
                                            type: record.type, severity: record.severity, at: record.at)
            guard let text = MomentCenter.text(for: candidate, place: place, file: file(for: place)) else { return nil }
            return QuietMoment(momentId: record.momentId, line: text.title,
                               time: Formatting.clock(record.at, place.city.timeZone))
        }
    }

    /// Reads the permission without asking for it (REQ-MOM-004: the prompt stays tied to a ready
    /// notification).
    func refreshNotificationStatus() async {
        notificationsDenied = await moments.permission.status() == .denied
    }

    /// Waits for the background work started by the last place change.
    func settle() async {
        await backgroundWork?.value
    }

    private func startBackgroundWork(_ work: @escaping @MainActor () async -> Void) {
        let previous = backgroundWork
        backgroundWork = Task { await previous?.value; await work() }
    }

    func panelModel(for place: Place, now: Date) -> SkyPanelModel {
        SkyPanelModel.make(id: place.id, name: place.name, city: place.city, file: file(for: place), now: now,
                           unit: temperatureUnit, homeTimeZone: homeTimeZone, homeHours: homeHours,
                           placeHours: hours(for: place), photo: place.photo)
    }

    @discardableResult
    func addPlace(name: String, city: PlaceCity) throws -> Place {
        guard canAddPlace else { throw PlaceLimit.premiumRequired }
        let isFirst = places.isEmpty
        let place = try store.add(name: name.trimmingCharacters(in: .whitespacesAndNewlines), city: city)
        reload()
        WidgetReloader.placesOrDataChanged()
        if isFirst { showWidgetPrompt = true }
        startBackgroundWork { [weak self] in
            await self?.refresh(trigger: .foreground)
        }
        return place
    }

    // MARK: Manage places (REQ-PLC-005)

    /// The place a delete confirmation is showing for; nil when none is.
    var pendingDeletion: Place?

    /// Onboarding shows until a place exists, and again after the last one is deleted.
    var showsOnboarding: Bool { places.isEmpty }

    /// Every delete asks first: the list's swipe action and the place screen's button both call this,
    /// and the confirmation dialog then calls `confirmDeletion()` or `cancelDeletion()`.
    func requestDeletion(of place: Place) {
        pendingDeletion = place
    }

    func cancelDeletion() {
        pendingDeletion = nil
    }

    func confirmDeletion() throws {
        guard let place = pendingDeletion else { throw ManagePlacesError.nothingToDelete }
        pendingDeletion = nil
        try delete(place)
    }

    /// Removes the place, its photo (stored on the place) and its moment history; widgets reload and
    /// fall back to the first remaining place; the reminders are rebuilt without it.
    func delete(_ place: Place) throws {
        let id = place.id
        // The photo goes first, so no image data outlives the place (REQ-PLC-006).
        if place.photo != nil {
            place.photo = nil
            try store.save()
        }
        try store.delete(place)
        reload()
        WidgetReloader.placesOrDataChanged()
        moments.forget(placeId: id)
        startBackgroundWork { [weak self] in await self?.syncNotifications() }
    }

    func setWakingWindow(_ window: WakingWindow?, for place: Place) throws {
        place.wakingWindowOverride = window
        try store.save()
        reload()
        notificationInputsChanged()
    }

    /// REQ-DAY-006: per place, off by default. Turning it on is what makes a reminder "ready", so the
    /// permission prompt follows here and never during onboarding (REQ-MOM-004).
    func setAwakeReminder(_ on: Bool, for place: Place) throws {
        place.awakeReminder = on
        try store.save()
        reload()
        notificationInputsChanged()
    }

    /// Links (or with nil, unlinks) the number used by the call buttons on Their day.
    func setCallNumber(_ number: String?, for place: Place) throws {
        place.callNumber = number
        try store.save()
        reload()
    }

    // MARK: Place photo (REQ-PLC-006)

    /// Stores the picked image downscaled (long side 512 px, JPEG, no metadata) and reloads the
    /// widgets. The work happens off the main actor; the current photo stays if the data is unreadable.
    func setPhoto(_ picked: Data, for place: Place) async throws {
        let downscaled = await Task.detached(priority: .userInitiated) { PlacePhoto.downscaled(picked) }.value
        guard let downscaled else { throw PlacePhoto.Failure.unreadable }
        place.photo = downscaled
        try store.save()
        reload()
        WidgetReloader.placesOrDataChanged()
    }

    /// Deletes the stored image; the panel, Their day and every widget return to the no-photo look.
    /// The settings screen asks for confirmation before calling this.
    func removePhoto(for place: Place) throws {
        guard place.photo != nil else { return }
        place.photo = nil
        try store.save()
        reload()
        WidgetReloader.placesOrDataChanged()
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

struct PendingNavigation: Equatable {
    var placeId: UUID
    var momentId: String?
}

/// The sky card on screen: a moment, or Send this sky (REQ-DAY-008) when `momentId` is nil.
struct CardRef: Identifiable, Equatable {
    var placeId: UUID
    var momentId: String?
    var id: String { "\(placeId.uuidString).\(momentId ?? "now")" }
}

struct QuietMoment: Identifiable, Equatable {
    var momentId: String
    var line: String
    var time: String
    var id: String { momentId }
}

enum ManagePlacesError: Error, Equatable {
    case nothingToDelete
}

/// Adding a place needs premium (REQ-PLC-003): the caller shows the paywall.
enum PlaceLimit: Error, Equatable {
    case premiumRequired
}
