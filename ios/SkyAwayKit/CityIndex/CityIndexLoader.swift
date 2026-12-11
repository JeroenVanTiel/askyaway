import Foundation

/// Loads the bundled city index (data/city-index.v1.json.gz, REQ-PLC-002) once, off the main
/// thread, and shares the resulting `CitySearch`. Keystrokes never leave the device.
public actor CityIndexLoader {
    public static let shared = CityIndexLoader()

    public enum LoadError: Error { case missingResource }

    private var task: Task<CitySearch, Error>?
    private let resourceURL: () -> URL?

    public init(resourceURL: @escaping () -> URL? = {
        Bundle.main.url(forResource: "city-index.v1.json", withExtension: "gz")
    }) {
        self.resourceURL = resourceURL
    }

    public func load() async throws -> CitySearch {
        if let task { return try await task.value }
        let url = resourceURL()
        let task = Task.detached(priority: .userInitiated) { () throws -> CitySearch in
            guard let url else { throw LoadError.missingResource }
            let raw = try Gzip.decompress(Data(contentsOf: url, options: .mappedIfSafe))
            return try CitySearch(indexData: raw)
        }
        self.task = task
        do {
            return try await task.value
        } catch {
            self.task = nil
            throw error
        }
    }
}
