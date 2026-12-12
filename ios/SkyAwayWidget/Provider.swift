// Thin WidgetKit adapter around SkyAwayKit's WidgetTimeline (the tested logic).
import WidgetKit
import AppIntents
import SkyAwayKit

struct PlaceEntry: TimelineEntry {
    let model: WidgetEntryModel
    var date: Date { model.date }
}

enum PlaceTimeline {
    static func timeline(for place: WidgetPlace?, family: WidgetFamily = .systemSmall,
                         source: WidgetTimelineSource = WidgetTimelineSource()) -> Timeline<PlaceEntry> {
        let plan = source.plan(for: place, surface: surface(for: family))
        return Timeline(entries: plan.entries.map(PlaceEntry.init(model:)), policy: .after(plan.reloadAfter))
    }

    /// Lock screen families keep a smaller timeline: WidgetKit refuses theirs at 1,440 entries.
    static func surface(for family: WidgetFamily) -> WidgetSurface {
        switch family {
        case .accessoryRectangular, .accessoryCircular, .accessoryInline: .lockScreen
        default: .homeScreen
        }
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
        PlaceTimeline.timeline(for: await place(for: configuration), family: context.family)
    }
}
