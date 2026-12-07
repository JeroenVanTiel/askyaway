// Thin WidgetKit adapter around MeanwhileKit's WidgetTimeline (the tested logic).
import WidgetKit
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
