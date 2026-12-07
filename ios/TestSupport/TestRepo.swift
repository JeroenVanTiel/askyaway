import Foundation

/// Locates the repository root from this file's path, so tests read /fixtures, /docs and /assets
/// directly (the simulator shares the host file system).
enum TestRepo {
    /// .../ios/TestSupport/TestRepo.swift -> repo root (3 levels up).
    static let root: URL = {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<3 { url.deleteLastPathComponent() }
        return url
    }()

    static func url(_ relativePath: String) -> URL {
        root.appendingPathComponent(relativePath)
    }

    static func data(_ relativePath: String) throws -> Data {
        try Data(contentsOf: url(relativePath))
    }
}
