// Control Center and Lock Screen control (REQ-SYS-002), iOS 18 and later only; on iOS 17 the bundle
// leaves it out and the app works without it. The picker lists the stored places (PlaceEntity, shared
// with the widget and Siri); a deleted place falls back to the first place (WidgetPlaces.resolve).
import AppIntents
import SwiftUI
import WidgetKit
import SkyAwayKit

@available(iOS 18.0, *)
struct PlaceControl: ControlWidget {
    static let kind = "app.askyaway.place.control"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: Self.kind, provider: PlaceControlProvider()) { value in
            ControlWidgetButton(action: value.intent) {
                Label {
                    Text(verbatim: value.title)
                } icon: {
                    Image(systemName: "cloud.sun")
                }
            }
        }
        .displayName(LocalizedStringResource("control.title", defaultValue: "Their sky", table: "Localizable"))
    }
}

@available(iOS 18.0, *)
struct SelectControlPlaceIntent: ControlConfigurationIntent {
    static var title = LocalizedStringResource("control.title", defaultValue: "Their sky", table: "Localizable")

    @Parameter(title: LocalizedStringResource("widget.place_label", table: "Localizable"))
    var place: PlaceEntity?

    init() {}
}

@available(iOS 18.0, *)
struct PlaceControlProvider: AppIntentControlValueProvider {
    struct Value {
        var place: WidgetPlace?

        var title: String { place?.name ?? L10n.string("web.brand") }

        /// Opens the place's sky; with no places yet, just the app.
        var intent: ShowPlaceSkyIntent {
            place.map { ShowPlaceSkyIntent(place: PlaceEntity(place: $0)) } ?? ShowPlaceSkyIntent()
        }
    }

    func previewValue(configuration: SelectControlPlaceIntent) -> Value {
        Value(place: configuration.place?.place)
    }

    func currentValue(configuration: SelectControlPlaceIntent) async throws -> Value {
        let container = try await WidgetPlaces.container()
        return Value(place: try WidgetPlaces.resolve(id: configuration.place?.id, in: container))
    }
}
