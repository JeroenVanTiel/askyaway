import Foundation

/// Locates the repository root from this file's path so tests read /fixtures and /data directly.
enum TestSupport {
    /// .../ios/MeanwhileCore/Tests/MeanwhileCoreTests/TestSupport.swift -> repo root (5 levels up).
    static let repoRoot: URL = {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return url
    }()

    static func url(_ relativePath: String) -> URL {
        repoRoot.appendingPathComponent(relativePath)
    }

    static func data(_ relativePath: String) throws -> Data {
        try Data(contentsOf: url(relativePath))
    }
}
