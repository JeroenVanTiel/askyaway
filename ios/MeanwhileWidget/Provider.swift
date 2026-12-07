// Thin WidgetKit adapter around MeanwhileKit's WidgetTimeline (the tested logic).
import WidgetKit
import AppIntents
import MeanwhileKit

struct PlaceEntry: TimelineEntry {
    let model: WidgetEntryModel
    var date: Date { model.date }
}

enum PlaceTimeline {
    static func timeline(for place: WidgetPlace?, source: WidgetTimelineSource = WidgetTimelineSource()) -> Timeline<PlaceEntry> {
        let plan = source.plan(for: place)
        return Timeline(entries: plan.entries.map(PlaceEntry.init(model:)), policy: .after(plan.reloadAfter))
    }

    static func entry(for place: WidgetPlace?, source: WidgetTimelineSource = WidgetTimelineSource()) -> PlaceEntry {
        PlaceEntry(model: source.entry(for: place))
    }
}

/// Timeline for the configured place; resolves the place from the local store on every reload so
/// renamed places stay current and deleted ones fall back to the first place.
struct Provider: AppIntentTimelineProvider {
    private func place(for configuration: SelectPlaceIntent) async -> WidgetPlace? {
        guard let container = try? await WidgetPlaces.container() else { return configuration.place?.place }
        return (try? WidgetPlaces.resolve(id: configuration.place?.id, in: container)) ?? nil
    }

    func placeholder(in context: Context) -> PlaceEntry {
        PlaceTimeline.entry(for: nil)
    }

    func snapshot(for configuration: SelectPlaceIntent, in context: Context) async -> PlaceEntry {
        PlaceTimeline.entry(for: await place(for: configuration))
    }

    func timeline(for configuration: SelectPlaceIntent, in context: Context) async -> Timeline<PlaceEntry> {
        PlaceTimeline.timeline(for: await place(for: configuration))
    }
}
