#if DEBUG
import Foundation
import SkyAwayKit

/// `-seedDemoWorld` (owner demo video): made-up people in cities around the world that cover every
/// landscape, each with one weather pinned for the next day, so the recording shows many skies at
/// once. The place files are synthetic (no network); light comes from the real time of day there.
enum DemoWorld {
    struct Weather {
        var wmo: Int, cloud: Int, precip: Double = 0, snow: Double = 0, gust: Double = 12, temp: Double
    }

    struct Seed {
        var name: String
        var id: String, city: String, country: String, admin1: String?, lat: Double, lon: Double, tz: String
        var land: SkyLand
        var weather: Weather
    }

    // Lands as data/city-index.v1.json.gz has them (checked 2026-12-12).
    static let seeds: [Seed] = [
        Seed(name: "Mama", id: "1717512", city: "Cebu City", country: "PH", admin1: "Central Visayas", lat: 10.3157, lon: 123.8854,
             tz: "Asia/Manila", land: .city, weather: Weather(wmo: 63, cloud: 85, precip: 2.2, temp: 26)),
        Seed(name: "Kenji", id: "1850147", city: "Tokyo", country: "JP", admin1: "Tokyo", lat: 35.6895, lon: 139.6917,
             tz: "Asia/Tokyo", land: .city, weather: Weather(wmo: 0, cloud: 5, temp: 7)),
        Seed(name: "Jack", id: "2073124", city: "Darwin", country: "AU", admin1: "Northern Territory", lat: -12.4634, lon: 130.8456,
             tz: "Australia/Darwin", land: .coast, weather: Weather(wmo: 95, cloud: 95, precip: 6, gust: 60, temp: 29)),
        Seed(name: "Mere", id: "2186313", city: "Napier", country: "NZ", admin1: "Hawke's Bay Region", lat: -39.4926, lon: 176.9123,
             tz: "Pacific/Auckland", land: .coast, weather: Weather(wmo: 63, cloud: 90, precip: 3, gust: 110, temp: 14)),
        Seed(name: "Opa", id: "3133895", city: "Tromsø", country: "NO", admin1: "Troms", lat: 69.6496, lon: 18.956,
             tz: "Europe/Oslo", land: .coast, weather: Weather(wmo: 73, cloud: 85, precip: 0.6, snow: 0.6, temp: -4)),
        Seed(name: "Anna", id: "3413829", city: "Reykjavík", country: "IS", admin1: "Capital Region", lat: 64.1355, lon: -21.8954,
             tz: "Atlantic/Reykjavik", land: .coast, weather: Weather(wmo: 0, cloud: 5, temp: 1)),
        Seed(name: "Ingrid", id: "2644605", city: "Lerwick", country: "GB", admin1: "Scotland", lat: 60.1534, lon: -1.1443,
             tz: "Europe/London", land: .coast, weather: Weather(wmo: 3, cloud: 96, temp: 6)),
        Seed(name: "Lena", id: "3094802", city: "Kraków", country: "PL", admin1: "Lesser Poland", lat: 50.0614, lon: 19.9366,
             tz: "Europe/Warsaw", land: .city, weather: Weather(wmo: 96, cloud: 90, precip: 5, temp: 3)),
        Seed(name: "Luca", id: "2660253", city: "Interlaken", country: "CH", admin1: "Bern", lat: 46.6839, lon: 7.8664,
             tz: "Europe/Zurich", land: .mountains, weather: Weather(wmo: 45, cloud: 60, temp: 2)),
        Seed(name: "Lucía", id: "3696378", city: "Huaraz", country: "PE", admin1: "Ancash", lat: -9.5261, lon: -77.5287,
             tz: "America/Lima", land: .mountains, weather: Weather(wmo: 1, cloud: 10, temp: 12)),
        Seed(name: "Ibrahim", id: "2448085", city: "Agadez", country: "NE", admin1: "Agadez", lat: 16.9733, lon: 7.9911,
             tz: "Africa/Niamey", land: .dunes, weather: Weather(wmo: 0, cloud: 5, temp: 43)),
        Seed(name: "Amadou", id: "2449067", city: "Timbuktu", country: "ML", admin1: "Tombouctou", lat: 16.7735, lon: -3.0074,
             tz: "Africa/Bamako", land: .dunes, weather: Weather(wmo: 2, cloud: 40, gust: 65, temp: 30)),
        Seed(name: "Sam", id: "3166548", city: "Siena", country: "IT", admin1: "Tuscany", lat: 43.3186, lon: 11.3306,
             tz: "Europe/Rome", land: .hills, weather: Weather(wmo: 66, cloud: 90, precip: 1, temp: 0)),
        Seed(name: "Noor", id: "2799047", city: "Durbuy", country: "BE", admin1: "Wallonia", lat: 50.3529, lon: 5.4563,
             tz: "Europe/Brussels", land: .hills, weather: Weather(wmo: 53, cloud: 80, precip: 0.4, temp: 8)),
        Seed(name: "Rosa", id: "5308655", city: "Phoenix", country: "US", admin1: "Arizona", lat: 33.4484, lon: -112.074,
             tz: "America/Phoenix", land: .city, weather: Weather(wmo: 2, cloud: 50, temp: 12)),
    ]

