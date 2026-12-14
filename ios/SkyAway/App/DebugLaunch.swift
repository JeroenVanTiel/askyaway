#if DEBUG || PERF_SEED
import Foundation
import UIKit
import SkyAwayKit

/// Launch arguments for previews, UI tests and performance runs. Compiled into Debug and the
/// Performance configuration (PERF_SEED) only, never into Release.
///   -resetStore    start as a fresh install: no places, no settings, empty place-file cache
///   -premium / -free  force the tier (seeding implies premium unless -free)
///   -systemNotifications  use the system notification center with -seedFixtures
///   -seedFixtures  seed fixtures/place-files into the cache (re-dated to today) and three places.
///                  The fixtures come from the launch environment (`FixtureFiles.environmentKey`)
///                  when a test passes them (real devices), otherwise from the repository (simulator).
enum DebugLaunch {
    static var arguments: [String] { ProcessInfo.processInfo.arguments }
    static var resetStore: Bool { arguments.contains("-resetStore") }
    static var seedFixtures: Bool { arguments.contains("-seedFixtures") }
    /// `-seedDemoWorld` (DEBUG): the owner demo's people around the world (`DemoWorld`).
    static var seedDemoWorld: Bool {
        #if DEBUG
        arguments.contains("-seedDemoWorld")
        #else
        false
        #endif
    }
    /// `-demoNow <ISO 8601>` (DEBUG, store screenshots): pins the app's clock, so every sky, the
    /// header time and the seeded place files show that moment.
    static var demoNow: Date? {
        #if DEBUG
        guard let i = arguments.firstIndex(of: "-demoNow"), i + 1 < arguments.count,
              let ms = parseISO8601Millis(arguments[i + 1]) else { return nil }
        return Date(timeIntervalSince1970: ms / 1000)
        #else
        return nil
        #endif
    }
    /// `-demoPeople Kenji,Mama,Opa` (DEBUG, with -seedDemoWorld): only these demo people, in this order.
    static var demoPeople: [String]? {
        #if DEBUG
        guard let i = arguments.firstIndex(of: "-demoPeople"), i + 1 < arguments.count else { return nil }
        return arguments[i + 1].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        #else
        return nil
        #endif
    }
    /// Premium without a purchase: `-premium`, and by default with -seedFixtures (three places);
    /// `-free` keeps the free tier for lock-state checks.
    static var premium: Bool {
        !arguments.contains("-free") && (arguments.contains("-premium") || seedFixtures || seedDemoWorld)
    }
    /// `-checkIn` (DEBUG): this build may show the M3 check-in; `-checkInDue day7|day30` backdates the
    /// first launch so that round is due now (UI tests).
    static var checkIn: Bool {
        #if DEBUG
        arguments.contains("-checkIn")
        #else
        false
        #endif
    }

    #if DEBUG
    static func prepareCheckIn(_ defaults: UserDefaults) {
        guard let i = arguments.firstIndex(of: "-checkInDue"), i + 1 < arguments.count,
              let round = CheckIn.Round(rawValue: arguments[i + 1]) else { return }
        let days: Double = round == .day7 ? 7 : 30
        defaults.set(Date().addingTimeInterval(-days * 86_400 - 60), forKey: CheckIn.firstLaunchKey)
        for r in CheckIn.Round.allCases { defaults.removeObject(forKey: CheckIn.doneKey(r)) }
    }
    #endif

