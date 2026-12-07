import XCTest
import MeanwhileKit

final class CityIndexLoaderTests: XCTestCase {
    func testGunzipRejectsNonGzipData() {
        XCTAssertThrowsError(try Gzip.decompress(Data("{}".utf8)))
    }

    func testLoadsTheBundledIndexOffTheMainThreadAndSearchesOffline() async throws {
        let search = try await CityIndexLoader.shared.load()
        XCTAssertGreaterThan(search.cityCount, 100_000)
        // REQ-PLC-002: "Vanc" returns both Vancouvers first, with no network.
        let top = search.search("Vanc").prefix(2)
        XCTAssertEqual(top.map(\.name), ["Vancouver", "Vancouver"])
        XCTAssertEqual(Set(top.map(\.country)), ["CA", "US"])
    }

    func testLoadIsSharedBetweenCallers() async throws {
        async let a = CityIndexLoader.shared.load()
        async let b = CityIndexLoader.shared.load()
        let (x, y) = try await (a, b)
        XCTAssertTrue(x === y)
    }

    /// T102 reference only: the acceptance target (< 30 ms) is for an iPhone 12, not the simulator.
    func testFourCharacterQueryTimingOnSimulator() async throws {
        let search = try await CityIndexLoader.shared.load()
        var samples: [Double] = []
        for q in ["vanc", "amst", "kra", "cebu", "lond", "sydn", "toky", "lago"] {
            let start = DispatchTime.now().uptimeNanoseconds
            _ = search.search(q)
            samples.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
        }
        samples.sort()
        print("T102 simulator city search ms: median \(samples[samples.count / 2]) max \(samples.last!)")
    }
}
