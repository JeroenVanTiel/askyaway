// T108 (REQ-SYS-002): the iOS 18 control opens the chosen place's sky; a deleted place falls back to the
// first place; iOS 17 keeps building and running without it. The control lives in the extension (which
// tests cannot import), so its place resolution is WidgetPlaces.resolve, tested here, and its iOS 18
// gating is checked on the sources and the project settings.
import SwiftData
import XCTest
import MeanwhileKit

@MainActor
final class PlaceControlTests: XCTestCase {
    private func source(_ path: String) throws -> String {
        try String(contentsOf: TestRepo.url(path), encoding: .utf8)
    }

    func testDeletedPlaceFallsBackToTheFirstPlaceAndPickerListsStoredPlaces() throws {
        let store = PlaceStore(container: try PlaceStore.makeContainer(inMemory: true))
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        let mama = try store.add(name: "Mama", city: PlaceCity(id: "1717512", name: "Cebu City", admin1: nil, country: "PH",
                                                               lat: 10.3, lon: 123.9, tz: "Asia/Manila"), now: t)
        let lena = try store.add(name: "Lena", city: PlaceCity(id: "3094802", name: "Kraków", admin1: nil, country: "PL",
                                                               lat: 50.1, lon: 19.9, tz: "Europe/Warsaw"), now: t.addingTimeInterval(1))
        XCTAssertEqual(try WidgetPlaces.all(in: store.container).map(\.name), ["Mama", "Lena"])
        let chosen = lena.id.uuidString
        XCTAssertEqual(try WidgetPlaces.resolve(id: chosen, in: store.container)?.name, "Lena")
        try store.delete(lena)
        XCTAssertEqual(try WidgetPlaces.resolve(id: chosen, in: store.container)?.id, mama.id.uuidString)
    }

    func testControlResolvesThroughTheWidgetPlaces() throws {
        let control = try source("ios/MeanwhileWidget/Controls/PlaceControl.swift")
        XCTAssertTrue(control.contains("WidgetPlaces.resolve(id:"), "the control uses the shared fallback")
        XCTAssertTrue(control.contains("ShowPlaceSkyIntent(place:"), "the control opens the place's sky")
    }

    func testControlIsGatedToIOS18AndTheAppStillTargetsIOS17() throws {
        let control = try source("ios/MeanwhileWidget/Controls/PlaceControl.swift")
        let types = control.components(separatedBy: "\n").filter { $0.hasPrefix("struct ") }
        XCTAssertFalse(types.isEmpty)
        for line in types {
            let before = control.components(separatedBy: line)[0].components(separatedBy: "\n").suffix(3).joined()
            XCTAssertTrue(before.contains("@available(iOS 18.0, *)"), "\(line) is not gated to iOS 18")
        }
        let bundle = try source("ios/MeanwhileWidget/MeanwhileWidgetBundle.swift")
        XCTAssertTrue(bundle.contains("if #available(iOS 18.0, *)"))
        let project = try source("ios/Meanwhile.xcodeproj/project.pbxproj")
        XCTAssertTrue(project.contains("IPHONEOS_DEPLOYMENT_TARGET = 17.0;"))
        XCTAssertFalse(project.contains("IPHONEOS_DEPLOYMENT_TARGET = 18"))
    }
}