    /// Use the real notification center even when seeding (permission UI tests).
    static var systemNotifications: Bool { arguments.contains("-systemNotifications") }
    /// The app is the host process of a unit-test bundle. StoreKit is left alone at launch then: the
    /// first StoreKit call binds the process to an environment, and on a clean simulator that is the
    /// Sandbox, before the tests' SKTestSession can select the .storekit configuration.
    /// Seeded launches (UI tests, recordings, review screenshots) stay offline: a refresh would replace
    /// the seeded place files with live data mid-test. `-seedPhoto` always comes with `-seedFixtures`.
    static var seedsPlaces: Bool { seedFixtures || seedDemoWorld }
    /// Launched by a UI test, a recording or a seeded run: every such launch passes one of these.
    static var drivenByTests: Bool {
        ["-resetStore", "-seedFixtures", "-seedDemoWorld", "-seedPhoto", "-deliverTestMoment", "-premium", "-free"]
            .contains(where: arguments.contains)
    }
    static var hostsUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    /// Runs before the store opens.
    static func resetIfRequested() {
        guard resetStore else { return }
        let fm = FileManager.default
        let store = AppGroup.placeStoreURL
        for suffix in ["", "-shm", "-wal"] {
            try? fm.removeItem(at: URL(fileURLWithPath: store.path + suffix))
        }
        try? fm.removeItem(at: AppGroup.placeFileCacheURL)
        AppSettings.shared.defaults.removePersistentDomain(forName: AppSettings.suiteName)
        for key in AppSettings.shared.defaults.dictionaryRepresentation().keys where key.hasPrefix("settings.") {
            AppSettings.shared.defaults.removeObject(forKey: key)
        }
    }

    @MainActor
    static func seedIfRequested(_ model: AppModel, now: Date = demoNow ?? Date()) {
        #if DEBUG
        if seedDemoWorld {
            DemoWorld.seed(model, now: now)
            model.reload()
            WidgetReloader.placesOrDataChanged()
            return
        }
        #endif
        guard seedFixtures else { return }
        // Lands as data/city-index.v1.json.gz has them for these cities.
        let seeds: [(name: String, file: String, land: SkyLand)] = [
            ("Mama", "cebu", .city), ("Lena", "krakow", .city), ("Opa", "tromso-polar-night", .coast),
        ]
        for seed in seeds {
            guard var file = FixtureFiles.placeFile(seed.file) else { continue }
            FixtureFiles.redate(&file, to: now)
            try? model.cache.store(file, fetchedAt: now)
            if !model.places.contains(where: { $0.cityId == file.city.id }) {
                let c = file.city
                let city = PlaceCity(id: c.id, name: c.name, admin1: c.admin1, country: c.country, lat: c.lat, lon: c.lon, tz: c.tz,
                                     land: seed.land)
                _ = try? model.store.add(name: seed.name, city: city, now: now)
            }
        }
        if model.homeCity == nil {
            model.homeCity = PlaceCity(id: "2759794", name: "Amsterdam", admin1: "North Holland", country: "NL",
                                       lat: 52.37403, lon: 4.88969, tz: "Europe/Amsterdam", land: .city)
        }
        if arguments.contains("-seedPhoto"), let mama = (try? model.store.places())?.first(where: { $0.name == "Mama" }) {
            mama.photo = PlacePhoto.downscaled(placeholderPortrait())
            try? model.store.save()
        }
        model.reload()
        WidgetReloader.placesOrDataChanged()
    }

    /// `-seedPhoto` (review screenshots): a drawn stand-in portrait, so no real photo is needed.
    private static func placeholderPortrait() -> Data {
        let size = CGSize(width: 900, height: 1200)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let c = ctx.cgContext
            let colors = [UIColor(red: 0.96, green: 0.80, blue: 0.62, alpha: 1).cgColor,
                          UIColor(red: 0.55, green: 0.33, blue: 0.40, alpha: 1).cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
            c.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            UIColor(red: 0.25, green: 0.30, blue: 0.45, alpha: 1).setFill()
            c.fillEllipse(in: CGRect(x: size.width * 0.12, y: size.height * 0.62, width: size.width * 0.76, height: size.height * 0.6))
            UIColor(red: 0.86, green: 0.65, blue: 0.52, alpha: 1).setFill()
            c.fillEllipse(in: CGRect(x: size.width * 0.3, y: size.height * 0.22, width: size.width * 0.4, height: size.width * 0.46))
            UIColor(red: 0.22, green: 0.16, blue: 0.14, alpha: 1).setFill()
            c.fillEllipse(in: CGRect(x: size.width * 0.28, y: size.height * 0.17, width: size.width * 0.44, height: size.width * 0.2))
        }
        return image.jpegData(compressionQuality: 0.9) ?? Data()
    }
}