    @MainActor
    static func seed(_ model: AppModel, now: Date) {
        let chosen = DebugLaunch.demoPeople.map { names in names.compactMap { n in seeds.first { $0.name == n } } } ?? seeds
        for seed in chosen {
            guard let file = placeFile(seed, now: now) else { continue }
            try? model.cache.store(file, fetchedAt: now)
            if !model.places.contains(where: { $0.cityId == seed.id }) {
                let city = PlaceCity(id: seed.id, name: seed.city, admin1: seed.admin1, country: seed.country,
                                     lat: seed.lat, lon: seed.lon, tz: seed.tz, land: seed.land)
                _ = try? model.store.add(name: seed.name, city: city, now: now)
            }
        }
        if model.homeCity == nil {
            model.homeCity = PlaceCity(id: "2759794", name: "Amsterdam", admin1: "North Holland", country: "NL",
                                       lat: 52.37403, lon: 4.88969, tz: "Europe/Amsterdam", land: .city)
        }
    }

    /// A place file with the seed's weather in every hour from 12 hours ago to 36 hours ahead.
    static func placeFile(_ seed: Seed, now: Date) -> PlaceFile? {
        let start = (now.timeIntervalSince1970 / 3600).rounded(.down) * 3600
        let w = seed.weather
        func iso(_ t: Double) -> String { formatISO8601Seconds(t * 1000) }
        let hours: [[String: Any]] = (-12..<36).map { h in
            ["t": iso(start + Double(h) * 3600), "temp_c": w.temp, "wmo_code": w.wmo, "cloud_cover": w.cloud,
             "precip_mm": w.precip, "snowfall_cm": w.snow]
        }
        let isDay = ((try? PlaceSky.sky(forInputs: seed, at: now)) ?? 0) > -0.833
        // Holidays for "Coming up there" come from the Cebu fixture for Mama.
        let days: Any = seed.name == "Mama" ? (cebuDays() ?? []) : []
        let json: [String: Any] = [
            "v": 1,
            "city": ["id": seed.id, "name": seed.city, "country": seed.country, "admin1": seed.admin1 as Any,
                     "lat": seed.lat, "lon": seed.lon, "tz": seed.tz],
            "generated_at": iso(start), "source": "demo",
            "now": ["temp_c": w.temp, "wmo_code": w.wmo, "cloud_cover": w.cloud, "precip_mm": w.precip,
                    "snowfall_cm": w.snow, "wind_gust_kmh": w.gust, "is_day": isDay,
                    "summary_key": WeatherSummary.key(wmoCode: w.wmo, isDay: isDay)],
            "hourly": hours, "sun": [], "days": days, "moments": [],
            "attribution": ["Demo data"],
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: json) else { return nil }
        return try? JSONDecoder().decode(PlaceFile.self, from: data)
    }

    private static func cebuDays() -> Any? {
        guard let file = FixtureFiles.placeFile("cebu"), let data = try? JSONEncoder().encode(file),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return obj["days"]
    }
}

private extension PlaceSky {
    /// Sun altitude at the seed's city, for the file's day/night flag.
    static func sky(forInputs seed: DemoWorld.Seed, at date: Date) throws -> Double {
        try computeSky(SkyInputs(lat: seed.lat, lon: seed.lon, timeUtc: isoString(date), cloudCover: 0, precipMm: 0,
                                 snowfallCm: 0, wmoCode: 0)).sunAltitudeDeg
    }
}
#endif
