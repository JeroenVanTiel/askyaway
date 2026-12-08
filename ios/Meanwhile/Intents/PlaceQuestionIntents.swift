// "What time is it at <place>?" and "Is it a good time to call <place>?" (REQ-SYS-001). Answered in the
// app process from the app group store and cache (PlaceIntentData); works offline, nothing leaves the
// device. Phrases: MeanwhileShortcuts.
import AppIntents
import MeanwhileKit

struct TimeAtPlaceIntent: AppIntent {
    static var title = LocalizedStringResource("siri.title.time_at", defaultValue: "Time at a place", table: "Localizable")

    @Parameter(title: LocalizedStringResource("onb.name_label", table: "Localizable"))
    var place: PlaceEntity

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$place)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let answer = try PlaceIntentData.shared().time(placeID: place.id)
        let time = answer?.time ?? WidgetTimeline.localTime(Date(), in: place.place.city.timeZone)
        return .result(value: time, dialog: IntentDialog(stringLiteral: answer?.dialog ?? "\(place.place.name) \u{00B7} \(time)"))
    }
}

struct CallPlaceIntent: AppIntent {
    static var title = LocalizedStringResource("siri.title.call", defaultValue: "Good time to call?", table: "Localizable")

    @Parameter(title: LocalizedStringResource("onb.name_label", table: "Localizable"))
    var place: PlaceEntity

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$place)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Bool> & ProvidesDialog {
        let answer = try PlaceIntentData.shared().call(placeID: place.id)
        return .result(value: answer?.isGoodTime ?? false,
                       dialog: IntentDialog(stringLiteral: answer?.dialog ?? place.place.name))
    }
}

/// Siri and Spotlight phrases. English here; the Dutch phrases go in AppShortcuts.xcstrings once the
/// proposed shortcut.* keys are approved (see the S16 report).
struct MeanwhileShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TimeAtPlaceIntent(), phrases: [
            "What time is it at \(\.$place) in \(.applicationName)",
            "Time at \(\.$place) in \(.applicationName)",
        ], shortTitle: LocalizedStringResource("siri.title.time_at", defaultValue: "Time at a place", table: "Localizable"),
           systemImageName: "clock")
        AppShortcut(intent: CallPlaceIntent(), phrases: [
            "Is it a good time to call \(\.$place) in \(.applicationName)",
            "Can I call \(\.$place) in \(.applicationName)",
        ], shortTitle: LocalizedStringResource("siri.title.call", defaultValue: "Good time to call?", table: "Localizable"),
           systemImageName: "phone")
        AppShortcut(intent: ShowPlaceSkyIntent(), phrases: [
            "Show \(\.$place)'s sky in \(.applicationName)",
            "Show the sky at \(\.$place) in \(.applicationName)",
        ], shortTitle: LocalizedStringResource("siri.title.show_sky", defaultValue: "Show their sky", table: "Localizable"),
           systemImageName: "cloud.sun")
    }
}
