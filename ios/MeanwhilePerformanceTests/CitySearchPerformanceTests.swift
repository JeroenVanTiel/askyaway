import XCTest
import MeanwhileKit

/// REQ-PLC-002 (T102): a 4-character city query returns in under 30 ms on an iPhone 12, with the
/// bundled index loaded off the main thread. Run in the optimised Performance configuration.
@MainActor
final class CitySearchPerformanceTests: XCTestCase {
    static let target: Double = 30
    static let queries = ["vanc", "amst", "lond", "pari", "cebu", "sydn", "toky", "lago",
                          "kra", "tromso", "sao ", "new ", "port", "sant", "berl", "mumb"]
    /// No city starts with this, so every row is scanned: the slowest possible 4-character query.
    static let fullScan = "zzzq"

    func testIndexLoadsWithoutBlockingTheMainThread() async throws {
        let loader = CityIndexLoader()           // fresh instance, not the shared cache
        var mainTicks = 0
        let timer = Timer.scheduledTimer(withTimeInterval: 0.01, repeats: true) { _ in mainTicks += 1 }
        let start = Date()
        let search = try await loader.load()
        let loadMs = Date().timeIntervalSince(start) * 1000
        timer.invalidate()
        XCTAssertGreaterThan(search.cityCount, 100_000)
        // The main run loop kept turning while the index was decompressed and decoded.
        XCTAssertGreaterThan(mainTicks, Int(loadMs / 10 / 4), "main thread was blocked during the load")
        PerfReport(name: "T102 index load (off main)", unit: "ms", samples: [loadMs]).attach(to: self)
    }

    func testFourCharacterQueriesUnderThirtyMilliseconds() async throws {
        let search = try await CityIndexLoader.shared.load()
        _ = search.search("warm")                // first query pays one-time costs
        var typical: [Double] = []
        for q in Self.queries.map({ String($0.prefix(4)) }) {
            let runs = (0..<7).map { _ in PerfSupport.milliseconds { _ = search.search(q) } }.sorted()
            typical.append(runs[runs.count / 2])
        }
        let scans = (0..<7).map { _ in PerfSupport.milliseconds { _ = search.search(Self.fullScan) } }
        let report = PerfReport(name: "T102 4-char query (median per query)", unit: "ms", samples: typical)
        let worst = PerfReport(name: "T102 4-char full scan", unit: "ms", samples: scans)
        report.attach(to: self)
        worst.attach(to: self)
        if PerfSupport.isDevice {
            XCTAssertLessThan(report.worst, Self.target, report.summary)
            XCTAssertLessThan(worst.median, Self.target, worst.summary)
        }
    }

    /// Xcode's clock metric for one typical query, for the xcresult report on device clouds.
    func testQueryClockMetric() async throws {
        let search = try await CityIndexLoader.shared.load()
        measure(metrics: [XCTClockMetric()]) {
            for _ in 0..<10 { _ = search.search("vanc") }
        }
    }
}
