import XCTest
@testable import SkyAwayCore

final class PackageSmokeTests: XCTestCase {
    func testRepoRootContainsFixturesAndSchemas() {
        let fm = FileManager.default
        for dir in ["fixtures/sky", "fixtures/place-files", "schemas"] {
            XCTAssertTrue(fm.fileExists(atPath: TestSupport.url(dir).path), "missing \(dir) under \(TestSupport.repoRoot.path)")
        }
    }

    func testPackageVersionIsExposed() {
        XCTAssertFalse(SkyAwayCore.version.isEmpty)
    }
}
