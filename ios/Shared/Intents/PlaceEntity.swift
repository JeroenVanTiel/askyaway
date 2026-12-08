// The place entity behind the widget's place picker (T070), Siri, Shortcuts and Spotlight (T107) and
// the iOS 18 control (T108). Compiled into both the app and the widget extension (ios/Shared is a
// synced folder of both targets). Everything is read from the local SwiftData store in the app group;
// nothing touches the network, so display names never leave the device (REQ-PLC-001, REQ-PLC-004).
import AppIntents
import SwiftData
import MeanwhileKit

struct PlaceEntity: AppEntity {
    // docs/strings has no widget-specific key yet; "Name" (onb.name_label) labels the picker. The
    // strings come from the extension's own bundle: MeanwhileWidget/Localizable.xcstrings is a
    // symlink to the generated MeanwhileKit catalog (App Intents metadata needs `bundle: .main`).
    // Names are verbatim (stringLiteral), never catalog keys.
    static var typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("onb.name_label", table: "Localizable"))
    static var defaultQuery = PlaceEntityQuery()

    let place: WidgetPlace
    var id: String { place.id }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: LocalizedStringResource(stringLiteral: place.name),
                              subtitle: LocalizedStringResource(stringLiteral: place.city.name))
    }
}

struct PlaceEntityQuery: EntityStringQuery {
    private func container() async throws -> ModelContainer { try await WidgetPlaces.container() }

    func entities(for identifiers: [PlaceEntity.ID]) async throws -> [PlaceEntity] {
        try await WidgetPlaces.places(ids: identifiers, in: container()).map(PlaceEntity.init)
    }

    func entities(matching string: String) async throws -> [PlaceEntity] {
        try await WidgetPlaces.places(matching: string, in: container()).map(PlaceEntity.init)
    }

    func suggestedEntities() async throws -> [PlaceEntity] {
        try await WidgetPlaces.all(in: container()).map(PlaceEntity.init)
    }

    func defaultResult() async -> PlaceEntity? {
        guard let container = try? await container() else { return nil }
        return (try? WidgetPlaces.resolve(id: nil, in: container)).flatMap { $0 }.map(PlaceEntity.init)
    }
}
