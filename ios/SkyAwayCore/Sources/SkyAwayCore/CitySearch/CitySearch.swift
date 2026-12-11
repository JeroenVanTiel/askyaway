// City index loader and search over the city-index.v1 contract. Port of packages/city-search.
// The loader takes already-decompressed JSON `Data`; gunzip is the app's job. No networking.
import Foundation

public struct CityResult: Equatable {
    public var id: Int
    public var name: String
    /// Admin region name, nil if unknown.
    public var admin1: String?
    /// ISO 3166 alpha-2 country code.
    public var country: String
    public var lat: Double
    public var lon: Double
    /// IANA time zone, so callers can show local time.
    public var tz: String
    public var population: Int
    /// Landscape drawn under the sky.
    public var land: SkyLand

    public init(id: Int, name: String, admin1: String?, country: String, lat: Double, lon: Double,
                tz: String, population: Int, land: SkyLand = .hills) {
        self.id = id
        self.name = name
        self.admin1 = admin1
        self.country = country
        self.lat = lat
        self.lon = lon
        self.tz = tz
        self.population = population
        self.land = land
    }
}

public enum CitySearchError: Error, Equatable {
    /// The data starts with the gzip magic bytes: decompress it first.
    case gzippedInput
    case unsupportedVersion(Int)
    case malformed(String)
}

/// Row layout: id, name, search key, country, admin1 idx, lat, lon, tz idx, population, land code.
private struct CityRow: Decodable {
    let id: Int
    let name: String
    let key: [UInt8]
    let country: String
    let admin1Index: Int?
    let lat: Double
    let lon: Double
    let tzIndex: Int
    let population: Int
    let land: SkyLand

    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        id = try c.decode(Int.self)
        name = try c.decode(String.self)
        key = Array(try c.decode(String.self).utf8)
        country = try c.decode(String.self)
        admin1Index = try c.decodeIfPresent(Int.self)
        lat = try c.decode(Double.self)
        lon = try c.decode(Double.self)
        tzIndex = try c.decode(Int.self)
        population = try c.decode(Int.self)
        land = SkyLand(code: c.isAtEnd ? nil : try c.decode(Int.self))
    }
}

private struct IndexFile: Decodable {
    let v: Int
    let tz: [String]
    let admin1: [String]
    let cities: [CityRow]
}

public final class CitySearch {
    public static let defaultLimit = 10

    private let rows: [CityRow]
    private let admin1: [String]
    private let tz: [String]

    public var cityCount: Int { rows.count }

    /// - Parameter indexData: the decompressed `city-index.v1.json`.
    public init(indexData: Data) throws {
        if indexData.count >= 2, indexData[indexData.startIndex] == 0x1f, indexData[indexData.startIndex + 1] == 0x8b {
            throw CitySearchError.gzippedInput
        }
        let file: IndexFile
        do {
            file = try JSONDecoder().decode(IndexFile.self, from: indexData)
        } catch {
            throw CitySearchError.malformed(String(describing: error))
        }
        guard file.v == 1 else { throw CitySearchError.unsupportedVersion(file.v) }
        rows = file.cities
        admin1 = file.admin1
        tz = file.tz
    }

    /// Ranking (contract x-search): the query is trimmed, folded, and matched as a prefix of any
    /// '|' segment of the search key. Cities whose name (first segment) matches rank before cities
    /// that only match an alternate name; within each group the index order applies (population
    /// descending). An empty query or one containing '|' returns nothing.
    public func search(_ query: String, limit: Int = CitySearch.defaultLimit) -> [CityResult] {
        let folded = foldSearchText(trimLikeJavaScript(query))
        if folded.isEmpty || folded.contains("|") || limit <= 0 { return [] }
        let q = Array(folded.utf8)
        let needle = [UInt8(ascii: "|")] + q

        var byName: [CityRow] = []
        var byAlternate: [CityRow] = []
        for row in rows {
            if Self.hasPrefix(row.key, q) {
                byName.append(row)
                if byName.count >= limit { break } // the top `limit` are all name matches
            } else if byAlternate.count < limit && Self.contains(row.key, needle) {
                byAlternate.append(row)
            }
        }
        return (byName + byAlternate).prefix(limit).map(result)
    }

    /// A default home city for an IANA time zone (REQ-ONB-001): the zone's namesake city when the
    /// index has it ("Europe/Amsterdam" -> Amsterdam), otherwise the most populous city in the zone.
    /// nil when no city uses the zone.
    public func largestCity(inTimeZone identifier: String) -> CityResult? {
        guard let index = tz.firstIndex(of: identifier) else { return nil }
        let namesake = identifier.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") }
        var best: CityRow?
        var named: CityRow?
        for row in rows where row.tzIndex == index {
            if best == nil || row.population > best!.population { best = row }
            if row.name == namesake, named == nil || row.population > named!.population { named = row }
        }
        return (named ?? best).map(result)
    }

    private func result(_ row: CityRow) -> CityResult {
        CityResult(
            id: row.id,
            name: row.name,
            admin1: row.admin1Index.flatMap { $0 >= 0 && $0 < admin1.count ? admin1[$0] : nil },
            country: row.country,
            lat: row.lat,
            lon: row.lon,
            tz: row.tzIndex >= 0 && row.tzIndex < tz.count ? tz[row.tzIndex] : "UTC",
            population: row.population,
            land: row.land
        )
    }

    private static func hasPrefix(_ key: [UInt8], _ prefix: [UInt8]) -> Bool {
        if prefix.count > key.count { return false }
        for i in 0..<prefix.count where key[i] != prefix[i] { return false }
        return true
    }

    private static func contains(_ key: [UInt8], _ needle: [UInt8]) -> Bool {
        let n = needle.count
        if n > key.count { return false }
        let first = needle[0]
        var i = 0
        let last = key.count - n
        while i <= last {
            if key[i] == first {
                var j = 1
                while j < n && key[i + j] == needle[j] { j += 1 }
                if j == n { return true }
            }
            i += 1
        }
        return false
    }
}
