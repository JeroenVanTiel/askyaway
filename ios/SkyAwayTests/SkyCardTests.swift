// T078: sky card (REQ-MOM-005). The share payload is the user's line plus https://<domain>/s/<city_id>;
// no display name unless the user typed it.
import XCTest
import SwiftUI
@testable import SkyAway
import SkyAwayKit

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

    // T118 (REQ-MOM-006): storm, earthquake and hazard_alert cards say the warning is informative only.
    private func card(_ type: String) -> SkyCardModel {
        SkyCardModel.make(type: type, place: place, file: file, now: file.generatedAt.addingTimeInterval(40 * 60), unit: .celsius)
    }

    func testWarningCardsCarryTheNote() {
        let note = "For information only. Follow official local warnings."
        for type in ["storm", "earthquake", "hazard_alert"] {
            XCTAssertEqual(card(type).warningNote, note, type)
            XCTAssertTrue(card(type).imageTexts(message: "").contains(note), "travels with the shared image")
            XCTAssertFalse(card(type).shareText(message: card(type).defaultLine).contains(note), "not in the message text")
        }
        for type in ["first_snow", "heat_wave", "cold_snap", "holiday_tomorrow"] {
            XCTAssertNil(card(type).warningNote, type)
        }
    }

    private func stormCard() -> some View {
        SkyCardImage(model: card("storm"), message: "Stay safe tonight.").frame(width: 350)
            .padding(20).background(Theme.background)
    }

    func testStormCardSnapshot() {
        assertSnapshot(stormCard(), size: CGSize(width: 390, height: 540), named: "skycard_storm_note")
    }

    func testStormCardRightToLeft() {
        assertSnapshot(stormCard(), size: CGSize(width: 390, height: 540), named: "skycard_storm_note_rtl",
                       layoutDirection: .rightToLeft)
    }

    func testStormCardAtAccessibilityXXXL() {
        assertSnapshot(stormCard(), size: CGSize(width: 390, height: 900), named: "skycard_storm_note_xxxl",
                       dynamicType: AccessibilityLayoutTests.xxxl)
    }

    // REQ-DAY-008: Send this sky from Their day, the current sky without a moment.
    func testSendThisSkyHasNoMomentAndNeverCarriesTheName() {
        let now = file.generatedAt.addingTimeInterval(40 * 60)
        let sky = SkyCardModel.now(place: place, file: file, now: now, unit: .celsius)
        XCTAssertFalse(sky.isMoment)
        XCTAssertTrue(card.isMoment)
        XCTAssertEqual(sky.headline, "The sky where Lena is now")
        XCTAssertNil(sky.detail)
        XCTAssertNil(sky.warningNote)
        let summaryKey = WeatherSummary.key(for: file, at: now, sky: try? PlaceSky.sky(for: file, at: now))
        XCTAssertEqual(sky.cardTitle, Copy.optional(summaryKey))
        XCTAssertFalse(sky.cardTitle?.isEmpty ?? true)
        XCTAssertNotNil(sky.temperature)
        XCTAssertEqual(sky.localTime, "16:40")
        XCTAssertEqual(sky.signature, card.signature)
        XCTAssertEqual(sky.defaultLine, card.defaultLine)
        for line in [sky.defaultLine, ""] {
            XCTAssertFalse(sky.imageTexts(message: line).joined().contains("Lena"))
            XCTAssertFalse(sky.shareText(message: line).contains("Lena"))
        }
        XCTAssertEqual(sky.shareText(message: "Thinking of you."),
                       "Thinking of you.\n\(AppConfig.siteBaseURL.absoluteString)/s/3094802")
    }

    func testSendThisSkyWithoutAPlaceFileHasNoTitleOrTemperature() {
        let sky = SkyCardModel.now(place: place, file: nil, now: file.generatedAt, unit: .celsius)
        XCTAssertNil(sky.cardTitle)
        XCTAssertNil(sky.temperature)
        XCTAssertEqual(sky.cityName, "Kraków")
        XCTAssertFalse(sky.isMoment)
    }
}
