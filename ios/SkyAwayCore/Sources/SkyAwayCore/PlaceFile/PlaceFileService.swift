// HTTP behind a protocol (the app implements it with URLSession in S15; tests use a fake), the
// request builder, and the service that combines cache, freshness policy and network.
import Foundation

public struct HTTPRequest: Equatable {
    public var url: URL
    public var method: String
    public var headers: [String: String]

    public init(url: URL, method: String, headers: [String: String]) {
        self.url = url
        self.method = method
        self.headers = headers
    }
}

public struct HTTPResponse: Equatable {
    public var status: Int
    public var body: Data

    public init(status: Int, body: Data) {
        self.status = status
        self.body = body
    }
}

public protocol HTTPClient {
    func send(_ request: HTTPRequest) async throws -> HTTPResponse
}

public enum PlaceFileError: Error, Equatable {
    case invalidCityId(String)
    case httpStatus(Int)
    case cityMismatch(requested: String, received: String)
}

public enum PlaceFileRequest {
    /// `GET <base>/v1/places/<city_id>.json`. The city id is the only variable part: no query, no
    /// body, no identifiers or coordinates (spec: no place data on the wire).
    public static func make(baseURL: URL, cityId: String) throws -> HTTPRequest {
        guard !cityId.isEmpty, cityId.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }) else {
            throw PlaceFileError.invalidCityId(cityId)
        }
        let url = baseURL
            .appendingPathComponent("v1")
            .appendingPathComponent("places")
            .appendingPathComponent("\(cityId).json")
        return HTTPRequest(url: url, method: "GET", headers: ["Accept": "application/json"])
    }
}

public struct PlaceFileResult: Equatable {
    public enum Origin: Equatable { case network, cache }
    public var place: PlaceFile
    public var origin: Origin
    /// generated_at is more than 12 h old: the UI shows the stale label.
    public var isStale: Bool
}

public final class PlaceFileService {
    private let baseURL: URL
    private let http: HTTPClient
    private let cache: PlaceFileCache
    private let policy: FetchPolicy
    private let clock: () -> Date

    public init(baseURL: URL, http: HTTPClient, cache: PlaceFileCache, policy: FetchPolicy = FetchPolicy(),
                clock: @escaping () -> Date = Date.init) {
        self.baseURL = baseURL
        self.http = http
        self.cache = cache
        self.policy = policy
        self.clock = clock
    }

    /// Returns the cached place file when the policy allows, otherwise fetches. If the fetch fails
    /// and a cached copy exists, the cached copy is returned (the stale label then does its job).
    public func place(cityId: String, trigger: FetchTrigger) async throws -> PlaceFileResult {
        let request = try PlaceFileRequest.make(baseURL: baseURL, cityId: cityId)
        let now = clock()
        let cached = try cache.load(cityId: cityId)
        func result(_ place: PlaceFile, _ origin: PlaceFileResult.Origin) -> PlaceFileResult {
            PlaceFileResult(place: place, origin: origin, isStale: policy.isStale(generatedAt: place.generatedAt, now: now))
        }

        if let cached = cached,
           !policy.shouldRefetch(cityId: cityId, fetchedAt: cached.fetchedAt, now: now, trigger: trigger) {
            return result(cached.place, .cache)
        }

        do {
            let response = try await http.send(request)
            guard response.status == 200 else { throw PlaceFileError.httpStatus(response.status) }
            let place = try JSONDecoder().decode(PlaceFile.self, from: response.body)
            guard place.city.id == cityId else {
                throw PlaceFileError.cityMismatch(requested: cityId, received: place.city.id)
            }
            try cache.store(place, fetchedAt: now)
            return result(place, .network)
        } catch {
            if let cached = cached { return result(cached.place, .cache) }
            throw error
        }
    }
}
