import Foundation
import MeanwhileKit

/// URLSession behind MeanwhileCore's HTTPClient. Ephemeral: no cookies, no URL cache on disk (the
/// place-file cache is the only cache).
struct URLSessionHTTPClient: HTTPClient {
    var session: URLSession = URLSession(configuration: .ephemeral)

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        var urlRequest = URLRequest(url: request.url, timeoutInterval: 20)
        urlRequest.httpMethod = request.method
        for (name, value) in request.headers { urlRequest.setValue(value, forHTTPHeaderField: name) }
        let (data, response) = try await session.data(for: urlRequest)
        return HTTPResponse(status: (response as? HTTPURLResponse)?.statusCode ?? 0, body: data)
    }
}
