#if DEBUG
import Foundation
import MeanwhileKit

/// DEBUG-only launch arguments for previews, UI tests and the simulator. Compiled out of Release.
///   -resetStore    start as a fresh install: no places, no settings, empty place-file cache
///   -seedFixtures  seed fixtures/place-files into the cache (re-dated to today) and three places
enum DebugLaunch {
    static var arguments: [String] { ProcessInfo.processInfo.arguments }
    static var resetStore: Bool { arguments.contains("-resetStore") }
    static var seedFixtures: Bool { arguments.contains("-seedFixtures") }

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
    static func seedIfRequested(_ model: AppModel, now: Date = Date()) {
        guard seedFixtures else { return }
        let seeds: [(name: String, file: String)] = [("Mama", "cebu"), ("Lena", "krakow"), ("Opa", "tromso-polar-night")]
        for seed in seeds {
            guard var file = FixtureFiles.placeFile(seed.file) else { continue }
            FixtureFiles.redate(&file, to: now)
            try? model.cache.store(file, fetchedAt: now)
            if !model.places.contains(where: { $0.cityId == file.city.id }) {
                let c = file.city
                let city = PlaceCity(id: c.id, name: c.name, admin1: c.admin1, country: c.country, lat: c.lat, lon: c.lon, tz: c.tz)
                _ = try? model.store.add(name: seed.name, city: city, now: now)
            }
        }
        if model.homeCity == nil {
            model.homeCity = PlaceCity(id: "2759794", name: "Amsterdam", admin1: "North Holland", country: "NL",
                                       lat: 52.37403, lon: 4.88969, tz: "Europe/Amsterdam")
        }
        model.reload()
        WidgetReloader.placesOrDataChanged()
    }
}

/// Reads /fixtures/place-files straight from the repository (the simulator shares the host file
/// system), so no test data is bundled into the app.
enum FixtureFiles {
    static let repoRoot: URL = {
        var url = URL(fileURLWithPath: #filePath)   // .../ios/Meanwhile/App/DebugLaunch.swift
        for _ in 0..<4 { url.deleteLastPathComponent() }
        return url
    }()

    static func placeFile(_ name: String) -> PlaceFile? {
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
