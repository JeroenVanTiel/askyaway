// On-disk cache of place files, one JSON envelope per city. The directory is injected (the app
// passes the app-group container in S15), so the package never decides where data lives.
import Foundation

public struct CachedPlace: Equatable {
    public var place: PlaceFile
    public var fetchedAt: Date
}

public struct PlaceFileCache {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    private struct Envelope: Codable {
        var fetchedAt: String
        var place: PlaceFile
        enum CodingKeys: String, CodingKey { case fetchedAt = "fetched_at", place }
    }

    private func fileURL(_ cityId: String) -> URL {
        directory.appendingPathComponent("\(cityId).json")
    }

    public func store(_ place: PlaceFile, fetchedAt: Date) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let stamp = formatISO8601Seconds((fetchedAt.timeIntervalSince1970 * 1000).rounded())
        let data = try JSONEncoder().encode(Envelope(fetchedAt: stamp, place: place))
        try data.write(to: fileURL(place.city.id), options: .atomic)
    }

    /// nil when there is no entry or it cannot be read (a corrupt entry is treated as missing).
    public func load(cityId: String) throws -> CachedPlace? {
        let url = fileURL(cityId)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        guard let data = try? Data(contentsOf: url),
              let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
              let ms = parseISO8601Millis(envelope.fetchedAt) else { return nil }
        return CachedPlace(place: envelope.place, fetchedAt: Date(timeIntervalSince1970: ms / 1000))
    }

    public func remove(cityId: String) throws {
        let url = fileURL(cityId)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
}
