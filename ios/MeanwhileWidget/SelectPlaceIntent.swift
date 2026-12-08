// Place picker for the widget (T070); PlaceEntity is shared with the app (ios/Shared/Intents).
// Everything is read from the local SwiftData store in the app group; the intent never touches the
// network, so display names never leave the device (REQ-PLC-001, REQ-PLC-004).
import AppIntents
import SwiftData
import WidgetKit
import MeanwhileKit

struct SelectPlaceIntent: WidgetConfigurationIntent {
    static var title = LocalizedStringResource("web.brand", table: "Localizable")

    @Parameter(title: LocalizedStringResource("onb.name_label", table: "Localizable"))
    var place: PlaceEntity?

    init() {}

    init(place: PlaceEntity?) {
        self.place = place
    }
}