/// Fixture place files for seeding. Nothing is bundled into the app: a test passes the JSON in the
/// launch environment, or on the simulator they are read straight from the repository.
enum FixtureFiles {
    /// Launch-environment key carrying a fixture's JSON, e.g. MW_SEED_tromso_polar_night.
    static func environmentKey(_ name: String) -> String {
        "MW_SEED_" + name.replacingOccurrences(of: "-", with: "_")
    }

    static let repoRoot: URL = {
        var url = URL(fileURLWithPath: #filePath)   // .../ios/SkyAway/App/DebugLaunch.swift
        for _ in 0..<4 { url.deleteLastPathComponent() }
        return url
    }()

    static func placeFile(_ name: String) -> PlaceFile? {
        if let json = ProcessInfo.processInfo.environment[environmentKey(name)] {
            return try? JSONDecoder().decode(PlaceFile.self, from: Data(json.utf8))
        }
        let url = repoRoot.appendingPathComponent("fixtures/place-files/\(name).json")
        return (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(PlaceFile.self, from: $0) }
    }

    /// Moves generated_at, hourly and sun forward by whole days so the file is fresh at `now`.
    static func redate(_ file: inout PlaceFile, to now: Date) {
        let days = (now.timeIntervalSince(file.generatedAt) / 86400).rounded(.down)
        guard days > 0 else { return }
        let ms = days * 86_400_000
        func shift(_ s: String?) -> String? {
            s.flatMap(parseISO8601Millis).map { formatISO8601Seconds($0 + ms) }
        }
        func shiftDate(_ s: String) -> String {
            shift("\(s)T00:00:00Z").map { String($0.prefix(10)) } ?? s
        }
        file.generatedAt = file.generatedAt.addingTimeInterval(days * 86400)
        for i in file.hourly.indices { file.hourly[i].t = shift(file.hourly[i].t) ?? file.hourly[i].t }
        for i in file.sun.indices {
            file.sun[i].date = shiftDate(file.sun[i].date)
            file.sun[i].sunrise = shift(file.sun[i].sunrise)
            file.sun[i].sunset = shift(file.sun[i].sunset)
        }
    }
}
#endif

#if DEBUG
import SwiftUI

/// `-deliverTestMoment`: shortly after launch, deliver a synthetic severe moment for the first place
/// as if a push had arrived, so a UI test can see the deferred permission prompt (REQ-MOM-004).
enum DebugTestMoment {
    static var requested: Bool { ProcessInfo.processInfo.arguments.contains("-deliverTestMoment") }

    @MainActor
    static func deliverIfRequested(_ model: AppModel) async {
        // `-testMomentCity <city_id>` and `-testMomentType <type>` pick the moment (demo recording);
        // by default the first place's first snow.
        let defaults = UserDefaults.standard
        let cityId = defaults.string(forKey: "testMomentCity")
        guard requested, let place = model.places.first(where: { cityId == nil || $0.cityId == cityId }) else { return }
        model.debugNotificationStatus = "\(await model.moments.notifications.authorizationStatus())"
        try? await Task.sleep(for: .seconds(defaults.double(forKey: "testMomentDelay").clamped(1, 30)))
        await model.handlePush(userInfo: ["v": "1", "city_id": place.cityId, "moment_id": "debug-\(UUID().uuidString.prefix(8))",
                                          "type": defaults.string(forKey: "testMomentType") ?? "first_snow", "severity": "severe"])
    }
}

private extension Double {
    func clamped(_ low: Double, _ high: Double) -> Double { Swift.min(Swift.max(self, low), high) }
}

/// Hidden element carrying the notification status seen before the test moment.
struct NotificationStatusProbe: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Text(verbatim: model.debugNotificationStatus)
            .font(.system(size: 1))
            .opacity(0.01)
            .frame(width: 1, height: 1)
            .accessibilityIdentifier("debug.notificationStatus")
            .accessibilityLabel(Text(verbatim: model.debugNotificationStatus.isEmpty ? "pending" : model.debugNotificationStatus))
    }
}
#endif
