// T078: sky card (REQ-MOM-005). The share payload is the user's line plus https://<domain>/s/<city_id>;
// no display name unless the user typed it.
import XCTest
@testable import Meanwhile
import MeanwhileKit

@MainActor
final class SkyCardTests: XCTestCase {
    private var store: PlaceStore!
    private var place: Place!
    private var file: PlaceFile!

    override func setUp() async throws {
        file = try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/krakow.json"))
        store = PlaceStore(container: try PlaceStore.makeContainer(inMemory: true))
        let c = file.city
        place = try store.add(name: "Lena", city: PlaceCity(id: c.id, name: c.name, admin1: c.admin1, country: c.country,
                                                             lat: c.lat, lon: c.lon, tz: c.tz))
    }

    private var card: SkyCardModel {
        SkyCardModel.make(type: "first_snow", place: place, file: file, now: file.generatedAt.addingTimeInterval(40 * 60),
                          unit: .celsius)
    }

    func testHeadlineUsesTheNameOnScreen() {
        XCTAssertTrue(card.headline.contains("Lena"), card.headline)
        XCTAssertEqual(card.detail, "First snow in Kraków")
        XCTAssertEqual(card.localTime, "16:40")
    }

    func testLinkIsTheCityPageOnly() {
        let url = card.shareURL
        XCTAssertEqual(url.absoluteString, "\(AppConfig.siteBaseURL.absoluteString)/s/3094802")
        XCTAssertNil(url.query)
        XCTAssertNil(url.fragment)
    }

    func testShareTextHasNoNameUnlessTyped() {
        for line in [card.defaultLine, "", "  Thinking of you. Is it sticking?  "] {
            let text = card.shareText(message: line)
            XCTAssertFalse(text.contains("Lena"), text)
            XCTAssertTrue(text.hasSuffix("/s/3094802"))
            XCTAssertFalse(card.imageTexts(message: line).joined().contains("Lena"))
        }
        XCTAssertTrue(card.shareText(message: "Lena, is it sticking?").contains("Lena"), "only what the user typed")
    }

    func testCardImageRendersOnDevice() throws {
        let image = try XCTUnwrap(SkyCardImage.render(card, message: "Thinking of you."))
        XCTAssertEqual(image.size.width, 360, accuracy: 1)
        XCTAssertGreaterThan(image.size.height, 300)
        XCTAssertNotNil(image.pngData())
    }

    func testCardSnapshot() {
        assertSnapshot(SkyCardImage(model: card, message: "Thinking of you. Is it sticking?").frame(width: 350)
                        .padding(20).background(Theme.background),
                       size: CGSize(width: 390, height: 480), named: "skycard_krakow")
    }
}
