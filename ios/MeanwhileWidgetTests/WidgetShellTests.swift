import XCTest
import MeanwhileKit

final class WidgetShellTests: XCTestCase {
    func testWidgetTestsSeeTheSharedCache() {
        XCTAssertEqual(AppGroup.placeFileCache().directory, AppGroup.placeFileCacheURL)
    }
}
