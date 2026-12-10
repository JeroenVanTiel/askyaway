// WidgetKit glue for the family views in MeanwhileKit/Widget/Views (T071).
import SwiftUI
import WidgetKit
import MeanwhileKit

struct PlaceWidgetEntryView: View {
    let entry: PlaceEntry
    @Environment(\.widgetFamily) private var family
    /// Vibrant on a home-screen family means StandBy night mode (REQ-SKY-005).
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var content: WidgetContent {
        WidgetContent(model: entry.model, unit: AppSettings.shared.temperatureUnit)
    }

    var body: some View {
        switch family {
        case .accessoryRectangular:
            RectangularWidgetView(content: content)
                .containerBackground(for: .widget) { AccessoryWidgetBackground() }
        case .accessoryCircular:
            CircularWidgetView(content: content)
                .containerBackground(for: .widget) { AccessoryWidgetBackground() }
        case .systemMedium:
            MediumWidgetView(content: content)
                .containerBackground(for: .widget) { sky(photoScale: 1) }
        default:
            SmallWidgetView(content: content)
                .containerBackground(for: .widget) { sky(photoScale: SkyPhotoLayer.smallWidgetScale) }
        }
    }

    private func sky(photoScale: CGFloat) -> some View {
        WidgetSkyBackground(model: entry.model, shape: .wide, home: AppSettings.shared.homeCity,
                            style: renderingMode == .vibrant ? .night : .standard, photoScale: photoScale)
    }
}
