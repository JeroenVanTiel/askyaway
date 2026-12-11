import XCTest
import SkyAwayKit

final class WidgetShellTests: XCTestCase {
    func testWidgetTestsSeeTheSharedCache() {
        XCTAssertEqual(AppGroup.placeFileCache().directory, AppGroup.placeFileCacheURL)
    }
}
