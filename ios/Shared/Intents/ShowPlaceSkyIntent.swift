// "Show <place>'s sky" (REQ-SYS-001), also the action of the iOS 18 control (REQ-SYS-002). Opens the
// app on that place's Their day. The request goes through the app group (PlaceOpenRequest), so it
// works whether perform() runs in the app or arrives before the scene is up.
import AppIntents
import MeanwhileKit

struct ShowPlaceSkyIntent: AppIntent {
    static var title = LocalizedStringResource("siri.title.show_sky", defaultValue: "Show their sky", table: "Localizable")
    static var openAppWhenRun = true

    /// Optional so the control can still open the app when no place exists yet.
    @Parameter(title: LocalizedStringResource("onb.name_label", table: "Localizable"))
    var place: PlaceEntity?

    init() {}

    init(place: PlaceEntity) {
        self.place = place
    }

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$place)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let place else { return .result(dialog: IntentDialog(stringLiteral: L10n.string("web.brand"))) }
        PlaceOpenRequest.post(id: place.id)
        let dialog = (try? PlaceIntentData.shared().showSky(placeID: place.id)) ?? nil
        return .result(dialog: IntentDialog(stringLiteral: dialog ?? place.place.name))
    }
}
