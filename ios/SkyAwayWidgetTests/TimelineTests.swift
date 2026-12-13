// T068: the widget timeline (REQ-SKY-003, NFR-006). The timeline is built by pure code in
// SkyAwayKit/Widget with an injected clock; the extension's Provider is a thin adapter around it.
import XCTest
import SkyAwayKit

final class TimelineTests: XCTestCase {
    private var cacheDir: URL!

    override func setUpWithError() throws {
        cacheDir = FileManager.default.temporaryDirectory.appendingPathComponent("TimelineTests-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: cacheDir)
    }

    private func fixture(_ name: String) throws -> PlaceFile {
        try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/\(name).json"))
    }

    private func widgetPlace(for file: PlaceFile, name: String) -> WidgetPlace {
        let c = file.city
        return WidgetPlace(id: "test-\(c.id)", name: name,
                           city: PlaceCity(id: c.id, name: c.name, admin1: c.admin1, country: c.country,
                                           lat: c.lat, lon: c.lon, tz: c.tz))
    }

    /// A source reading a temporary cache, with a fixed clock and no network dependency.
    private func source(caching file: PlaceFile, now: Date, premium: Bool = true) throws -> WidgetTimelineSource {
        let cache = PlaceFileCache(directory: cacheDir)
        try cache.store(file, fetchedAt: file.generatedAt)
        return WidgetTimelineSource(cache: cache, tier: FixedTier(premium: premium), clock: { now })
    }

    private func localTime(_ date: Date, _ tz: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: tz)
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    // MARK: 96 frames at 15-minute steps

    func testNinetySixFramesAtFifteenMinuteSteps() throws {
        let file = try fixture("cebu")
        let now = file.generatedAt.addingTimeInterval(7 * 60 + 30) // 15:07:30Z
        let plan = try source(caching: file, now: now).plan(for: widgetPlace(for: file, name: "Mama"))

        XCTAssertEqual(plan.frames.count, 96)
        XCTAssertEqual(plan.frames.first?.date, file.generatedAt.addingTimeInterval(7 * 60), "starts at the current minute")
        for (a, b) in zip(plan.frames, plan.frames.dropFirst()) {
            XCTAssertEqual(b.date.timeIntervalSince(a.date), 15 * 60, accuracy: 0.001)
        }
        let span = try XCTUnwrap(plan.frames.last?.date).timeIntervalSince(try XCTUnwrap(plan.frames.first?.date))
        XCTAssertEqual(span, 24 * 3600 - 15 * 60, accuracy: 0.001, "the frames cover 24 hours")
    }

    func testEveryEntryShowsItsOwnMinuteAndTheLatestFrame() throws {
        let file = try fixture("cebu")
        let now = file.generatedAt.addingTimeInterval(42)
        let plan = try source(caching: file, now: now).plan(for: widgetPlace(for: file, name: "Mama"))

        XCTAssertFalse(plan.entries.isEmpty)
        XCTAssertEqual(plan.entries.first?.date, file.generatedAt, "first entry at the current minute")
        let last = try XCTUnwrap(plan.entries.last?.date)
        XCTAssertLessThan(last.timeIntervalSince(file.generatedAt), 24 * 3600, "entries stay within 24 hours")
        for entry in plan.entries {
            XCTAssertEqual(entry.localTime, localTime(entry.date, file.city.tz))
            let frame = try XCTUnwrap(entry.frame)
            XCTAssertLessThanOrEqual(frame.date, entry.date)
            XCTAssertLessThan(entry.date.timeIntervalSince(frame.date), 15 * 60, "entry uses the latest frame")
        }
    }

    // MARK: timeline size per surface (WidgetKit refuses a timeline archive over about 10 MB)

    func testLockScreenStepsByTheMinuteForSixHoursThenByFrame() throws {
        let file = try fixture("cebu")
        let now = file.generatedAt.addingTimeInterval(42)
        let plan = try source(caching: file, now: now).plan(for: widgetPlace(for: file, name: "Mama"), surface: .lockScreen)

        XCTAssertEqual(plan.frames.count, 96, "the sky still changes every 15 minutes")
        XCTAssertEqual(plan.entries.count, 6 * 60 + (96 - 6 * 4))
        let start = file.generatedAt
        XCTAssertEqual(plan.entries.first?.date, start)
        for (a, b) in zip(plan.entries, plan.entries.dropFirst()) {
            let expected: TimeInterval = a.date.timeIntervalSince(start) < 6 * 3600 ? 60 : 15 * 60
            XCTAssertEqual(b.date.timeIntervalSince(a.date), expected, accuracy: 0.001, "at \(a.date)")
        }
        for entry in plan.entries {
            XCTAssertEqual(entry.localTime, localTime(entry.date, file.city.tz))
            let frame = try XCTUnwrap(entry.frame)
            XCTAssertLessThanOrEqual(frame.date, entry.date)
            XCTAssertLessThan(entry.date.timeIntervalSince(frame.date), 15 * 60, "entry uses the latest frame")
        }
    }

    func testEveryPlanFitsItsSurfacesEntryBudget() throws {
        // Measured on the simulator: 1,440 lock screen entries were refused (15.4 and 22.7 MB) and so
        // were 768 rectangular ones (12.1 MB); 432 render. Keep the lock screen well under that.
        XCTAssertLessThanOrEqual(WidgetSurface.lockScreen.entryBudget, 500)
        for name in ["cebu", "krakow"] {
            let file = try fixture(name)
            for surface in WidgetSurface.allCases {
                let plan = try source(caching: file, now: file.generatedAt.addingTimeInterval(1234))
                    .plan(for: widgetPlace(for: file, name: "Mama"), surface: surface)
                XCTAssertLessThanOrEqual(plan.entries.count, surface.entryBudget, "\(name) \(surface)")
            }
            let home = try source(caching: file, now: file.generatedAt).plan(for: widgetPlace(for: file, name: "Mama"))
            XCTAssertEqual(home.entries.count, 1440, "the home screen keeps a minute clock for 24 h")
        }
    }

    // MARK: reload policy (REQ-SKY-003: at most 1 reload per hour)

    func testReloadIsRequestedNoEarlierThanOneHour() throws {
        let file = try fixture("krakow")
        let now = file.generatedAt.addingTimeInterval(1234)
        let plan = try source(caching: file, now: now).plan(for: widgetPlace(for: file, name: "Lena"))
        XCTAssertGreaterThanOrEqual(plan.reloadAfter.timeIntervalSince(now), 3600)

        let empty = try source(caching: file, now: now).plan(for: nil)
        XCTAssertGreaterThanOrEqual(empty.reloadAfter.timeIntervalSince(now), 3600)
    }

    // MARK: 12 hours offline (NFR-006)

    func testTwelveHoursAheadWithoutNetworkKeepsTimeAndSunBasedSky() throws {
        let file = try fixture("krakow")
        let now = file.generatedAt.addingTimeInterval(12 * 3600) // clock 12 h past the cached file
        let plan = try source(caching: file, now: now).plan(for: widgetPlace(for: file, name: "Lena"))

        let entry = try XCTUnwrap(plan.entries.first)
        XCTAssertEqual(entry.date, now)
        XCTAssertEqual(entry.localTime, "04:00", "Kraków is UTC+1 in winter")
        XCTAssertEqual(entry.localTime, localTime(now, "Europe/Warsaw"))

        for frame in plan.frames {
            let expected = try computeSky(PlaceSky.inputs(for: file, at: frame.date))
            XCTAssertEqual(frame.sky, expected, "frame at \(frame.date) matches the sky model")
        }
        // Sun-based: a frame at local noon the next day is a day sky, the 04:00 frame a night sky.
        let first = try XCTUnwrap(plan.frames.first)
        XCTAssertLessThan(first.sky.sunAltitudeDeg, -18)
        let noon = try XCTUnwrap(plan.frames.first { localTime($0.date, "Europe/Warsaw") == "12:00" })
        XCTAssertGreaterThan(noon.sky.sunAltitudeDeg, 0)
        XCTAssertNotEqual(noon.sky.gradient, first.sky.gradient)
    }

    /// Owner decision 2026-12-13: past FetchPolicy.staleAfter (12 h) the medium status line keeps the
    /// weather summary; the widget shows no "Updated …h ago" note (the app's sky panel does).
    func testStaleFileKeepsTheWeatherSummaryInTheStatusLine() throws {
        L10n.forcedLocale = "en"
        defer { L10n.forcedLocale = nil }
        let file = try fixture("krakow")
        let old = WidgetTimeline.entry(place: widgetPlace(for: file, name: "Lena"), file: file,
                                       at: file.generatedAt.addingTimeInterval(14 * 3600 + 120), premium: true)
        let content = WidgetContent(model: old, unit: .celsius)
        XCTAssertNotNil(content.summary)
        if old.frame?.moment == nil {
            XCTAssertEqual(content.statusLine, content.summary)
        }
        XCTAssertFalse(content.statusLine?.hasPrefix("Updated") ?? false)
    }

    // MARK: weather by nearest hour

    func testWeatherIsPickedFromTheNearestHour() throws {
        let file = try fixture("cebu")
        let hour3 = file.hourly[3], hour4 = file.hourly[4]
        let t3 = try XCTUnwrap(parseISO8601Millis(hour3.t)) / 1000
        // 20 minutes past hour 3 is nearest to hour 3; 40 minutes past is nearest to hour 4.
        let early = try source(caching: file, now: Date(timeIntervalSince1970: t3 + 20 * 60))
            .plan(for: widgetPlace(for: file, name: "Mama"))
        XCTAssertEqual(early.frames.first?.tempC, hour3.tempC)
        let late = try source(caching: file, now: Date(timeIntervalSince1970: t3 + 40 * 60))
            .plan(for: widgetPlace(for: file, name: "Mama"))
        XCTAssertEqual(late.frames.first?.tempC, hour4.tempC)
    }

    func testStatusUsesThePlaceFileSummaryNowAndTheHourlyCodeLater() throws {
        let file = try fixture("cebu")
        let plan = try source(caching: file, now: file.generatedAt).plan(for: widgetPlace(for: file, name: "Mama"))
        XCTAssertEqual(plan.frames.first?.summaryKey, file.now.summaryKey)
        // 12 h later the summary follows the nearest hour's weather code and the sun.
        let later = try XCTUnwrap(plan.frames[48...].first)
        let hour = try XCTUnwrap(PlaceSky.nearestHour(in: file, to: later.date))
        XCTAssertEqual(later.summaryKey,
                       WeatherSummary.key(wmoCode: hour.wmoCode, isDay: later.sky.sunAltitudeDeg > -0.833))
    }

    func testWeatherSummaryKeysMatchThePipeline() {
        XCTAssertEqual(WeatherSummary.key(wmoCode: 0, isDay: true), "wx.clear.none.day")
        XCTAssertEqual(WeatherSummary.key(wmoCode: 2, isDay: false), "wx.partly_cloudy.none.night")
        XCTAssertEqual(WeatherSummary.key(wmoCode: 61, isDay: false), "wx.rain.light.night")
        XCTAssertEqual(WeatherSummary.key(wmoCode: 86, isDay: true), "wx.snow.heavy.day")
        XCTAssertEqual(WeatherSummary.key(wmoCode: 99, isDay: true), "wx.thunderstorm.none.day")
        XCTAssertEqual(WeatherSummary.key(wmoCode: 47, isDay: true), "wx.fog.none.day")
        XCTAssertEqual(WeatherSummary.key(wmoCode: 5, isDay: true), "wx.overcast.none.day")
        for code in [0, 1, 2, 3, 45, 48, 51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 71, 73, 75, 77, 80, 81, 82, 85, 86, 95, 96, 99] {
            for isDay in [true, false] {
                XCTAssertTrue(L10n.has(WeatherSummary.key(wmoCode: code, isDay: isDay)), "key for \(code)")
            }
        }
    }

    func testAnActiveMomentIsTheStatusLine() throws {
        let file = try fixture("krakow") // first_snow at 14:00Z, one hour before generated_at
        let plan = try source(caching: file, now: file.generatedAt).plan(for: widgetPlace(for: file, name: "Lena"))
        let frame = try XCTUnwrap(plan.frames.first)
        XCTAssertEqual(frame.moment, WidgetMoment(key: "moment.first_snow.title", args: ["city": "Kraków"]))
        // A day after the moment it is no longer shown.
        XCTAssertNil(plan.frames.last?.moment)
    }

    // MARK: cache and empty states

    func testReadsThePlaceFileFromTheAppGroupCacheByDefault() {
        XCTAssertEqual(WidgetTimelineSource().cache.directory, AppGroup.placeFileCacheURL)
    }

    func testNoPlaceChosenIsTheEmptyState() throws {
        let file = try fixture("cebu")
        let plan = try source(caching: file, now: file.generatedAt).plan(for: nil)
        XCTAssertEqual(plan.entries.count, 1)
        XCTAssertNil(plan.entries[0].place)
        XCTAssertNil(plan.entries[0].frame)
    }

    func testAPlaceWithoutACachedFileStillHasTimeAndSunBasedSky() throws {
        let file = try fixture("tromso-polar-night")
        let now = file.generatedAt
        let source = WidgetTimelineSource(cache: PlaceFileCache(directory: cacheDir), tier: FixedTier(premium: true), clock: { now })
        let place = widgetPlace(for: file, name: "Daan")
        let plan = source.plan(for: place)
        XCTAssertEqual(plan.frames.count, 96)
        let frame = try XCTUnwrap(plan.frames.first)
        XCTAssertNil(frame.tempC)
        XCTAssertNil(frame.summaryKey)
        XCTAssertEqual(frame.sky, try PlaceSky.clearSky(for: place.city, at: now))
        XCTAssertEqual(plan.entries.first?.localTime, localTime(now, file.city.tz))
    }

    func testEntriesCarryTheTier() throws {
        let file = try fixture("cebu")
        let free = try source(caching: file, now: file.generatedAt, premium: false).plan(for: widgetPlace(for: file, name: "Mama"))
        XCTAssertEqual(free.entries.first?.premium, false)
        let defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
        XCTAssertFalse(AppGroupTierProvider(defaults: defaults).isPremium, "free until the app verifies a purchase")
        AppGroupTierProvider.write(true, to: defaults)
        XCTAssertTrue(AppGroupTierProvider(defaults: defaults).isPremium)
    }
}

private struct FixedTier: TierProvider {
    let premium: Bool
    var isPremium: Bool { premium }
}
