import XCTest

/// NFR-001 (T067): the main screen with cached data is visible within 1.0 s of launch on an
/// iPhone 12. Runs in the MeanwhilePerformance scheme (optimised Performance configuration); the
/// Meanwhile scheme skips it. The app reports its own time from process start to the first frame
/// showing a place with cached data (`perf.launchMs`, see ios/Meanwhile/App/LaunchClock.swift).
/// The threshold is asserted on a real device only; on the simulator the numbers are just reported.
final class LaunchPerformanceTests: XCTestCase {
    static let target: Double = 1000
    static let launches = 5

    override func setUp() {
        continueAfterFailure = false
    }

    /// Fixture place files from this test bundle, passed to the app's seeder (devices cannot read
    /// the repository).
    private func seedEnvironment() throws -> [String: String] {
        var env: [String: String] = [:]
        for name in ["cebu", "krakow", "tromso-polar-night"] {
            let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json"), name)
            env["MW_SEED_" + name.replacingOccurrences(of: "-", with: "_")] = try String(contentsOf: url, encoding: .utf8)
        }
        return env
    }

    private func readLaunchMilliseconds(_ app: XCUIApplication) -> Double? {
        let probe = app.descendants(matching: .any)["perf.launchMs"]
        guard probe.waitForExistence(timeout: UITimeout.element) else { return nil }
        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline {
            if let ms = Double(probe.label) { return ms }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return nil
    }

    func testMainScreenWithCachedDataWithinOneSecond() throws {
        // Seed three places and their cached place files once.
        let app = XCUIApplication()
        app.launchArguments = ["-resetStore", "-seedFixtures"]
        app.launchEnvironment = try seedEnvironment()
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "panel").firstMatch.waitForExistence(timeout: UITimeout.element))

        // Relaunch from the store and cache only.
        var samples: [Double] = []
        for _ in 0..<Self.launches {
            app.terminate()
            app.launchArguments = []
            app.launchEnvironment = [:]
            app.launch()
            samples.append(try XCTUnwrap(readLaunchMilliseconds(app), "the main screen never showed cached data"))
        }
        let report = PerfReport(name: "T067 launch to main screen with cached data", unit: "ms", samples: samples)
        report.attach(to: self)
        #if !targetEnvironment(simulator)
        XCTAssertLessThan(report.median, Self.target, report.summary)
        #endif
    }

    /// Xcode's own launch metric (time to first frame), for the xcresult report on device clouds.
    func testLaunchMetric() throws {
        measure(metrics: [XCTApplicationLaunchMetric(waitUntilResponsive: true)]) {
            XCUIApplication().launch()
        }
    }
}

/// Median and worst of a set of samples, printed with a "PERF" prefix and attached to the result.
struct PerfReport {
    var name: String
    var unit: String
    var samples: [Double]

    var sorted: [Double] { samples.sorted() }
    var median: Double { sorted.isEmpty ? .nan : sorted[sorted.count / 2] }
    var worst: Double { sorted.last ?? .nan }

    var summary: String {
        let list = samples.map { String(format: "%.1f", $0) }.joined(separator: ", ")
        return String(format: "PERF %@: median %.1f %@, worst %.1f %@ (n=%d: %@)", name, median, unit, worst, unit, samples.count, list)
    }

    func attach(to test: XCTestCase) {
        print(summary)
        let attachment = XCTAttachment(string: summary)
        attachment.name = name
        attachment.lifetime = .keepAlways
        test.add(attachment)
    }
}
