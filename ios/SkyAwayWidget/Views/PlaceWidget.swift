import SwiftUI
import WidgetKit
import SkyAwayKit

/// One place per widget (REQ-SKY-003): home screen small and medium, lock screen rectangular and
/// circular. The views pad themselves, so the system content margins are off.
struct PlaceWidget: Widget {
    static let kind = "app.askyaway.place"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: SelectPlaceIntent.self, provider: Provider()) { entry in
            PlaceWidgetEntryView(entry: entry)
        }
        .configurationDisplayName(Text(LocalizedStringResource("widget.gallery_title", table: "Localizable")))
        .description(Text(LocalizedStringResource("widget.gallery_description", table: "Localizable")))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
        .contentMarginsDisabled()
        // StandBy keeps the sky full-bleed instead of dropping it for a plain background (REQ-SKY-005).
        .containerBackgroundRemovable(false)
    }
}
